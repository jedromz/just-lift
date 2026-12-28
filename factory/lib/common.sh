# shellcheck shell=bash
# Shared helpers for the factory core. Sourced, never executed.
# Constraints: bash 3.2 compatible (macOS default), no associative arrays,
# portable between BSD (macOS) and GNU (Linux CI) userlands.

set -u

# --- locations ---------------------------------------------------------------

FX_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
FACTORY_DIR="${FACTORY_DIR:-$(cd "$FX_LIB_DIR/.." && pwd -P)}"
FX_POLICY="${FACTORY_POLICY:-$FACTORY_DIR/policy.json}"
FX_STACK="${FACTORY_STACK:-$FACTORY_DIR/stack.json}"
FX_PATTERNS="$FX_LIB_DIR/secret-patterns.txt"

# Exit codes (documented in factory/README.md)
FX_E_USAGE=64
FX_E_INVALID=65      # invalid transition / validation failure
FX_E_BUDGET=3        # retry budget exhausted -> escalated
FX_E_LOCKED=75       # lock held by someone else
FX_E_SECRET=66       # secret / transcript detected

fx_die() { # msg [code]
  printf 'factory: %s\n' "$1" >&2
  exit "${2:-1}"
}

# --- jq ----------------------------------------------------------------------
# Prefer the system jq on macOS (Anaconda's jq 1.6 shadows it on PATH here).
if [ -n "${FACTORY_JQ:-}" ]; then
  JQ="$FACTORY_JQ"
elif [ -x /usr/bin/jq ]; then
  JQ=/usr/bin/jq
else
  JQ="$(command -v jq 2>/dev/null || true)"
fi
[ -n "$JQ" ] || fx_die "jq not found (set FACTORY_JQ)" 69

# --- time --------------------------------------------------------------------
# FACTORY_NOW (epoch seconds) overrides the clock for deterministic tests.
fx_now_epoch() { if [ -n "${FACTORY_NOW:-}" ]; then echo "$FACTORY_NOW"; else date -u +%s; fi; }
fx_now_iso() { "$JQ" -nr --argjson e "$(fx_now_epoch)" '$e | todate'; }

# --- repo --------------------------------------------------------------------
fx_repo_root() {
  if [ -n "${FACTORY_REPO_ROOT:-}" ]; then echo "$FACTORY_REPO_ROOT"; return; fi
  git rev-parse --show-toplevel 2>/dev/null || fx_die "not inside a git repository" "$FX_E_USAGE"
}

fx_policy() { "$JQ" -r "$1" "$FX_POLICY"; }
fx_stack() { "$JQ" -r "$1" "$FX_STACK"; }

fx_delivery_root() { echo "$(fx_repo_root)/$(fx_policy '.delivery_root')"; }

# Resolve the delivery dir for an issue number; prints absolute path or nothing.
fx_find_delivery_dir() { # issue
  local root d
  root="$(fx_delivery_root)"
  for d in "$root/$1"-*; do
    [ -d "$d" ] && { echo "$d"; return 0; }
  done
  return 1
}

# Resolution order: explicit issue -> FACTORY_DELIVERY_DIR -> .factory/current
fx_resolve_dir() { # [issue]
  local d=""
  if [ -n "${1:-}" ]; then
    d="$(fx_find_delivery_dir "$1")" || fx_die "no delivery dir for issue #$1" "$FX_E_USAGE"
  elif [ -n "${FACTORY_DELIVERY_DIR:-}" ]; then
    d="$FACTORY_DELIVERY_DIR"
  elif [ -f "$(fx_repo_root)/.factory/current" ]; then
    d="$(fx_repo_root)/$(cat "$(fx_repo_root)/.factory/current")"
  fi
  [ -n "$d" ] && [ -d "$d" ] || fx_die "cannot resolve delivery dir (pass -i <issue>)" "$FX_E_USAGE"
  echo "$d"
}

# --- hashing -----------------------------------------------------------------
fx_sha256_file() { shasum -a 256 "$1" | cut -d' ' -f1; }
fx_sha256_stdin() { shasum -a 256 | cut -d' ' -f1; }

# --- atomic write ------------------------------------------------------------
# Writes stdin to target via temp file in the same dir + rename (atomic on POSIX
# filesystems). Optional JSON validation. Process-crash safe; not fsync'd.
fx_atomic_write() { # target [--json]
  local target="$1" tmp
  tmp="$target.tmp.$$"
  cat > "$tmp" || { rm -f "$tmp"; fx_die "write failed: $target"; }
  if [ "${2:-}" = "--json" ]; then
    "$JQ" -e . "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; fx_die "refusing to write invalid JSON to $target" "$FX_E_INVALID"; }
  fi
  mv -f "$tmp" "$target"
}

# --- short-lived mutation lock ------------------------------------------------
# mkdir is atomic. The lock dir records the holder pid; a lock whose pid is dead
# is stale (holder crashed) and is reclaimed.
fx_lock_acquire() { # lockdir
  local lock="$1" i=0 holder
  while ! mkdir "$lock" 2>/dev/null; do
    holder="$(cat "$lock/pid" 2>/dev/null || true)"
    if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
      rm -rf "$lock"
      printf 'factory: reclaimed stale lock from dead pid %s\n' "$holder" >&2
      continue
    fi
    if [ -z "$holder" ] && [ -d "$lock" ]; then
      # pid file not yet written, or holder crashed between mkdir and write.
      # Give it a moment; after the wait treat it as stale.
      :
    fi
    i=$((i + 1))
    if [ "$i" -ge "${FACTORY_LOCK_RETRIES:-50}" ]; then
      if [ -z "$holder" ]; then rm -rf "$lock"; continue; fi
      fx_die "lock busy: $lock (pid $holder)" "$FX_E_LOCKED"
    fi
    sleep 0.1
  done
  echo "$$" > "$lock/pid"
  FX_HELD_LOCK="$lock"
  trap 'fx_lock_release' EXIT
}

fx_lock_release() {
  if [ -n "${FX_HELD_LOCK:-}" ]; then rm -rf "$FX_HELD_LOCK"; FX_HELD_LOCK=""; fi
}

# --- redaction ----------------------------------------------------------------
# Replaces anything matching factory/lib/secret-patterns.txt with [REDACTED].
fx_redact() {
  local args=() p
  while IFS= read -r p || [ -n "$p" ]; do
    case "$p" in ''|'#'*) continue ;; esac
    args+=(-e "s/$p/[REDACTED]/g")
  done < "$FX_PATTERNS"
  sed -E "${args[@]}"
}

# Returns 0 if stdin contains a secret or transcript marker.
fx_contains_secret() {
  grep -Eqf <(grep -Ev '^(#|$)' "$FX_PATTERNS")
}

# --- test crash injection ----------------------------------------------------
# FACTORY_TEST_CRASH_AT=<point> kills the process at that point (SIGKILL: no
# traps run, exactly like a real crash).
fx_crashpoint() {
  if [ "${FACTORY_TEST_CRASH_AT:-}" = "$1" ]; then kill -9 $$; fi
}
