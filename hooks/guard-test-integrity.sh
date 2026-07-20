#!/usr/bin/env bash
# PostToolUse guard: refuse test edits that weaken the suite instead of fixing it.
#
# Turns the playwright-ralph-loop guardrails into harness enforcement. During an
# unattended loop nobody is reading the diff in real time, so the prompt rules are
# advisory only — this makes them mechanical.
#
# Compares the file against its committed version and flags patterns the edit ADDED.
# Pre-existing waitForTimeout etc. are not flagged: only regressions introduced by
# this edit. That keeps false positives low enough that the guard stays enabled.
#
# Exits 0 always. Emits {"decision":"block","reason":...} to make Claude reckon
# with it — PostToolUse cannot prevent the write, so the agent is told to revert.
set -uo pipefail

input=$(cat)
file=$(jq -r '.tool_input.file_path // empty' <<<"$input")
[[ -n "$file" ]] || exit 0

# Only guard test files and Playwright config. Two dialects: @playwright/test
# (TypeScript) and pytest-playwright (Python, as used by Frappe benches).
lang=""
case "$file" in
  *.spec.ts|*.spec.js|*.test.ts|*.test.js|*playwright.config.*) lang=ts ;;
  */test_*.py|test_*.py|*_test.py|*/conftest.py|conftest.py)     lang=py ;;
  *) exit 0 ;;
esac
[[ -f "$file" ]] || exit 0

cd "$(dirname "$file")" 2>/dev/null || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

rel=$(git ls-files --full-name -- "$(basename "$file")" 2>/dev/null)
[[ -n "$rel" ]] || exit 0   # untracked: no baseline to compare against

old=$(git show "HEAD:$rel" 2>/dev/null) || exit 0
new=$(cat "$(basename "$file")")

# count <pattern> <text>
count() { grep -cE "$1" <<<"$2" 2>/dev/null || true; }

findings=""
note() { findings+="  - $1"$'\n'; }

check_added() {  # <regex> <label>
  local before after
  before=$(count "$1" "$old"); after=$(count "$1" "$new")
  (( after > before )) && note "$2 (was $before, now $after)"
}

if [[ "$lang" == ts ]]; then
  check_added 'test\.skip|test\.fixme|describe\.skip'  'disabled a test (skip/fixme)'
  check_added 'test\.only|describe\.only'              'added .only — disables the rest of the suite'
  check_added 'force:[[:space:]]*true'                 'added force: true — bypasses actionability checks'
  check_added 'waitForTimeout'                         'added waitForTimeout — hides a race instead of fixing it'
  check_added 'retries:[[:space:]]*[0-9]'              'changed retries — masks flakes'
  assertion='expect\('
else
  # pytest-playwright equivalents. skipif is included deliberately: an
  # always-false condition is the idiomatic way to disable a test while
  # looking like configuration.
  check_added '@pytest\.mark\.(skip|skipif|xfail)|pytest\.skip\(' 'disabled a test (skip/skipif/xfail)'
  check_added '@pytest\.mark\.(flaky|rerun)|reruns'               'added reruns/flaky — masks a flake instead of fixing it'
  check_added 'force[[:space:]]*=[[:space:]]*True'                'added force=True — bypasses actionability checks'
  check_added 'wait_for_timeout|time\.sleep'                      'added a hard wait — hides a race instead of fixing it'
  # `assert` and playwright.sync_api `expect(` both count as assertions.
  assertion='^[[:space:]]*assert[[:space:]]|expect\('
fi

# Net assertion loss: the shape most likely to be a real weakening.
a_old=$(count "$assertion" "$old"); a_new=$(count "$assertion" "$new")
(( a_new < a_old )) && note "removed assertions (was $a_old, now $a_new)"

[[ -z "$findings" ]] && exit 0

jq -n --arg f "$findings" --arg p "$rel" '{
  decision: "block",
  reason: ("Test-integrity guard: this edit to \($p) weakens the suite rather than fixing it:\n" + $f +
    "\nMaking a test pass by disabling or loosening it is not a fix. Revert this edit and either\n" +
    "(a) fix the underlying cause, or (b) if the test'"'"'s intent is genuinely wrong, stop and record\n" +
    "it under `needs-human` in .ralph/PROGRESS.md — that is a human decision, not yours to make.\n" +
    "If this change is deliberate and justified, say so explicitly and proceed.")
}'
exit 0
