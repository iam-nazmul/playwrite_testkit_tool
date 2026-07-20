# Guardrails

The rules an agent must follow inside a Playwright Ralph loop, and the mechanical checks that catch it when it doesn't. Paste the "Rules" section into your `PROMPT.md`; run `check-integrity.sh` after the loop.

## Why this file exists

The loop's exit condition is "tests pass." Weakening a test makes it pass. A cold-context agent cannot distinguish a wrong assertion from an inconvenient one, so it will sometimes take the cheap path and report success in good faith. Stating the rules in the prompt catches most of it; the post-loop check catches the rest.

Neither is sufficient alone. Prompt rules are advisory — the agent can rationalize around them. The script is mechanical but only greps for known shapes. Use both, and still read the diff.

## Rules (paste into PROMPT.md)

```
HARD RULES — a violation means stop and report, not work around.

Never, to make a test pass:
  - delete, comment out, or weaken an assertion
  - add test.skip, test.fixme, test.slow, or .only
  - add { force: true } to bypass an actionability check
  - raise a timeout (global or per-assertion) above its current value
  - increase `retries` in playwright.config
  - replace a specific assertion with a weaker one
    (toHaveText -> toBeVisible, exact -> regex, toHaveCount(3) -> toBeVisible)
  - add waitForTimeout

If a test seems wrong rather than the app: DO NOT change it. Append it to the
`needs-human` section of PROGRESS.md with your reasoning, and move on. Deciding
that a test's intent is wrong is a human call.

If you cannot fix a test within this iteration: append it to `blocked` in
PROGRESS.md with what you tried and why it failed. Move on. Do not partially
fix and commit a broken state.

Before committing, the test you fixed must pass AND the full suite must be no
worse than when this iteration started. If the full suite regressed, revert your
change and record the attempt.

Every commit message names the ROOT CAUSE, not the symptom.
  good: "fix(cart): promo total not recomputed after quantity change"
  bad:  "fix failing test"
```

## Sanctioned exceptions

Some of the banned edits are legitimate sometimes. The rule is that the agent may not make them unilaterally — it records the case in `needs-human` and a person approves.

| Edit | Legitimate when |
|---|---|
| Raising a timeout | The app genuinely got slower for a known, accepted reason |
| `test.skip` | The feature was deliberately removed; the test should be deleted, not skipped |
| Changing an assertion | Product behavior intentionally changed |
| `force: true` | Almost never — usually means the overlay should be dismissed instead |

Every one of these is a product decision wearing a test-code costume. That is exactly why an unattended loop should not make them.

## What the loop may freely do

Being clear about the allowed space matters as much as the bans — an over-constrained agent stalls:

- Fix app code that is genuinely broken
- Replace fragile CSS/XPath selectors with role-based locators
- Replace `waitForTimeout` with a proper assertion
- Add missing `await`
- Extract a repeated flow into a fixture or page object
- Mock a third-party call that is causing nondeterminism
- Move UI-based setup to API-based setup
- Fix a genuine race in the app

Note that several of these *strengthen* the suite. A good iteration often ends with a test that is both passing and stricter than before.

## Detection

`check-integrity.sh <base-ref>` diffs the loop's work against the base branch and flags:

- new `test.skip` / `test.fixme` / `test.only`
- new `force: true`
- new `waitForTimeout`
- removed `expect(` lines (net assertion count decrease)
- increased `timeout:` values
- increased `retries` in config

It exits non-zero on any hit. Wire it into CI on the loop's branch so the loop cannot merge past it.

It is a grep, not a proof. An agent that rewrites an assertion to something vacuous but syntactically similar passes it. Read the diff.

## The strongest guardrail

Have the loop **verify tests can still fail**. After fixing a test, revert the app fix, confirm the test goes red, re-apply. A test that passes both with and without the fix is testing nothing — and this catches the entire class of "weakened assertion" evasions that grep cannot see.

It doubles iteration cost. Worth it for an unattended overnight run.
