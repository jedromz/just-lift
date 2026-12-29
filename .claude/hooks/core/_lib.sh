# shellcheck shell=bash
# Shared hook helpers. Hooks run OUTSIDE the Bash sandbox with the user's
# privileges, so they must stay small, read-only (except event appends) and
# fail closed where they guard.

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
HOOK_ROOT_GUESS="$(cd "$HOOK_DIR/../../.." && pwd -P)"

HOOK_INPUT="$(cat)"

# Project root: CLAUDE_PROJECT_DIR (stable even if the session cd's away),
# else the hook's own checkout.
if [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -d "$CLAUDE_PROJECT_DIR" ]; then
  HOOK_ROOT="$(cd "$CLAUDE_PROJECT_DIR" && pwd -P)"
else
  HOOK_ROOT="$HOOK_ROOT_GUESS"
fi
export FACTORY_REPO_ROOT="$HOOK_ROOT"

# shellcheck source=../../../factory/lib/common.sh
. "$HOOK_ROOT_GUESS/factory/lib/common.sh"

hook_field() { printf '%s' "$HOOK_INPUT" | "$JQ" -r "$1 // empty" 2>/dev/null; }

hook_input_valid() { printf '%s' "$HOOK_INPUT" | "$JQ" -e 'type == "object"' >/dev/null 2>&1; }

hook_decide() { # deny|ask reason
  "$JQ" -nc --arg d "$1" --arg r "$2" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: $d, permissionDecisionReason: $r}}'
  exit 0
}

# Glob list -> one ERE alternation that finds the path inside a shell command.
globs_to_ere() { # newline-separated globs on stdin
  local out="" g
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    g="$(printf '%s' "$g" | sed -E 's/[.]/\\./g; s/\*$//; s/\*/[^[:space:]"'"'"']*/g')"
    out="${out:+$out|}$g"
  done
  printf '%s' "$out"
}

is_factory_role() { [ -n "$1" ] && [ "$("$JQ" -r --arg r "$1" '.roles | has($r)' "$FX_POLICY")" = "true" ]; }
