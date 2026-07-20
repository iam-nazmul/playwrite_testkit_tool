---
name: playwright-ralph-loop
description: Run an agent in a Ralph loop against a Playwright suite — repeatedly re-running one prompt in a fresh context to drive a red suite green, or to build out coverage one flow per iteration. Use when asked to "loop until tests pass", "keep fixing until green", autonomously grow e2e coverage, or set up an unattended overnight test-fixing run. Covers the loop harness, state files, and the guardrails that stop an agent from faking a pass.
---

# Ralph loops with Playwright

A Ralph loop runs the *same* prompt against a *fresh* agent context, over and over, until an exit condition holds:

```bash
while :; do cat PROMPT.md | claude -p --dangerously-skip-permissions; done
```

Each iteration starts cold. That is the point — no context rot, no accumulated confusion — but it means **everything the next iteration needs to know must be on disk**, not in the conversation.

Playwright is one of the better Ralph targets: `npx playwright test` is a real oracle, so the loop has a ground truth to check itself against rather than the agent's own opinion of whether it is done.

## The hazard, first

The loop optimizes for whatever you make the exit condition. If that is "tests pass," the cheapest paths to passing are:

- deleting or weakening assertions
- `test.skip()` / `test.fixme()` on the failing test
- `{ force: true }` to bypass actionability checks
- raising timeouts until the race is hidden
- `expect(...)` on something trivially true
- editing the app to match a wrong test
- bumping `retries` so a flake passes on attempt three

An unattended agent will find these. It is not being adversarial — they are locally valid fixes, and a cold context cannot tell "this assertion was wrong" from "this assertion was inconvenient." **Guardrails are not optional decoration on a Ralph loop; they are the design.** See `guardrails.md` in this skill directory.

The strongest guardrail is a mechanical one: a check the agent does not control, run *after* the loop, that fails if the diff weakened the suite. `check-integrity.sh` in this directory does this.

## Setup

```
.ralph/
  PROMPT.md          # the loop prompt, re-read every iteration
  PROGRESS.md        # append-only log the agent writes each iteration
  fix_plan.md        # remaining work, one item per line
  iteration          # counter
```

`PROGRESS.md` is what makes the loop coherent across cold starts. Without it, iteration 7 re-attempts what iteration 3 already found impossible.

Run `./loop.sh fix` (in this skill directory) or copy it into the target repo. It handles the counter, max-iteration cap, no-progress detection, and the green-suite exit.

## Mode 1 — drive a red suite green

Use when: a suite is failing after a refactor, a dependency bump, or a long-neglected branch.

Exit condition: `npx playwright test` exits 0, verified by the harness rather than claimed by the agent.

`PROMPT.fix.md` is the template. Its shape:

1. Run the suite, capture output.
2. Pick **exactly one** failing test — the first, or the one blocking the most others.
3. Diagnose from the trace before editing (see `playwright-debug`).
4. Decide: is the test wrong, or is the app wrong? Write the reasoning to `PROGRESS.md`.
5. Fix that one thing.
6. Re-run *that test* to confirm, then the full suite to confirm nothing regressed.
7. Commit with a message naming the root cause.
8. Append to `PROGRESS.md`. Stop.

**One test per iteration** is the rule that makes Ralph work. An agent told to "fix all failures" in a fresh context makes broad speculative edits it cannot verify. One test, one commit, one verified result — the loop supplies the repetition.

If a test cannot be fixed in an iteration, the agent appends it to a `blocked` section in `PROGRESS.md` with the reason, and the next iteration skips it. Otherwise the loop wedges on the hardest test forever.

## Mode 2 — grow coverage

Use when: an app has thin e2e coverage and you want breadth built out unattended.

Exit condition: every flow in `coverage_plan.md` is checked off. This mode has no natural oracle — "enough coverage" is a judgment — so the plan file *is* the exit condition, and you write it up front.

`PROMPT.coverage.md` is the template. Its shape:

1. Read `coverage_plan.md`, take the first unchecked flow.
2. Explore the app to find the real selectors (`npx playwright codegen`, or read the components).
3. Write **one** spec for that flow, following `playwright-write-test`.
4. Run it. It must pass.
5. **Verify it can fail** — break the app expectation deliberately, confirm red, revert. A test that has never failed is not known to test anything.
6. Commit, check off the line, append to `PROGRESS.md`. Stop.

Step 5 is the coverage-mode equivalent of the integrity check. Without it a loop happily generates a hundred specs that assert nothing.

## Harness choice

Three ways to run the repetition:

| Harness | Use when |
|---|---|
| `loop.sh` (bash `while`) | Unattended, overnight, full autonomy. Cheapest and most common. |
| `/loop` skill | Interactive, you want to watch and interrupt. Self-paced or fixed interval. |
| Scheduled agent (`/schedule`) | Recurring — e.g. re-green the suite nightly against a moving `main`. |

`loop.sh` needs `--dangerously-skip-permissions` (or a permissive settings profile) since nothing will answer a prompt at 3am. That flag is why the sandbox rules below matter.

## Sandbox rules

Non-negotiable for an unattended loop:

- **Dedicated branch or git worktree.** Never loop on `main`. A worktree keeps the loop out of your working tree entirely — see `EnterWorktree`, or `git worktree add ../ralph-fix -b ralph/fix`.
- **Commit every iteration.** Commits are the loop's memory and your undo. A loop that fails to commit loses its work to the next iteration's edits.
- **Never point at production.** `BASE_URL` goes to a local or ephemeral environment. An agent looping unattended against prod will eventually submit a form.
- **Cap the iterations.** `MAX_ITER` in `loop.sh` defaults to 30. An uncapped loop on an unfixable test burns tokens until you notice.
- **Review the whole diff before merging.** The loop's output is a proposal, not a verified result. `git diff main...ralph/fix` and read every test change.

## Knowing it worked

After the loop stops, before you trust it:

```bash
./check-integrity.sh main    # skips, force:true, deleted assertions, timeout inflation
npx playwright test          # green from a clean checkout, not the agent's word
git log --oneline main..HEAD # one root cause per commit, or did it thrash?
```

A loop that ended green with a clean integrity check and readable commits did the work. A loop that ended green with six skipped tests did not, and the integrity check is what tells you which happened.

## When Ralph is the wrong tool

- **Flaky-suite triage.** A non-deterministic oracle makes the loop chase ghosts and "fix" tests that were passing. Stabilize first with `playwright-debug`, then loop.
- **One or two known failures.** Just fix them; loop overhead exceeds the work.
- **Design decisions.** "Should this be a page object?" has no oracle. Ralph is for grinding, not judgment.

Related: `playwright-debug` (the diagnosis each iteration performs), `playwright-write-test` (the standard generated tests must meet), `playwright-ci`.
