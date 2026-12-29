# shellcheck shell=bash
# Scoped factory GitHub token resolution. NEVER falls back to the maintainer's
# own gh/git credentials: no `gh auth token`, no keyring entry of gh, no git
# credential helpers, no SSH keys.
#
# Sources, in order:
#   1. $FACTORY_GH_TOKEN (e.g. exported by the human in the shell that launches Claude)
#   2. macOS Keychain generic password, service = policy.github.keychain_service
# If neither is present the caller must fail closed.

fx_factory_token() {
  local env_name svc tok=""
  env_name="$(fx_policy '.github.token_env')"
  svc="$(fx_policy '.github.keychain_service')"
  eval "tok=\"\${$env_name:-}\""
  if [ -z "$tok" ] && command -v security >/dev/null 2>&1; then
    tok="$(security find-generic-password -s "$svc" -w 2>/dev/null || true)"
  fi
  [ -n "$tok" ] || return 1
  # Reject anything that is not a fine-grained PAT: classic PATs (ghp_) and
  # OAuth tokens (gho_, i.e. what `gh auth login` stores) are broad-scoped.
  case "$tok" in
    github_pat_*) printf '%s' "$tok" ;;
    *) printf 'factory: token is not a fine-grained PAT (github_pat_...); refusing\n' >&2; return 2 ;;
  esac
}
