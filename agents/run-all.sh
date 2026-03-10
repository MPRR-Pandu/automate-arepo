#!/bin/bash
# Run agents sequentially, in parallel, or pick one
# Usage:
#   ./run-all.sh              — all 3 sequentially: review → test → refactor
#   ./run-all.sh parallel     — all 3 as subagents in one session
#   ./run-all.sh review       — just code-reviewer
#   ./run-all.sh test         — just test-writer
#   ./run-all.sh refactor     — just refactor-bot
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"

case "${1:-all}" in
  parallel) exec bash "$DIR/hat.sh" all "${@:2}" ;;
  review)   exec bash "$DIR/code-reviewer/run.sh" "${@:2}" ;;
  test)     exec bash "$DIR/test-writer/run.sh" "${@:2}" ;;
  refactor) exec bash "$DIR/refactor-bot/run.sh" "${@:2}" ;;
  all)
    echo "═══ Pipeline: review → test → refactor ═══"
    echo ""
    echo "═══ [1/3] Code Review ═══"
    bash "$DIR/code-reviewer/run.sh"
    echo ""
    echo "═══ [2/3] Test Writing ═══"
    bash "$DIR/test-writer/run.sh"
    echo ""
    echo "═══ [3/3] Refactoring ═══"
    bash "$DIR/refactor-bot/run.sh"
    echo ""
    echo "═══ Pipeline complete ═══"
    ;;
  *) echo "Usage: $0 [all|parallel|review|test|refactor]"; exit 1 ;;
esac
