#!/bin/bash
# End-to-end test suite for the hat composition system.
# Validates effective runtime behavior, not just config existence.
#
# Usage: ./test-hats.sh
# Exit: 0 if all pass, 1 on first failure
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
PASS=0
FAIL=0
TOTAL=0

# --- Test helpers ---

test_start() {
  TOTAL=$((TOTAL + 1))
  echo ""
  echo "--- TEST $TOTAL: $1 ---"
}

test_pass() {
  PASS=$((PASS + 1))
  echo "  PASS: $1"
}

test_fail() {
  FAIL=$((FAIL + 1))
  echo "  FAIL: $1" >&2
}

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  if echo "$haystack" | grep -q "$needle"; then
    test_pass "$label"
  else
    test_fail "$label — expected to find '$needle'"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" label="$3"
  if echo "$haystack" | grep -q "$needle"; then
    test_fail "$label — found '$needle' but shouldn't have"
  else
    test_pass "$label"
  fi
}

assert_equals() {
  local actual="$1" expected="$2" label="$3"
  if [ "$actual" = "$expected" ]; then
    test_pass "$label"
  else
    test_fail "$label — expected '$expected', got '$actual'"
  fi
}

assert_json_field() {
  local json="$1" path="$2" expected="$3" label="$4"
  local actual
  actual=$(echo "$json" | jq -r "$path" 2>/dev/null || echo "JQ_ERROR")
  if [ "$actual" = "$expected" ]; then
    test_pass "$label"
  else
    test_fail "$label — $path expected '$expected', got '$actual'"
  fi
}

# ============================================================
# TEST 1: Instructions appear in effective context
# ============================================================
test_start "Instructions: agent identity + hat expertise in composed output"

RESOLVED=$(cd "$DIR" && ./hat-loader.sh bugs-bunny frontend-ui-ux 2>/dev/null)

# Agent identity must be present
assert_contains "$RESOLVED" "Bugs Bunny" "Agent identity: Bugs Bunny name"
assert_contains "$RESOLVED" "what's up doc" "Agent identity: catchphrase"
assert_contains "$RESOLVED" "READ-ONLY" "Agent identity: tool constraint"

# Hat expertise must be present
assert_contains "$RESOLVED" "accessibility" "Hat expertise: accessibility"
assert_contains "$RESOLVED" "WCAG" "Hat expertise: WCAG"
assert_contains "$RESOLVED" "semantic HTML" "Hat expertise: semantic HTML"
assert_contains "$RESOLVED" "responsive" "Hat expertise: responsive design"

# Overrides content must be present
assert_contains "$RESOLVED" "accessibility violations" "Hat override: quality bar content"
assert_contains "$RESOLVED" "No inline event handlers" "Hat override: safety bar content"
assert_contains "$RESOLVED" "UI/UX Review" "Hat override: output format content"

# Tool-use policies must be present (as advisory text, not enforcement)
assert_contains "$RESOLVED" "Tool-Use Policies" "Tool-use policies section"
assert_contains "$RESOLVED" "advisory" "Tool-use policies: marked advisory"

# ============================================================
# TEST 2: Hook handlers registered for correct events
# ============================================================
test_start "Hook registration: handlers on correct events with correct matchers"

HOOKS=$(echo "$RESOLVED" | jq '.hooks')

# PostToolUse should have Edit|Write matcher from hat
POST_MATCHER=$(echo "$HOOKS" | jq -r '.PostToolUse[0].matcher // "NONE"')
assert_equals "$POST_MATCHER" "Edit|Write" "PostToolUse has Edit|Write matcher"

# PostToolUse handler should be from the hat
POST_CMD=$(echo "$HOOKS" | jq -r '.PostToolUse[0].hooks[0].command // "NONE"')
assert_contains "$POST_CMD" "frontend-ui-ux" "PostToolUse handler is from hat"

# Stop should have hat's stop hook
STOP_CMD=$(echo "$HOOKS" | jq -r '.Stop[0].hooks[0].command // "NONE"')
assert_contains "$STOP_CMD" "frontend-ui-ux" "Stop handler is from hat"

