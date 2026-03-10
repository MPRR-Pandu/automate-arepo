#!/bin/bash
# hat-loader.sh — Composition engine
# Resolves agent identity + hat specialization + shared safety into effective config.
# Outputs resolved config JSON to stdout, source map to stderr.
#
# Usage: ./hat-loader.sh <agent-name> <hat-name>
# Example: ./hat-loader.sh bugs-bunny frontend-ui-ux
set -euo pipefail

AGENT_NAME="${1:?Usage: hat-loader.sh <agent-name> <hat-name>}"
HAT_NAME="${2:?Usage: hat-loader.sh <agent-name> <hat-name>}"

DIR="$(cd "$(dirname "$0")" && pwd)"
AGENT_DIR="$DIR/$AGENT_NAME"
AGENT_JSON="$AGENT_DIR/agent.json"
HAT_DIR="$DIR/hats/$HAT_NAME"
HAT_JSON="$HAT_DIR/hat.json"
SHARED_DIR="$DIR/shared"

export AGENT_NAME HAT_NAME DIR AGENT_DIR HAT_DIR SHARED_DIR HAT_JSON

# --- Validation ---

[ ! -f "$AGENT_JSON" ] && { echo "Error: agent.json not found at $AGENT_JSON" >&2; exit 1; }
[ ! -f "$HAT_JSON" ] && { echo "Error: hat.json not found at $HAT_JSON" >&2; exit 1; }

# Validate hat is parseable JSON with required fields
python3 -c "
import json, sys
with open('$HAT_JSON') as f:
    hat = json.load(f)
errors = []
for field in ['name', 'version', 'description', 'instructions']:
    if field not in hat:
        errors.append(f'Missing required field: {field}')
if 'instructions' in hat and 'append' not in hat['instructions']:
    errors.append('instructions.append is required')
for i, p in enumerate(hat.get('hook_policies', [])):
    event = p.get('event', '')
    if event in ('Stop','UserPromptSubmit','TeammateIdle','TaskCompleted','WorktreeCreate','WorktreeRemove','InstructionsLoaded') and 'matcher' in p:
        errors.append(f'hook_policies[{i}]: event \"{event}\" does not support matchers')
    for j, h in enumerate(p.get('handlers', [])):
        t = h.get('type', '')
        if t not in ('command','http','prompt','agent'):
            errors.append(f'hook_policies[{i}].handlers[{j}]: invalid type \"{t}\"')
        if t == 'command' and 'command' not in h:
            errors.append(f'hook_policies[{i}].handlers[{j}]: command type requires command field')
        if t == 'http' and 'url' not in h:
            errors.append(f'hook_policies[{i}].handlers[{j}]: http type requires url field')
        if t in ('prompt','agent') and 'prompt' not in h:
            errors.append(f'hook_policies[{i}].handlers[{j}]: {t} type requires prompt field')
if errors:
    for e in errors:
        print(f'Schema error: {e}', file=sys.stderr)
    sys.exit(1)
" || exit 1

# --- Read inputs ---

AGENT=$(cat "$AGENT_JSON")
HAT=$(cat "$HAT_JSON")

# --- Compatibility check ---

AGENT_CLASS=$(echo "$AGENT" | jq -r '.class // [] | .[]' 2>/dev/null || true)
HAT_COMPAT=$(echo "$HAT" | jq -r '.compatible_with // [] | .[]' 2>/dev/null || true)

if [ -n "$HAT_COMPAT" ]; then
  if [ -z "$AGENT_CLASS" ]; then
    echo "[warn] Agent '$AGENT_NAME' has no class tags. Hat expects: $(echo $HAT_COMPAT | tr '\n' ', ')" >&2
  else
    MATCHED=""
    MISSING=""
    for tag in $HAT_COMPAT; do
      if echo "$AGENT_CLASS" | grep -q "^${tag}$"; then
        MATCHED="${MATCHED:+$MATCHED, }$tag"
      else
        MISSING="${MISSING:+$MISSING, }$tag"
      fi
    done
    if [ -z "$MATCHED" ]; then
      echo "[warn] No compatibility. Agent has: [$(echo $AGENT_CLASS | tr '\n' ', ')]. Hat needs: [$(echo $HAT_COMPAT | tr '\n' ', ')]. Hat hooks requiring those capabilities won't fire." >&2
    elif [ -n "$MISSING" ]; then
      echo "[info] Partial compatibility. Has: [$MATCHED]. Missing: [$MISSING]. Some hat hooks may not fire." >&2
    fi
  fi
fi

# --- Compose instructions ---

