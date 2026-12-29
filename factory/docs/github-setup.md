# GitHub setup (human-only steps)

The factory talks to GitHub only through `factory/bin/gh` and `factory/bin/push`,
which use a **scoped fine-grained PAT** and refuse to run without it. They never
fall back to your personal `gh` login, git credential helpers or SSH keys.

Never paste a token into a Claude conversation, a file in this repo, or a
command Claude runs.

## 1. Create the public repository and bootstrap `main`

`main` has a single bootstrap commit locally. Push it yourself **before** the
ruleset exists (afterwards direct pushes to `main` are rejected):

```sh
gh repo create jedromz/just-lift --public --source . --remote origin   # or create it in the web UI
git remote set-url origin https://github.com/jedromz/just-lift.git      # factory/bin/push requires https
git push -u origin main
```

## 2. Push the Phase 1 branch yourself

The branch contains `.github/workflows/`, which the factory token deliberately
cannot push (no *Workflows* permission). So the first push is yours:

```sh
git push -u origin factory/phase-1-core
gh pr create --base main --head factory/phase-1-core --fill
```

## 3. Apply the `main` ruleset (requires admin; the factory token cannot)

```sh
gh api -X POST repos/jedromz/just-lift/rulesets --input .github/rulesets/main.json
```

To update the existing ruleset after `main.json` changes (ruleset id `30786123`):

```sh
gh api -X PUT repos/jedromz/just-lift/rulesets/30786123 --input .github/rulesets/main.json
```

It requires a PR (0 approvals, so you can merge your own PRs), the
`factory-core (ubuntu-latest)` check, squash merges only, and blocks force pushes and deletion.
Factory CI runs on Ubuntu only. macOS runners are reserved for the iOS build,
unit-test and simulator jobs (Phase 5); macOS compatibility of the factory shell
(bash 3.2, BSD userland) is checked by running `factory/tests/run.sh` locally.
Required-check names must match the workflow job names; adjust after the first
CI run if GitHub shows different names. Run `factory/bin/sync-labels` (after
step 4) to create the factory labels.

Recommended repository settings (Settings → Code security): secret scanning and
push protection on; Dependabot alerts on. Settings → Actions → General: require
approval for fork PR workflows from outside collaborators (the default).

## 4. Create the factory token

GitHub → Settings → Developer settings → Fine-grained personal access tokens → Generate:

| Field | Value |
|---|---|
| Resource owner | jedromz |
| Repository access | Only select repositories → `just-lift` |
| Expiration | ≤ 90 days |
| Contents | Read and write |
| Pull requests | Read and write |
| Issues | Read and write |
| Actions | Read-only |
| Metadata | Read-only (mandatory) |
| **Administration** | **No access** (cannot change rulesets/settings) |
| **Workflows** | **No access** (cannot push `.github/workflows/**`) |
| everything else | No access |

## 5. Store it in the macOS Keychain

Run this in **your own terminal** (not via Claude, not with `!`). With `-w` as
the last option, `security` prompts for the value, so it never appears in
shell history or in the conversation:

```sh
security add-generic-password -U -a "$USER" -s just-lift-factory-gh -w
```

The wrappers read it at call time (`security find-generic-password -s just-lift-factory-gh -w`).
Claude's Bash guard denies running that command directly.

Alternative: export `FACTORY_GH_TOKEN` in the shell that launches Claude Code
(e.g. via a password manager CLI). The wrappers accept only `github_pat_…`
tokens and reject classic (`ghp_`) and OAuth (`gho_`) tokens.

Rotation: generate a new token, re-run the `security add-generic-password -U …`
command, revoke the old token.

## 6. Verify (Phase 3 records the results in the enforcement matrix)

```sh
factory/bin/gh repo view --json name           # works with the scoped token
factory/bin/gh api repos/jedromz/just-lift/rulesets   # GET is allowed; listing may need admin → expected 403/404
```
