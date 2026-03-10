#!/bin/bash
# Stop hook for code-review hat
# Verifies review completeness: did Claude produce a structured review?
# If not, nudges it to finish. If yes, logs summary.
set -euo pipefail

INPUT=$(cat)
STOP_ACTIVE=$(echo "$INPUT" | jq -r '.stop_hook_active // false')
LAST_MSG=$(echo "$INPUT" | jq -r '.last_assistant_message // ""')

# Don't loop — if stop hook already triggered a continuation, exit
[ "$STOP_ACTIVE" = "true" ] && exit 0

# Check if the review looks complete
HAS_SUMMARY=false
HAS_FINDINGS=false

echo "$LAST_MSG" | grep -qi "review summary\|code review\|no issues found\|looks good\|lgtm" && HAS_SUMMARY=true
echo "$LAST_MSG" | grep -qE "🔴|🟡|🟣|no issues|no findings|no bugs" && HAS_FINDINGS=true

if [ "$HAS_SUMMARY" = true ] && [ "$HAS_FINDINGS" = true ]; then
  # Review looks complete — log stats
  NORMAL_COUNT=$(echo "$LAST_MSG" | grep -c "🔴" || echo "0")
  NIT_COUNT=$(echo "$LAST_MSG" | grep -c "🟡" || echo "0")
  PREEXISTING_COUNT=$(echo "$LAST_MSG" | grep -c "🟣" || echo "0")

  SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
  FEEDBACK_FILE="$SCRIPT_DIR/../feedback.jsonl"

  # Log review result
  jq -n \
    --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson normal "$NORMAL_COUNT" \
    --argjson nits "$NIT_COUNT" \
    --argjson preexisting "$PREEXISTING_COUNT" \
    '{timestamp: $ts, normal: $normal, nits: $nits, preexisting: $preexisting}' \
    >> "$FEEDBACK_FILE" 2>/dev/null || true

  exit 0
fi

# Review looks incomplete — nudge Claude to finish
jq -n '{
  hookSpecificOutput: {
    hookEventName: "Stop",
    additionalContext: "Your review appears incomplete. Before finishing, ensure you have: (1) A Code Review Summary section with overall assessment. (2) All findings tagged with severity (🔴/🟡/🟣) with file:line references. (3) If no issues were found, an explicit confirmation. Check the review-template in your instructions."
  }
}'