AGENT_PROMPT=$(echo "$AGENT" | jq -r '.prompt // ""')
HAT_APPEND=$(echo "$HAT" | jq -r '.instructions.append // ""')
HAT_QUALITY=$(echo "$HAT" | jq -r '.instructions.overrides.quality_bar // ""')
HAT_SAFETY=$(echo "$HAT" | jq -r '.instructions.overrides.safety_bar // ""')
HAT_OUTPUT_FMT=$(echo "$HAT" | jq -r '.instructions.overrides.output_format // ""')

COMPOSED_INSTRUCTIONS="$AGENT_PROMPT"

if [ -n "$HAT_APPEND" ]; then
  COMPOSED_INSTRUCTIONS="${COMPOSED_INSTRUCTIONS}

${HAT_APPEND}"
fi

if [ -n "$HAT_QUALITY" ]; then
  COMPOSED_INSTRUCTIONS="${COMPOSED_INSTRUCTIONS}

${HAT_QUALITY}"
fi

if [ -n "$HAT_SAFETY" ]; then
  COMPOSED_INSTRUCTIONS="${COMPOSED_INSTRUCTIONS}

${HAT_SAFETY}"
fi

if [ -n "$HAT_OUTPUT_FMT" ]; then
  COMPOSED_INSTRUCTIONS="${COMPOSED_INSTRUCTIONS}

${HAT_OUTPUT_FMT}"
fi

