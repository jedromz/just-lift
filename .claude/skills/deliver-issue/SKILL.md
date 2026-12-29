---
name: deliver-issue
description: Deliver an accepted GitHub issue through the factory pipeline (requirements, architecture/UX, implementation, QA, review, fixes, PR, CI) up to the human merge.
argument-hint: <issue-number>
disable-model-invocation: true
---

# /deliver-issue $ARGUMENTS

Issue: `$0`. Owner id: `cc-${CLAUDE_SESSION_ID}`. `S` = `factory/bin/state -i $0 --owner cc-${CLAUDE_SESSION_ID}`.

1. `$0` must be a number. If `factory/bin/state -i $0 dir` succeeds, the issue is
   already in delivery: stop and tell the human to run `/resume-issue $0`.
2. `git status --porcelain` must be empty; otherwise stop.
3. `factory/bin/gh issue view $0 --json number,title,body,labels,state`.
   - It must be open and labelled `factory:ready` (the PO's H1 acceptance); otherwise stop.
   - Exit 77 (scoped token unavailable): report it separately, then ask the PO to
     paste the issue title and body and confirm it is accepted. Continue locally;
     the pr stage will stop at ESC until the token exists.
4. Branch: prefix `fix/` for `type:bug`, `chore/` for `type:chore`, else `feat/`;
   slug = kebab-case title, ≤ 40 chars, `[a-z0-9-]`. Branch `<prefix>$0-<slug>`.
   If local `main` is behind `origin/main`, fast-forward it (`git fetch origin main`,
   `git switch main`, `git merge --ff-only origin/main`). Then `git switch -c <branch> main`.
5. `factory/bin/state --owner cc-${CLAUDE_SESSION_ID} init $0 <slug> --branch <branch>`.
6. If GitHub is reachable: `factory/bin/gh issue edit $0 --add-label factory:in-progress`.
7. Read `${CLAUDE_SKILL_DIR}/pipeline.md` and follow its **Loop** until it stops.