# PreToolUse should have two matcher groups (Bash + Edit|Write)
PRE_COUNT=$(echo "$HOOKS" | jq '.PreToolUse | length')
assert_equals "$PRE_COUNT" "2" "PreToolUse has 2 matcher groups"

# PreToolUse Bash group should have guard-commands
BASH_GROUP=$(echo "$HOOKS" | jq '.PreToolUse[] | select(.matcher == "Bash")')
assert_contains "$BASH_GROUP" "guard-commands" "PreToolUse[Bash] has guard-commands"

# PreToolUse Edit|Write group should have protect-files
EDIT_GROUP=$(echo "$HOOKS" | jq '.PreToolUse[] | select(.matcher == "Edit|Write")')
assert_contains "$EDIT_GROUP" "protect-files" "PreToolUse[Edit|Write] has protect-files"

# PermissionRequest should have auto-approve
PERM_CMD=$(echo "$HOOKS" | jq -r '.PermissionRequest[0].hooks[0].command // "NONE"')
assert_contains "$PERM_CMD" "auto-approve" "PermissionRequest has auto-approve"

# Count total handler registrations
TOTAL_HANDLERS=$(echo "$HOOKS" | jq '[.[][] | .hooks | length] | add')
echo "  (Total handlers across all events: $TOTAL_HANDLERS)"

# ============================================================
# TEST 3: Matcher behavior — matcherless events have no matcher
# ============================================================
test_start "Matcher correctness: matcherless events have no matcher field"

# Stop must not have a matcher
STOP_HAS_MATCHER=$(echo "$HOOKS" | jq '.Stop[0] | has("matcher")')
assert_equals "$STOP_HAS_MATCHER" "false" "Stop has no matcher field"

# UserPromptSubmit must not have a matcher
UPS_HAS_MATCHER=$(echo "$HOOKS" | jq '.UserPromptSubmit[0] | has("matcher")')
assert_equals "$UPS_HAS_MATCHER" "false" "UserPromptSubmit has no matcher field"

# SessionStart must not have a matcher
SS_HAS_MATCHER=$(echo "$HOOKS" | jq '.SessionStart[0] | has("matcher")')
assert_equals "$SS_HAS_MATCHER" "false" "SessionStart has no matcher field"

# PreToolUse MUST have matchers
PRE_HAS_MATCHER=$(echo "$HOOKS" | jq '.PreToolUse[0] | has("matcher")')
assert_equals "$PRE_HAS_MATCHER" "true" "PreToolUse has matcher field"

# PostToolUse MUST have matcher
POST_HAS_MATCHER=$(echo "$HOOKS" | jq '.PostToolUse[0] | has("matcher")')
assert_equals "$POST_HAS_MATCHER" "true" "PostToolUse has matcher field"

# ============================================================
# TEST 4: Schema validation — invalid hats fail
# ============================================================
test_start "Schema validation: invalid hats produce specific errors"

# Create invalid hats in the actual hats/ dir, clean up after
cleanup_bad_hats() {
  rm -rf "$DIR/hats/bad-no-name" "$DIR/hats/bad-matcher" "$DIR/hats/bad-type" "$DIR/hats/bad-cmd"
}
trap cleanup_bad_hats EXIT

# 4a: Missing required field (no name)
mkdir -p "$DIR/hats/bad-no-name"
cat > "$DIR/hats/bad-no-name/hat.json" <<'EOF'
{
  "version": "0.1.0",
  "description": "Missing name field",
  "instructions": { "append": "test" }
}
EOF

RESULT_4A=$(cd "$DIR" && ./hat-loader.sh bugs-bunny bad-no-name 2>&1 || true)
assert_contains "$RESULT_4A" "Missing required field" "Rejects hat without name"

# 4b: Matcher on matcherless event (Stop with matcher)
mkdir -p "$DIR/hats/bad-matcher"
cat > "$DIR/hats/bad-matcher/hat.json" <<'EOF'
{
  "name": "bad-matcher",
  "version": "0.1.0",
  "description": "Has matcher on Stop event which is invalid",
  "instructions": { "append": "test" },
  "hook_policies": [
    {
      "event": "Stop",
      "matcher": "SomeValue",
      "handlers": [{ "type": "command", "command": "echo hi" }]
    }
  ]
}
EOF

