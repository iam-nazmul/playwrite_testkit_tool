---
name: playwright-auth
description: Authenticate Playwright tests once and reuse the session — setup projects, storageState, per-role and per-worker auth, API login, and handling MFA/SSO. Use when tests need a logged-in user, when login is repeated in beforeEach, or when auth state leaks between tests.
---

# Authentication

Logging in through the UI in every test is the largest avoidable cost in most suites. Authenticate once, save the browser storage state, and start every test already signed in.

## Setup project (default choice)

One setup test performs the login and writes cookies + localStorage to a file:

```ts
// e2e/auth.setup.ts
import { test as setup, expect } from '@playwright/test';
import path from 'path';

const authFile = path.join(__dirname, '../playwright/.auth/user.json');

setup('authenticate', async ({ page }) => {
  await page.goto('/login');
  await page.getByLabel('Username or email address').fill(process.env.E2E_USER!);
  await page.getByLabel('Password').fill(process.env.E2E_PASSWORD!);
  await page.getByRole('button', { name: 'Sign in' }).click();

  // Login can set cookies across several redirects — wait for the settled state,
  // not just the click, or the saved state will be incomplete.
  await page.waitForURL('/dashboard');
  await expect(page.getByRole('button', { name: 'Account' })).toBeVisible();

  await page.context().storageState({ path: authFile });
});
```

Wire it up as a dependency so it runs before everything else:

```ts
// playwright.config.ts
projects: [
  { name: 'setup', testMatch: /.*\.setup\.ts/ },
  {
    name: 'chromium',
    use: { ...devices['Desktop Chrome'], storageState: 'playwright/.auth/user.json' },
    dependencies: ['setup'],
  },
]
```

Every test in `chromium` now starts authenticated, with no credentials in test files.

**Credentials come from env vars**, never literals in the repo. Keep them in `.env` (gitignored) locally and in CI secrets. And confirm `playwright/.auth/` is gitignored — that file is a live session.

## Testing the login flow itself

Opt out of the shared state for those specific tests:

```ts
test.use({ storageState: { cookies: [], origins: [] } });
```

Otherwise the test starts signed in and can never exercise the login page.

## Multiple roles

Write one state file per role in the setup project, then expose each as a fixture:

```ts
import { test as base } from '@playwright/test';

export const test = base.extend<{ adminPage: Page; userPage: Page }>({
  adminPage: async ({ browser }, use) => {
    const context = await browser.newContext({ storageState: 'playwright/.auth/admin.json' });
    await use(await context.newPage());
    await context.close();
  },
  userPage: async ({ browser }, use) => {
    const context = await browser.newContext({ storageState: 'playwright/.auth/user.json' });
    await use(await context.newPage());
    await context.close();
  },
});
```

Alternatively, keep one project per role in the config — cleaner when whole spec files are role-specific.

## Tests that mutate server-side account state

A shared account breaks under parallelism: one test's changes are visible to another. Give each worker its own account and authenticate once per worker:

```ts
export const test = baseTest.extend<{}, { workerStorageState: string }>({
  storageState: ({ workerStorageState }, use) => use(workerStorageState),

  workerStorageState: [async ({ browser }, use) => {
    const id = test.info().parallelIndex;
    const fileName = path.resolve(test.info().project.outputDir, `.auth/${id}.json`);

    if (fs.existsSync(fileName)) {
      await use(fileName);
      return;
    }

    // Authenticate in a clean environment — unset any inherited storage state.
    const page = await browser.newPage({ storageState: undefined });
    const account = await acquireAccount(id);   // unique per worker
    // ...perform login...
    await page.context().storageState({ path: fileName });
    await page.close();
    await use(fileName);
  }, { scope: 'worker' }],
});
```

## API login (fastest, when the app allows it)

Skip the browser entirely if the session is cookie-based:

```ts
setup('authenticate via API', async ({ request }) => {
  await request.post('/api/login', {
    data: { username: process.env.E2E_USER, password: process.env.E2E_PASSWORD },
  });
  await request.storageState({ path: authFile });
});
```

For token-in-localStorage apps, override `storageState` with the origin's local storage entries, or inject via `context.addInitScript`.

## MFA, SSO, and CAPTCHA

These cannot and should not be automated against a real provider. Options, best first:

1. A test-only account with MFA disabled, on a non-production environment.
2. A TOTP secret held in CI secrets, generating the code in the setup project.
3. A bypass/impersonation endpoint gated to non-production.

Never disable security controls in production to make tests pass, and never commit a TOTP seed.

## Expiring sessions

`storageState` is captured once per run. If the session TTL is shorter than the suite runtime, tests will fail late in the run with unexplained redirects to login — re-authenticate per worker, or lengthen the TTL in the test environment.

Related: `playwright-setup`, `playwright-write-test`, `playwright-ci`.
