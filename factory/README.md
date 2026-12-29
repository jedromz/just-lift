# Factory core

Stack-agnostic delivery machinery for Claude Code: workflow state, checkpoints,
retry budgets, human checkpoints, observability and guard hooks. It has no app-
or language-specific knowledge; everything stack-specific comes from
`factory/stack.json` and the files that profile points to.

Status: **Phase 2** (core + role agents + workflow skills). Enforcement claims are
limited to what `docs/enforcement-matrix.md` lists as verified.

## Layout

| Path | Purpose |
|---|---|
| `policy.json` | stages + dependencies, retry budgets, human checkpoints, role write paths, protected paths, GitHub allowlist |
| `stack.json` | the active stack profile (`ios-swift`): gate commands, source/test paths, fingerprint paths, per-role skills |
| `stacks/docs-only.json` | profile without app code; the core tests run against it |
| `bin/state` | the only writer of `docs/delivery/*/state.json` |
| `bin/event` | appends a schema-restricted event to `events.jsonl` |
| `bin/metrics` | aggregates events (text / json / markdown) |
| `bin/gh`, `bin/push` | the only GitHub access path; scoped fine-grained PAT, no fallback |
| `bin/scan-secrets` | credential + transcript-marker scanner (used at every checkpoint commit) |
| `bin/gate-docs` | fast gate of the placeholder `docs-only` stack |
| `bin/status` | read-only overview of all deliveries, or one in detail (`/factory-status`) |
| `lib/` | shared shell (bash 3.2 compatible, BSD + GNU portable) |
| `templates/` | stage artifact + ADR templates (front-matter keys are machine-read) |
| `tests/` | the core's own test suite (`factory/tests/run.sh`) |
| `docs/` | enforcement matrix, GitHub setup |

Hooks live in `.claude/hooks/core/` (generic) and `.claude/hooks/stack/` (stack pack, Phase 5).
Agents live in `.claude/agents/`, workflow skills in `.claude/skills/`.

## Agents and skills (Phase 2)

The main session is the **orchestrator**. It runs the skills, is the single writer
of workflow state (TD-1), commits, pushes and talks to GitHub. Each stage is
delegated to a role agent whose `name` equals its `policy.json` role, so
`guard-paths.sh` enforces the role's write paths from the hook's `agent_type`.

| Agent | Stage | Writes | Tools | Model |
|---|---|---|---|---|
| `product-analyst` | analysis; drafts for `/new-issue` | `01-requirements.md`, `docs/product/` | Read, Grep, Glob, Write, Edit | sonnet |
| `software-architect` | architecture | `02-architecture.md`, `docs/adr/`, `docs/architecture.md` | + Bash (read-only use) | opus |
| `ux-designer` | ux (only if `stack.has_ui`) | `02-ux.md`, design system | Read, Grep, Glob, Write, Edit | sonnet |
| `developer` (iOS Developer) | implementation and every fix round | stack source/test paths, `03-implementation.md` | + Bash | inherit |
| `qa-engineer` | qa | stack test paths, `04-qa-r<k>.md` | + Bash | sonnet |
| `code-reviewer` | review | `05-review-r<k>.md` only (no Edit) | Read, Grep, Glob, Bash, Write | opus |
| `devops-engineer` | ci failure diagnosis, CI/infra fixes | `scripts/`, `.github/`, build config | + Bash | sonnet |

Shared design choices:
- No agent has the Agent tool (no nesting); `maxTurns` bounds every run.
- `omitClaudeMd: true`: each agent carries only the rules it needs, which keeps
  repeated context small. The orchestrator passes **paths**, never file contents,
  and reads only front matter plus the agent's fixed handoff block (`RESULT:` ...).
- Independence: QA gets the requirements and the diff, not the developer's notes;
  the reviewer gets requirements, architecture, the QA report and the diff, matching
  `policy.stages[].inputs`. Neither can edit production code.
- Agents never run mutating `factory/bin/state` or `factory/bin/event`; `guard-bash.sh`
  denies those commands inside subagents (advisory, like the rest of that guard).

| Skill | Does | Mutates |
|---|---|---|
| `/new-issue <need>` | analyst drafts an issue; created as `factory:proposed` after confirmation | GitHub only |
| `/deliver-issue <n>` | checks `factory:ready`, branches, `state init`, runs the pipeline | yes |
| `/resume-issue <n> [answer]` | claim (human-confirmed takeover), `reconcile`, checkpoint answer, pipeline | yes |
| `/factory-status [n]` | `bin/status` summary | no |

The procedure both delivery skills follow is `.claude/skills/deliver-issue/pipeline.md`.
Loop budgets: `developer_invocations` before every developer run; `qa_rounds` /
`review_rounds` on each failing verdict (then `invalidate implementation`, which
re-opens QA and review too); `ci_flaky_reruns` / `ci_fixes` on CI failures by class;
`challenge_bounces` when an agent challenges an upstream artifact.
`impl_gate_runs` is per developer invocation: the developer stops after 5 gate runs
and the SubagentStop gate blocks once; it is not a state counter.
The session owner id is `cc-<session id>`; a new session takes over a live claim only
after the human confirms the old session has ended (`release` as the old owner).

