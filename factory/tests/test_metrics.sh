# Metrics aggregation from events.jsonl.

M() { "$FX/factory/bin/metrics" "$@"; }

test_metrics_for_full_run() {
  mk_fixture
  run_until 1 ci
  S -i 1 budget consume qa_rounds >/dev/null
  S -i 1 set-status pr_open >/dev/null
  tick 600
  S -i 1 set-status done >/dev/null
  j="$(M -i 1 --format json)"
  assert_eq "1" "$("$JQ" -r '.summary.issue_count' <<<"$j")"
  assert_eq "true" "$("$JQ" -r '.issues[0].finished' <<<"$j")"
  assert_eq "7" "$("$JQ" -r '.issues[0].stages_completed' <<<"$j")" "7 stages (ux skipped)"
  # run_until: 7 x (60 + 120)s, then 600s
  assert_eq "1860" "$("$JQ" -r '.issues[0].cycle_seconds' <<<"$j")"
  assert_eq "120" "$("$JQ" -r '.issues[0].stage_seconds.qa' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].fix_iterations.qa_rounds' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].qa_findings.major' <<<"$j")"
  assert_eq "3" "$("$JQ" -r '.issues[0].review_findings.minor' <<<"$j")"
  assert_eq "unavailable" "$("$JQ" -r '.issues[0].usage' <<<"$j")"
  assert_eq "0" "$("$JQ" -r '.corrupt_lines' <<<"$j")"
}

test_findings_sum_across_rounds() {
  mk_fixture
  run_until 1 qa
  S -i 1 invalidate qa --reason retest >/dev/null
  S -i 1 start qa >/dev/null
  write_artifact "$(delivery 1-demo)/04-qa-r2.md" verdict=fail findings_blocker=1 findings_major=0 findings_minor=0
  S -i 1 complete qa >/dev/null
  j="$(M -i 1 --format json)"
  assert_eq "2" "$("$JQ" -r '.issues[0].qa_findings.rounds' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].qa_findings.blocker' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].qa_findings.major' <<<"$j")"
}

test_human_interventions_counted() {
  mk_fixture
  S init 1 demo >/dev/null
  S -i 1 start analysis >/dev/null
  write_artifact "$(delivery 1-demo)/01-requirements.md" open_business_questions=1
  S -i 1 complete analysis >/dev/null
  tick 300
  S -i 1 resolve --resolution answered >/dev/null
  S -i 1 flag --checkpoint H4 --reason "new package" >/dev/null
  "$FX/factory/bin/event" -i 1 permission_prompt kind=Bash
  j="$(M -i 1 --format json)"
  assert_eq "1" "$("$JQ" -r '.issues[0].human_interventions.checkpoints' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].human_interventions.merge_flags' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].human_interventions.permission_prompts' <<<"$j")"
  assert_eq "300" "$("$JQ" -r '.issues[0].human_interventions.wait_seconds' <<<"$j")"
}

test_usage_only_from_verified_sources() {
  mk_fixture
  S init 1 demo >/dev/null
  "$FX/factory/bin/event" -i 1 usage source=guess input_tokens=100 output_tokens=10 cost_usd=0.5
  assert_eq "unavailable" "$(M -i 1 --format json | "$JQ" -r '.issues[0].usage')"
  "$JQ" '.metrics.verified_usage_sources = ["otel"]' factory/policy.json > p.tmp && mv p.tmp factory/policy.json
  "$FX/factory/bin/event" -i 1 usage source=otel input_tokens=1000 output_tokens=200 cost_usd=1.25
  j="$(M -i 1 --format json)"
  assert_eq "1000" "$("$JQ" -r '.issues[0].usage.input_tokens' <<<"$j")" "unverified source excluded"
  assert_eq "1.25" "$("$JQ" -r '.issues[0].usage.cost_usd' <<<"$j")"
}

test_corrupt_lines_skipped_and_counted() {
  mk_fixture
  run_until 1 analysis
  printf '{"ts":"2026-12-28T00:00:00Z","issue":1,"type":"gate_res' >> "$(delivery 1-demo)/events.jsonl"
  j="$(M -i 1 --format json)"
  assert_eq "1" "$("$JQ" -r '.corrupt_lines' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.issues[0].stages_completed' <<<"$j")"
}

test_multi_issue_summary_and_formats() {
  mk_fixture
  run_until 1 ci; S -i 1 set-status pr_open >/dev/null; S -i 1 set-status done >/dev/null
  run_until 2 analysis
  j="$(M --format json)"
  assert_eq "2" "$("$JQ" -r '.summary.issue_count' <<<"$j")"
  assert_eq "1" "$("$JQ" -r '.summary.finished' <<<"$j")"
  md="$(M -i 1 --format markdown)"
  assert_contains "$md" "| Tokens / cost | unavailable (no verified source) |"
  assert_contains "$(M)" "summary:"
}
