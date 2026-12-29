# Delivery pipeline (orchestrator procedure)

Shared by `/deliver-issue` and `/resume-issue`. You are the **orchestrator**: you
own workflow state, commits, pushes and GitHub; the role agents do the stage work.

## Rules
- `S` means `factory/bin/state -i <N> --owner <OWNER>` with the values from the skill.
  Write the full command every time. **One state/event command per Bash call, never
  in parallel tool calls, never backgrounded, never from an agent** (TD-1).
- Delegate every stage to its agent (`subagent_type` = role id). Do not write
  stage artifacts, code or tests yourself, and do not edit another role's artifact.
- Pass agents **paths**, never file contents. Read only front matter
  (`head -n 12 <artifact>`) and the agent's handoff block, not whole artifacts.
- Stage agents commit nothing: `S complete <stage>` commits the delivery dir and
  the stage role's paths. `D` = output of `factory/bin/state -i <N> dir`.
- Exit code 3 from `S budget consume` = escalated: go to **Checkpoints**. Never retry
  around a budget. Exit 65/75 or another unexpected error: stop and report it.
- Never merge, never push to `main`, never change repo settings (H5 is the human's).

## Loop
Run `S next`, then act on the answer and repeat:

| `next` prints | Do |
|---|---|
| a stage id | its section below (if `S next --all` lists both `architecture` and `ux`, start both, spawn both agents in one message, then complete each) |
| `blocked:awaiting_human` / `blocked:escalated` | **Checkpoints** |
| `complete` | **Finish** |
| `blocked:done` / `blocked:cancelled` | report and stop |
| `blocked:dependencies` | blocking error: `S show`, report, stop |

Fix inputs (used on any implementation attempt > 1): the newest `D/04-qa-r*.md`
and `D/05-review-r*.md`, plus a CI diagnosis if one is pending.

## Stages

**analysis**: `art=$(S start analysis)`. Spawn `product-analyst` (mode `analysis`):
issue number, title, body (from GitHub or as the PO pasted it), `art`, and on a
re-run the PO's answers or the challenge, verbatim. Then `S complete analysis`
(prints `done` or `awaiting_human:H1`).

**architecture**: `art=$(S start architecture)`. Spawn `software-architect`:
`D/01-requirements.md`, `art`, PO guidance/challenge on re-run. Then
`S complete architecture` (may print `awaiting_human:H2`). If the handoff names a
`NEW_DEPENDENCY`: `S flag --checkpoint H4 --reason "<dependency>"`.

**ux** (only when the stack has a UI; otherwise it is `skipped`): `art=$(S start ux)`.
Spawn `ux-designer`: `D/01-requirements.md`, `art`. Then `S complete ux`.

**implementation**:
1. `S budget consume developer_invocations --reason "<initial | qa rK | review rK | ci>"`
2. `art=$(S start implementation)`
3. Spawn `developer`: `D`, `art`, upstream paths (`01-requirements.md`,
   `02-architecture.md`, `02-ux.md` unless `S get .stages.ux.status` is `skipped`),
   and the fix inputs on attempt > 1.
4. Handoff `RESULT: blocked` or a gate line with `"passed":false`:
   `S fail implementation --reason "gate red after <n> runs"`, back to the loop.
   Otherwise `S complete implementation`.

**qa**: `art=$(S start qa)` (round k = the number in the file name). Spawn
`qa-engineer`: `D/01-requirements.md`, round k, `art`, diff range `main...HEAD`.
Do **not** pass the developer's notes or summary (independence). Then `S complete qa`.
If front matter `verdict: fail`:
`S budget consume qa_rounds --reason "qa rk failed"`, then
`S invalidate implementation --reason "QA rk: <b> blocker, <m> major"`, back to the loop.

**review**: `art=$(S start review)`. Spawn `code-reviewer`: `D/01-requirements.md`,
`D/02-architecture.md`, the QA report (`S get .stages.qa.artifact`, in `D`), the
previous review report when k > 1, round k, `art`, diff range `main...HEAD`.
Then `S complete review` (may print `awaiting_human:H2`). For each flag in the
handoff `FLAGS`: `S flag --checkpoint <H3|H4> --reason "<why>"`.
If `verdict: changes_requested`: `S budget consume review_rounds --reason "review rk"`,
then `S invalidate implementation --reason "review rk: <b> blocker, <m> major"`, back to the loop.
Minor findings do not loop; list them in the PR body.

**pr**:
1. Flags from the diff (`git diff --name-only main...HEAD`, ignore `docs/delivery/`):
   a path under `.claude/ factory/ .github/ scripts/` or `CLAUDE.md` ⇒
   `S flag --checkpoint H3 --reason "protected paths: <dirs>"`; a file in the stack's
   `dependency_manifests` ⇒ `S flag --checkpoint H4 ...` (skip flags already in `S show`).
2. `S start pr`, then `factory/bin/push <branch>`. On failure (77 = scoped token
   unavailable; a rejection of `.github/workflows/` changes means the human must push):
   `S fail pr --reason "<cause>"`, `S await --checkpoint ESC --reason "<cause>"`, report, stop.
3. Write the body to `.factory/pr-<N>.md` following `.github/pull_request_template.md`:
   3-line summary from the requirements, `Closes #<N>`, the flags ticked, the final
   gate line, open minor findings, and `factory/bin/metrics -i <N> --format markdown`.
   End it with the Claude Code attribution line.
4. If `factory/bin/gh pr view <branch> --json number,url` finds no PR:
   `factory/bin/gh pr create --base main --head <branch> --title "<title> (#<N>)" --body-file .factory/pr-<N>.md`;
   otherwise `factory/bin/gh pr edit <pr> --body-file .factory/pr-<N>.md`.
   Add labels for flags: `factory/bin/gh pr edit <pr> --add-label factory:security-review` (H3),
   `factory:new-dependency` (H4).
5. `S complete pr`.

**ci**:
1. `S start ci`, then `factory/bin/gh pr checks <pr> --watch --interval 30`
   (Bash timeout 600000; at most 3 calls). Still pending after that:
   `S fail ci --reason "ci still pending"`, report, stop (resume later).
2. `factory/bin/gh run list --branch <branch> --limit 1 --json databaseId,conclusion,headSha`, then
   `factory/bin/event -i <N> ci_result conclusion=<conclusion> run_id=<id>`.
3. Success: `S complete ci`. Failure: spawn `devops-engineer` (issue, branch, PR, run id) and act on `CLASS`:
   - `flaky`: `S budget consume ci_flaky_reruns --reason "<run id>"`,
     `factory/bin/gh run rerun <id> --failed`, back to step 1's watch (stage stays running).
   - `code`: `S budget consume ci_fixes --reason "<one line>"`, `S fail ci --reason "code defect"`,
     `S invalidate implementation --reason "CI: <one line>"`; pass `DIAGNOSIS` to the developer as a fix input.
   - `infra`: `S budget consume ci_fixes --reason "infra"`, commit the `CHANGED` paths
     (`git add <paths>`, `git commit -m "ci: <summary> (#<N>)"`; the guard asks the human, H3),
     `S flag --checkpoint H3 --reason "CI infrastructure fix"`, `factory/bin/push <branch>`
     (on failure: ESC as in **pr**), `S fail ci --reason "infra fix pushed"`, back to the loop.

## Checkpoints
Read `S get .awaiting` (and `S budget show` for ESC). Never answer business
questions or approve on the PO's behalf; resolve only on the human's answer in
this conversation (or passed as the skill's arguments).
1. If GitHub is reachable: `factory/bin/gh issue comment <N> --body "<checkpoint, reason, questions>"`
   and `factory/bin/gh issue edit <N> --add-label factory:needs-po`. For H1, the questions are
   the "Business questions for the PO" section of `D/01-requirements.md`.
2. Ask the human (AskUserQuestion, or plain text for open answers). If no answer now: stop.
3. Apply the answer, then remove `factory:needs-po` and continue the loop:
   - **H1** answered: `S resolve --resolution answered --note "<short>"`,
     `S invalidate analysis --reason "PO answered H1"`; re-run analysis with the answers verbatim.
   - **H2** from architecture: approve ⇒ `S resolve --resolution approved`; changes ⇒
     `resolve --resolution answered` + `S invalidate architecture --reason "PO guidance"` and pass the guidance.
   - **H2** from review (impact disagreement): approve ⇒ `resolve approved`, then apply the
     review verdict as in **review**; redesign ⇒ `resolve answered` + `S invalidate architecture ...`.
   - **ESC** from a budget: only on the PO's explicit instruction, `S budget grant <budget> <n> --reason "PO: <why>"`,
     then redo the step that escalated (consume again). From a blocking error:
     `S resolve --resolution approved --note "<what the human fixed>"`.
   - Rejected / cancelled by the PO: `S resolve --resolution rejected`.

## Challenges
A handoff `CHALLENGE: <upstream>: <text>` means that stage's artifact cannot be used
as is. `S budget consume challenge_bounces --reason "<stage> -> <upstream>"`,
`S fail <stage> --reason "challenge to <upstream>"`,
`S invalidate <upstream> --reason "challenge from <stage>"`, back to the loop;
the upstream agent gets the challenge text verbatim.

## Finish (`next` prints `complete`)
1. `S set-status pr_open --reason "CI green; awaiting H5 merge"`, then
   `factory/bin/push <branch>` so the PR carries the final delivery record.
2. `factory/bin/gh issue comment <N> --body "PR <url> ready for review and merge (H5)."`
3. Report: PR URL, flags (H3/H4), `factory/bin/metrics -i <N> --format text`, and
   that merging is the human's. Do not merge.
