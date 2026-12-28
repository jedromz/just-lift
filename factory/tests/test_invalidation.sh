# Downstream checkpoints are invalidated when their inputs (code or upstream
# artifacts) change after they were recorded.

test_code_change_invalidates_qa_review_pr_ci() {
  mk_fixture
  run_until 1 ci
  echo "post-review change" >> docs/product/vision.md
  out="$(S -i 1 reconcile)"
  assert_eq "qa" "$out"
  for s in qa review pr ci; do assert_eq "invalidated" "$(S -i 1 get ".stages.$s.status")" "$s"; done
  for s in analysis architecture implementation; do assert_eq "done" "$(S -i 1 get ".stages.$s.status")" "$s"; done
  assert_eq "4" "$(grep -c '"type":"stage_invalidated"' "$(delivery 1-demo)/events.jsonl")"
}

test_new_untracked_code_file_invalidates() {
  mk_fixture
  run_until 1 review
  echo "new" > docs/product/new-section.md
  assert_eq "qa" "$(S -i 1 reconcile)"
}

test_upstream_artifact_change_invalidates_dependents() {
  mk_fixture
  run_until 1 implementation
  echo "scope change" >> "$(delivery 1-demo)/01-requirements.md"
  S -i 1 reconcile >/dev/null
  assert_eq "done" "$(S -i 1 get .stages.analysis.status)"
  assert_eq "invalidated" "$(S -i 1 get .stages.architecture.status)"
  assert_eq "invalidated" "$(S -i 1 get .stages.implementation.status)"
}

test_delivery_dir_writes_do_not_count_as_code() {
  mk_fixture
  run_until 1 review
  "$FX/factory/bin/event" -i 1 gate_result gate=fast passed=true
  assert_eq "pr" "$(S -i 1 reconcile)"
}

test_explicit_invalidate_cascades() {
  mk_fixture
  run_until 1 review
  S -i 1 invalidate implementation --reason "review r1 major findings" >/dev/null
  for s in implementation qa review; do assert_eq "invalidated" "$(S -i 1 get ".stages.$s.status")"; done
  assert_eq "pending" "$(S -i 1 get .stages.pr.status)" "never-run stages stay pending"
  assert_eq "implementation" "$(S -i 1 next)"
}

test_fix_round_flow_reruns_qa_and_review() {
  mk_fixture
  run_until 1 review
  S -i 1 budget consume review_rounds >/dev/null
  S -i 1 invalidate implementation --reason "fix review findings" >/dev/null
  S -i 1 start implementation >/dev/null
  echo "fix" >> docs/product/vision.md
  S -i 1 complete implementation >/dev/null
  assert_eq "qa" "$(S -i 1 next)"
  out="$(S -i 1 start qa)"
  assert_contains "$out" "04-qa-r2.md"
}
