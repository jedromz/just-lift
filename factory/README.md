# Factory core

Stack-agnostic delivery machinery for Claude Code: workflow state, checkpoints,
retry budgets, human checkpoints, observability and guard hooks. It has no app-
or language-specific knowledge; everything stack-specific comes from
`factory/stack.json` and the files that profile points to.

Status: **Phase 1** (core only). Agents and the `/deliver-issue`, `/resume-issue`,
`/factory-status`, `/new-issue` skills arrive in Phase 2. Enforcement claims are
limited to what `docs/enforcement-matrix.md` lists as verified.

## Layout

| Path | Purpose |
|---|---|
| `policy.json` | stages + dependencies, retry budgets, human checkpoints, role write paths, protected paths, GitHub allowlist |
| `stack.json` | the stack profile: gate commands, source/test paths, fingerprint paths, per-role skills |
| `bin/state` | the only writer of `docs/delivery/*/state.json` |
| `bin/event` | appends a schema-restricted event to `events.jsonl` |
| `bin/metrics` | aggregates events (text / json / markdown) |
| `bin/gh`, `bin/push` | the only GitHub access path; scoped fine-grained PAT, no fallback |
| `bin/scan-secrets` | credential + transcript-marker scanner (used at every checkpoint commit) |
| `bin/gate-docs` | fast gate of the placeholder `docs-only` stack |
| `lib/` | shared shell (bash 3.2 compatible, BSD + GNU portable) |
| `templates/` | stage artifact + ADR templates (front-matter keys are machine-read) |
| `tests/` | the core's own test suite (`factory/tests/run.sh`) |
| `docs/` | enforcement matrix, GitHub setup |

Hooks live in `.claude/hooks/core/` (generic) and `.claude/hooks/stack/` (stack pack, Phase 5).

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
