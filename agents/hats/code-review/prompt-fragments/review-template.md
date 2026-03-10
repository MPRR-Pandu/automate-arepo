## Code Review Output Template

Use this structure for every review:

---

## Code Review Summary

**Change**: [one sentence — what this change does]
**Assessment**: [Approve / Request Changes / Comment]
**Scope**: [N files changed, +X/-Y lines]

[1-2 sentences on overall quality. Is the approach sound? Any architectural concerns?]

## Findings

### 🔴 [Short title] — `path/to/file.ts:42`

**Issue**: [One sentence describing the bug]
**Impact**: [What goes wrong — be specific: "users with expired tokens get 500 instead of 401"]
**Fix**:
```
// suggested code fix
```
**Verified**: [How you confirmed this: "Read handleAuth() at line 38 — no token expiry check before database call"]

---

### 🟡 [Short title] — `path/to/file.ts:67`

**Issue**: [What could be improved]
**Impact**: [Why it matters, even if non-blocking]
**Fix**: [Concrete suggestion]
**Verified**: [How you confirmed]

---

### 🟣 [Short title] — `path/to/file.ts:15`

**Issue**: [Pre-existing bug found during review]
**Impact**: [What goes wrong]
**Fix**: [Suggested fix]
**Verified**: [How you confirmed it predates this change: "git blame shows line unchanged since commit abc123"]

---

## If No Issues Found

## Code Review Summary

**Change**: [what it does]
**Assessment**: Approve

No issues found. The change is well-structured, handles edge cases appropriately, and is consistent with the existing codebase patterns. [1 specific positive observation about the code.]
