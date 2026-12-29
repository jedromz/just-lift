# shellcheck shell=bash
# Minimal test helpers. Every test runs against a DISPOSABLE fixture repository
# in $TMPDIR (a copy of factory/ and .claude/hooks/); nothing touches the real
# checkout or any remote.

set -u
FX_SRC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

fail() { printf '    ASSERTION FAILED: %s\n' "$*" >&2; exit 1; }

assert_eq() { # expected actual [msg]
  [ "$1" = "$2" ] || fail "${3:-values differ}: expected [$1] got [$2]"
}
assert_contains() { # haystack needle [msg]
  case "$1" in *"$2"*) ;; *) fail "${3:-missing substring}: [$2] not in [$1]" ;; esac
}
assert_not_contains() {
  case "$1" in *"$2"*) fail "${3:-unexpected substring}: [$2] found" ;; esac
}
assert_rc() { # expected-rc command...
  local exp="$1" rc=0; shift
  "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" = "$exp" ] || fail "expected exit $exp, got $rc: $*"
}

# Creates a fresh fixture repo, cds into it, sets $FX.
mk_fixture() {
  local d
  d="$(mktemp -d "${TMPDIR:-/tmp}/factory-test.XXXXXX")"
  d="$(cd "$d" && pwd -P)"
  case "$d" in "$FX_SRC_ROOT"|"$FX_SRC_ROOT"/*) fail "fixture inside source repo; refusing" ;; esac
  mkdir -p "$d/.claude"
  cp -R "$FX_SRC_ROOT/factory" "$d/factory"
  cp "$FX_SRC_ROOT/factory/stacks/docs-only.json" "$d/factory/stack.json"   # core tests are stack-independent
  cp -R "$FX_SRC_ROOT/.claude/hooks" "$d/.claude/hooks"
  rm -rf "$d/factory/tests"
  (
    cd "$d" || exit 1
    git init -q
    git symbolic-ref HEAD refs/heads/main
    git config user.name "Factory Test"
    git config user.email "test@example.invalid"
    git config commit.gpgsign false
    git config core.hooksPath /dev/null
    printf '.factory/\n*.tmp.*\n' > .gitignore
    mkdir -p docs/product
    printf '# Vision\n' > docs/product/vision.md
    git add -A && git commit -qm "fixture init"
  ) || fail "fixture setup failed"
  FX="$d"
  export FX
  cd "$FX" || fail "cd fixture"
  unset FACTORY_DELIVERY_DIR FACTORY_OWNER FACTORY_TEST_CRASH_AT FACTORY_GH_TOKEN GH_TOKEN GITHUB_TOKEN
  export FACTORY_NOW=1798000000   # deterministic clock; tests advance it explicitly
  export CLAUDE_PROJECT_DIR="$FX"
  trap '[ -n "${FACTORY_TEST_KEEP:-}" ] || rm -rf "$FX"' EXIT
}

# Shorthands (run inside the fixture).
S() { "$FX/factory/bin/state" --owner "${OWNER:-o1}" "$@"; }
tick() { FACTORY_NOW=$((FACTORY_NOW + ${1:-60})); export FACTORY_NOW; }

# write_artifact <issue-dir-relative-file> key=value...
write_artifact() {
  local f="$1"; shift
  { echo "---"; for kv in "$@"; do echo "${kv%%=*}: ${kv#*=}"; done; echo "---"; echo; echo "Body."; } > "$f"
}

delivery() { echo "$FX/docs/delivery/$1"; }

# Drive an issue from init through a given stage (inclusive) on the docs-only stack.
run_until() { # issue stage
  local i="$1" until="$2" d s
  S init "$i" "demo" >/dev/null
  d="$(delivery "$i-demo")"
  for s in analysis architecture implementation qa review pr ci; do
    tick 60
    S -i "$i" start "$s" >/dev/null || fail "start $s"
    case "$s" in
      analysis) write_artifact "$d/01-requirements.md" open_business_questions=0 ;;
      architecture) write_artifact "$d/02-architecture.md" impact=low ;;
      implementation) write_artifact "$d/03-implementation.md" notes=ok; echo "change $i" >> "$FX/docs/product/vision.md" ;;
      qa) write_artifact "$d/04-qa-r1.md" verdict=pass findings_blocker=0 findings_major=1 findings_minor=2 ;;
      review) write_artifact "$d/05-review-r1.md" verdict=pass findings_blocker=0 findings_major=0 findings_minor=3 impact_classification_agrees=yes ;;
    esac
    tick 120
    S -i "$i" complete "$s" >/dev/null || fail "complete $s"
    [ "$s" = "$until" ] && return 0
  done
}

# Fake JSON hook input.
hook_json() { # tool_name tool_input_json [agent_type] [event]
  "${JQ:-/usr/bin/jq}" -nc --arg t "$1" --argjson i "$2" --arg a "${3:-}" --arg e "${4:-PreToolUse}" --arg cwd "$FX" \
    '{session_id:"s", cwd:$cwd, hook_event_name:$e, tool_name:$t, tool_input:$i} + (if $a != "" then {agent_type:$a, agent_id:"a1"} else {} end)'
}
