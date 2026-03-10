# Lessons Learned

What we discovered building the agent + hat composition system for Claude Code.

## 1. Model the Platform, Not an Idealized Abstraction

First design described hats as "system prompt + tool permissions + hooks." Sounds clean but doesn't match how Claude Code works. Hooks are organized by `event → matcher group → handler list`. Tool permissions aren't something hooks grant — they're a session property.

Fix: Renamed to "instructions + hook policies + optional metadata." Hat schema mirrors the real hook model: `hook_policies` is `{event, matcher?, handlers[]}` — same shape as `settings.json`.

## 2. Composition Needs Rules Before Code

First plan jumped straight to building files. No discussion of what happens when things conflict.

Fix: Started with `COMPOSITION.md` — layer precedence, instruction merge strategy, hook merge by event+matcher, conflict resolution, compatibility warnings. Define merge semantics in prose before writing code.

## 3. "Instructions" Not "System Prompts"

Calling the hat's text a "system prompt" implies replacement. Hats have `instructions.append` (additive) and `instructions.overrides` (raise-only). The agent's `prompt` is immutable.

Naming shapes implementation. "System prompt" suggests a replaceable blob. "Instructions with append and overrides" suggests layers.

## 4. Matcherless Events Are a Real API Constraint

First schema let every event have an optional matcher. Claude Code silently ignores matchers on `Stop`, `UserPromptSubmit`, `PreCompact`, etc. Silent ignoring is worse than loud failing.

Fix: Validator rejects `matcher` on matcherless events. Tests verify no matcher field in output.

## 5. Test Effective Behavior, Not Config Existence

"Verify config file exists and JSON is valid" catches nothing meaningful. A valid JSON file with wrong hooks is just as broken as a missing one.

Fix: 11 test categories, 70 assertions that check semantic correctness — grep for identity + expertise in instructions, count handlers per event, verify matcherless events, create malformed hats and check error strings, diff CLI output vs direct loader.

## 6. Source Maps Make Composition Debuggable

When a composed config has 7+ handlers across 6 events, you need to know which layer contributed which handler.

The hat-loader emits a source map on stderr. The `inspect` command shows it without writing files. `_meta` in settings.json records agent + hat + timestamp.

## 7. Compatibility Is a Warning, Not a Gate

A read-only agent wearing a hat that expects Bash won't crash — the Bash-dependent hooks just never fire. Nothing breaks, it's just less useful.

Fix: Three levels on stderr — full match (silent), partial match (info), no match (warning). Always proceed.

## 8. Backwards Compatibility Is a Test Category

Updating `gen-settings.sh` to support hat composition could break agent-only usage. Test 7 validates: agent-only produces valid JSON, has hooks, has no `_meta`, has shared safety hooks.

## 9. The Hat Is Not the Agent

A hat can: add domain expertise, add hook policies, raise quality/safety bars, suggest tool-use patterns.

A hat cannot: change personality, replace the prompt, lower bars, grant tool permissions.

Without this boundary, hats become "agent templates with a different name."

## 10. Avoid Over-Engineering the Composition Layer

First pass had: a Python schema validator duplicating the JSON Schema, instruction section headers like `[Quality Bar — raised by hat]:`, an unused `assets` field in the schema, three duplicate launch blocks in the CLI, a 70-line heredoc for agent-only settings.

Fix: Inline validator (no wrapper function), direct content appending (no headers), removed `assets`, extracted `launch_session()`, Python builder for agent-only mode. The right amount of complexity is the minimum needed for the current task.
