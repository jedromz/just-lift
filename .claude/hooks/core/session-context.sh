#!/usr/bin/env bash
# SessionStart: surface the active delivery (if any) so a fresh or resumed
# session rebuilds context from committed state instead of chat history.
trap 'exit 0' EXIT
set -uo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/_lib.sh" || exit 0

cur="$HOOK_ROOT/.factory/current"
[ -f "$cur" ] || exit 0
dir="$HOOK_ROOT/$(cat "$cur")"
[ -f "$dir/state.json" ] || exit 0
echo "Factory: active delivery in $(cat "$cur") (state is authoritative; resume with /resume-issue):"
FACTORY_DELIVERY_DIR="$dir" "$HOOK_ROOT_GUESS/factory/bin/state" show 2>/dev/null | head -n 20
exit 0
