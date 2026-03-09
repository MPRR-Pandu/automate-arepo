# Task System

This project uses `.claude-task.json` for stateful task execution across sessions.

## How it works

1. Drop a `.claude-task.json` in any project root
2. On session start, hooks inject: what's done, what's next, what can run in parallel
3. On session end (or token exhaustion), hooks save progress — `in_progress` steps roll back to `pending`
4. Next session picks up exactly where it left off
5. When multiple steps have all deps met, hooks tell Claude to spawn subagents

## Marking progress

After completing a step:
```bash
~/.claude/hooks/task-state.sh update <step_name> done
```

If a step fails:
```bash
~/.claude/hooks/task-state.sh update <step_name> failed "error message"
```

## Task file format

```json
{
  "task": "description of the full task",
  "status": "pending|in_progress|has_failures|complete",
  "steps": [
    {
      "name": "step-id",
      "description": "what to do",
      "status": "pending|in_progress|done|failed",
      "depends_on": ["other-step-id"],
      "files": ["src/file.ts"]
    }
  ]
}
```

`depends_on` controls execution order. Steps with all deps met can run in parallel via subagents.
