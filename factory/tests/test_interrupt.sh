# Interrupted execution: crash injection (SIGKILL) at every checkpoint phase,
# then `reconcile` as /resume-issue would run it.

crash_complete() { # issue stage crashpoint
  local rc=0
  FACTORY_TEST_CRASH_AT="$3" S -i "$1" complete "$2" >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || fail "expected crash at $3"
}

head_status() { git show "HEAD:docs/delivery/$1/state.json" | "$JQ" -r ".stages.$2.status"; }

test_crash_after_state_write_is_finalized() {
  mk_fixture
  run_until 1 analysis
  S -i 1 start architecture >/dev/null
  write_artifact "$(delivery 1-demo)/02-architecture.md" impact=low
  crash_complete 1 architecture after_state_write
  assert_eq "running" "$(head_status 1-demo architecture)" "commit did not happen"
  [ -d "$FX/.factory/locks/1.mutex" ] || fail "crash left the mutation lock behind"
  out="$(S -i 1 reconcile)"
  assert_eq "implementation" "$out" "completed stage is not re-run"
  assert_eq "done" "$(head_status 1-demo architecture)"
  assert_contains "$(cat "$(delivery 1-demo)/events.jsonl")" '"type":"checkpoint_recovered"'
  assert_eq "" "$(git status --porcelain -- docs/delivery)"
}

test_crash_after_events_is_finalized() {
  mk_fixture
  run_until 1 analysis
  S -i 1 start architecture >/dev/null
  write_artifact "$(delivery 1-demo)/02-architecture.md" impact=low
  crash_complete 1 architecture after_events
  S -i 1 reconcile >/dev/null
  assert_eq "done" "$(head_status 1-demo architecture)"
  assert_eq "1" "$(grep -c '"type":"stage_completed","stage":"architecture"' "$(delivery 1-demo)/events.jsonl")" "no duplicate completion event"
}

test_crash_before_state_write_marks_interrupted() {
  mk_fixture
  run_until 1 analysis
  S -i 1 start architecture >/dev/null
  write_artifact "$(delivery 1-demo)/02-architecture.md" impact=low
  crash_complete 1 architecture before_state_write
  out="$(S -i 1 reconcile)"
  assert_eq "architecture" "$out"
  assert_eq "interrupted" "$(S -i 1 get .stages.architecture.status)"
  assert_eq "done" "$(S -i 1 get .stages.analysis.status)" "earlier stages untouched"
  S -i 1 start architecture >/dev/null
  assert_eq "2" "$(S -i 1 get .stages.architecture.attempt)"
}

test_crash_then_artifact_changed_rolls_back_but_keeps_budgets() {
  mk_fixture
  run_until 1 analysis
  S -i 1 budget consume developer_invocations >/dev/null
  S -i 1 start architecture >/dev/null
  write_artifact "$(delivery 1-demo)/02-architecture.md" impact=low
  crash_complete 1 architecture after_state_write
  # Uncommitted budget consumption in the working tree (crash window) ...
  tmp="$(delivery 1-demo)/state.json"
  "$JQ" '.budgets.developer_invocations.used = 2' "$tmp" > "$tmp.x" && mv "$tmp.x" "$tmp"
  # ... and the artifact is edited after the crashed checkpoint.
  echo "edited" >> "$(delivery 1-demo)/02-architecture.md"
  S -i 1 reconcile >/dev/null
  assert_eq "interrupted" "$(S -i 1 get .stages.architecture.status)" "unverifiable checkpoint rolled back"
  assert_eq "2" "$(S -i 1 get .budgets.developer_invocations.used)" "budgets never reset"
  assert_contains "$(cat "$(delivery 1-demo)/events.jsonl")" '"type":"checkpoint_rolled_back"'
}

test_running_stage_of_dead_session_is_interrupted_on_resume() {
  mk_fixture
  run_until 1 analysis
  S -i 1 start architecture >/dev/null
  tick 8000
  OWNER=o2 S -i 1 claim --steal >/dev/null
  assert_eq "architecture" "$(OWNER=o2 S -i 1 reconcile)"
  assert_eq "interrupted" "$(S -i 1 get .stages.architecture.status)"
  assert_contains "$(cat "$(delivery 1-demo)/events.jsonl")" '"type":"stage_interrupted"'
}

test_reconcile_is_idempotent() {
  mk_fixture
  run_until 1 review
  before="$(git rev-parse HEAD)"
  assert_eq "pr" "$(S -i 1 reconcile)"
  assert_eq "pr" "$(S -i 1 reconcile)"
  assert_eq "$before" "$(git rev-parse HEAD)" "no-op reconcile makes no commits"
}

test_leftover_tmp_file_is_harmless() {
  mk_fixture
  S init 1 demo >/dev/null
  echo '{"partial' > "$(delivery 1-demo)/state.json.tmp.99999"
  S -i 1 start analysis >/dev/null
  assert_eq "running" "$(S -i 1 get .stages.analysis.status)"
  assert_eq "" "$(git status --porcelain -- docs/delivery)" "tmp files are gitignored"
}
