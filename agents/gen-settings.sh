#!/bin/bash
# Generates a settings.json for an agent, optionally composed with a hat.
# Usage:
#   ./gen-settings.sh <agent-name>              # agent only (backwards compatible)
#   ./gen-settings.sh <agent-name> <hat-name>   # agent + hat composition
# Output: writes agents/<agent-name>/settings.json
set -euo pipefail

AGENT="${1:?Usage: gen-settings.sh <agent-name> [hat-name]}"
HAT="${2:-}"
DIR="$(cd "$(dirname "$0")" && pwd)"
AGENT_DIR="$DIR/$AGENT"
HOOKS_DIR="$AGENT_DIR/hooks"

[ ! -d "$AGENT_DIR" ] && { echo "Error: agent directory $AGENT_DIR not found" >&2; exit 1; }

# --- Hat mode: delegate to hat-loader ---
if [ -n "$HAT" ]; then
  echo "Composing: $AGENT + $HAT" >&2

  # Get resolved config from hat-loader
  RESOLVED=$("$DIR/hat-loader.sh" "$AGENT" "$HAT" 2>/dev/null)

  # Extract hooks and write settings.json
  echo "$RESOLVED" | jq '{
    _meta: ._meta,
    hooks: .hooks
  }' > "$AGENT_DIR/settings.json"

  # Write composed instructions to a sidecar file for hat.sh to use
  echo "$RESOLVED" | jq -r '.instructions' > "$AGENT_DIR/.composed-instructions"
  echo "$RESOLVED" | jq -r '.model' > "$AGENT_DIR/.composed-model"
  echo "$RESOLVED" | jq -r '.max_turns' > "$AGENT_DIR/.composed-max-turns"

  echo "Generated: $AGENT_DIR/settings.json (with hat: $HAT)" >&2
  exit 0
fi

# --- Agent-only mode: build shared hooks + any agent hooks ---
[ ! -d "$HOOKS_DIR" ] && mkdir -p "$HOOKS_DIR"

HOOKS_DIR="$HOOKS_DIR" DIR="$DIR" HOME="$HOME" python3 -c "
import json, os

hooks_dir = os.environ['HOOKS_DIR']
dir_path = os.environ['DIR']
home = os.environ['HOME']

shared = dir_path + '/shared'
hooks = {}

def add(event, matcher, handlers):
    if event not in hooks:
        hooks[event] = []
    group = {'hooks': [h for h in handlers if h]}
    if group['hooks']:
        if matcher:
            group['matcher'] = matcher
        hooks[event].append(group)

def agent_hook(name):
    path = os.path.join(hooks_dir, name)
    return {'type': 'command', 'command': path} if os.path.isfile(path) else None

add('SessionStart', None, [
    agent_hook('session-start.sh'),
    {'type': 'command', 'command': home + '/.claude/hooks/inject-context.sh'}
])
add('UserPromptSubmit', None, [
    agent_hook('user-prompt.sh'),
    {'type': 'command', 'command': shared + '/token-optimizer.sh'}
])
add('PreToolUse', 'Edit|Write', [
    agent_hook('pre-tool-use.sh'),
    {'type': 'command', 'command': shared + '/protect-files.sh'}
])
add('PreToolUse', 'Bash', [
    {'type': 'command', 'command': shared + '/guard-commands.sh'}
])
add('PermissionRequest', 'Bash|Read|Glob|Grep|Edit|Write', [
    {'type': 'command', 'command': shared + '/auto-approve.sh'}
])
add('PostToolUse', 'Edit|Write|Read|Grep', [
    agent_hook('post-tool-use.sh')
])
add('PreCompact', None, [agent_hook('pre-compact.sh')])
add('Stop', None, [agent_hook('stop.sh')])

# Remove empty event groups
hooks = {k: v for k, v in hooks.items() if v}
json.dump({'hooks': hooks}, open('$AGENT_DIR/settings.json', 'w'), indent=2)
"

echo "Generated: $AGENT_DIR/settings.json" >&2
