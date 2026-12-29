# Locking: one orchestrator per issue (session claim) + serialized mutations.

test_second_orchestrator_is_refused() {
  mk_fixture
  S init 1 demo >/dev/null
  assert_rc 75 env "$FX/factory/bin/state" --owner o2 -i 1 claim
  assert_rc 75 "$FX/factory/bin/state" --owner o2 -i 1 start analysis
  S -i 1 start analysis >/dev/null   # o1 still fine
}

test_stale_claim_requires_explicit_steal() {
  mk_fixture
  S init 1 demo >/dev/null
  tick 7201
  assert_rc 75 "$FX/factory/bin/state" --owner o2 -i 1 claim
  "$FX/factory/bin/state" --owner o2 -i 1 claim --steal >/dev/null
  assert_rc 75 S -i 1 start analysis   # original owner is now locked out
  assert_contains "$(cat "$(delivery 1-demo)/events.jsonl")" '"type":"session_lock_stolen"'
}

test_heartbeat_keeps_claim_fresh() {
  mk_fixture
  S init 1 demo >/dev/null
  tick 7000; S -i 1 start analysis >/dev/null
  tick 7000
  assert_rc 75 "$FX/factory/bin/state" --owner o2 -i 1 claim   # heartbeat refreshed 7000s ago (< TTL)
}

test_release_allows_new_owner() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 release >/dev/null
  "$FX/factory/bin/state" --owner o2 -i 1 claim >/dev/null
  "$FX/factory/bin/state" --owner o2 -i 1 start analysis >/dev/null
}

test_stale_mutation_lock_from_dead_process_is_reclaimed() {
  mk_fixture
  S init 1 demo >/dev/null
  d="$(delivery 1-demo)"
  sh -c 'exit 0' & dead=$!; wait "$dead"
  mkdir -p "$FX/.factory/locks"; mkdir "$FX/.factory/locks/1.mutex"; echo "$dead" > "$FX/.factory/locks/1.mutex/pid"
  S -i 1 start analysis >/dev/null
  [ ! -d "$FX/.factory/locks/1.mutex" ] || fail "lock released after mutation"
}

test_live_mutation_lock_blocks() {
  mk_fixture
  S init 1 demo >/dev/null
  d="$(delivery 1-demo)"
  sleep 30 & live=$!
  mkdir -p "$FX/.factory/locks"; mkdir "$FX/.factory/locks/1.mutex"; echo "$live" > "$FX/.factory/locks/1.mutex/pid"
  rc=0; FACTORY_LOCK_RETRIES=3 S -i 1 start analysis >/dev/null 2>&1 || rc=$?
  kill "$live" 2>/dev/null
  assert_eq "75" "$rc"
  assert_eq "pending" "$(S -i 1 get .stages.analysis.status)"
}

test_concurrent_mutations_are_serialized() {
  mk_fixture
  S init 1 demo >/dev/null
  for n in 1 2 3; do S -i 1 budget consume developer_invocations >/dev/null 2>&1 & done
  wait
  assert_eq "3" "$(S -i 1 get .budgets.developer_invocations.used)" "no lost update"
  assert_eq "3" "$(grep -c '"type":"budget_consumed"' "$(delivery 1-demo)/events.jsonl")"
  assert_eq "" "$(git status --porcelain -- docs/delivery)"
}

test_concurrent_event_appends_do_not_interleave() {
  mk_fixture
  S init 1 demo >/dev/null
  for n in $(seq 1 25); do "$FX/factory/bin/event" -i 1 gate_result gate=fast passed=true "count=$n" & done
  wait
  f="$(delivery 1-demo)/events.jsonl"
  assert_eq "25" "$(grep -c '"type":"gate_result"' "$f")"
  "$JQ" -c . "$f" >/dev/null || fail "every line is valid JSON"
}

# Regression (CI run 52302254192, ubuntu): a waiter read holder pid A, A then
# released and exited, C took the lock, and the waiter "reclaimed" C's lock
# because A was dead -> two writers, lost update. Forces that interleaving.
test_stale_reclaim_never_removes_a_newer_lock() {
  mk_fixture
  S init 1 demo >/dev/null
  locks="$FX/.factory/locks"; gate="$FX/.factory/pause"
  mkdir -p "$locks"
  sleep 30 & a=$!
  mkdir "$locks/1.mutex"; echo "$a" > "$locks/1.mutex/pid"
  FACTORY_LOCK_RETRIES=5 FACTORY_TEST_PAUSE_AT="lock-holder-read:$gate" \
    S -i 1 budget consume developer_invocations >/dev/null 2>&1 & b=$!
  n=0; while [ ! -e "$gate.reached" ]; do n=$((n + 1)); [ "$n" -lt 200 ] || fail "waiter never paused"; sleep 0.05; done
  # A releases and exits; C takes the lock while the waiter still holds A's pid.
  rm -rf "$locks/1.mutex"; kill "$a"; wait "$a" 2>/dev/null || true
  sleep 30 & c=$!
  mkdir "$locks/1.mutex"; echo "$c" > "$locks/1.mutex/pid"
  : > "$gate"
  rc=0; wait "$b" || rc=$?
  held="$(cat "$locks/1.mutex/pid" 2>/dev/null || true)"
  kill "$c" 2>/dev/null
  assert_eq "$c" "$held" "live holder's lock must survive a stale-reclaim attempt"
  assert_eq "75" "$rc" "waiter must time out, not enter the critical section"
  assert_eq "0" "$(S -i 1 get .budgets.developer_invocations.used)"
}

test_many_concurrent_mutations_lose_no_update() {
  mk_fixture
  S init 1 demo >/dev/null
  export FACTORY_LOCK_RETRIES=600   # contention, not timeouts, is under test
  assert_eq "8" "$(S -i 1 get .budgets.developer_invocations.max)" "fixture assumes max 8 (all consumes succeed)"
  for n in 1 2 3 4 5 6 7 8; do S -i 1 budget consume developer_invocations >/dev/null 2>&1 & done
  wait
  assert_eq "8" "$(S -i 1 get .budgets.developer_invocations.used)" "no lost update under contention"
  assert_eq "8" "$(grep -c '"type":"budget_consumed"' "$(delivery 1-demo)/events.jsonl")"
  [ ! -e "$FX/.factory/locks/1.mutex" ] || fail "mutation lock left behind"
  [ ! -e "$FX/.factory/locks/1.mutex.reclaim" ] || fail "reclaim guard left behind"
}

test_leftover_reclaim_guard_is_bounded_and_explained() {
  mk_fixture
  S init 1 demo >/dev/null
  sh -c 'exit 0' & dead=$!; wait "$dead"
  locks="$FX/.factory/locks"; mkdir -p "$locks/1.mutex" "$locks/1.mutex.reclaim"
  echo "$dead" > "$locks/1.mutex/pid"
  rc=0; out="$(FACTORY_LOCK_RETRIES=3 S -i 1 start analysis 2>&1)" || rc=$?
  assert_eq "75" "$rc"
  assert_contains "$out" "reclaim guard"
  assert_eq "pending" "$(S -i 1 get .stages.analysis.status)"
}
