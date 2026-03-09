#!/bin/bash
# Standalone verification script - can be used as a Stop hook or run manually
# This is the "command" equivalent of the agent-based verification
# Use this if you don't want the agent hook (which costs tokens)

echo "=== Feature Verification Report ===" >&2

ERRORS=""
WARNINGS=""

# 1. Check for uncommitted changes
DIRTY=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
if [ "$DIRTY" -gt 0 ]; then
  WARNINGS="$WARNINGS\n- $DIRTY uncommitted files"
fi

# 2. Check for debug/temp code in recent changes
if git diff HEAD~1 2>/dev/null | grep -iE "(console\.log|debugger|print\(|pdb\.set_trace|binding\.pry|TODO|FIXME|HACK|XXX)" >/dev/null 2>&1; then
  DEBUG_LINES=$(git diff HEAD~1 2>/dev/null | grep -iE "(console\.log|debugger|print\(|pdb\.set_trace|binding\.pry)" | head -5)
  if [ -n "$DEBUG_LINES" ]; then
    WARNINGS="$WARNINGS\n- Debug statements found in recent changes:\n$DEBUG_LINES"
  fi
fi

# 3. Check for secrets patterns in recent changes
if git diff HEAD~1 2>/dev/null | grep -iE "(api_key|apikey|secret|password|token|credential).*=.*['\"][^'\"]{8,}" >/dev/null 2>&1; then
  ERRORS="$ERRORS\n- POTENTIAL SECRET found in recent changes!"
fi

# 4. Check for large files added
LARGE_FILES=$(git diff --cached --name-only 2>/dev/null | while read f; do
  if [ -f "$f" ]; then
    SIZE=$(wc -c < "$f" | tr -d ' ')
    if [ "$SIZE" -gt 1000000 ]; then
      echo "  $f ($(( SIZE / 1024 ))KB)"
    fi
  fi
done)
if [ -n "$LARGE_FILES" ]; then
  WARNINGS="$WARNINGS\n- Large files detected:\n$LARGE_FILES"
fi

# 5. Run tests
if [ -f "package.json" ] && jq -e '.scripts.test' package.json &>/dev/null; then
  npm test 2>&1
  if [ $? -ne 0 ]; then
    ERRORS="$ERRORS\n- Tests FAILED"
  else
    echo "Tests: PASSED" >&2
  fi
elif [ -f "pyproject.toml" ] || [ -f "pytest.ini" ]; then
  pytest --tb=short -q 2>&1
  if [ $? -ne 0 ]; then
    ERRORS="$ERRORS\n- Tests FAILED"
  else
    echo "Tests: PASSED" >&2
  fi
fi

# 6. Build check
if [ -f "package.json" ] && jq -e '.scripts.build' package.json &>/dev/null; then
  npm run build 2>&1
  if [ $? -ne 0 ]; then
    ERRORS="$ERRORS\n- Build FAILED"
  else
    echo "Build: PASSED" >&2
  fi
fi

# Report
echo "" >&2
if [ -n "$ERRORS" ]; then
  echo -e "ERRORS (must fix):$ERRORS" >&2
  echo -e "Verification FAILED. Issues found:$ERRORS"
  if [ -n "$WARNINGS" ]; then
    echo -e "\nWarnings:$WARNINGS"
  fi
  exit 2
fi

if [ -n "$WARNINGS" ]; then
  echo -e "Warnings (review recommended):$WARNINGS" >&2
  echo -e "Verification passed with warnings:$WARNINGS"
  exit 0
fi

echo "Verification: ALL CLEAR" >&2
echo "All verification checks passed."
exit 0
