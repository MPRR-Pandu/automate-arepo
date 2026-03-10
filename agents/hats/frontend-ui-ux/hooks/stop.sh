#!/bin/bash
# Stop hook for frontend-ui-ux hat
# Produces UX/accessibility review checklist as additionalContext
# Input: JSON on stdin with last_assistant_message, stop_hook_active
set -euo pipefail

INPUT=$(cat)
STOP_ACTIVE=$(echo "$INPUT" | jq -r '.stop_hook_active // false')

# Don't loop — if we already triggered a stop hook continuation, exit
[ "$STOP_ACTIVE" = "true" ] && exit 0

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHECKLIST=""

# Load review checklist template if it exists
TEMPLATE="$SCRIPT_DIR/../prompt-fragments/review-checklist.md"
if [ -f "$TEMPLATE" ]; then
  CHECKLIST=$(cat "$TEMPLATE")
else
  # Inline fallback
  CHECKLIST="## UI/UX Review Checklist

### Accessibility
- [ ] All images have alt text
- [ ] Interactive elements are keyboard-navigable
- [ ] Form inputs have associated labels
- [ ] Color contrast meets WCAG AA (4.5:1)
- [ ] Focus indicators are visible
- [ ] ARIA attributes used correctly

### Responsive Design
- [ ] Layout works at 320px (mobile)
- [ ] Layout works at 768px (tablet)
- [ ] Layout works at 1024px+ (desktop)
- [ ] Touch targets >= 44x44px on mobile
- [ ] No horizontal scrolling at any breakpoint

### Component Quality
- [ ] Components are small and single-purpose
- [ ] Props are typed and documented
- [ ] No prop drilling beyond 2 levels
- [ ] State is minimal and derived where possible

### UX Patterns
- [ ] Loading states for async operations
- [ ] Error states with recovery actions
- [ ] Empty states with guidance
- [ ] Transitions/animations are purposeful"
fi

jq -n --arg ctx "Before finishing, verify your frontend changes against this checklist:\n\n$CHECKLIST" '{
  hookSpecificOutput: {
    hookEventName: "Stop",
    additionalContext: $ctx
  }
}'
