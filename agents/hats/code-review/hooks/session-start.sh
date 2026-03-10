#!/bin/bash
# SessionStart hook for code-review hat
# Injects: git diff context, REVIEW.md rules, recent commits, changed file list
# Output: additionalContext on stdout for Claude
set -euo pipefail

CONTEXT=""

# Detect the base branch (main, master, or develop)
BASE=""
for branch in main master develop; do
  if git rev-parse --verify "$branch" &>/dev/null; then
    BASE="$branch"
    break
  fi
done

# Get the diff — PR-style (against base) or working tree
DIFF=""
if [ -n "$BASE" ]; then
  # Check if we're on a feature branch
  CURRENT=$(git branch --show-current 2>/dev/null || echo "")
  if [ -n "$CURRENT" ] && [ "$CURRENT" != "$BASE" ]; then
    DIFF=$(git diff "$BASE"...HEAD 2>/dev/null || true)
    COMMIT_LOG=$(git log --oneline "$BASE"..HEAD 2>/dev/null | head -20 || true)
    CONTEXT="${CONTEXT}Branch: $CURRENT (against $BASE)\n"
    if [ -n "$COMMIT_LOG" ]; then
      CONTEXT="${CONTEXT}\nCommits in this branch:\n${COMMIT_LOG}\n"
    fi
  fi
fi

# Fallback: staged + unstaged changes
if [ -z "$DIFF" ]; then
  DIFF=$(git diff HEAD 2>/dev/null || git diff 2>/dev/null || true)
  CONTEXT="${CONTEXT}Reviewing: working tree changes\n"
fi

# Changed files list
if [ -n "$DIFF" ]; then
  CHANGED_FILES=$(echo "$DIFF" | grep '^diff --git' | sed 's|diff --git a/.* b/||' || true)
  FILE_COUNT=$(echo "$CHANGED_FILES" | wc -l | tr -d ' ')
  CONTEXT="${CONTEXT}\nChanged files (${FILE_COUNT}):\n${CHANGED_FILES}\n"

  # Diff stats
  INSERTIONS=$(echo "$DIFF" | grep '^+' | grep -v '^+++' | wc -l | tr -d ' ')
  DELETIONS=$(echo "$DIFF" | grep '^-' | grep -v '^---' | wc -l | tr -d ' ')
  CONTEXT="${CONTEXT}\nDiff size: +${INSERTIONS} -${DELETIONS} lines\n"
else
  CONTEXT="${CONTEXT}\nNo changes detected. Use 'git diff <base>..HEAD' to specify a range.\n"
fi

# Read REVIEW.md if it exists
REVIEW_MD=""
for path in REVIEW.md review.md .github/REVIEW.md; do
  if [ -f "$path" ]; then
    REVIEW_MD=$(cat "$path")
    CONTEXT="${CONTEXT}\n--- REVIEW.md (project review rules) ---\n${REVIEW_MD}\n--- end REVIEW.md ---\n"
    break
  fi
done

# Read CLAUDE.md review-relevant sections (if exists)
if [ -f "CLAUDE.md" ]; then
  # Extract just review-relevant lines if possible
  CLAUDE_RULES=$(grep -iE '(review|lint|style|convention|standard|test|require)' CLAUDE.md 2>/dev/null | head -20 || true)
  if [ -n "$CLAUDE_RULES" ]; then
    CONTEXT="${CONTEXT}\nReview-relevant CLAUDE.md rules:\n${CLAUDE_RULES}\n"
  fi
fi

# Output as additionalContext
if [ -n "$CONTEXT" ]; then
  jq -n --arg ctx "$CONTEXT" '{
    hookSpecificOutput: {
      hookEventName: "SessionStart",
      additionalContext: $ctx
    }
  }'
else
  exit 0
fi
