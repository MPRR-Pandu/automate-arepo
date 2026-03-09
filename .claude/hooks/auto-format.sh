#!/bin/bash
# PostToolUse hook: Auto-format files after edit
INPUT=$(cat)
FILE=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then
  exit 0
fi

# Detect and run appropriate formatter
case "$FILE" in
  *.ts|*.tsx|*.js|*.jsx|*.json|*.css|*.html|*.md)
    if command -v npx &>/dev/null && [ -f "node_modules/.bin/prettier" ]; then
      npx prettier --write "$FILE" 2>/dev/null
      echo "Formatted $FILE with prettier" >&2
    fi
    ;;
  *.py)
    if command -v black &>/dev/null; then
      black --quiet "$FILE" 2>/dev/null
      echo "Formatted $FILE with black" >&2
    elif command -v ruff &>/dev/null; then
      ruff format "$FILE" 2>/dev/null
      echo "Formatted $FILE with ruff" >&2
    fi
    ;;
  *.go)
    if command -v gofmt &>/dev/null; then
      gofmt -w "$FILE" 2>/dev/null
      echo "Formatted $FILE with gofmt" >&2
    fi
    ;;
  *.rs)
    if command -v rustfmt &>/dev/null; then
      rustfmt "$FILE" 2>/dev/null
      echo "Formatted $FILE with rustfmt" >&2
    fi
    ;;
esac

exit 0
