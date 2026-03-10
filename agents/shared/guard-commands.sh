#!/bin/bash
# Shared PreToolUse: guard dangerous bash commands (delegates to global hook)
exec "$HOME/.claude/hooks/guard-dangerous-commands.sh"
