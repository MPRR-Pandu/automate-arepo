#!/bin/bash
# Hat system CLI — apply, inspect, list, and run agent+hat compositions.
#
# Usage:
#   ./hat.sh list                                 # show agents and hats
#   ./hat.sh inspect <hat> [agent]                # show resolved config + source map
#   ./hat.sh apply <hat> [agent]                  # generate composed settings.json
#   ./hat.sh run <hat> [agent] [prompt]           # launch claude with composed config
#   ./hat.sh bugs-bunny+frontend "review the UI"  # shorthand: agent+hat with prompt
#   ./hat.sh reviewer "check the auth module"     # legacy: alias-based (no hat)
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
CMD="${1:-list}"
shift 2>/dev/null || true

# --- Helpers ---

resolve_agent_alias() {
  case "$1" in
    reviewer|review|code-reviewer|cr)  echo "bugs-bunny" ;;
    fixer|fix|bug-fixer|df)            echo "daffy-duck" ;;
    tester|test|test-writer|tw)        echo "tweety" ;;
    *) echo "$1" ;;
  esac
}

resolve_hat_name() {
  local name="$1"
  if [ -f "$DIR/hats/$name/hat.json" ]; then
    echo "$name"
  else
    case "$name" in
      frontend|fe|ui|ux|ui-ux) echo "frontend-ui-ux" ;;
      review|cr|code-review|pr-review) echo "code-review" ;;
      *) echo "" ;;
    esac
  fi
}

default_agent() {
  for d in "$DIR"/*/; do
    [ -f "$d/agent.json" ] && { basename "$d"; return; }
  done
  echo ""
}

# Launch a claude session with composed config
launch_session() {
  local agent="$1" hat="$2" prompt="$3"

  bash "$DIR/gen-settings.sh" "$agent" "$hat"

  local settings="$DIR/$agent/settings.json"
  local instructions model max_turns
  instructions=$(cat "$DIR/$agent/.composed-instructions")
  model=$(cat "$DIR/$agent/.composed-model")
  max_turns=$(cat "$DIR/$agent/.composed-max-turns")

  if [ -n "$prompt" ]; then
    exec claude -p \
      --settings "$settings" \
      --model "$model" \
      --max-turns "$max_turns" \
      --append-system-prompt "$instructions" \
      "$prompt"
  else
    exec claude \
      --settings "$settings" \
      --model "$model" \
      --append-system-prompt "$instructions"
  fi
}

list_agents() {
  echo "Agents:"
  for d in "$DIR"/*/; do
    [ -f "$d/agent.json" ] || continue
    local name desc class
    name=$(jq -r '.name' "$d/agent.json")
    desc=$(jq -r '.description' "$d/agent.json")
    class=$(jq -r '.class // [] | join(", ")' "$d/agent.json")
    echo "  $name [$class]"
    echo "    $desc"
  done
}

