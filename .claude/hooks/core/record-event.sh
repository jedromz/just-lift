#!/usr/bin/env bash
# Observability hook (PostToolUse on Agent/Task, PermissionRequest).
# Records ONLY metadata: agent type, wall-clock duration, tool-call count, or the
# tool name that needed a human permission decision. Never prompt text, tool
# input, subagent output or token counts (Agent `totalTokens` covers only the
# final request, so it is deliberately not recorded as usage).
# Never blocks: always exits 0.
trap 'exit 0' EXIT
set -uo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/_lib.sh" || exit 0
hook_input_valid || exit 0

cur="$HOOK_ROOT/.factory/current"
[ -f "$cur" ] || exit 0
dir="$HOOK_ROOT/$(cat "$cur")"
[ -f "$dir/state.json" ] || exit 0
EVENT="$HOOK_ROOT_GUESS/factory/bin/event"

case "$(hook_field '.hook_event_name')" in
  PostToolUse)
    case "$(hook_field '.tool_name')" in Agent|Task) ;; *) exit 0 ;; esac
    [ "$(hook_field '.tool_response.status')" = "completed" ] || exit 0
    args=("agent_type=$(hook_field '.tool_input.subagent_type' | tr -cd 'A-Za-z0-9_.:-')")
    d="$(hook_field '.tool_response.totalDurationMs')"; [ -n "$d" ] && args+=("duration_ms=$d")
    t="$(hook_field '.tool_response.totalToolUseCount')"; [ -n "$t" ] && args+=("tool_uses=$t")
    "$EVENT" --dir "$dir" subagent_completed "${args[@]}" 2>/dev/null
    ;;
  PermissionRequest)
    "$EVENT" --dir "$dir" permission_prompt "kind=$(hook_field '.tool_name' | tr -cd 'A-Za-z0-9_.:-')" \
      "agent_type=$(hook_field '.agent_type' | tr -cd 'A-Za-z0-9_.:-')" 2>/dev/null
    ;;
esac
exit 0
