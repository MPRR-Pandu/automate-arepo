# Hat Composition Rules

How agent identities and hat specializations merge into effective runtime config.

## Layer Precedence (highest to lowest)

1. **CLI flags** — `--model`, `--max-turns`, `--settings` override everything
2. **Hat overrides** — `instructions.overrides` in hat.json (can raise bars, never lower)
3. **Hat defaults** — `instructions.append`, `hook_policies`, `defaults` in hat.json
4. **Agent identity** — `agent.json` (immutable base: personality, tools, class tags)
5. **Shared safety** — `shared/` hooks (always last, always present)

## Instruction Composition

Agent identity is **immutable**. A hat never replaces it.

```
effective_instructions = [
  agent.prompt,                        # identity: personality, role, constraints
  hat.instructions.append,             # expertise: domain knowledge, patterns, heuristics
  hat.instructions.overrides.*         # raised bars: quality, safety, output format
]
```

### Rules

- `agent.prompt` — the base. Never modified by a hat. Contains personality,
  role definition, tool constraints, output format.
- `hat.instructions.append` — additive expertise. Concatenated after agent prompt.
  Contains domain knowledge the agent wouldn't otherwise have.
- `hat.instructions.overrides` — can only **raise** bars, never lower them.
  If the agent says "be concise" and the hat says "be thorough on accessibility",
  both apply (the hat adds a concern, doesn't remove the agent's preference).

Override fields: `quality_bar`, `safety_bar`, `output_format`. Each is appended
directly after the hat instructions — no section headers or separators injected.

## Hook Composition

Hooks compose by **(event, matcher) group**. Each unique `(event, matcher)` pair
produces one matcher group in the output. Handlers within a group are ordered:

```
1. Agent hooks       — from agents/<name>/hooks/
2. Hat hooks         — from hat.hook_policies
3. Shared safety     — from agents/shared/
```

### Deduplication

Within a group, handlers are deduped by identity:
- **command** hooks: deduped by command string
- **http** hooks: deduped by URL
- **prompt/agent** hooks: deduped by prompt text

If an agent hook and hat hook have the same command string, only the first
(agent's) is kept.

### Matcherless Events

These events **ignore matchers entirely** (per Claude Code API). Any `matcher`
field on these events is a schema validation error:

- `Stop`
- `UserPromptSubmit`
- `TeammateIdle`
- `TaskCompleted`
- `WorktreeCreate`
- `WorktreeRemove`
- `InstructionsLoaded`

For these events, all handlers from all layers go into a single group
(no matcher field in the output).

### Matcher Events

These events support matchers (regex against tool name, session source, etc.):

| Event                | Matcher filters     |
|:---------------------|:--------------------|
| `PreToolUse`         | tool name           |
| `PostToolUse`        | tool name           |
| `PostToolUseFailure` | tool name           |
| `PermissionRequest`  | tool name           |
| `SessionStart`       | session source      |
| `Notification`       | notification type   |
| `SubagentStart`      | agent type          |
| `SubagentStop`       | agent type          |
| `ConfigChange`       | config source       |
| `PreCompact`         | trigger (manual, auto) |
| `SessionEnd`         | exit reason         |

When agent and hat both define handlers for the same `(event, matcher)`,
they merge into one group. When they define handlers for different matchers
on the same event, they produce separate groups.

Example — agent has `PreToolUse` matcher `Bash`, hat has `PreToolUse` matcher
`Edit|Write`. Output has two matcher groups under `PreToolUse`:

```json
"PreToolUse": [
  { "matcher": "Bash", "hooks": [ ...agent handlers, ...shared safety ] },
  { "matcher": "Edit|Write", "hooks": [ ...hat handlers, ...shared safety ] }
]
```

## Conflict Resolution

### Deny vs Allow (same event + matcher)

**Most restrictive wins.** If any handler in a group returns `deny`,
the tool call is denied regardless of other handlers returning `allow`.

This is how Claude Code already works — all matching hooks run in parallel,
and `deny` takes precedence. The composition spec doesn't change this behavior,
it just documents it.

### Overlapping Matchers

Agent has `PreToolUse` matcher `Edit|Write`, hat also has `PreToolUse` matcher
`Edit|Write`. They **merge into one group** (same event + same matcher string).
Handlers concatenate in layer order, deduped.

Agent has `Edit|Write`, hat has `Edit`. These are **different matcher strings**,
so they produce separate groups. Both will fire on an `Edit` tool call
(Claude Code evaluates all matcher groups per event). This is fine — it means
the agent's broader matcher and the hat's narrower matcher both run.

### Instruction Tension

When agent identity and hat expertise create tension:

| Scenario                                      | Resolution                                      |
|:----------------------------------------------|:------------------------------------------------|
| Terse agent + pedagogical hat                 | Identity stays terse, hat appends what to teach  |
| Playful persona + enterprise safety hat       | Personality unchanged, safety bar raised         |
| Speed-focused agent + thoroughness hat        | Agent keeps speed preference, hat adds concerns  |
| Agent output format + hat output format       | Hat extends (adds sections), doesn't replace     |

The principle: **identity is who you are, hat is what you know.**
A hat can add concerns and expertise, but can't change personality or role.

## Compatibility

Hats declare `compatible_with`: an array of agent class tags.

Standard tags:
- `read-only` — agent can only Read, Grep, Glob
- `can-edit` — agent can Edit existing files
- `can-write` — agent can Write new files
- `can-bash` — agent can run Bash commands

Agents declare their class in `agent.json` via a `class` field (array of tags).

### Validation behavior

- **All tags match**: proceed normally
- **Partial match**: proceed with warning on stderr
- **No tags match**: proceed with loud warning — hat may not work as intended
- **No `compatible_with` field**: hat is universal, no check needed

This is a **warning system**, not a hard gate. A read-only agent wearing a hat
that expects `can-bash` won't crash — the hat's Bash-dependent hooks will just
never fire because the agent can't trigger Bash tool calls.

## CLI Overrides

CLI flags have highest precedence and override any composed value:

| Flag               | Overrides                           |
|:-------------------|:------------------------------------|
| `--model`          | hat.defaults.model, agent.model     |
| `--max-turns`      | hat.defaults.max_turns, agent.maxTurns |
| `--settings`       | entire generated settings.json      |
| `--append-system-prompt` | added after all composed instructions |

## Source Map

The hat-loader emits a source map on stderr showing provenance:

```
[source-map]
instructions[0]: agent:bugs-bunny (identity)
instructions[1]: hat:frontend-ui-ux (append)
instructions[2]: hat:frontend-ui-ux (override:quality_bar)
hooks.PreToolUse[Edit|Write][0]: hat:frontend-ui-ux/hooks/post-tool-use.sh
hooks.PreToolUse[Edit|Write][1]: shared:protect-files.sh
hooks.PreToolUse[Bash][0]: shared:guard-commands.sh
hooks.Stop[][0]: hat:frontend-ui-ux/hooks/stop.sh
hooks.PermissionRequest[Bash|Read|Glob|Grep|Edit|Write][0]: shared:auto-approve.sh
model: agent:bugs-bunny → sonnet (no override)
max_turns: agent:bugs-bunny → 10 (no override)
```

This makes debugging composed hats straightforward: you can see exactly which
layer contributed each piece of the effective config.
