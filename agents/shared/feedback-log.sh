#!/bin/bash
# Shared: append structured JSONL to the agent's local feedback log
# Usage: echo '{"event":"..."}' | ./feedback-log.sh <agent-name>
INPUT=$(cat)
AGENT="${1:-unknown}"
PROJECT="${CLAUDE_PROJECT_DIR:-.}"
LOG="$PROJECT/agents/$AGENT/feedback.jsonl"

mkdir -p "$(dirname "$LOG")" 2>/dev/null

TS=$(date -u +%FT%TZ)
echo "$INPUT" | jq -c --arg ts "$TS" --arg agent "$AGENT" '. + {ts: $ts, agent: $agent}' >> "$LOG" 2>/dev/null

# Keep last 200 entries
if [ -f "$LOG" ]; then
  LINES=$(wc -l < "$LOG" | tr -d ' ')
  if [ "$LINES" -gt 200 ]; then
    tail -200 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
fi

exit 0
