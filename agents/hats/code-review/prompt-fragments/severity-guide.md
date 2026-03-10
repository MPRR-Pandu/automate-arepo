## Severity Classification Guide

### 🔴 Normal — Must Fix Before Merge

Use when the issue will cause incorrect behavior in production:

- **Logic errors**: wrong condition, off-by-one, inverted boolean, missing return
- **Null/undefined paths**: unhandled null that will throw at runtime
- **Security vulnerabilities**: injection, auth bypass, secrets in code, SSRF
- **Data loss**: silent failures that drop data, race conditions on writes
- **API contract breaks**: changed return type, removed field, altered semantics
- **Resource leaks**: unclosed connections, uncleared intervals, missing cleanup

Ask yourself: "Will this cause a bug report, a security incident, or data corruption?"
If yes → 🔴

### 🟡 Nit — Worth Fixing, Not Blocking

Use for improvements that don't cause bugs but make the code better:

- **Simplification**: complex logic that has a clearer equivalent
- **Error messages**: unhelpful errors that will waste debugging time
- **Performance**: O(n²) where O(n) is straightforward (not micro-optimization)
- **Naming**: variable/function name that actively misleads
- **Dead code**: unreachable branches, unused imports that add confusion
- **REVIEW.md violations**: project conventions not followed

Ask yourself: "Would I approve the PR without this fixed, but leave a comment?"
If yes → 🟡

### 🟣 Pre-existing — Not From This Change

Use when the issue exists in the codebase but was not introduced by the current diff:

- Bug you discovered while reviewing adjacent code
- Security issue in a function that was called before this change
- Pattern violation that predates this PR

Always verify by checking git blame or the base branch. If the issue exists
on the base branch, it's pre-existing.

Ask yourself: "Would this issue exist even if this PR was reverted?"
If yes → 🟣

### Verification Checklist

Before assigning any severity, confirm:

- [ ] You read the actual source file, not just the diff hunk
- [ ] You checked for error handling that might cover this case
- [ ] You checked for tests that exercise this path
- [ ] You checked if the issue is pre-existing (git blame / base branch)
- [ ] You can explain specifically how this causes a problem (not hypothetical)

If you can't check all boxes, **don't report the finding**.
