# Agent + Hat System

Multi-agent orchestration with composable skill specializations for Claude Code. Agents have identities (personality, role, tool access). Hats have expertise (domain knowledge, hook policies, quality bars). Wear a hat on any agent to specialize it without cloning.

## Architecture

```
agents/
├── COMPOSITION.md                  # Rules engine: how agents + hats merge
├── hat-loader.sh                   # Composition engine: agent + hat → resolved config
├── hat.sh                          # CLI: list, inspect, apply, run, agent+hat shorthand
├── gen-settings.sh                 # Serializes resolved config to settings.json
├── run-all.sh                      # Pipeline orchestrator (sequential or parallel)
├── test-hats.sh                    # E2E test suite (70 assertions, 11 categories)
│
├── hats/                           # Skill specializations
│   ├── hat-schema.json             # JSON Schema — validates hat.json files
│   ├── frontend-ui-ux/             # Hat: accessibility, responsive, UX
│   │   ├── hat.json
│   │   ├── hooks/
│   │   │   ├── post-tool-use.sh    # Lint + a11y checks on frontend files after Edit/Write
│   │   │   └── stop.sh             # UX review checklist on session end
│   │   └── prompt-fragments/
│   │       └── review-checklist.md
│   └── code-review/                # Hat: logic-aware code review with severity tagging
│       ├── hat.json
│       ├── hooks/
│       │   ├── session-start.sh    # Injects git diff, REVIEW.md, changed files
│       │   └── stop.sh             # Verifies review completeness, logs findings
│       └── prompt-fragments/
│           ├── severity-guide.md   # 🔴/🟡/🟣 classification guide
│           └── review-template.md  # Structured output template
│
├── bugs-bunny/                     # Agent: code reviewer (read-only)
│   └── agent.json
├── daffy-duck/                     # Agent: bug fixer (can-edit)
│   └── agent.json
├── tweety/                         # Agent: test runner (can-bash)
│   └── agent.json
│
├── looney-tunes/
│   └── agents.json                 # Combined --agents config for native multi-agent mode
│
└── shared/                         # Safety hooks (always present, always last)
    ├── auto-approve.sh             # PermissionRequest: auto-approve safe read ops
    ├── protect-files.sh            # PreToolUse: block .env, credentials, secrets
    ├── guard-commands.sh           # PreToolUse: block rm -rf, DROP TABLE, force push
    └── token-optimizer.sh          # UserPromptSubmit: reduce token waste
```

## Core Concepts

### Agents Have Identity

An agent is a persona with fixed traits: personality, role, tool access, class tags.

```json
{
  "name": "bugs-bunny",
  "description": "Code reviewer. Finds bugs with read-only access.",
  "class": ["read-only"],
  "prompt": "You are Bugs Bunny, a sharp code reviewer...",
  "tools": ["Read", "Grep", "Glob"],
  "model": "sonnet",
  "maxTurns": 10
}
```

The `class` field declares what the agent can do: `read-only`, `can-edit`, `can-write`, `can-bash`. Hats use this for compatibility checking.

### Hats Have Expertise

A hat is a skill profile that layers onto any agent. It adds domain knowledge and hook policies without touching the agent's identity.

```json
{
  "name": "frontend-ui-ux",
  "version": "0.1.0",
  "description": "Frontend specialization: accessibility, responsive design, UX.",
  "compatible_with": ["read-only", "can-edit", "can-write", "can-bash"],
  "instructions": {
    "append": "You have frontend UI/UX expertise...",
    "overrides": {
      "quality_bar": "Flag accessibility violations as blocking.",
      "safety_bar": "No innerHTML with user input. No eval().",
      "output_format": "Include a UI/UX Review section."
    }
  },
  "hook_policies": [
    { "event": "PostToolUse", "matcher": "Edit|Write", "handlers": [...] },
    { "event": "Stop", "handlers": [...] }
  ]
}
```

### Identity + Expertise = Composed Config

```
bugs-bunny + frontend-ui-ux  →  a code reviewer who thinks in components and a11y
daffy-duck + code-review     →  a bug fixer who reviews changes before committing
tweety     + code-review     →  a test runner who audits code for regressions
```

Same hat, different agents, different effective behaviors. The agent decides *how* to work, the hat decides *what domain knowledge* to apply.

## Agents

