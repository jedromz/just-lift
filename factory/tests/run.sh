#!/usr/bin/env bash
# Factory core test runner. Usage: factory/tests/run.sh [test_file_glob_filter]
# Each test_* function runs in its own subshell with its own disposable fixture.
set -u
cd "$(dirname "$0")" || exit 1
TESTS_DIR="$(pwd -P)"
filter="${1:-}"
pass=0 failn=0 failed_names=""

if [ -x /usr/bin/jq ]; then export JQ=/usr/bin/jq; else JQ="$(command -v jq)"; export JQ; fi

for file in "$TESTS_DIR"/test_*.sh; do
  case "$file" in *"$filter"*) ;; *) continue ;; esac
  names="$(bash -c ". '$TESTS_DIR/lib.sh'; . '$file'; compgen -A function | grep '^test_'")"
  for t in $names; do
    out="$(bash -c ". '$TESTS_DIR/lib.sh'; . '$file'; $t" 2>&1)"; rc=$?
    if [ "$rc" -eq 0 ]; then
      pass=$((pass + 1)); printf 'ok    %s :: %s\n' "$(basename "$file" .sh)" "$t"
    else
      failn=$((failn + 1)); failed_names="$failed_names $t"
      printf 'FAIL  %s :: %s (exit %s)\n' "$(basename "$file" .sh)" "$t" "$rc"
      printf '%s\n' "$out" | sed 's/^/      /' | tail -n 25
    fi
  done
done

printf '\n%s passed, %s failed\n' "$pass" "$failn"
[ "$failn" -eq 0 ]
