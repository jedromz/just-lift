#!/usr/bin/env bash
# PreToolUse guard for Edit|Write|MultiEdit|NotebookEdit.
#   state/event files, .git, secret files -> deny (everyone; use factory/bin/state)
#   factory role subagent                 -> deny unless path matches the role's write globs
#   other subagent                        -> deny on protected paths
#   main session (orchestrator / human)   -> ask on protected paths (H3)
# Fails closed: any internal error exits 2 (blocks the tool call).
trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "guard-paths: internal error ($rc); blocking" >&2; exit 2; fi' EXIT
set -uo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/_lib.sh"

hook_input_valid || { echo "guard-paths: unreadable hook input" >&2; exit 2; }

path="$(hook_field '.tool_input.file_path // .tool_input.notebook_path // .tool_input.path')"
agent="$(hook_field '.agent_type')"
cwd="$(hook_field '.cwd')"
[ -n "$path" ] || exit 0

case "$path" in /*) abs="$path" ;; *) abs="${cwd:-$HOOK_ROOT}/$path" ;; esac
case "/$abs/" in */../*|*/./*) hook_decide deny "path contains relative components: $path" ;; esac

# Resolve symlinked directories so a link cannot smuggle writes into protected areas.
parent="$(dirname "$abs")"
while [ ! -d "$parent" ] && [ "$parent" != "/" ]; do parent="$(dirname "$parent")"; done
resolved_parent="$(cd "$parent" && pwd -P)"
resolved="$resolved_parent${abs#"$parent"}"

rel_of() { case "$1" in "$HOOK_ROOT"/*) printf '%s' "${1#"$HOOK_ROOT"/}" ;; *) printf '' ;; esac; }
rel="$(rel_of "$abs")"; rrel="$(rel_of "$resolved")"
# Unresolved absolute paths may use a symlinked prefix of the root (/tmp vs /private/tmp).
[ -n "$rel" ] || rel="$rrel"

matches_any() { # path globs...
  local p="$1" g; shift
  [ -n "$p" ] || return 1
  for g in "$@"; do
    # shellcheck disable=SC2254  # intentional glob match ('*' also matches '/')
    case "$p" in $g) return 0 ;; esac
  done
  return 1
}

globs() { "$JQ" -r "$1 // [] | .[]" "$FX_POLICY"; }
read_list() { local IFS=$'\n'; set -f; LIST=($1); set +f; }

read_list "$(globs .state_files)"; STATE=(${LIST[@]+"${LIST[@]}"})
read_list "$(globs .never_write_paths)"; NEVER=(${LIST[@]+"${LIST[@]}"})
read_list "$(globs .protected_paths)"; PROT=(${LIST[@]+"${LIST[@]}"})

for p in "$rel" "$rrel"; do
  matches_any "$p" "${STATE[@]}" && hook_decide deny "$p is written only by factory/bin/state and factory/bin/event"
  matches_any "$p" "${NEVER[@]}" && hook_decide deny "$p is never writable by the factory"
done
base="$(basename "$abs")"
matches_any "$base" "${NEVER[@]}" && hook_decide deny "$base is never writable by the factory"

if [ -z "$agent" ]; then
  for p in "$rel" "$rrel"; do
    matches_any "$p" "${PROT[@]}" && hook_decide ask "security-sensitive path ($p): human approval required (H3)"
  done
  exit 0
fi

if is_factory_role "$agent"; then
  [ -n "$rel" ] || hook_decide deny "role $agent may not write outside the repository: $path"
  ROLE_GLOBS=()
  while IFS= read -r g; do
    case "$g" in
      @delivery/*) ROLE_GLOBS+=("$("$JQ" -r .delivery_root "$FX_POLICY")/*/${g#@delivery/}") ;;
      @*) while IFS= read -r s; do [ -n "$s" ] && ROLE_GLOBS+=("$s"); done < <("$JQ" -r ".${g#@} // [] | .[]" "$FX_STACK") ;;
      *) ROLE_GLOBS+=("$g") ;;
    esac
  done < <("$JQ" -r --arg r "$agent" '.roles[$r].write // [] | .[]' "$FX_POLICY")
  if [ "${#ROLE_GLOBS[@]}" -gt 0 ] && matches_any "$rel" "${ROLE_GLOBS[@]}" && { [ -z "$rrel" ] || matches_any "$rrel" "${ROLE_GLOBS[@]}"; }; then
    exit 0
  fi
  hook_decide deny "role $agent may not write $rel (allowed: ${ROLE_GLOBS[*]:-none})"
fi

# Non-factory subagent (e.g. Explore, general-purpose)
for p in "$rel" "$rrel"; do
  matches_any "$p" "${PROT[@]}" && hook_decide deny "subagent $agent may not write protected path $p"
done
exit 0
