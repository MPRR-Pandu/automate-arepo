#!/bin/bash
# PostToolUse hook: Run tests after code changes
# This gives Claude immediate feedback if a change breaks tests
INPUT=$(cat)
FILE=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

if [ -z "$FILE" ]; then
  exit 0
fi

# Skip test runs for non-source files
case "$FILE" in
  *.md|*.txt|*.json|*.yaml|*.yml|*.toml|*.cfg|*.ini)
    exit 0
    ;;
esac

# Detect project type and run appropriate tests
# --- Node.js / TypeScript ---
if [ -f "package.json" ]; then
  # Check if there's a test script
  if jq -e '.scripts.test' package.json &>/dev/null; then
    TEST_CMD=$(jq -r '.scripts.test' package.json)
    if [ "$TEST_CMD" != "no test specified" ] && [ -n "$TEST_CMD" ]; then
      echo "Running tests after editing $FILE..." >&2
      npm test 2>&1
      TEST_EXIT=$?
      if [ $TEST_EXIT -ne 0 ]; then
        echo "TESTS FAILED after editing $FILE. Please fix before continuing." >&2
        # Exit 0 (not 2) so it feeds back to Claude as context, not a block
        echo "Tests failed with exit code $TEST_EXIT. Fix the failing tests."
        exit 0
      fi
      echo "All tests passed."
      exit 0
    fi
  fi
fi

# --- Python ---
if [ -f "pyproject.toml" ] || [ -f "setup.py" ] || [ -f "pytest.ini" ]; then
  if command -v pytest &>/dev/null; then
    echo "Running pytest after editing $FILE..." >&2
    pytest --tb=short -q 2>&1
    TEST_EXIT=$?
    if [ $TEST_EXIT -ne 0 ]; then
      echo "TESTS FAILED after editing $FILE." >&2
      echo "Tests failed with exit code $TEST_EXIT. Fix the failing tests."
      exit 0
    fi
    echo "All tests passed."
    exit 0
  fi
fi

# --- Go ---
if [ -f "go.mod" ]; then
  echo "Running go test after editing $FILE..." >&2
  go test ./... 2>&1
  TEST_EXIT=$?
  if [ $TEST_EXIT -ne 0 ]; then
    echo "Tests failed with exit code $TEST_EXIT. Fix the failing tests."
    exit 0
  fi
  echo "All tests passed."
  exit 0
fi

# --- Rust ---
if [ -f "Cargo.toml" ]; then
  echo "Running cargo test after editing $FILE..." >&2
  cargo test 2>&1
  TEST_EXIT=$?
  if [ $TEST_EXIT -ne 0 ]; then
    echo "Tests failed with exit code $TEST_EXIT. Fix the failing tests."
    exit 0
  fi
  echo "All tests passed."
  exit 0
fi

exit 0
