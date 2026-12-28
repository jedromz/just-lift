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
