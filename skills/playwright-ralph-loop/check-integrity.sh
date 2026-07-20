#!/usr/bin/env bash
# Did the loop actually fix the tests, or just weaken them?
#
#   ./check-integrity.sh <base-ref>     e.g. ./check-integrity.sh main
#
# Exits non-zero if the diff contains a known suite-weakening pattern.
# This is a grep, not a proof — it catches the common evasions, not clever ones.
# Read the diff regardless.
set -uo pipefail

BASE="${1:-main}"
git rev-parse --verify "$BASE" >/dev/null 2>&1 || { echo "unknown ref: $BASE"; exit 2; }

DIFF=$(git diff "$BASE"...HEAD -- '*.ts' '*.js' '*.tsx')
[[ -n "$DIFF" ]] || { echo "no changes vs $BASE"; exit 0; }

fail=0
flag() { echo "FAIL: $1"; echo "$2" | sed 's/^/    /'; fail=1; }

added()   { echo "$DIFF" | grep '^+' | grep -v '^+++'; }
removed() { echo "$DIFF" | grep '^-' | grep -v '^---'; }

# 1. disabled tests
hits=$(added | grep -E 'test\.(skip|fixme|only)|describe\.(skip|only)' || true)
[[ -n "$hits" ]] && flag "tests disabled (skip/fixme/only)" "$hits"

# 2. actionability bypassed
hits=$(added | grep -E 'force:\s*true' || true)
[[ -n "$hits" ]] && flag "force: true added — bypasses actionability checks" "$hits"

# 3. hard waits
hits=$(added | grep -E 'waitForTimeout' || true)
[[ -n "$hits" ]] && flag "waitForTimeout added — hides a race" "$hits"

# 4. net assertion loss
add_n=$(added | grep -c 'expect(' || true)
rem_n=$(removed | grep -c 'expect(' || true)
if (( rem_n > add_n )); then
  flag "net assertion count dropped ($rem_n removed, $add_n added)" \
       "$(removed | grep 'expect(' | head -20)"
fi

# 5. timeout inflation
hits=$(added | grep -E 'timeout:\s*[0-9]' || true)
[[ -n "$hits" ]] && flag "timeout values changed — confirm these are justified" "$hits"

# 6. retries bumped
hits=$(git diff "$BASE"...HEAD -- '*playwright.config*' | grep '^+' | grep -E 'retries' || true)
[[ -n "$hits" ]] && flag "retries changed in config — masks flakes" "$hits"

echo
if (( fail )); then
  echo "INTEGRITY CHECK FAILED — the suite may be weaker, not fixed."
  exit 1
fi
echo "integrity check passed (no known weakening patterns)"
echo "this is necessary, not sufficient — still read: git diff $BASE...HEAD"
