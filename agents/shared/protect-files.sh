#!/bin/bash
# Shared PreToolUse: protect sensitive files (delegates to global hook)
exec "$HOME/.claude/hooks/protect-files.sh"
