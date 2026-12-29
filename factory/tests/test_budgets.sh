# Retry budgets: bounded, persisted, escalate on exhaustion, never reset by resume.

test_budget_consume_until_exhausted() {
  mk_fixture
  S init 1 demo >/dev/null
  assert_eq "qa_rounds 1/2" "$(S -i 1 budget consume qa_rounds --reason r1)"
  assert_eq "qa_rounds 2/2" "$(S -i 1 budget consume qa_rounds --reason r2)"
  assert_rc 3 S -i 1 budget consume qa_rounds --reason r3
  assert_eq "escalated" "$(S -i 1 get .status)"
  assert_eq "ESC" "$(S -i 1 get .awaiting.checkpoint)"
  assert_eq "2" "$(S -i 1 get .budgets.qa_rounds.used)" "exhaustion does not over-count"
  assert_eq "blocked:escalated" "$(S -i 1 next)"
  assert_rc 65 S -i 1 start analysis
  assert_eq "" "$(git status --porcelain -- docs/delivery)" "escalation committed"
}

test_every_policy_budget_is_bounded() {
  mk_fixture
  S init 1 demo >/dev/null
  for b in $("$JQ" -r '.budgets | keys[]' factory/policy.json); do
    max="$("$JQ" -r ".budgets[\"$b\"].max" factory/policy.json)"
    [ "$max" -ge 1 ] && [ "$max" -le 10 ] || fail "budget $b has unbounded/odd max $max"
  done
}

test_human_grant_reopens() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 budget consume ci_fixes >/dev/null; S -i 1 budget consume ci_fixes >/dev/null; S -i 1 budget consume ci_fixes >/dev/null
  assert_rc 3 S -i 1 budget consume ci_fixes
  assert_rc 64 S -i 1 budget grant ci_fixes 1
  S -i 1 budget grant ci_fixes 1 --reason "PO: flaky infra, one more" >/dev/null
  assert_eq "in_progress" "$(S -i 1 get .status)"
  assert_eq "ci_fixes 4/4" "$(S -i 1 budget consume ci_fixes)"
}

test_budgets_survive_new_session_and_reconcile() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 budget consume review_rounds >/dev/null
  S -i 1 budget consume review_rounds >/dev/null
  tick 99999   # first orchestrator's claim goes stale
  OWNER=o2 S -i 1 claim --steal >/dev/null
  OWNER=o2 S -i 1 reconcile >/dev/null
  assert_eq "2" "$(S -i 1 get .budgets.review_rounds.used)"
  assert_eq "review_rounds 3/3" "$(OWNER=o2 S -i 1 budget consume review_rounds)"
  assert_rc 3 env OWNER=o2 "$FX/factory/bin/state" --owner o2 -i 1 budget consume review_rounds
}

test_unknown_budget() {
  mk_fixture
  S init 1 demo >/dev/null
  assert_rc 64 S -i 1 budget consume nope
}