## Workflow model

Stages (from `policy.json`): `analysis → {architecture ∥ ux} → implementation → qa → review → pr → ci`.
Stage statuses: `pending | running | done | failed | skipped | invalidated | interrupted`.
Issue statuses: `in_progress | awaiting_human | escalated | pr_open | done | cancelled`.

```
state init <issue> <slug>          # creates delivery dir, claims the issue for --owner
state -i N next                    # first ready stage | blocked:<why> | complete
state -i N start <stage>           # prints the artifact path the stage must write
state -i N complete <stage>        # validates artifact, records fingerprints, commits checkpoint
state -i N reconcile               # resume: crash recovery + downstream invalidation, prints next
state -i N budget consume <name>   # exit 3 + escalation when exhausted
state -i N await|flag|resolve …    # human checkpoints
```

Every mutating command needs `--owner <id>` (or `FACTORY_OWNER`) matching the
issue's session claim, so two orchestrators cannot drive the same issue.

Exit codes: `0` ok · `3` budget exhausted (escalated) · `64` usage · `65` invalid
transition/validation · `66` secret detected · `75` locked · `77` scoped token unavailable.

### Crash consistency

1. A short-lived mutation lock (`.factory/locks/<issue>.mutex`, `mkdir`-atomic,
   stale if its pid is dead) serialises writers. Parallel mutations are **not**
   proven safe (TD-1 in `docs/known-issues.md`): until that is closed, one process
   at a time mutates an issue's state (single active writer).
2. `state.json` is replaced atomically (temp file + rename). Events are appended
   as single lines and tolerated if truncated (metrics skip corrupt lines).
3. Each transition is committed (`factory(#N): …`) together with the delivery dir
   and the stage role's paths. **Committed state is the source of truth.**
4. `reconcile` handles a crash between write and commit: if the uncommitted
   `done` stages' artifacts still hash to the recorded value the checkpoint is
   finalised, otherwise state rolls back to `HEAD` — keeping the higher budget
   counters, so budgets are never reset. Stages left `running` become `interrupted`.

Guarantee level: process-crash consistent (SIGKILL-tested). Not fsync'd, so a
power loss could still lose the last un-synced write; the committed history is
unaffected.

### Invalidation

Each `done` stage records a fingerprint of its inputs: the current contents of
its upstream stages' artifacts and, when `inputs.code` is true, of
`stack.fingerprint_paths` (working tree, delivery dir excluded). `reconcile`
recomputes them; any mismatch marks the stage and all transitive dependents
`invalidated`. So a code change after review re-opens QA, review, PR and CI.

### Human checkpoints

`H1` (business ambiguity) and `H2` (high-impact architecture, or reviewer
disagrees with the impact classification) are triggered deterministically by
artifact front matter (`policy.stages[].await_human_when`). `H3`/`H4` are
non-blocking merge flags. `ESC` comes from exhausted budgets. `H5` (merge) is
always the human's, outside the factory.

`budget grant` and `resolve` record human decisions. The factory cannot verify
*who* ran them; the skills (Phase 2) run them only after the PO has answered.

## Observability

`bin/metrics` reports per issue: cycle time, stage durations, completed stages,
restarts, invalidations, fix iterations per budget, QA/review findings by
severity, human interventions (checkpoints, escalations, merge flags,
permission prompts, budget grants, wait time), subagent runs, gate/CI results.

Token usage / cost is reported **only** from `usage` events whose `source` is in
`policy.metrics.verified_usage_sources` (empty until Phase 3 verifies a source);
otherwise `unavailable`. The Agent tool's `totalTokens` covers only a subagent's
final request and is deliberately never recorded.

Events accept only whitelisted types/keys with scalar values; strings are
redacted (`lib/secret-patterns.txt`) and truncated to 200 chars, so prompts,
outputs and transcripts cannot be stored.

## Porting to another stack

1. Write a new `factory/stack.json` (gates, paths, fingerprint paths, skills, `has_ui`).
2. Provide gate scripts honouring the `factory-gate-v1` contract: exit 0 = pass,
   last stdout line `{"gate":…,"passed":bool,"tests":{"passed":n,"failed":m},"warnings":k}`.
3. Add stack knowledge skills and (optionally) stack hooks under `.claude/hooks/stack/`.
4. Adjust `policy.json` `protected_paths` if the stack has other sensitive files.
5. Run `factory/tests/run.sh`.

Nothing in `bin/`, `lib/`, `hooks/core/` or `templates/` should need to change.

## Running the tests

```
factory/tests/run.sh            # all
factory/tests/run.sh interrupt  # files matching a filter
```

Tests build disposable git repos under `$TMPDIR`; they never touch this
checkout, the network, the keychain or real credentials (`gh`, `git push` and
`security` are stubbed). `FACTORY_TEST_KEEP=1` keeps fixtures for debugging.
