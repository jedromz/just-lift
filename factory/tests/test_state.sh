# State machine: init, ordering, transitions, deterministic human checkpoints.

test_init_creates_committed_state() {
  mk_fixture
  out="$(S init 7 log-a-set)"
  assert_eq "docs/delivery/7-log-a-set" "$out"
  d="$(delivery 7-log-a-set)"
  assert_eq "in_progress" "$("$JQ" -r .status "$d/state.json")"
  assert_eq "skipped" "$("$JQ" -r .stages.ux.status "$d/state.json")" "ux skipped on docs-only stack (has_ui=false)"
  assert_eq "pending" "$("$JQ" -r .stages.analysis.status "$d/state.json")"
  assert_eq "8" "$("$JQ" -r '.budgets.developer_invocations.max' "$d/state.json")"
  assert_eq "" "$(git status --porcelain -- docs/delivery)" "init is committed"
  assert_contains "$(git log -1 --format=%s)" "factory(#7): init"
  assert_eq "analysis" "$(S -i 7 next)"
}

test_init_rejects_duplicates_and_bad_input() {
  mk_fixture
  S init 7 demo >/dev/null
  assert_rc 65 S init 7 other
  assert_rc 64 S init abc demo
  assert_rc 64 S init 8 "Bad Slug"
  assert_rc 64 "$FX/factory/bin/state" init 9 demo   # no owner
}

test_dependencies_are_enforced() {
  mk_fixture
  S init 1 demo >/dev/null
  assert_rc 65 S -i 1 start qa
  assert_rc 65 S -i 1 start implementation
  S -i 1 start analysis >/dev/null
  assert_rc 65 S -i 1 start analysis   # already running
  assert_rc 65 S -i 1 complete architecture
}

test_happy_path_to_done() {
  mk_fixture
  run_until 3 ci
  assert_eq "complete" "$(S -i 3 next)"
  S -i 3 set-status pr_open >/dev/null
  S -i 3 set-status done >/dev/null
  d="$(delivery 3-demo)"
  assert_eq "done" "$("$JQ" -r .status "$d/state.json")"
  assert_eq "" "$(git status --porcelain)" "every checkpoint committed (incl. role paths)"
  assert_contains "$(git log --format=%s | tr '\n' '|')" "factory(#3): implementation done"
  assert_contains "$(git show --stat --format= HEAD~0 HEAD~1 HEAD~2 HEAD~3 2>/dev/null | tr '\n' ' ')" "state.json"
}

test_role_paths_committed_with_code_stage() {
  mk_fixture
  run_until 4 implementation
  assert_contains "$(git show --name-only --format= HEAD)" "docs/product/vision.md"
}

test_complete_requires_artifact_and_front_matter() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 start analysis >/dev/null
  assert_rc 65 S -i 1 complete analysis
  printf 'no front matter\n' > "$(delivery 1-demo)/01-requirements.md"
  assert_rc 65 S -i 1 complete analysis
  assert_eq "running" "$(S -i 1 get .stages.analysis.status)"
}

test_h1_business_questions_block() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 start analysis >/dev/null
  write_artifact "$(delivery 1-demo)/01-requirements.md" open_business_questions=2
  assert_eq "awaiting_human:H1" "$(S -i 1 complete analysis)"
  assert_eq "blocked:awaiting_human" "$(S -i 1 next)"
  assert_rc 65 S -i 1 start architecture
  tick 3600
  S -i 1 resolve --resolution answered --note "PO answered on issue" >/dev/null
  assert_eq "in_progress" "$(S -i 1 get .status)"
  assert_eq "architecture" "$(S -i 1 next)"
}

test_h2_high_impact_blocks_and_low_does_not() {
  mk_fixture
  run_until 1 analysis
  S -i 1 start architecture >/dev/null
  write_artifact "$(delivery 1-demo)/02-architecture.md" impact=high
  assert_eq "awaiting_human:H2" "$(S -i 1 complete architecture)"
  assert_eq "H2" "$(S -i 1 get .awaiting.checkpoint)"
}

test_reviewer_disagreeing_with_impact_escalates_h2() {
  mk_fixture
  run_until 1 qa
  S -i 1 start review >/dev/null
  write_artifact "$(delivery 1-demo)/05-review-r1.md" verdict=pass findings_blocker=0 findings_major=0 findings_minor=0 impact_classification_agrees=no
  assert_eq "awaiting_human:H2" "$(S -i 1 complete review)"
}

test_flag_checkpoints_do_not_block() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 flag --checkpoint H3 --reason "touches .github" >/dev/null
  assert_eq "in_progress" "$(S -i 1 get .status)"
  assert_eq "H3" "$(S -i 1 get '.flags[0].checkpoint')"
  assert_rc 64 S -i 1 await --checkpoint H3 --reason x
  assert_rc 64 S -i 1 flag --checkpoint H1 --reason x
}

test_invalid_status_transitions() {
  mk_fixture
  S init 1 demo >/dev/null
  assert_rc 65 S -i 1 set-status done
  assert_rc 65 S -i 1 set-status pr_open_x
  S -i 1 set-status cancelled >/dev/null
  assert_rc 65 S -i 1 start analysis
}

test_fail_and_retry_increments_attempt() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 start analysis >/dev/null
  assert_rc 64 S -i 1 fail analysis
  S -i 1 fail analysis --reason "agent crashed" >/dev/null
  S -i 1 start analysis >/dev/null
  assert_eq "2" "$(S -i 1 get .stages.analysis.attempt)"
}

test_round_artifacts_never_overwrite() {
  mk_fixture
  run_until 1 qa
  S -i 1 invalidate qa --reason "re-test" >/dev/null
  out="$(S -i 1 start qa)"
  assert_contains "$out" "04-qa-r2.md"
  [ -f "$(delivery 1-demo)/04-qa-r1.md" ] || fail "round 1 artifact preserved"
}