RESULT_4B=$(cd "$DIR" && ./hat-loader.sh bugs-bunny bad-matcher 2>&1 || true)
assert_contains "$RESULT_4B" "does not support matchers" "Rejects matcher on Stop event"

# 4c: Invalid handler type
mkdir -p "$DIR/hats/bad-type"
cat > "$DIR/hats/bad-type/hat.json" <<'EOF'
{
  "name": "bad-type",
  "version": "0.1.0",
  "description": "Has invalid handler type",
  "instructions": { "append": "test" },
  "hook_policies": [
    {
      "event": "PreToolUse",
      "matcher": "Bash",
      "handlers": [{ "type": "webhook", "url": "http://example.com" }]
    }
  ]
}
EOF

RESULT_4C=$(cd "$DIR" && ./hat-loader.sh bugs-bunny bad-type 2>&1 || true)
assert_contains "$RESULT_4C" "invalid type" "Rejects invalid handler type 'webhook'"

# 4d: Command handler without command field
mkdir -p "$DIR/hats/bad-cmd"
cat > "$DIR/hats/bad-cmd/hat.json" <<'EOF'
{
  "name": "bad-cmd",
  "version": "0.1.0",
  "description": "Command handler missing command",
  "instructions": { "append": "test" },
  "hook_policies": [
    {
      "event": "PreToolUse",
      "matcher": "Bash",
      "handlers": [{ "type": "command" }]
    }
  ]
}
EOF

RESULT_4D=$(cd "$DIR" && ./hat-loader.sh bugs-bunny bad-cmd 2>&1 || true)
assert_contains "$RESULT_4D" "requires command field" "Rejects command handler without command"

# ============================================================
# TEST 5: Conflict resolution — predictable output
# ============================================================
test_start "Conflicts: overlapping matchers merge, agent precedence holds"

# Test with daffy-duck (can-edit) + frontend hat
RESOLVED_DAFFY=$(cd "$DIR" && ./hat-loader.sh daffy-duck frontend-ui-ux 2>/dev/null)
DAFFY_HOOKS=$(echo "$RESOLVED_DAFFY" | jq '.hooks')

# Both hat and shared have PostToolUse Edit|Write — should merge into one group
POST_GROUPS=$(echo "$DAFFY_HOOKS" | jq '.PostToolUse | length')
assert_equals "$POST_GROUPS" "1" "PostToolUse Edit|Write groups merged (not duplicated)"

# The merged group should have hat handler
POST_HANDLERS=$(echo "$DAFFY_HOOKS" | jq '.PostToolUse[0].hooks | length')
echo "  (PostToolUse handlers in merged group: $POST_HANDLERS)"
POST_FIRST=$(echo "$DAFFY_HOOKS" | jq -r '.PostToolUse[0].hooks[0].command')
assert_contains "$POST_FIRST" "frontend-ui-ux" "Hat handler present in merged PostToolUse"

# Agent identity preserved despite hat
assert_contains "$RESOLVED_DAFFY" "Daffy Duck" "Daffy identity preserved"
assert_contains "$RESOLVED_DAFFY" "master programmer" "Daffy catchphrase preserved"
# Hat expertise also present
assert_contains "$RESOLVED_DAFFY" "WCAG" "Hat expertise present alongside Daffy identity"

# Model comes from agent (sonnet), not hat default
assert_json_field "$RESOLVED_DAFFY" ".model" "sonnet" "Model from agent takes precedence"

# Max turns from agent (15), not hat default (15 happens to match, but verify source)
assert_json_field "$RESOLVED_DAFFY" ".max_turns" "15" "Max turns from agent config"

# ============================================================
# TEST 6: CLI parity — apply and direct loader produce same config
# ============================================================
test_start "CLI parity: hat.sh apply and hat-loader produce identical hooks"

# Run hat-loader directly
LOADER_OUTPUT=$(cd "$DIR" && ./hat-loader.sh bugs-bunny frontend-ui-ux 2>/dev/null)
LOADER_HOOKS=$(echo "$LOADER_OUTPUT" | jq -S '.hooks')

# Run via gen-settings.sh (which hat.sh apply calls)
cd "$DIR" && bash ./gen-settings.sh bugs-bunny frontend-ui-ux 2>/dev/null
SETTINGS_HOOKS=$(jq -S '.hooks' "$DIR/bugs-bunny/settings.json")

