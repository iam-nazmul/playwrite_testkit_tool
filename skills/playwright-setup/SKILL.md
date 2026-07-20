---
name: playwright-setup
description: Scaffold or repair a Playwright test project — install, playwright.config.ts, directory layout, webServer, projects/devices, baseURL. Use when a repo has no Playwright yet, when adding a browser/mobile project, or when `npx playwright test` fails to start (config, browsers-not-installed, server-not-running errors).
---

# Playwright setup

Get a repo from zero to a green `npx playwright test`, or fix a config that will not boot.

## Decide before scaffolding

Read the repo first — do not scaffold blindly:

- `package.json` — is `@playwright/test` already there? What starts the dev server, and on what port?
- Existing `playwright.config.*`, `e2e/`, `tests/` — extend what exists rather than overwrite.
- Is this a component-test or e2e need? These skills target **e2e** (`@playwright/test`). Component testing is a separate, still-experimental runner.

If a config already exists, edit it. Never replace a config you did not write without showing the user the diff.

## Install

```bash
npm init playwright@latest        # interactive scaffold: config + example tests + CI file
npx playwright install --with-deps  # browsers; --with-deps needed on Linux/CI
```

For an existing project that only needs browsers, the second command alone is enough. A "browser executable doesn't exist" error always means this step was skipped.

## Config baseline

```ts
import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,   // fails the build if test.only was committed
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: process.env.CI ? 'github' : 'html',

  use: {
    baseURL: 'http://localhost:3000',
    trace: 'on-first-retry',       // see playwright-debug
  },

  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
    { name: 'firefox',  use: { ...devices['Desktop Firefox'] } },
    { name: 'webkit',   use: { ...devices['Desktop Safari'] } },
  ],

  webServer: {
    command: 'npm run start',
    url: 'http://localhost:3000',
    reuseExistingServer: !process.env.CI,
  },
});
```

Key choices and why:

- **`baseURL`** — lets tests call `page.goto('/login')`. Always set it; it makes the suite portable across local/staging/CI via `BASE_URL` env override.
- **`webServer`** — Playwright starts the app itself and waits for `url` to respond. `reuseExistingServer: !process.env.CI` means a dev server you already have running locally is reused, but CI always gets a fresh one.
- **`retries` on CI only** — retries locally hide flakes from the person best placed to fix them.
- **`forbidOnly`** — cheapest guard against a `test.only` silently disabling the suite.

Start with chromium only if the suite is new; add firefox/webkit once tests are stable, or cross-browser failures will swamp real signal.

## Layout

```
e2e/
  fixtures.ts            # custom fixtures, re-exports test/expect
  pages/                 # page objects
  auth.setup.ts          # auth setup project (see playwright-auth)
  *.spec.ts
playwright/.auth/        # generated storage state — gitignore this
playwright.config.ts
```

Add to `.gitignore`:

```
node_modules/
/test-results/
/playwright-report/
/blob-report/
/playwright/.cache/
/playwright/.auth/
```

`playwright/.auth/` holds live session cookies. Committing it leaks credentials — always confirm it is ignored before the first auth run.

## Verify

```bash
npx playwright test --list    # config loads, tests are discovered
npx playwright test --ui      # interactive run; best first smoke check
```

## Common startup failures

| Symptom | Cause |
|---|---|
| `Executable doesn't exist at ...` | `npx playwright install` not run |
| Host system missing dependencies | rerun with `--with-deps` (Linux) |
| `webServer` timeout | wrong `url`/port, or the app needs env vars the config does not pass |
| Zero tests found | `testDir` or `testMatch` does not match actual file names |
| Tests hang on CI, pass locally | `reuseExistingServer` true on CI, attaching to nothing |

Related: `playwright-write-test`, `playwright-auth`, `playwright-ci`.