| Agent | Role | Class | Tools |
|-------|------|-------|-------|
| `bugs-bunny` | Code Reviewer | `read-only` | Read, Grep, Glob |
| `daffy-duck` | Bug Fixer | `can-edit` | Read, Edit, Grep, Glob |
| `tweety` | Test Runner | `can-bash`, `read-only` | Read, Bash, Glob |

## Hats

| Hat | Domain | Compatible With |
|-----|--------|----------------|
| `frontend-ui-ux` | Accessibility, responsive design, components, UX heuristics | all classes |
| `code-review` | Logic-aware code review with severity tagging (🔴/🟡/🟣) | read-only, can-edit, can-bash |

## Usage

### Hat CLI

```bash
# List everything
./hat.sh list

# Inspect resolved config + source map
./hat.sh inspect frontend bugs-bunny

# Generate composed settings.json
./hat.sh apply frontend bugs-bunny

# Launch a claude session with hat
./hat.sh run frontend bugs-bunny "review the login form for a11y issues"

# Shorthand: agent+hat with prompt
./hat.sh bugs-bunny+frontend "review the UI"
./hat.sh bugs-bunny+cr "review the changes"

# Legacy: agent-only (no hat)
./hat.sh reviewer "check src/todo.ts"
```

**Hat aliases**: `frontend`/`fe`/`ui`/`ux` → `frontend-ui-ux`, `review`/`cr`/`code-review`/`pr-review` → `code-review`.

**Agent aliases**: `reviewer`/`cr` → bugs-bunny, `fixer`/`df` → daffy-duck, `tester`/`tw` → tweety.

### Native Multi-Agent Mode

```bash
claude --agents "$(cat agents/looney-tunes/agents.json)" \
  "Review src/todo.ts, fix bugs, then run tests"
```

### Pipeline Orchestrator

```bash
./run-all.sh                # sequential: review → fix → test
./run-all.sh parallel       # all 3 as subagents in one session
./run-all.sh review         # just the reviewer
```

## Composition Rules

Full spec in [COMPOSITION.md](COMPOSITION.md). Summary:

### Layer Precedence

```
CLI flags  >  hat overrides  >  hat defaults  >  agent identity  >  shared safety
```

### Instructions

- Agent prompt is **immutable** — hats never replace it
- Hat instructions **append** domain expertise after the agent identity
- Hat overrides can only **raise** bars (quality, safety), never lower them
- Overrides are appended directly — no section headers injected

### Hook Composition

Hooks merge by `(event, matcher)` group. Within each group:

```
1. Agent hooks       (from agents/<name>/hooks/)
2. Hat hooks         (from hat.hook_policies)
3. Shared safety     (from agents/shared/)
```

Deduped by handler identity (command string, URL, or prompt text).

### Matcherless Events

These events don't support matchers — the validator rejects them:

`Stop`, `UserPromptSubmit`, `TeammateIdle`, `TaskCompleted`, `WorktreeCreate`, `WorktreeRemove`, `InstructionsLoaded`

## Validation

### Schema

`hats/hat-schema.json` is the formal spec for hat.json files. The loader runs inline validation on load:

- Required fields: `name`, `version`, `description`, `instructions.append`
- Matcherless events must not have `matcher` field
- Handler types must be `command`, `http`, `prompt`, or `agent`
- Handler-specific required fields (command needs `command`, http needs `url`, etc.)

### Test Suite

```bash
./test-hats.sh
```

11 test categories, 70 assertions:

| # | Category | What it validates |
|---|----------|-------------------|
| 1 | Instructions | Agent identity + hat expertise both present in composed output |
| 2 | Hook Registration | Handlers on correct events with correct matchers |
| 3 | Matcher Correctness | Matcherless events have no matcher field; matcher events do |
| 4 | Schema Validation | Invalid hats fail with specific error messages |
| 5 | Conflict Resolution | Overlapping matchers merge; agent precedence holds |
| 6 | CLI Parity | `hat.sh apply` and `hat-loader.sh` produce identical output |
| 7 | Backwards Compat | `gen-settings.sh` without hat works as before |
| 8 | Code-Review Instructions | Review process, severity, REVIEW.md, overrides present |
| 9 | Code-Review Hooks | SessionStart/Stop registered, matcherless enforced, shared hooks present |
| 10 | Code-Review Aliases | All 4 aliases resolve correctly |
| 11 | Code-Review Cross-Agent | Composes with different agents, preserves identity |