# Include tool_use_policies as instructional text
TOOL_POLICIES=$(echo "$HAT" | jq -r '
  .tool_use_policies // [] | to_entries[] |
  "- \(.value.tool): \(.value.policy) — \(.value.reason // "no reason given")"
' 2>/dev/null || true)

if [ -n "$TOOL_POLICIES" ]; then
  COMPOSED_INSTRUCTIONS="${COMPOSED_INSTRUCTIONS}

[Tool-Use Policies — advisory]:
${TOOL_POLICIES}"
fi

# --- Compose hooks ---
# Strategy: collect all (event, matcher) groups, merge handlers in order:
#   1. Agent hooks (from hooks/ dir)
#   2. Hat hooks (from hook_policies)
#   3. Shared safety hooks

# Use python for JSON composition — bash can't sanely merge JSON arrays
COMPOSED_HOOKS=$(python3 <<'PYEOF'
import json, os, sys

agent_name = os.environ.get("AGENT_NAME", "")
hat_name = os.environ.get("HAT_NAME", "")
dir_path = os.environ.get("DIR", "")
agent_dir = os.environ.get("AGENT_DIR", "")
hat_dir = os.environ.get("HAT_DIR", "")
shared_dir = os.environ.get("SHARED_DIR", "")
hat_json_path = os.environ.get("HAT_JSON", "")

with open(hat_json_path) as f:
    hat = json.load(f)

# Events that don't support matchers (per Claude Code API)
MATCHERLESS = {
    "Stop", "UserPromptSubmit", "TeammateIdle",
    "TaskCompleted", "WorktreeCreate", "WorktreeRemove", "InstructionsLoaded"
}

# Collect hooks by (event, matcher) -> list of handlers
# matcher = None for matcherless events or omitted matcher
groups = {}  # (event, matcher_or_none) -> [handlers]
source_map = []

def add_handler(event, matcher, handler, source_label):
    key = (event, matcher)
    if key not in groups:
        groups[key] = []

    # Dedup by handler identity
    identity = handler.get("command") or handler.get("url") or handler.get("prompt", "")
    for existing in groups[key]:
        existing_id = existing.get("command") or existing.get("url") or existing.get("prompt", "")
        if identity == existing_id:
            return  # duplicate, skip

    groups[key].append(handler)
    matcher_label = f"[{matcher}]" if matcher else "[]"
    source_map.append(f"hooks.{event}{matcher_label}[{len(groups[key])-1}]: {source_label}")

# 1. Agent hooks from hooks/ directory
agent_hooks_dir = os.path.join(agent_dir, "hooks")
hook_file_map = {
    "session-start.sh": ("SessionStart", None),
    "user-prompt.sh": ("UserPromptSubmit", None),
    "pre-tool-use.sh": ("PreToolUse", "Edit|Write"),
    "post-tool-use.sh": ("PostToolUse", "Edit|Write"),
    "pre-compact.sh": ("PreCompact", None),
    "stop.sh": ("Stop", None),
}

if os.path.isdir(agent_hooks_dir):
    for filename, (event, matcher) in hook_file_map.items():
        filepath = os.path.join(agent_hooks_dir, filename)
        if os.path.isfile(filepath):
            # Matcherless events: force matcher to None
            if event in MATCHERLESS:
                matcher = None
            add_handler(event, matcher, {
                "type": "command",
                "command": filepath
            }, f"agent:{agent_name}/{filename}")

# 2. Hat hooks from hook_policies
for policy in hat.get("hook_policies", []):
    event = policy["event"]
    matcher = policy.get("matcher")
    # Enforce matcherless
    if event in MATCHERLESS:
        matcher = None
    for handler in policy.get("handlers", []):
        add_handler(event, matcher, handler, f"hat:{hat_name}")

# 3. Shared safety hooks (always last)
shared_hooks = [
    # SessionStart: inject context
    ("SessionStart", None, {
        "type": "command",
        "command": os.path.expandvars("$HOME/.claude/hooks/inject-context.sh")
    }, "shared:inject-context.sh"),

    # UserPromptSubmit: token optimizer
    ("UserPromptSubmit", None, {
        "type": "command",
        "command": os.path.join(shared_dir, "token-optimizer.sh")
    }, "shared:token-optimizer.sh"),

    # PreToolUse Edit|Write: protect files
    ("PreToolUse", "Edit|Write", {
        "type": "command",
        "command": os.path.join(shared_dir, "protect-files.sh")
    }, "shared:protect-files.sh"),

    # PreToolUse Bash: guard commands
    ("PreToolUse", "Bash", {
        "type": "command",
        "command": os.path.join(shared_dir, "guard-commands.sh")
    }, "shared:guard-commands.sh"),

    # PermissionRequest: auto-approve
    ("PermissionRequest", "Bash|Read|Glob|Grep|Edit|Write", {
        "type": "command",
        "command": os.path.join(shared_dir, "auto-approve.sh")
    }, "shared:auto-approve.sh"),
]

for event, matcher, handler, label in shared_hooks:
    if event in MATCHERLESS:
        matcher = None
    add_handler(event, matcher, handler, label)

# Build output: settings.json hooks structure
hooks_output = {}
for (event, matcher), handlers in sorted(groups.items(), key=lambda x: (x[0][0], x[0][1] or "")):
    if event not in hooks_output:
        hooks_output[event] = []

    group = {"hooks": handlers}
    if matcher is not None:
        group["matcher"] = matcher

    hooks_output[event].append(group)

json.dump(hooks_output, sys.stdout, indent=2)

# Source map to stderr
print("\n[source-map]", file=sys.stderr)
for line in source_map:
    print(line, file=sys.stderr)

PYEOF
)

if [ -z "$COMPOSED_HOOKS" ]; then
  echo "Error: hook composition produced no output (python may have crashed)" >&2
  exit 1
fi

# --- Compose defaults ---

AGENT_MODEL=$(echo "$AGENT" | jq -r '.model // "sonnet"')
HAT_MODEL=$(echo "$HAT" | jq -r '.defaults.model // ""')
AGENT_TURNS=$(echo "$AGENT" | jq -r '.maxTurns // 10')
HAT_TURNS=$(echo "$HAT" | jq -r '.defaults.max_turns // ""')

# Agent takes precedence over hat defaults; CLI overrides both (handled by caller)
EFFECTIVE_MODEL="${AGENT_MODEL}"
EFFECTIVE_TURNS="${AGENT_TURNS}"

# Hat defaults only apply if agent doesn't specify
[ "$AGENT_MODEL" = "null" ] || [ -z "$AGENT_MODEL" ] && EFFECTIVE_MODEL="${HAT_MODEL:-sonnet}"
[ "$AGENT_TURNS" = "null" ] || [ -z "$AGENT_TURNS" ] && EFFECTIVE_TURNS="${HAT_TURNS:-10}"

# --- Source map: instructions + defaults ---

{
  echo "instructions[0]: agent:$AGENT_NAME (identity)"
  [ -n "$HAT_APPEND" ] && echo "instructions[1]: hat:$HAT_NAME (append)"
  [ -n "$HAT_QUALITY" ] && echo "instructions[2]: hat:$HAT_NAME (override:quality_bar)"
  [ -n "$HAT_SAFETY" ] && echo "instructions[3]: hat:$HAT_NAME (override:safety_bar)"
  [ -n "$HAT_OUTPUT_FMT" ] && echo "instructions[4]: hat:$HAT_NAME (override:output_format)"
  echo "model: agent:$AGENT_NAME → $EFFECTIVE_MODEL"
  echo "max_turns: agent:$AGENT_NAME → $EFFECTIVE_TURNS"
} >&2

# --- Output resolved config ---

jq -n \
  --arg agent "$AGENT_NAME" \
  --arg hat "$HAT_NAME" \
  --arg instructions "$COMPOSED_INSTRUCTIONS" \
  --arg model "$EFFECTIVE_MODEL" \
  --argjson turns "${EFFECTIVE_TURNS}" \
  --argjson hooks "$COMPOSED_HOOKS" \
  --arg timestamp "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{
    _meta: {
      agent: $agent,
      hat: $hat,
      composed_at: $timestamp
    },
    instructions: $instructions,
    model: $model,
    max_turns: $turns,
    hooks: $hooks
  }'
