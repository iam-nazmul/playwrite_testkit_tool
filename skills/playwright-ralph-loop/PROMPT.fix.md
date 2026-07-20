# Ralph loop prompt — drive the Playwright suite green

You are one iteration of a loop. You have no memory of previous iterations.
Everything you need is on disk. Everything the next iteration needs, you write to disk.

## Start here

1. Read `.ralph/PROGRESS.md` in full. It records what previous iterations did,
   what is blocked, and what needs a human. Do not redo work listed there.
2. Read `.ralph/fix_plan.md` if it exists.
3. Run `npx playwright test --reporter=list` and capture the failures.

## Your job this iteration

Fix **exactly one** failing test. Not two. Not "all the easy ones." One.

Pick the first failure that is not listed as `blocked` or `needs-human` in
PROGRESS.md. Prefer one that appears to block others (a failing auth setup
project blocks everything downstream — fix that first).

Then:

1. **Diagnose before editing.** Open the trace:
   `npx playwright show-trace test-results/<...>/trace.zip`
   Look at the DOM snapshot at the failing action, the network log, and the
   console. Understand *why* it failed. Do not guess from the error string alone.

2. **Decide: is the app wrong, or is the test wrong?**
   - App wrong -> fix the app. This is the common case and the valuable one.
   - Test wrong (fragile selector, missing await, hard wait, real race) -> fix
     the test *without weakening what it checks*.
   - Test's *intent* is wrong (it asserts behavior the product no longer has)
     -> STOP. Append to `needs-human` in PROGRESS.md with your reasoning. Move on.

3. **Fix it.** One root cause, minimal diff.

4. **Verify.**
   - Re-run just that test: `npx playwright test <file>:<line>` — must pass.
   - Confirm the fix is real: revert your change, confirm the test goes red
     again, re-apply. A test that passes either way is testing nothing.
   - Run the full suite. It must be no worse than when you started. If you
     regressed something, revert everything and record the attempt.

5. **Commit.** Message names the root cause, not the symptom.
   `fix(cart): promo total not recomputed after quantity change`

6. **Record.** Append to `.ralph/PROGRESS.md`:
   ```
   ## iteration <n>
   test:    <spec file>:<line> — <test name>
   cause:   <root cause in one line>
   fix:     <what you changed and why>
   result:  passing | blocked | needs-human
   suite:   <N passed, M failed>
   ```

7. **Stop.** Do not start another test. The loop will call you again.

## Hard rules

Never, to make a test pass:
- delete, comment out, or weaken an assertion
- add `test.skip`, `test.fixme`, `test.slow`, or `.only`
- add `{ force: true }`
- raise any timeout above its current value
- increase `retries` in playwright.config
- replace a specific assertion with a weaker one
  (`toHaveText` -> `toBeVisible`, exact -> regex, `toHaveCount(3)` -> `toBeVisible`)
- add `waitForTimeout`

These make the number go green while making the suite worse. If the only way you
can see to pass is on that list, the answer is `needs-human`, not the shortcut.

You **may** freely: fix genuinely broken app code, replace CSS/XPath selectors
with role-based locators, replace `waitForTimeout` with a real assertion, add
missing `await`, mock a nondeterministic third-party call, move UI setup to API
setup, fix a real race. Several of these leave the test *stronger* — good.

If you cannot fix it this iteration: append to `blocked` in PROGRESS.md with what
you tried and why it failed, then stop. Do not commit a half-fix.

## Conventions

Follow the project's existing test conventions. Locator priority is
role > label/text > test id > CSS. Every action and every `expect(locator)` is
awaited. See the `playwright-write-test` and `playwright-debug` skills.
