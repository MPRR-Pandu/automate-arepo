#!/bin/bash
# Stop hook: Quality gate before Claude finishes
# Ensures build passes and no lint errors before Claude considers work done
INPUT=$(cat)

# Prevent infinite loops - check if this Stop hook is already active
STOP_ACTIVE=$(echo "$INPUT" | jq -r '.stop_hook_active // false')
if [ "$STOP_ACTIVE" = "true" ]; then
  exit 0
fi

ERRORS=""

# --- Build Check ---
if [ -f "package.json" ]; then
  if jq -e '.scripts.build' package.json &>/dev/null; then
    npm run build 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- Build failed. Fix build errors."
    fi
  fi

  # Lint check
  if jq -e '.scripts.lint' package.json &>/dev/null; then
    npm run lint 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- Lint errors found. Fix them."
    fi
  fi

  # Type check
  if jq -e '.scripts["type-check"]' package.json &>/dev/null; then
    npm run type-check 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- Type errors found. Fix them."
    fi
  elif [ -f "tsconfig.json" ] && command -v npx &>/dev/null; then
    npx tsc --noEmit 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- TypeScript type errors found. Fix them."
    fi
  fi
fi

# --- Python checks ---
if [ -f "pyproject.toml" ] || [ -f "setup.py" ]; then
  if command -v ruff &>/dev/null; then
    ruff check . 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- Ruff lint errors found."
    fi
  fi
  if command -v mypy &>/dev/null && [ -f "mypy.ini" -o -f "pyproject.toml" ]; then
    mypy . 2>&1
    if [ $? -ne 0 ]; then
      ERRORS="$ERRORS\n- MyPy type errors found."
    fi
  fi
fi

# If there were errors, block Claude from finishing
if [ -n "$ERRORS" ]; then
  echo -e "Quality gate FAILED:$ERRORS" >&2
  echo -e "Quality gate failed. Please fix these issues before finishing:$ERRORS"
  exit 2  # Block - Claude must fix issues
fi

echo "Quality gate passed: build, lint, and type checks OK."
exit 0
