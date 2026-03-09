#!/bin/bash
# PreToolUse hook: Block dangerous bash commands
INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')

if [ -z "$COMMAND" ]; then
  exit 0
fi

# Dangerous patterns to block
BLOCKED_PATTERNS=(
  "rm -rf /"
  "rm -rf ~"
  "rm -rf \$HOME"
  "> /dev/sda"
  "mkfs\."
  "dd if=/dev/zero"
  ":(){:|:&};:"        # fork bomb
  "chmod -R 777 /"
  "git push.*--force.*main"
  "git push.*--force.*master"
  "git reset --hard.*origin"
  "DROP TABLE"
  "DROP DATABASE"
  "TRUNCATE TABLE"
  "curl.*| bash"       # pipe to bash
  "wget.*| bash"
  "curl.*| sh"
  "wget.*| sh"
)

for pattern in "${BLOCKED_PATTERNS[@]}"; do
  if echo "$COMMAND" | grep -qiE "$pattern"; then
    echo "BLOCKED: Command matches dangerous pattern '$pattern'. This requires explicit user approval." >&2
    exit 2
  fi
done

# Warn (but allow) for mildly risky commands
WARN_PATTERNS=(
  "git push --force"
  "git reset --hard"
  "rm -rf"
  "docker system prune"
  "npm publish"
)

for pattern in "${WARN_PATTERNS[@]}"; do
  if echo "$COMMAND" | grep -qiE "$pattern"; then
    echo "WARNING: Command matches risky pattern '$pattern'. Proceeding with caution." >&2
    # Exit 0 to allow, but stderr warning goes to Claude's context
    exit 0
  fi
done

exit 0
