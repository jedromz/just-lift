# shellcheck shell=bash
# Event emission: one JSON object per line, append-only, schema-restricted.
# Only whitelisted types and keys; values must be scalars; strings are redacted
# and truncated. This is what keeps transcripts/credentials out of events.jsonl.

FX_EVENT_TYPES=" issue_started stage_started stage_completed stage_failed stage_skipped
 stage_interrupted stage_invalidated budget_consumed budget_exhausted budget_granted
 human_intervention_requested human_intervention_resolved permission_prompt
 subagent_completed gate_result ci_result findings checkpoint_recovered
 checkpoint_rolled_back status_changed usage session_claimed session_released
 session_lock_stolen "

FX_EVENT_KEYS=" stage status reason budget used max checkpoint resolution agent_type
 duration_ms tool_uses gate passed tests_passed tests_failed warnings source blocker
 major minor verdict commit from to kind conclusion run_id attempt input_tokens
 output_tokens cost_usd owner count "

# Normalise whitespace so membership tests can use " name " matching.
# shellcheck disable=SC2086
FX_EVENT_TYPES=" $(echo $FX_EVENT_TYPES) "
# shellcheck disable=SC2086
FX_EVENT_KEYS=" $(echo $FX_EVENT_KEYS) "

FX_EVENT_MAX_STR=200

# fx_emit_event <delivery_dir> <type> [key=value ...]
fx_emit_event() {
  local dir="$1" type="$2" issue k v obj
  shift 2
  case "$FX_EVENT_TYPES" in *" $type "*) ;; *) fx_die "unknown event type: $type" "$FX_E_INVALID" ;; esac
  issue="$(basename "$dir" | sed -E 's/^([0-9]+)-.*/\1/')"
  case "$issue" in ''|*[!0-9]*) fx_die "cannot derive issue number from $dir" "$FX_E_INVALID" ;; esac
  obj="$("$JQ" -nc --arg ts "$(fx_now_iso)" --argjson issue "$issue" --arg type "$type" \
        '{ts:$ts, issue:$issue, type:$type}')"
  for kv in "$@"; do
    k="${kv%%=*}"; v="${kv#*=}"
    [ "$k" != "$kv" ] || fx_die "event field must be key=value: $kv" "$FX_E_USAGE"
    case "$FX_EVENT_KEYS" in *" $k "*) ;; *) fx_die "event key not allowed: $k" "$FX_E_INVALID" ;; esac
    if [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]]; then
      obj="$("$JQ" -c --arg k "$k" --argjson v "$v" '. + {($k): $v}' <<<"$obj")"
    elif [ "$v" = "true" ] || [ "$v" = "false" ]; then
      obj="$("$JQ" -c --arg k "$k" --argjson v "$v" '. + {($k): $v}' <<<"$obj")"
    elif [ "$v" = "null" ]; then
      obj="$("$JQ" -c --arg k "$k" '. + {($k): null}' <<<"$obj")"
    else
      v="$(printf '%s' "$v" | tr '\n\r\t' '   ' | fx_redact)"
      obj="$("$JQ" -c --arg k "$k" --arg v "$v" --argjson n "$FX_EVENT_MAX_STR" \
             '. + {($k): ($v | if length > $n then .[0:$n] + "…" else . end)}' <<<"$obj")"
    fi
  done
  # Single write of one line (< PIPE_BUF) with O_APPEND: concurrent appenders
  # do not interleave within a line.
  printf '%s\n' "$obj" >> "$dir/events.jsonl"
}
