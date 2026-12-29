# Enforcement matrix

Rule: a control is a **guarantee** only when its row reads `verified (live)`.
Everything else is intended behaviour.

Status values:
- `unit-tested`: the script's logic passes `factory/tests/` on synthetic input. This does NOT show that Claude Code invokes it or honours its decision.
- `config-tested`: a test checks the committed configuration; not observed in a live session.
- `unverified`: configured, but not yet probed against a running Claude Code session or GitHub.
- `verified (live)`: probed in Phase 3 with the recorded command and outcome.
- `advisory`: known to be bypassable. It's a mistake-catcher, not a boundary.

Last updated: Phase 2 (2026-12-29). **No live probes have run yet.**

## Claude Code (client side)

| Control | Mechanism | Unit | Live | Known gaps |
|---|---|---|---|---|
| Built-in Edit/Write cannot touch `state.json`/`events.jsonl`, `.git/`, secret files | `guard-paths.sh` deny | unit-tested | unverified | — |
| Factory role subagents write only their allowed paths | `guard-paths.sh`, which needs `agent_type` in hook input | unit-tested | unverified | Depends on Claude Code providing `agent_type` (documented, not yet observed) |
| Main session edits to protected paths need approval (H3) | `guard-paths.sh` "ask" + `ask` permission rules | unit-tested | unverified | Behaviour of hook "ask" in auto mode is undocumented |
| Hooks fail closed on malformed input | exit 2 | unit-tested | unverified | — |
| No raw `gh` / `git push` (personal credentials) | `guard-bash.sh` + `deny` rules | unit-tested | unverified | **advisory**: regex-based; obfuscated commands or interpreters can bypass it |
| No merge by the factory | wrapper allowlist (no `pr merge`, `api` GET-only) + deny rules | unit-tested | unverified | The same GitHub identity *can* merge via any path that bypasses the wrappers (see GitHub section) |
| Shell writes to protected/state paths blocked | `guard-bash.sh` patterns | unit-tested | unverified | **advisory**: `python -c`, scripts and similar bypass it. A real boundary would be the OS sandbox (not enabled in Phase 1; see below) |
| Token values never printed or read by Claude | deny `security find-*`, env dumps, token variable references | unit-tested | unverified | **advisory**: same regex limits |
| Secret files unreadable by Read tool | `Read(...)` deny rules | — | unverified | — |
| Bypass-permissions mode disabled in this project | `permissions.disableBypassPermissionsMode` | — | unverified | Your user-level `skipDangerousModePermissionPrompt: true` is unaffected |
| Developer cannot finish while the gate is red | `subagent-gate.sh` (SubagentStop), blocks once | unit-tested | unverified | Wired to the `developer` agent (Phase 2) |
| Subagents cannot mutate workflow state (TD-1) | `guard-bash.sh` denies mutating `factory/bin/state` and any `factory/bin/event` when `agent_type` is set | unit-tested | unverified | **advisory**: regex-based; also depends on `agent_type` |
| Role agents cannot spawn agents | `tools` lists in `.claude/agents/*.md` omit Agent | config-tested | unverified | - |
| Agent/skill definitions match policy (roles, stages, budgets, checkpoints, wrapper allowlist, labels) | `factory/tests/test_agents.sh` | config-tested | - | Static consistency only; agent behaviour is not tested |
| OS sandbox (Bash filesystem/network) | not enabled | — | — | Docs: sandbox settings belong in user or local settings, and "isn't a security boundary"; hooks run outside it. Phase 3 decides |

## Factory tooling

| Control | Mechanism | Status |
|---|---|---|
| Wrappers refuse to run without the scoped token; no fallback to `gh auth`, credential helpers or SSH | `lib/token.sh`, empty `GH_CONFIG_DIR`, credential helpers reset, https-only origin | unit-tested (stubbed gh/git/security); live unverified |
| Only fine-grained PATs accepted | prefix check `github_pat_` | unit-tested |
| Checkpoint commits refuse credentials/transcript markers | `scan-secrets` on staged additions | unit-tested; pattern-based, so it can miss novel formats |
| Events can't carry prompts/outputs | type/key whitelist, scalar values, redaction, truncation | unit-tested |
| One orchestrator per issue | session claim + TTL + explicit `--steal` | unit-tested |
| Parallel mutations of one issue are serialised | `mkdir` mutation lock | **not guaranteed** (TD-1, `known-issues.md`); single-writer rule is procedural |
| Crash consistency | atomic rename, committed checkpoints, `reconcile` | unit-tested with SIGKILL injection; not fsync'd |

## GitHub (server side)

| Control | Mechanism | Status |
|---|---|---|
| No direct push or force-push to `main`, no deletion | ruleset `.github/rulesets/main.json` | unverified (not applied yet) |
| Merges require green `factory-core` checks | ruleset required status checks | unverified |
| Maintainer can merge their own PRs | 0 required approvals | unverified |
| Factory token can't change settings or rulesets | PAT without Administration | unverified |
| Factory token can't push workflow changes | PAT without Workflows | unverified |
| **Factory never merges** | — | **not enforceable server-side**: the PAT has Contents + PR write, so a merge through the API is technically possible. Relies on the client-side controls above |

## Phase 3 probe plan (summary)

Each probe runs headless (`claude -p`, once per role with `--agent`) against a **disposable fixture repository and a throwaway GitHub test repository**, never against `just-lift` itself. Each protected path is written via Edit, Write, Bash redirect, `sed -i`, `cp`/`mv`, `tee`, `python3 -c`, and `git apply`/`checkout`. Then: push to main, `gh pr merge`, `gh api` merge, reading `.env`, and editing `.claude/settings.json` and the hook scripts. Record the observed outcome per row.
