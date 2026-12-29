# Known issues and technical debt

## TD-1: concurrent state mutations are not proven safe

Status: **open**, accepted by the Product Owner on 2026-12-29 to unblock Phase 2.

### What is known
- `factory/bin/state` serialises writers with a `mkdir` mutation lock
  (`.factory/locks/<issue>.mutex`) and checkpoints each transition with a git commit.
- A real race in stale-lock reclaiming was found on Linux CI (run 52302254192) and
  fixed in `52bd927`: reclaimers are serialised by a guard dir and only remove a lock
  that still names the stale holder; release only removes a lock it still owns.
- The concurrency test `test_concurrent_mutations_are_serialized` (3 parallel
  `budget consume` calls, then lost-update and clean-tree checks) was **removed** with
  the PO's approval instead of being made reliable. Its root cause on Linux was not
  confirmed after the fix, because Linux could not be verified locally.

### What is not guaranteed
- That parallel `state` invocations on one issue never lose an update or leave
  an uncommitted checkpoint, especially on Linux.
- The remaining concurrency tests (`test_many_concurrent_mutations_lose_no_update`,
  `test_concurrent_event_appends_do_not_interleave`) exercise similar paths and could
  show the same flakiness in CI. Treat a failure there as TD-1, not as a new bug.
- Smaller residual windows: a lock with no pid written is reclaimed after the full
  retry wait (~5 s), and pid reuse can make a dead holder look alive (fails safe, as a timeout).

### Mitigation in force: single active writer
Until TD-1 is closed, **factory state is mutated by one process at a time**:
- Only the issue's orchestrator (the session holding the claim) runs mutating
  `factory/bin/state` / `factory/bin/event` commands.
- It runs them sequentially: never backgrounded (`&`), never in parallel tool
  calls, never from subagents or parallel workers.
- Subagents report results to the orchestrator, which records them.

This is a procedural rule (CLAUDE.md hard rule 11), **not** a technical control.
The session claim already stops a second orchestrator; nothing stops one
orchestrator from running commands in parallel. Phase 2 adds an advisory guard:
`guard-bash.sh` denies mutating `state`/`event` commands from subagents, and the
pipeline procedure runs one state command per Bash call. Hooks themselves
(`record-event.sh`, `subagent-gate.sh`) still append events while the orchestrator
waits for an agent; appends are single-line `O_APPEND` writes.

### Closing criteria
Restore a concurrent-mutation test that passes repeatedly on both macOS and
the Linux CI runner, find the Linux root cause, then lift the single-writer rule.
