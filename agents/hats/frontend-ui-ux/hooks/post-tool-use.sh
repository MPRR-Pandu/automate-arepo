#!/bin/bash
# PostToolUse hook for frontend-ui-ux hat
# Runs lint/type-check on frontend files after Edit|Write
# Input: JSON on stdin with tool_input.file_path
# Output: additionalContext on stdout if issues found
set -euo pipefail

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

# No file path means nothing to check
[ -z "$FILE_PATH" ] && exit 0

# Only check frontend files
case "$FILE_PATH" in
  *.tsx|*.jsx|*.ts|*.js|*.css|*.html|*.vue|*.svelte) ;;
  *) exit 0 ;;  # not a frontend file, skip
esac

ISSUES=""

# Run TypeScript type-check if tsconfig exists
if [ -f "tsconfig.json" ] && command -v npx &>/dev/null; then
  case "$FILE_PATH" in
    *.tsx|*.jsx|*.ts|*.js)
      TYPE_OUTPUT=$(npx tsc --noEmit 2>&1 || true)
      if echo "$TYPE_OUTPUT" | grep -q "error TS"; then
        # Filter to only errors in the changed file
        FILE_ERRORS=$(echo "$TYPE_OUTPUT" | grep "$(basename "$FILE_PATH")" || true)
        if [ -n "$FILE_ERRORS" ]; then
          ISSUES="${ISSUES}Type errors in $(basename "$FILE_PATH"):\n${FILE_ERRORS}\n\n"
        fi
      fi
      ;;
  esac
fi

# Run ESLint if available
if [ -f "eslint.config.js" ] || [ -f ".eslintrc.json" ] || [ -f ".eslintrc.js" ]; then
  if command -v npx &>/dev/null; then
    LINT_OUTPUT=$(npx eslint "$FILE_PATH" 2>&1 || true)
    if echo "$LINT_OUTPUT" | grep -qE "(error|warning)"; then
      ISSUES="${ISSUES}Lint issues in $(basename "$FILE_PATH"):\n${LINT_OUTPUT}\n\n"
    fi
  fi
fi

# Basic accessibility checks (grep-based, fast)
case "$FILE_PATH" in
  *.tsx|*.jsx|*.html|*.vue|*.svelte)
    # Check for images without alt
    if grep -n '<img ' "$FILE_PATH" 2>/dev/null | grep -v 'alt=' | grep -v 'alt={' >/dev/null 2>&1; then
      LINE=$(grep -n '<img ' "$FILE_PATH" | grep -v 'alt=' | grep -v 'alt={' | head -5)
      ISSUES="${ISSUES}Accessibility: <img> without alt attribute:\n${LINE}\n\n"
    fi
    # Check for onClick without keyboard handler
    if grep -n 'onClick' "$FILE_PATH" 2>/dev/null | grep -v 'onKeyDown\|onKeyUp\|onKeyPress\|role=\|<button\|<a ' >/dev/null 2>&1; then
      ISSUES="${ISSUES}Accessibility: onClick without keyboard handler or semantic element. Ensure interactive elements are keyboard-navigable.\n\n"
    fi
    # Check for div soup (heuristic: many nested divs)
    DIV_COUNT=$(grep -c '<div' "$FILE_PATH" 2>/dev/null || echo "0")
    SEMANTIC_COUNT=$(grep -cE '<(main|nav|header|footer|section|article|aside|figure)' "$FILE_PATH" 2>/dev/null || echo "0")
    if [ "$DIV_COUNT" -gt 10 ] && [ "$SEMANTIC_COUNT" -eq 0 ]; then
      ISSUES="${ISSUES}Accessibility: ${DIV_COUNT} <div> elements with no semantic HTML. Consider using <main>, <nav>, <section>, <article>.\n\n"
    fi
    ;;
esac

if [ -n "$ISSUES" ]; then
  jq -n --arg ctx "Frontend hat — issues detected after edit:\n\n$ISSUES" '{
    hookSpecificOutput: {
      hookEventName: "PostToolUse",
      additionalContext: $ctx
    }
  }'
else
  exit 0
fi
