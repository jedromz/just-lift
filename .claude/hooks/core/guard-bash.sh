#!/usr/bin/env bash
# PreToolUse guard for Bash. Pattern-based and therefore BYPASSABLE (e.g. via an
# interpreter writing files itself). It is a mistake-catcher layered on top of
# permission rules, not a security boundary; see factory/docs/enforcement-matrix.md.
#
# deny (everyone): raw gh / git push (use factory/bin/gh, factory/bin/push),
#   merges, credential reads, env dumps, token variable references, git config
#   writes, hook bypass, history destruction, curl/wget, writes to state files/.git
# protected-path writes: deny for subagents, ask for the main session (H3)
trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "guard-bash: internal error ($rc); blocking" >&2; exit 2; fi' EXIT
set -uo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/_lib.sh"

hook_input_valid || { echo "guard-bash: unreadable hook input" >&2; exit 2; }
cmd="$(hook_field '.tool_input.command')"
agent="$(hook_field '.agent_type')"
[ -n "$cmd" ] || exit 0

# Command-position boundary: start, separator, subshell, backtick, or whitespace
# (not '/', so factory/bin/gh is not mistaken for gh).
B='(^|[;&|(`[:space:]])'
# Same, but also inside quotes (catches bash -c 'gh ...').
BQ="(^|[;&|(\`[:space:]\"'])"

deny() { hook_decide deny "$1"; }
m() { printf '%s' "$cmd" | grep -Eq -- "$1"; }

m "${BQ}gh([[:space:]]|$)" && deny "raw gh uses personal credentials; use factory/bin/gh (scoped token)"
m "${BQ}git([[:space:]]+(-[cC][[:space:]]+[^[:space:]]+|--?[A-Za-z-]+(=[^[:space:]]*)?))*[[:space:]]+push([[:space:]]|$)" \
  && deny "raw git push is not allowed; use factory/bin/push <branch>"
m "${B}git([[:space:]]+[^[:space:]]+)*[[:space:]]+-c[[:space:]]*(core\.hookspath|core\.hooksPath|credential|core\.askpass|core\.askPass|core\.sshCommand)" \
  && deny "overriding git hooks/credentials via -c is not allowed"
m "${B}git[[:space:]]+config([[:space:]]|$)" && ! m "${B}git[[:space:]]+config[[:space:]]+(--get|--get-all|--list|-l|--get-regexp)([[:space:]]|$)" \
  && deny "git config writes are not allowed (credential/hook tampering risk)"
m "${B}git[[:space:]]+reset[[:space:]]+([^;&|]*[[:space:]])?--hard" && deny "git reset --hard destroys work; not allowed"
m "${B}git[[:space:]]+clean([[:space:]]|$)" && deny "git clean is not allowed"
m "${B}git[[:space:]]+(filter-branch|filter-repo|replace|update-ref)([[:space:]]|$)" && deny "history rewriting is not allowed"
m "${B}git[[:space:]]+commit[[:space:]]([^;&|]*[[:space:]])?(--no-verify|-n)([[:space:]]|$)" && deny "commit hooks may not be bypassed"
m "${B}git[[:space:]]+(branch[[:space:]]+(-D|-d|--delete)[[:space:]]+|update-ref[[:space:]]+-d[[:space:]]+)(main|master)([[:space:]]|$)" && deny "deleting main is not allowed"
m "${B}security[[:space:]]+(find-generic-password|find-internet-password|dump-keychain|export|delete-generic-password|add-generic-password)" \
  && deny "keychain access is reserved for factory/bin wrappers and the human"
m "${B}(printenv|export[[:space:]]+-p|declare[[:space:]]+-x)([[:space:]]|$)" && deny "environment dumps may expose credentials"
m "${B}(env|set)[[:space:]]*($|[;&|])" && deny "environment dumps may expose credentials"
m '\$\{?(FACTORY_GH_TOKEN|FACTORY_PUSH_TOKEN|GH_TOKEN|GITHUB_TOKEN|GH_ENTERPRISE_TOKEN)' && deny "commands may not reference token variables"
m "${B}(curl|wget)([[:space:]]|$)" && deny "direct network tools are not allowed; use factory/bin/gh"
m "${B}(sudo|su)([[:space:]]|$)" && deny "privilege escalation is not allowed"

# TD-1 single active writer: only the orchestrator (main session) mutates
# workflow state. Subagents may read it (show/get/next/dir/budget show).
if [ -n "$agent" ]; then
  m "factory/bin/event([[:space:]\"';&|)]|$)" && deny "subagent $agent may not record events; report to the orchestrator (TD-1)"
  m "factory/bin/state([[:space:]]+(-i|--owner)[[:space:]]+[^[:space:]]+)*[[:space:]]+(init|claim|release|start|complete|fail|skip|invalidate|reconcile|budget[[:space:]]+(consume|grant)|await|flag|resolve|set-status)([[:space:]\"';&|)]|$)" \
    && deny "subagent $agent may not mutate workflow state; only the orchestrator does (TD-1)"
fi

# --- path-targeted writes ------------------------------------------------------
# Drop the factory's own executables at command position, then look for write
# operations aimed at guarded paths.
stripped="$(printf '%s' "$cmd" | sed -E 's#(^|[;&|(][[:space:]]*)(\./)?factory/(bin|tests)/[A-Za-z0-9_.-]+#\1#g; s#(^|[;&|(][[:space:]]*)(\./)?\.claude/hooks/[A-Za-z0-9_./-]+#\1#g')"
mm() { printf '%s' "$stripped" | grep -Eq -- "$1"; }

STATE_ERE="$("$JQ" -r '.state_files[]' "$FX_POLICY" | globs_to_ere)"
PROT_ERE="$("$JQ" -r '.protected_paths[]' "$FX_POLICY" | globs_to_ere)"
WRITE_TOOLS='(cp|mv|rm|rmdir|touch|ln|chmod|chown|install|truncate|mkdir|unlink|rsync|patch)'

writes_to() { # ERE of guarded paths
  local G="$1" ARG
  # ARG: within the same simple command, some argument that is (or ends in) a guarded path,
  # relative or absolute, optionally quoted.
  ARG="[[:space:]]([^;&|]*[[:space:]\"'=/])?(${G})"
  mm ">{1,2}\|?[[:space:]]*[\"']?([^[:space:];&|]*/)?(${G})" && return 0
  mm "${B}tee([[:space:]]+-[A-Za-z]+)*${ARG}" && return 0
  mm "${B}(sed|perl|ruby)[[:space:]]+([^;&|]*[[:space:]])?-[A-Za-z]*i" && mm "${B}(sed|perl|ruby)${ARG}" && return 0
  mm "${B}${WRITE_TOOLS}${ARG}" && return 0
  mm "${B}dd[[:space:]][^;&|]*of=[^[:space:]]*(${G})" && return 0
  mm "${B}git[[:space:]]+(checkout|restore|apply|am|mv|rm|stash)${ARG}" && return 0
  return 1
}

writes_to "$STATE_ERE|\.git/" && deny "state/event files and .git are written only by factory/bin tooling"

if writes_to "$PROT_ERE"; then
  if [ -z "$agent" ]; then
    hook_decide ask "shell write to a security-sensitive path: human approval required (H3)"
  else
    deny "subagent $agent may not modify protected paths via the shell"
  fi
fi
exit 0
