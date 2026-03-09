#!/bin/bash
# PreToolUse hook: Block edits to sensitive files
INPUT=$(cat)
FILE=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

# Add patterns you want to protect
PROTECTED=(".env" "package-lock.json" "yarn.lock" ".git/" "secrets/" "*.pem" "*.key")

for pattern in "${PROTECTED[@]}"; do
  if [[ "$FILE" == *"$pattern"* ]]; then
    echo "BLOCKED: '$FILE' matches protected pattern '$pattern'. Ask user for approval first." >&2
    exit 2
  fi
done

exit 0