list_hats() {
  echo ""
  echo "Hats:"
  for d in "$DIR"/hats/*/; do
    [ -f "$d/hat.json" ] || continue
    local name desc compat
    name=$(jq -r '.name' "$d/hat.json")
    desc=$(jq -r '.description' "$d/hat.json")
    compat=$(jq -r '.compatible_with // [] | join(", ")' "$d/hat.json")
    echo "  $name (compatible: $compat)"
    echo "    $desc"
  done
}

# --- Commands ---

case "$CMD" in
  list|ls|help)
    list_agents
    list_hats
    echo ""
    echo "Usage:"
    echo "  hat.sh list                          — show agents and hats"
    echo "  hat.sh inspect <hat> [agent]          — show resolved config"
    echo "  hat.sh apply <hat> [agent]            — generate settings.json"
    echo "  hat.sh run <hat> [agent] [prompt]     — launch claude session"
    echo "  hat.sh <agent>+<hat> [prompt]         — shorthand"
    ;;

  inspect)
    HAT_ARG="${1:?Usage: hat.sh inspect <hat> [agent]}"
    shift
    AGENT_ARG="${1:-$(default_agent)}"
    shift 2>/dev/null || true

    AGENT=$(resolve_agent_alias "$AGENT_ARG")
    HAT=$(resolve_hat_name "$HAT_ARG")

    [ -z "$HAT" ] && { echo "Error: unknown hat '$HAT_ARG'" >&2; exit 1; }
    [ ! -f "$DIR/$AGENT/agent.json" ] && { echo "Error: agent '$AGENT' not found" >&2; exit 1; }

    echo "=== Resolved config: $AGENT + $HAT ===" >&2
    "$DIR/hat-loader.sh" "$AGENT" "$HAT"
    ;;

  apply)
    HAT_ARG="${1:?Usage: hat.sh apply <hat> [agent]}"
    shift
    AGENT_ARG="${1:-$(default_agent)}"
    shift 2>/dev/null || true

    AGENT=$(resolve_agent_alias "$AGENT_ARG")
    HAT=$(resolve_hat_name "$HAT_ARG")

    [ -z "$HAT" ] && { echo "Error: unknown hat '$HAT_ARG'" >&2; exit 1; }
    [ ! -f "$DIR/$AGENT/agent.json" ] && { echo "Error: agent '$AGENT' not found" >&2; exit 1; }

    bash "$DIR/gen-settings.sh" "$AGENT" "$HAT"
    echo "$DIR/$AGENT/settings.json"
    ;;

  run)
    HAT_ARG="${1:?Usage: hat.sh run <hat> [agent] [prompt]}"
    shift
    # Next arg: agent or prompt? Check if it's a known agent
    AGENT_ARG=""
    PROMPT=""
    if [ $# -gt 0 ]; then
      RESOLVED_TEST=$(resolve_agent_alias "$1")
      if [ -f "$DIR/$RESOLVED_TEST/agent.json" ]; then
        AGENT_ARG="$1"
        shift
        PROMPT="$*"
      else
        AGENT_ARG="$(default_agent)"
        PROMPT="$*"
      fi
    else
      AGENT_ARG="$(default_agent)"
    fi

    AGENT=$(resolve_agent_alias "$AGENT_ARG")
    HAT=$(resolve_hat_name "$HAT_ARG")

    [ -z "$HAT" ] && { echo "Error: unknown hat '$HAT_ARG'" >&2; exit 1; }
    [ ! -f "$DIR/$AGENT/agent.json" ] && { echo "Error: agent '$AGENT' not found" >&2; exit 1; }

    launch_session "$AGENT" "$HAT" "$PROMPT"
    ;;

  # Shorthand: agent+hat syntax
  *+*)
    AGENT_PART="${CMD%%+*}"
    HAT_PART="${CMD#*+}"
    PROMPT="$*"

    AGENT=$(resolve_agent_alias "$AGENT_PART")
    HAT=$(resolve_hat_name "$HAT_PART")

    [ -z "$HAT" ] && { echo "Error: unknown hat '$HAT_PART'" >&2; exit 1; }
    [ ! -f "$DIR/$AGENT/agent.json" ] && { echo "Error: agent '$AGENT' not found" >&2; exit 1; }

    launch_session "$AGENT" "$HAT" "$PROMPT"
    ;;

  # Legacy: alias-based (no hat, backwards compatible)
  *)
    AGENT=$(resolve_agent_alias "$CMD")
    PROMPT="$*"

    if [ ! -f "$DIR/$AGENT/agent.json" ]; then
      echo "Unknown command or agent: $CMD" >&2
      echo "Run './hat.sh list' to see available agents and hats" >&2
      exit 1
    fi

    # Check for run.sh first
    if [ -n "$PROMPT" ] && [ -f "$DIR/$AGENT/run.sh" ]; then
      exec bash "$DIR/$AGENT/run.sh" "$PROMPT"
    fi

    [ ! -f "$DIR/$AGENT/settings.json" ] && bash "$DIR/gen-settings.sh" "$AGENT"
    CONFIG=$(cat "$DIR/$AGENT/agent.json")
    MODEL=$(echo "$CONFIG" | jq -r '.model // "sonnet"')
    SYSPROMPT=$(echo "$CONFIG" | jq -r '.prompt')

    if [ -n "$PROMPT" ]; then
      exec claude -p \
        --settings "$DIR/$AGENT/settings.json" \
        --model "$MODEL" \
        --append-system-prompt "$SYSPROMPT" \
        "$PROMPT"
    else
      exec claude \
        --settings "$DIR/$AGENT/settings.json" \
        --model "$MODEL" \
        --append-system-prompt "$SYSPROMPT"
    fi
    ;;
esac
