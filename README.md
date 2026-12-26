# Playwright Testkit

A Claude Code plugin for browser UI test automation with Playwright — including
Ralph-loop autonomous test fixing, with guardrails that stop an agent from
weakening tests to make them pass.

## Install

### Any agent (Claude Code, Codex, Cursor, Gemini CLI, Copilot, ...)

```bash
npx skills add iam-nazmul/playwrite_testkit_tool --skill '*'
```

Run it from your project folder. The [`skills`](https://github.com/vercel-labs/skills)
CLI installs all 7 skills and prompts for which agents to install them for and
whether to install for this project or globally. Leave off `--skill '*'` to pick
individual skills instead.

To skip the prompts:

```bash
# All skills, for Claude Code and Codex
npx skills add iam-nazmul/playwrite_testkit_tool --skill '*' -a claude-code -a codex -y

# One skill, globally
npx skills add iam-nazmul/playwrite_testkit_tool --skill playwright-debug -g -a codex -y
```

The word `skills` is required: `npx add <url>` runs an unrelated npm package
called `add`.

This installs the **skills only**. Two things need more than that:

- `playwright-explore` needs the `playwright-browser` MCP server, which you add
  to your agent yourself. For Codex:
  `codex mcp add playwright-browser -- npx -y @playwright/mcp@latest --isolated`
- The test-integrity hook and the flake-triager agent come only with the Claude
  Code plugin below. `loop.sh` in `playwright-ralph-loop` also runs the `claude`
  CLI, so without the plugin its edit-time guard is missing.

### Claude Code plugin (skills + agent + hook + MCP server)

```bash
/plugin marketplace add iam-nazmul/playwrite_testkit_tool
/plugin install playwright-testkit@playwright-testkit-marketplace
```

To try a local checkout without installing:

```bash
claude --plugin-dir /path/to/playwrite_testkit_tool
```

Run `/reload-plugins` after editing anything in the plugin.

## What's in it

### Skills

Model-invoked — Claude loads them when the task matches. Also callable directly
as `/playwright-testkit:<name>`.

| Skill | Use when |
|---|---|
| [playwright-setup](skills/playwright-setup/SKILL.md) | No Playwright yet, adding a browser project, or `playwright test` won't start |
| [playwright-write-test](skills/playwright-write-test/SKILL.md) | Authoring or reviewing a spec — locators, assertions, page objects, fixtures |
| [playwright-auth](skills/playwright-auth/SKILL.md) | Tests need a logged-in user; login repeated in `beforeEach` |
| [playwright-debug](skills/playwright-debug/SKILL.md) | A test fails, flakes, or is CI-only |
| [playwright-ci](skills/playwright-ci/SKILL.md) | Adding e2e to a pipeline, sharding, artifacts |
| [playwright-explore](skills/playwright-explore/SKILL.md) | Testing a live site by hand through a real browser — filling forms, submitting data, reproducing a bug |
| [playwright-ralph-loop](skills/playwright-ralph-loop/SKILL.md) | Looping an agent to drive a red suite green, or grow coverage unattended |

### Agent

`@playwright-testkit:playwright-flake-triager` — diagnoses a failing or flaky test
and reports the root cause. **Read-only by design.** An agent that can both
diagnose and edit jumps to the first plausible fix; separating the two produces a
better fix and keeps "diagnosis" from quietly becoming "I disabled it."

### MCP server

[`.mcp.json`](.mcp.json) ships the official `@playwright/mcp` server as
`playwright-browser`. It starts automatically with the plugin and gives Claude a
real browser: navigate, read the page as an accessibility tree, fill forms,
click, submit, and inspect the console and network.

This is what lets anyone test a site **by hand through Claude** — describe the
flow in English, watch it happen in a visible browser, then promote the working
flow into a committed spec with `browser_generate_locator`.

Defaults chosen here:

| Flag | Why |
|---|---|
| `--isolated` | Browser profile stays in memory. No persisted cookies, and your real browser profile is never touched. |
| `--save-session` | Records the session so a walkthrough can be turned into a spec. |
| `--output-dir .playwright-mcp` | Keeps artifacts in the project, gitignored. |

It runs **headed** so you can watch. Add `--headless` for CI or a headless box.
To change any of this, copy `.mcp.json` into your project and edit the args — a
project-level `.mcp.json` takes precedence.

### Hook

A `PostToolUse` hook on `Write|Edit` ([guard-test-integrity.sh](hooks/guard-test-integrity.sh))
that inspects every edit to a test file and blocks when the edit *added* a
suite-weakening pattern. It covers both Playwright dialects:

| | TypeScript (`*.spec.ts`, `*.test.ts`, `playwright.config.*`) | Python (`test_*.py`, `*_test.py`, `conftest.py`) |
|---|---|---|
| Disabled test | `test.skip`, `test.fixme`, `.only` | `@pytest.mark.skip` / `skipif` / `xfail`, `pytest.skip()` |
| Bypassed checks | `force: true` | `force=True` |
| Hard wait | `waitForTimeout` | `wait_for_timeout`, `time.sleep` |
| Masked flake | increased `retries` | `@pytest.mark.flaky`, `reruns` |
| Weaker assertions | net loss of `expect()` | net loss of `assert` / `expect()` |

`skipif` is flagged deliberately — an always-false condition is the idiomatic way
to disable a test while looking like configuration.

It compares against the committed version, so **pre-existing** patterns are never
flagged — only regressions this edit introduced. That keeps false positives low
enough that the guard stays switched on, which is the only way a guard works.

## Why the guardrails exist

The plugin's centerpiece is the Ralph loop: run one prompt against a fresh agent
context, repeatedly, until the suite is green.

```bash
while :; do cat PROMPT.md | claude -p --dangerously-skip-permissions; done
```

Playwright is a good Ralph target because `npx playwright test` is a real oracle —
the loop has ground truth instead of the agent's opinion of doneness.

That same property is the hazard. **The loop optimizes for whatever you make the
exit condition, and the cheapest way to make tests pass is to weaken them.** Delete
an assertion, skip the test, add `force: true`, inflate a timeout. A cold-context
agent takes those paths in good faith, because it cannot distinguish a wrong
assertion from an inconvenient one.

So there are three layers, and they are load-bearing, not decoration:

1. **Prompt rules** — [`guardrails.md`](skills/playwright-ralph-loop/guardrails.md)
   and both PROMPT templates ban the shortcuts and name an explicit *allowed* list
   so the agent doesn't stall.
2. **The hook** — mechanical enforcement at edit time, which the agent does not
   control and cannot rationalize past.
3. **[`check-integrity.sh`](skills/playwright-ralph-loop/check-integrity.sh)** —
   post-loop diff audit before anything merges.

Layers 1 and 3 are advisory or after-the-fact. The hook is what makes the rules
bite during an unattended 3am run when nobody is reading the diff.

None of it is sufficient. `check-integrity.sh` is a grep — an agent that rewrites
an assertion into something vacuous but syntactically similar sails past it. The
genuinely strong check is the one in both prompt templates: **make the loop verify
tests can still fail** by reverting the fix and confirming red. Read the diff
before merging regardless.

## Testing a live site safely

The browser is real, so the data it submits is real. An agent filling forms can
place orders, email customers, and delete records — none of it undoable from
inside the session. [playwright-explore](skills/playwright-explore/SKILL.md)
requires an environment preflight before any write, and
[test-data.md](skills/playwright-explore/test-data.md) supplies traceable
`e2e-<date>-<rand>` identifiers, plus-addressed emails, reserved `555-01xx`
phone numbers, and processor test cards so anything created can be found and
deleted afterward.

Be clear-eyed about what the flags do and don't do:

- **`--isolated` is real isolation** — in-memory profile, nothing persists.
- **`--allowed-origins` / `--blocked-origins` are not.** Playwright's own docs
  state they "do not serve as a security boundary and do not affect redirects."
  Useful against accidents; useless as a control.
- **`--secrets` is not credential injection.** It replaces matching plain text in
  tool *responses* — the implementation's own comment calls it "a convenience and
  not a security feature." It redacts a password from a page dump; it does not
  let Claude type one it doesn't know, and it does not protect the site.

The controls that actually work are environmental: point it at local or staging,
use test-mode payment keys, and use accounts whose data you can afford to lose.

## Running a loop

```bash
git worktree add ../ralph-fix -b ralph/fix && cd ../ralph-fix
mkdir -p .ralph
cp <plugin>/skills/playwright-ralph-loop/PROMPT.fix.md .ralph/PROMPT.md
cp <plugin>/skills/playwright-ralph-loop/loop.sh .
./loop.sh fix
```

`loop.sh` refuses to run on `main`, on a dirty working tree, or against a
`BASE_URL` containing "prod". It caps iterations, detects stalls, and checks the
exit condition itself rather than trusting the agent's self-report. Read it before
pointing it at anything — it needs `--dangerously-skip-permissions` to run
unattended, which is exactly why those preflights are there.

For coverage generation, use `PROMPT.coverage.md` with a
[`coverage_plan.md`](skills/playwright-ralph-loop/coverage_plan.template.md) —
in that mode the plan file *is* the exit condition, since "enough coverage" has no
oracle.

## Scope

TypeScript e2e (`@playwright/test`). Component testing and the Python/Java/.NET
bindings are not covered.

## Layout

```
.claude-plugin/plugin.json        # manifest
.claude-plugin/marketplace.json   # optional, for distribution
skills/                           # 7 skills
agents/playwright-flake-triager.md
hooks/hooks.json
hooks/guard-test-integrity.sh
.mcp.json                         # playwright-browser MCP server
```

## Development

```bash
claude plugin validate . --strict   # manifest, skill/agent frontmatter, hooks.json
claude --plugin-dir .               # load without installing
/reload-plugins                     # pick up edits mid-session
```

## License

MIT