# Compare hooks (ignore _meta which has timestamps)
if [ "$LOADER_HOOKS" = "$SETTINGS_HOOKS" ]; then
  test_pass "hat-loader hooks == gen-settings hooks"
else
  test_fail "hat-loader hooks != gen-settings hooks"
  echo "  Loader:" >&2
  echo "$LOADER_HOOKS" | head -5 >&2
  echo "  Settings:" >&2
  echo "$SETTINGS_HOOKS" | head -5 >&2
fi

# Verify composed instructions sidecar matches loader output
LOADER_INSTR=$(echo "$LOADER_OUTPUT" | jq -r '.instructions')
SIDECAR_INSTR=$(cat "$DIR/bugs-bunny/.composed-instructions")

if [ "$LOADER_INSTR" = "$SIDECAR_INSTR" ]; then
  test_pass "Composed instructions: loader == sidecar file"
else
  test_fail "Composed instructions: loader != sidecar file"
fi

# ============================================================
# TEST 7: Backwards compatibility — agent-only still works
# ============================================================
test_start "Backwards compat: gen-settings.sh without hat"

# Generate agent-only settings
cd "$DIR" && bash ./gen-settings.sh daffy-duck 2>/dev/null

# Must produce valid JSON
if jq empty "$DIR/daffy-duck/settings.json" 2>/dev/null; then
  test_pass "Agent-only settings.json is valid JSON"
else
  test_fail "Agent-only settings.json is not valid JSON"
fi

# Must have hooks key
AGENT_ONLY_HAS_HOOKS=$(jq 'has("hooks")' "$DIR/daffy-duck/settings.json")
assert_equals "$AGENT_ONLY_HAS_HOOKS" "true" "Agent-only settings has hooks key"

# Must NOT have _meta (no hat composition)
AGENT_ONLY_HAS_META=$(jq 'has("_meta")' "$DIR/daffy-duck/settings.json")
assert_equals "$AGENT_ONLY_HAS_META" "false" "Agent-only settings has no _meta"

# Must have shared safety hooks
AGENT_ONLY_HOOKS=$(cat "$DIR/daffy-duck/settings.json")
assert_contains "$AGENT_ONLY_HOOKS" "protect-files" "Agent-only has protect-files"
assert_contains "$AGENT_ONLY_HOOKS" "guard-commands" "Agent-only has guard-commands"
assert_contains "$AGENT_ONLY_HOOKS" "auto-approve" "Agent-only has auto-approve"

# ============================================================
# TEST 8: Code-review hat: instructions + severity system
# ============================================================
test_start "Code-review hat: instructions include review process and severity"

RESOLVED_CR=$(cd "$DIR" && ./hat-loader.sh bugs-bunny code-review 2>/dev/null)

# Review process instructions
assert_contains "$RESOLVED_CR" "code review" "CR: has code review instruction"
assert_contains "$RESOLVED_CR" "severity" "CR: mentions severity system"
assert_contains "$RESOLVED_CR" "REVIEW.md" "CR: references REVIEW.md"

# Agent identity preserved
assert_contains "$RESOLVED_CR" "Bugs Bunny" "CR: agent identity preserved"

# Overrides content present
assert_contains "$RESOLVED_CR" "verified against actual code" "CR: quality bar content"
assert_contains "$RESOLVED_CR" "secrets, credentials" "CR: safety bar content"
assert_contains "$RESOLVED_CR" "Code Review Summary" "CR: output format content"

# Tool-use policies
assert_contains "$RESOLVED_CR" "Tool-Use Policies" "CR: tool-use policies section"
assert_contains "$RESOLVED_CR" "prefer" "CR: tool-use policy has preference"

# ============================================================
# TEST 9: Code-review hat: hooks registered correctly
# ============================================================
test_start "Code-review hat: hook registration and matcher correctness"

CR_HOOKS=$(echo "$RESOLVED_CR" | jq '.hooks')

# SessionStart should exist (hat has SessionStart hook)
SS_EXISTS=$(echo "$CR_HOOKS" | jq 'has("SessionStart")')
assert_equals "$SS_EXISTS" "true" "CR: SessionStart hook registered"

