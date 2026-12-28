#!/usr/bin/env bash
# SubagentStop gate: a role listed in policy.gate_on_stop_roles may not finish
# while the stack's fast gate is red. Blocks AT MOST ONCE per stop sequence
# (honours stop_hook_active) so it can never loop; the orchestrator then counts
# the failure against the retry budget.
trap 'exit 0' EXIT   # infrastructure errors must not trap the subagent
set -uo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/_lib.sh" || exit 0
hook_input_valid || exit 0

agent="$(hook_field '.agent_type')"
[ -n "$agent" ] || exit 0
"$JQ" -e --arg a "$agent" '.gate_on_stop_roles | index($a)' "$FX_POLICY" >/dev/null 2>&1 || exit 0
[ "$(hook_field '.stop_hook_active')" = "true" ] && exit 0

gate="$("$JQ" -r '.gates.fast // empty' "$FX_STACK")"
[ -n "$gate" ] || exit 0
out="$(cd "$HOOK_ROOT" && "$HOOK_ROOT/$gate" 2>&1)"; rc=$?
summary="$(printf '%s\n' "$out" | tail -n1)"

cur="$HOOK_ROOT/.factory/current"
if [ -f "$cur" ]; then
  passed=false; [ "$rc" -eq 0 ] && passed=true
  "$HOOK_ROOT_GUESS/factory/bin/event" --dir "$HOOK_ROOT/$(cat "$cur")" gate_result \
    "gate=fast" "passed=$passed" "agent_type=$agent" 2>/dev/null
fi

if [ "$rc" -ne 0 ]; then
  "$JQ" -nc --arg r "Fast gate is failing ($summary). Fix it, or finish and report the failure explicitly in your summary." \
    '{decision: "block", reason: $r}'
fi
exit 0
