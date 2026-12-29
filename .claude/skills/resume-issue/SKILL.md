---
name: resume-issue
description: Resume a factory delivery after an interruption, a new session or a human checkpoint. Reconciles state first and never re-runs completed stages. Optional text after the issue number is the human's answer to the pending checkpoint.
argument-hint: <issue-number> [answer to the pending checkpoint]
disable-model-invocation: true
---

# /resume-issue $ARGUMENTS

Issue: the first argument (if none was given, use the issue in `.factory/current`). Owner id:
`cc-${CLAUDE_SESSION_ID}`. `S` = `factory/bin/state -i <N> --owner cc-${CLAUDE_SESSION_ID}`.
Anything after the issue number in `$ARGUMENTS` is the human's checkpoint answer.

1. `factory/bin/state -i <N> show`. No delivery: tell the human to use `/deliver-issue <N>`.
2. Switch to the delivery branch (`factory/bin/state -i <N> get .branch`) if needed.
   If the tree is dirty on another branch, stop.
3. Claim: `S claim`.
   - "stale claim … re-run with --steal": `S claim --steal`.
   - "actively driven by '<X>'": ask the human whether that session has ended.
     Only if they confirm: `factory/bin/state -i <N> --owner <X> release`, then `S claim`.
4. `S reconcile` (repairs interrupted checkpoints, invalidates stale stages, prints
   `next`). Never re-run a stage that state reports as `done`.
5. If the status is `pr_open`: `factory/bin/gh pr view <branch> --json number,url,state,mergedAt`.
   - Merged: `S set-status done --reason "merged by PO"`, `S release`, report, stop.
   - Open with failing checks or a pending fix: `S set-status in_progress --reason "<why>"`,
     `S invalidate ci --reason "<why>"`, continue.
   - Open and green: report that it awaits the human merge (H5), stop.
6. Read `.claude/skills/deliver-issue/pipeline.md` and follow its **Loop**
   (a pending checkpoint goes through **Checkpoints**, using the answer above if given).