## Building a New Hat

### 1. Create the directory

```bash
mkdir -p agents/hats/my-hat/hooks agents/hats/my-hat/prompt-fragments
```

### 2. Write `hat.json`

```json
{
  "name": "my-hat",
  "version": "0.1.0",
  "description": "What this hat specializes in (shown in hat.sh list).",
  "compatible_with": ["can-edit", "can-bash"],
  "instructions": {
    "append": "Domain expertise appended to the agent's prompt...",
    "overrides": {
      "quality_bar": "Requirements this hat adds (can only raise).",
      "safety_bar": "Safety constraints this hat enforces.",
      "output_format": "Sections this hat adds to output."
    }
  },
  "hook_policies": [
    {
      "event": "PostToolUse",
      "matcher": "Edit|Write",
      "handlers": [{
        "type": "command",
        "command": "$CLAUDE_PROJECT_DIR/agents/hats/my-hat/hooks/post-tool-use.sh",
        "timeout": 30
      }]
    }
  ],
  "defaults": { "model": "sonnet", "max_turns": 15 },
  "context_globs": ["src/**/*.ts", "tests/**/*.ts"]
}
```

### 3. Write hook scripts

Hook scripts receive JSON on stdin and output JSON on stdout.

```bash
#!/bin/bash
set -euo pipefail
INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

# Your domain-specific checks here...

jq -n --arg ctx "Your feedback here" '{
  hookSpecificOutput: {
    hookEventName: "PostToolUse",
    additionalContext: $ctx
  }
}'
```

### 4. Test

```bash
./hat.sh inspect my-hat bugs-bunny    # check composition
./test-hats.sh                        # run full suite
```

## Building a New Agent

```json
{
  "name": "my-agent",
  "description": "What this agent does.",
  "class": ["can-edit", "can-bash"],
  "prompt": "You are [personality]. [role]. [constraints].",
  "tools": ["Read", "Edit", "Bash", "Grep", "Glob"],
  "model": "sonnet",
  "maxTurns": 15
}
```

Add aliases in `hat.sh` → `resolve_agent_alias()` if desired.

## Claude Code Hook Reference

Quick reference for hook events. Full docs: [code.claude.com/docs/en/hooks](https://code.claude.com/docs/en/hooks)

### Events With Matchers

| Event | Matcher Filters | Used For |
|-------|----------------|----------|
| `PreToolUse` | tool name (`Bash`, `Edit\|Write`) | Block tool calls, modify input |
| `PostToolUse` | tool name | Lint after edits, inject feedback |
| `PermissionRequest` | tool name | Auto-approve safe operations |
| `SessionStart` | `startup`, `resume`, `clear`, `compact` | Inject context on session start |
| `PreCompact` | `manual`, `auto` | Preserve critical context |
| `SessionEnd` | `clear`, `logout`, `prompt_input_exit`, etc. | Cleanup, state persistence |

### Events Without Matchers

| Event | Used For |
|-------|----------|
| `Stop` | Quality gates, review checklists |
| `UserPromptSubmit` | Prompt enrichment, token optimization |

### Handler Types

| Type | Required Field | Use Case |
|------|---------------|----------|
| `command` | `command` | Shell scripts, most common |
| `http` | `url` | External validation services |
| `prompt` | `prompt` | Single-turn LLM evaluation |
| `agent` | `prompt` | Multi-turn LLM with tool access |

### Decision Control

| Event | How to Block | JSON Pattern |
|-------|-------------|-------------|
| `PreToolUse` | `hookSpecificOutput.permissionDecision: "deny"` | Deny tool call |
| `PermissionRequest` | `hookSpecificOutput.decision.behavior: "deny"` | Deny permission |
| `UserPromptSubmit` | `decision: "block"` + `reason` | Reject the prompt |
| `Stop` | `decision: "block"` + `reason` | Force Claude to continue |

## Project Context

This repo is a todo app (`src/todo.ts`) used as a testbed:

- **Source**: `src/todo.ts` — Todo CRUD with search and priority
- **Tests**: `tests/todo.test.ts` — Vitest suite
- **Task state**: `.claude-task.json` tracks multi-step progress across sessions
