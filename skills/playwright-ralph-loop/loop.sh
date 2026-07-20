#!/usr/bin/env bash
# Ralph loop harness for Playwright suites.
#
#   ./loop.sh fix        drive a red suite green (exits when the suite passes)
#   ./loop.sh coverage   build out coverage (exits when coverage_plan.md is done)
#
# Run this on a dedicated branch or git worktree. Never on main.
set -uo pipefail

MODE="${1:-fix}"
MAX_ITER="${MAX_ITER:-30}"
STALL_LIMIT="${STALL_LIMIT:-3}"   # consecutive iterations with no new commit
RALPH_DIR=".ralph"
PROMPT="$RALPH_DIR/PROMPT.md"

# --- preflight ---------------------------------------------------------------

branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || { echo "not a git repo"; exit 1; }
if [[ "$branch" == "main" || "$branch" == "master" ]]; then
  echo "refusing to loop on '$branch' — create a branch or worktree first:"
  echo "  git worktree add ../ralph-$MODE -b ralph/$MODE"
  exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
  echo "working tree is dirty — commit or stash first, or the loop's commits will"
  echo "be tangled with your uncommitted work."
  exit 1
fi

[[ -f "$PROMPT" ]] || { echo "missing $PROMPT (copy PROMPT.$MODE.md into place)"; exit 1; }

if [[ "${BASE_URL:-}" == *"prod"* ]]; then
  echo "BASE_URL looks like production ($BASE_URL). Refusing."
  exit 1
fi

mkdir -p "$RALPH_DIR"
touch "$RALPH_DIR/PROGRESS.md"
START_REF=$(git rev-parse HEAD)

echo "ralph:$MODE on $branch — max $MAX_ITER iterations, base $START_REF"

# --- loop --------------------------------------------------------------------

stalled=0
for (( i=1; i<=MAX_ITER; i++ )); do
  echo "=== iteration $i/$MAX_ITER ==="
  echo "$i" > "$RALPH_DIR/iteration"
  before=$(git rev-parse HEAD)

  # Fresh context every iteration — that is the whole point.
  cat "$PROMPT" | claude -p --dangerously-skip-permissions

  after=$(git rev-parse HEAD)
  if [[ "$before" == "$after" ]]; then
    stalled=$(( stalled + 1 ))
    echo "no commit this iteration (stall $stalled/$STALL_LIMIT)"
    if (( stalled >= STALL_LIMIT )); then
      echo "STOP: $STALL_LIMIT iterations without progress. Read $RALPH_DIR/PROGRESS.md."
      break
    fi
  else
    stalled=0
  fi

  # Exit condition, checked by the harness — never by the agent's self-report.
  case "$MODE" in
    fix)
      if npx playwright test >/dev/null 2>&1; then
        echo "SUITE GREEN after $i iterations"
        break
      fi
      ;;
    coverage)
      if ! grep -q '^\s*-\s*\[ \]' "$RALPH_DIR/coverage_plan.md" 2>/dev/null; then
        echo "COVERAGE PLAN COMPLETE after $i iterations"
        break
      fi
      ;;
  esac
done

# --- report ------------------------------------------------------------------

echo
echo "=== done ==="
git --no-pager log --oneline "$START_REF"..HEAD
echo
if [[ -x ./check-integrity.sh ]]; then
  ./check-integrity.sh "$START_REF" || echo "^^ integrity check FAILED — review before merging"
fi
echo "review the full diff before merging:  git diff $START_REF..HEAD"
