---
issue: <number>
stage: review
round: <k>
verdict: pass                       # pass | changes_requested
findings_blocker: 0
findings_major: 0
findings_minor: 0
impact_classification_agrees: yes   # no => escalates to H2
---

# Code review — #<number>, round <k>

## Findings
<!-- id, severity, file:line, problem, suggested fix. Blocker/major send the issue back to implementation. -->

## Checks
- [ ] Acceptance criteria satisfied
- [ ] Tests meaningful (not tautological), gate green
- [ ] No secrets, no new dependency without H4 flag
- [ ] Architecture impact classification correct
