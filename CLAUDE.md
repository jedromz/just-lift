# Just Lift

Native iOS strength-training tracker, built by a Claude Code **software factory**:
specialised agents deliver each GitHub issue through
Analysis → Architecture/UX → Implementation → QA → Review → PR → CI, and the
human (Product Owner / Tech Lead) approves only business requirements,
high-impact architecture, security-sensitive changes, new dependencies and
the final merge.

Status: factory core + agents and workflow skills; the app is being built. The
active stack profile is `ios-swift` (`factory/stack.json`, fast gate
`scripts/gate-fast.sh`); the factory core tests pin `factory/stacks/docs-only.json`.
Don't start app work outside the factory workflow.

## Workflow
- `/new-issue <need>` drafts an issue (label `factory:proposed`); the PO accepts it with `factory:ready` (H1).
- `/deliver-issue <n>` runs the pipeline; `/resume-issue <n> [answer]` continues it; `/factory-status [n]` reports.
- The main session is the orchestrator: it alone mutates state, commits, pushes and
  talks to GitHub. Role agents in `.claude/agents/` (names = `policy.json` roles) do
  the stage work and return a short handoff. Procedure: `.claude/skills/deliver-issue/pipeline.md`.

## Product constraints (for when app work starts)
- Swift, SwiftUI, SwiftData, Swift Charts; Swift Testing (XCTest only for UI/perf).
- iOS 27 only. Layouts for iPhone Duo **folded and unfolded**.
- Offline-first. No backend, no social features, no AI coach, no analytics SDKs.
- Thin Xcode app target + local Swift package `Packages/JustLiftKit` (Phase 5).

## Where things are
- `factory/README.md`: workflow model, state CLI, crash consistency, invalidation, metrics, porting.
- `factory/policy.json`: stages, retry budgets, human checkpoints, role write paths, protected paths.
- `factory/stack.json`: the only coupling to the tech stack (gates, paths, skills).
- `factory/docs/enforcement-matrix.md`: what is actually enforced. Trust only rows marked `verified (live)`.
- `factory/docs/github-setup.md`: token, ruleset and label setup (human steps).
- `docs/delivery/<issue>-<slug>/`: per-issue stage artifacts + committed state.
- `.claude/agents/`, `.claude/skills/`: role agents and workflow skills.

## Hard rules
1. **Workflow state is written only by `factory/bin/state`.** Never edit `state.json`
   or `events.jsonl` by hand or with Edit/Write. Record events with `factory/bin/event`.
2. **Before resuming any issue, run `factory/bin/state -i <n> --owner <id> reconcile`.**
   It repairs interrupted checkpoints and invalidates stale downstream stages.
   Never re-run a stage that state reports as `done`.
3. **Every automated loop consumes a budget** (`state budget consume <name>`).
   Exit code 3 means escalated: stop and hand the issue to the human. Never loop around a budget.
4. **GitHub only via `factory/bin/gh` and `factory/bin/push`.** They use the scoped
   factory token and fail closed. Never use raw `gh`, `git push`, `gh auth token`,
   keychain reads or environment dumps, and never ask for or handle token values.
5. **Never merge PRs, push to `main`, force-push, or change repo settings or rulesets.** Merging (H5) is the human's.
6. **One writer per artifact.** Each role writes only its own stage file
   (`factory/templates/` shows the required front matter). Upstream problems go
   into your own artifact as a "challenge", never as an edit to someone else's.
7. **Protected paths** (`.claude/`, `factory/`, `.github/`, `scripts/`, `CLAUDE.md`)
   are security-sensitive (H3). Change them only for factory work, and flag the
   PR with `state flag --checkpoint H3`.
8. **New external dependencies** need `state flag --checkpoint H4` and an ADR.
9. **No secrets, personal data or conversation transcripts** in any committed file,
   event or state. Checkpoint commits are scanned and refused if they contain any.
10. Don't claim a security control or external capability works unless the
    enforcement matrix or a run you just did verifies it.
11. **Single active writer** (until TD-1 in `factory/docs/known-issues.md` is closed):
    only the issue's orchestrator runs mutating `factory/bin/state` / `factory/bin/event`
    commands, one at a time. Never background them, run them in parallel, or call
    them from subagents.

## Autonomy
Decide routine technical matters yourself and record them, as assumptions in the
stage artifact or as an ADR with status `accepted-by-factory`. Stop for the human
only at H1 (business ambiguity), H2 (high impact, per the checklist in
`factory/templates/02-architecture.md`), ESC (budget exhausted) or a blocking
error. H3 and H4 are merge flags, not stops.

## Commands
```sh
factory/tests/run.sh                         # factory core tests (must stay green)
scripts/gate-fast.sh                         # fast gate of the ios-swift stack (swift test + app build)
factory/bin/gate-docs                        # docs gate (secrets, CRLF, front matter)
factory/bin/state -i <n> show | next         # issue state
factory/bin/status [<n>]                     # read-only overview (used by /factory-status)
factory/bin/metrics -i <n> --format markdown # PR metrics table
```

## Conventions
- Branches: `feat/<issue>-<slug>`, `fix/…`, `chore/…`, `docs/…`, `factory/…`.
- Commits: imperative subject. Factory checkpoints use `factory(#<issue>): …`.
- PRs: squash-merged by the human. Use `.github/pull_request_template.md`.
- Shell in `factory/` must run on bash 3.2 (macOS) and GNU/Linux (CI). CI runs the
  factory core on Ubuntu only (macOS runners are reserved for iOS jobs), so run
  `factory/tests/run.sh` locally on macOS before committing factory changes. Use `/usr/bin/jq` locally; the Anaconda `jq` 1.6 on PATH is not used.
