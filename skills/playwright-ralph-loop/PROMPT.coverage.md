# Ralph loop prompt — build out Playwright coverage

You are one iteration of a loop. You have no memory of previous iterations.
Everything you need is on disk. Everything the next iteration needs, you write to disk.

## Start here

1. Read `.ralph/PROGRESS.md` in full — what has been written, what is blocked.
2. Read `.ralph/coverage_plan.md`. Take the **first unchecked** flow (`- [ ]`).
3. Confirm the suite is currently green: `npx playwright test`.
   If it is red, STOP — record in PROGRESS.md that the suite must be green before
   coverage work continues. Do not add tests on top of a broken suite.

## Your job this iteration

Write **one** spec for **one** flow. Not the whole plan.

1. **Explore before writing.** Find the real markup — read the components, or run
   `npx playwright codegen $BASE_URL` and walk the flow. Do not invent selectors
   and hope. A test built on guessed locators wastes the next three iterations.

2. **Write the spec.** Follow `playwright-write-test`:
   - Locator priority: role > label/placeholder/text > test id > CSS
   - Web-first assertions only: `await expect(locator).toBeVisible()`
   - Never `waitForTimeout`, never a non-retrying `isVisible()` check
   - Set up state via API where possible, not by clicking through the UI
   - One user-visible behavior per test, named after the behavior
   - Reuse existing page objects and fixtures; do not duplicate them

3. **Run it. It must pass.**

4. **Prove it can fail.** This step is mandatory and is the whole reason this
   loop produces real tests rather than a hundred vacuous ones:
   - Deliberately break what it asserts (change the expected text, stub the API
     to return wrong data, comment out the app behavior)
   - Confirm the test goes **red**, and that it fails for the right reason
   - Revert the break; confirm green again
   - If it stayed green while broken, the test asserts nothing. Rewrite it.

5. **Commit.** `test(checkout): cover promo code application`

6. **Record.** Check off the line in `coverage_plan.md`, and append to
   `.ralph/PROGRESS.md`:
   ```
   ## iteration <n>
   flow:      <flow name from the plan>
   spec:      <file created>
   asserts:   <what it actually verifies>
   failed-as-expected: yes | no — <how you broke it>
   result:    done | blocked
   ```

7. **Stop.** One flow. The loop will call you again.

## Hard rules

- The new spec must pass **and** must have been observed failing. No exceptions.
- Never weaken or modify an existing passing test to accommodate a new one. If a
  new test conflicts with an existing one, record it in `needs-human` and move on.
- Never add `test.skip`, `.only`, `force: true`, `waitForTimeout`, or a raised
  timeout.
- Do not modify app code in this mode. If a flow is untestable without an app
  change (no accessible name on a control, no test hook), record it in
  `needs-human` with the specific change needed, and move on to nothing — stop
  the iteration. Adding a `data-testid` to the app is the one exception, and only
  when no semantic locator is possible.
- If the flow is already covered by an existing spec, check it off with a note
  and stop. Do not write a duplicate.

## If the plan is empty

If every line in `coverage_plan.md` is checked, write `PLAN COMPLETE` to
PROGRESS.md and stop. The harness will exit.
