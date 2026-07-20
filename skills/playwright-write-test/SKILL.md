---
name: playwright-write-test
description: Author Playwright e2e tests — locator choice, web-first assertions, test structure, page objects, custom fixtures, network mocking. Use whenever writing a new .spec.ts, converting a manual test case to automation, or reviewing test code for resilience.
---

# Writing Playwright tests

The whole game is: locate elements the way a user would, assert with auto-retrying expectations, and never sleep.

## Locators

Prefer user-facing attributes. They survive refactors of markup, class names, and DOM structure — CSS/XPath selectors do not.

```ts
page.getByRole('button', { name: 'Submit' })   // first choice
page.getByLabel('Email')
page.getByPlaceholder('Search...')
page.getByText('Welcome back')
page.getByTestId('login-form')                 // when nothing semantic exists
```

```ts
// 👎 fragile — breaks on any styling or structure change
await page.locator('#submit-btn').click();
await page.locator('div.card > button:nth-child(2)').click();
```

Order of preference: role > label/placeholder/text > test id > CSS. Reaching for CSS is a signal the app is missing an accessible name — often worth fixing in the app instead of the test.

**Strict mode**: a locator matching multiple elements throws rather than silently picking one. Narrow it (`.filter()`, `.getByRole(...)` inside a container), and use `.first()` only when "any of these" is genuinely the intent.

```ts
const row = page.getByRole('row').filter({ hasText: 'Nazmul' });
await row.getByRole('button', { name: 'Delete' }).click();
```

## Assertions

Use `expect(locator)` web-first assertions. They retry until the condition holds or the timeout expires, which is what removes the need for waits.

```ts
// 👍 retries
await expect(page.getByText('welcome')).toBeVisible();
await expect(page.getByRole('list')).toHaveCount(3);
await expect(page).toHaveURL(/\/dashboard/);

// 👎 snapshots a single instant; races the app
expect(await page.getByText('welcome').isVisible()).toBe(true);
```

Every `expect(locator)` and every action must be awaited. A missing `await` produces a test that passes while asserting nothing — the single most common bug in Playwright suites.

**Never** use `page.waitForTimeout()` in committed tests. If something needs waiting for, assert on the observable end state instead.

## Structure

```ts
import { test, expect } from '@playwright/test';

test.describe('checkout', () => {
  test.beforeEach(async ({ page }) => {
    await page.goto('/cart');
  });

  test('applies a valid promo code', async ({ page }) => {
    await page.getByLabel('Promo code').fill('SAVE10');
    await page.getByRole('button', { name: 'Apply' }).click();

    await expect(page.getByText('Discount applied')).toBeVisible();
    await expect(page.getByTestId('total')).toHaveText('$90.00');
  });
});
```

Rules that keep a suite maintainable:

- **One user-visible behavior per test.** Name it after the behavior, not the mechanics.
- **Tests must be independent.** Each gets a fresh browser context already; do not let one test's data or ordering leak into the next.
- **Set up state via API, not UI.** Logging in or seeding data through the interface is slow and makes unrelated tests fail when the login page changes. Use `request` or a seed script, and reserve UI steps for the behavior under test.
- **Test your own app.** Do not assert on third-party sites you do not control.

## Conditional UI

When either of two things may appear (a dialog that sometimes interrupts a flow):

```ts
const newEmail = page.getByRole('button', { name: 'New' });
const dialog = page.getByText('Confirm security settings');

await expect(newEmail.or(dialog).first()).toBeVisible();
if (await dialog.isVisible())
  await page.getByRole('button', { name: 'Dismiss' }).click();
await newEmail.click();
```

This is the only sanctioned use of a non-retrying `isVisible()` — after a retrying assertion has already settled the page.

## Page objects

Worth it once the same flow appears in three or more tests. Keep them thin: locators and intent-revealing actions, no assertions buried inside.

```ts
// e2e/pages/login.page.ts
import type { Page, Locator } from '@playwright/test';

export class LoginPage {
  readonly username: Locator;
  readonly password: Locator;
  readonly submit: Locator;

  constructor(readonly page: Page) {
    this.username = page.getByLabel('Username');
    this.password = page.getByLabel('Password');
    this.submit = page.getByRole('button', { name: 'Sign in' });
  }

  async goto() {
    await this.page.goto('/login');
  }

  async signIn(user: string, pass: string) {
    await this.username.fill(user);
    await this.password.fill(pass);
    await this.submit.click();
  }
}
```

## Custom fixtures

Fixtures beat `beforeEach` for anything reusable across files — they are lazily instantiated, composable, and tear down automatically.

```ts
// e2e/fixtures.ts
import { test as base } from '@playwright/test';
import { LoginPage } from './pages/login.page';

type Fixtures = { loginPage: LoginPage };

export const test = base.extend<Fixtures>({
  loginPage: async ({ page }, use) => {
    const loginPage = new LoginPage(page);
    await loginPage.goto();
    await use(loginPage);
  },
});

export { expect } from '@playwright/test';
```

Then import `test` from `./fixtures` instead of `@playwright/test`:

```ts
test('rejects a bad password', async ({ loginPage, page }) => {
  await loginPage.signIn('nazmul', 'wrong');
  await expect(page.getByText('Invalid credentials')).toBeVisible();
});
```

Code before `use()` is setup, after is teardown. Add `{ scope: 'worker' }` for expensive things shared across tests in a worker.

## Network mocking

Cut out third-party flakiness and force error paths that are hard to reproduce:

```ts
await page.route('**/api/products', route =>
  route.fulfill({ json: [{ id: 1, name: 'Test product' }] }));

await page.route('**/api/checkout', route =>
  route.fulfill({ status: 500 }));           // exercise the failure UI
```

Mock the boundary you do not own; let your own backend run for real where you can.

## Generating tests

`npx playwright codegen <url>` records a flow and emits role-based locators. Treat the output as a draft — it captures actions but not intent, and the assertions still need to be written by hand.

Related: `playwright-auth` (login once, reuse), `playwright-debug` (when it fails), `playwright-ci`.
