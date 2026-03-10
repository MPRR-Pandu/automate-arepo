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

# Agent + Hat System

See `agents/README.md` for full documentation.

- `agents/hat.sh` — CLI for composing agents with hats
- `agents/test-hats.sh` — 70 assertions across 11 test categories
- `agents/COMPOSITION.md` — merge rules for instructions, hooks, conflicts
- `agents/hats/hat-schema.json` — formal schema for hat.json files
