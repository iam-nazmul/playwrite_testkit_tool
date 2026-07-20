---
name: playwright-ci
description: Run Playwright in CI — GitHub Actions and other providers, sharding, reporters, artifact upload, Docker, and keeping suites fast and non-flaky on shared runners. Use when adding e2e to a pipeline, splitting a slow suite, or triaging CI-only failures.
---

# Playwright in CI

## GitHub Actions

```yaml
name: Playwright Tests
on:
  push:
    branches: [main]
  pull_request:
    branches: [main]
jobs:
  test:
    timeout-minutes: 60
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - uses: actions/setup-node@v6
        with:
          node-version: lts/*
      - name: Install dependencies
        run: npm ci
      - name: Install Playwright Browsers
        run: npx playwright install --with-deps
      - name: Run Playwright tests
        run: npx playwright test
      - uses: actions/upload-artifact@v5
        if: ${{ !cancelled() }}
        with:
          name: playwright-report
          path: playwright-report/
          retention-days: 30
```

`if: ${{ !cancelled() }}` matters — without it the report is only uploaded on success, which is exactly when you do not need it.

`--with-deps` installs the OS libraries the browsers need. On Linux runners, omitting it is the most common cause of a pipeline that fails on the first browser launch.

## Config for CI

```ts
export default defineConfig({
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: process.env.CI ? 'github' : 'list',
  use: { trace: 'on-first-retry' },
});
```

The `github` reporter annotates failures inline on the PR diff. `workers: 1` is the safe starting point on a 2-core hosted runner; raise it only after measuring, since oversubscribed workers create timing flakes that look like app bugs.

## Sharding a slow suite

Split across parallel jobs:

```yaml
jobs:
  test:
    strategy:
      fail-fast: false
      matrix:
        shard: [1, 2, 3, 4]
    steps:
      # ...setup...
      - run: npx playwright test --shard=${{ matrix.shard }}/4
      - uses: actions/upload-artifact@v5
        if: ${{ !cancelled() }}
        with:
          name: blob-report-${{ matrix.shard }}
          path: blob-report/
```

Use `reporter: 'blob'` on sharded runs, then merge into one HTML report in a dependent job:

```bash
npx playwright merge-reports --reporter html ./all-blob-reports
```

Without merging you get N partial reports and no single view of the run. `fail-fast: false` keeps the other shards running so one failure does not hide the rest.

## Caching browsers

Browser binaries are large. Cache them on `~/.cache/ms-playwright`, keyed on the Playwright version in the lockfile — a version-agnostic key serves stale binaries that mismatch the library and fail confusingly. If the cache misses, `npx playwright install --with-deps` must still run.

## Docker

```
mcr.microsoft.com/playwright:v1.61.0-noble
```

Pin the image tag to the exact `@playwright/test` version in `package.json`. A mismatch between library and bundled browsers is a frequent, hard-to-read failure. The image already contains browsers and deps, so `playwright install` can be skipped.

## Other providers

The shape is identical everywhere — install deps, install browsers with `--with-deps`, run, upload the report. Provider-specific notes:

- **GitLab CI** — use the Playwright Docker image; publish `playwright-report/` as `artifacts:paths`.
- **Jenkins / self-hosted** — ensure the agent has a writable `HOME`, or browser installs land somewhere unexpected.
- **Any container** — Chromium may need `--no-sandbox`; prefer the official image over adding that flag, since it drops a real security boundary.

## Environment and secrets

Credentials and `BASE_URL` come from CI secrets, never the repo. Point `baseURL` at the deployed preview environment:

```ts
use: { baseURL: process.env.BASE_URL ?? 'http://localhost:3000' }
```

When testing a deployed URL, drop `webServer` from that run — otherwise CI starts a local server nobody talks to and pays the boot time anyway.

## Keeping CI honest

- Fail the build on flakes you have not triaged; a permanently-yellow suite gets ignored.
- Watch total wall time. Past ~10 minutes, shard before people start skipping the check.
- Set up state via API rather than UI (see `playwright-write-test`) — it is the single biggest runtime win.
- Review the HTML report's flaky section each week rather than raising `retries`.

Related: `playwright-setup`, `playwright-debug`, `playwright-auth`.