# SessionStart supports matchers — shared hook has no matcher, hat hook has "startup"
SS_SHARED_HAS_MATCHER=$(echo "$CR_HOOKS" | jq '.SessionStart[] | select(.hooks[].command | test("inject-context")) | has("matcher")')
assert_equals "$SS_SHARED_HAS_MATCHER" "false" "CR: SessionStart shared hook has no matcher"

SS_HAT_MATCHER=$(echo "$CR_HOOKS" | jq -r '.SessionStart[] | select(.hooks[].command | test("code-review")) | .matcher // "NONE"')
assert_equals "$SS_HAT_MATCHER" "startup" "CR: SessionStart hat hook has 'startup' matcher"

# SessionStart should have code-review hat handler
SS_ALL_CMDS=$(echo "$CR_HOOKS" | jq -r '.SessionStart[].hooks[] | select(.command != null) | .command')
assert_contains "$SS_ALL_CMDS" "code-review" "CR: SessionStart has code-review hat handler"

# Stop hook should exist
STOP_EXISTS=$(echo "$CR_HOOKS" | jq 'has("Stop")')
assert_equals "$STOP_EXISTS" "true" "CR: Stop hook registered"

# Stop is matcherless
STOP_HAS_MATCHER=$(echo "$CR_HOOKS" | jq '.Stop[0] | has("matcher")')
assert_equals "$STOP_HAS_MATCHER" "false" "CR: Stop has no matcher (matcherless event)"

# Stop handler should be from code-review hat
STOP_CMD=$(echo "$CR_HOOKS" | jq -r '.Stop[0].hooks[] | select(.command != null) | .command' | head -1)
assert_contains "$STOP_CMD" "code-review" "CR: Stop handler from code-review hat"

# Shared safety hooks still present
assert_contains "$CR_HOOKS" "protect-files" "CR: shared protect-files present"
assert_contains "$CR_HOOKS" "guard-commands" "CR: shared guard-commands present"
assert_contains "$CR_HOOKS" "auto-approve" "CR: shared auto-approve present"

# ============================================================
# TEST 10: Code-review hat: CLI alias resolution
# ============================================================
test_start "Code-review hat: CLI aliases resolve correctly"

# All aliases should resolve to code-review
for alias in review cr code-review pr-review; do
  RESOLVED_HAT=$("$DIR/hat.sh" inspect "$alias" bugs-bunny 2>/dev/null | jq -r '._meta.hat')
  assert_equals "$RESOLVED_HAT" "code-review" "CR alias '$alias' resolves to code-review"
done

# ============================================================
# TEST 11: Code-review hat: composition with different agents
# ============================================================
test_start "Code-review hat: composes with tweety (can-bash + read-only)"

RESOLVED_CR_TWEETY=$(cd "$DIR" && ./hat-loader.sh tweety code-review 2>/dev/null)

# Tweety identity preserved
assert_contains "$RESOLVED_CR_TWEETY" "Tweety" "CR+tweety: agent identity preserved"

# Hat expertise present
assert_contains "$RESOLVED_CR_TWEETY" "code review" "CR+tweety: hat expertise present"

# Model from agent, not hat
TWEETY_MODEL=$(echo "$RESOLVED_CR_TWEETY" | jq -r '.model')
assert_equals "$TWEETY_MODEL" "sonnet" "CR+tweety: model from agent"

# Meta shows correct composition
assert_json_field "$RESOLVED_CR_TWEETY" "._meta.hat" "code-review" "CR+tweety: meta hat correct"
assert_json_field "$RESOLVED_CR_TWEETY" "._meta.agent" "tweety" "CR+tweety: meta agent correct"

# Clean up generated files
rm -f "$DIR/bugs-bunny/settings.json" "$DIR/bugs-bunny/.composed-instructions" \
      "$DIR/bugs-bunny/.composed-model" "$DIR/bugs-bunny/.composed-max-turns" \
      "$DIR/daffy-duck/settings.json"

# ============================================================
# Summary
# ============================================================
echo ""
echo "========================================="
echo "Results: $PASS passed, $FAIL failed (of $TOTAL)"
echo "========================================="

[ "$FAIL" -gt 0 ] && exit 1
exit 0
