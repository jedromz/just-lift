# Consistency of the committed configuration (read-only checks on the source tree).

SRC() { echo "$FX_SRC_ROOT/$1"; }

test_settings_json_valid_and_hooks_exist() {
  "$JQ" -e . "$(SRC .claude/settings.json)" >/dev/null || fail "settings.json is not valid JSON"
  cmds="$("$JQ" -r '.hooks[][] | .hooks[] | .command' "$(SRC .claude/settings.json)")"
  [ -n "$cmds" ] || fail "no hooks configured"
  while IFS= read -r c; do
    p="$(printf '%s' "$c" | sed -E 's#^"\$CLAUDE_PROJECT_DIR"/##')"
    [ -x "$(SRC "$p")" ] || fail "hook not executable: $p"
  done <<<"$cmds"
}

test_settings_denies_personal_credential_paths() {
  deny="$("$JQ" -r '.permissions.deny[]' "$(SRC .claude/settings.json)")"
  for r in 'Bash(git push *)' 'Bash(gh *)' 'Bash(security *)' 'Read(~/.config/gh/**)'; do
    printf '%s\n' "$deny" | grep -qxF "$r" || fail "missing deny rule $r"
  done
  allow="$("$JQ" -r '.permissions.allow[]' "$(SRC .claude/settings.json)")"
  assert_not_contains "$allow" "gh pr merge"
}

test_policy_stage_graph_is_valid() {
  p="$(SRC factory/policy.json)"
  "$JQ" -e '[.stages[].id] as $ids | all(.stages[]; all(.after[]; . as $a | $ids | index($a)))' "$p" >/dev/null \
    || fail "stage 'after' references unknown stage"
  "$JQ" -e '[.stages[].id] as $ids | all(.stages | to_entries[]; .key as $i | all(.value.after[]; . as $a | ($ids | index($a)) < $i))' "$p" >/dev/null \
    || fail "stages must be listed after their dependencies (acyclic, topological order)"
  "$JQ" -e 'all(.stages[]; .role == "orchestrator" or (.role as $r | $r | IN(("'"$("$JQ" -r '.roles | keys | join("\",\"")' "$p")"'"))))' "$p" >/dev/null \
    || fail "stage role without a roles entry"
}

test_templates_carry_required_front_matter() {
  p="$(SRC factory/policy.json)"
  for pair in analysis:01-requirements.md architecture:02-architecture.md qa:04-qa-report.md review:05-review-report.md; do
    stage="${pair%%:*}"; tpl="$(SRC "factory/templates/${pair#*:}")"
    for k in $("$JQ" -r ".stages[] | select(.id==\"$stage\") | .required_front_matter // [] | .[]" "$p"); do
      grep -q "^$k:" "$tpl" || fail "template ${pair#*:} lacks front matter key $k"
    done
  done
}

test_unmodified_templates_complete_without_blocking() {
  mk_fixture
  S init 1 demo >/dev/null
  d="$(delivery 1-demo)"
  for pair in analysis:01-requirements.md architecture:02-architecture.md implementation:03-implementation.md qa:04-qa-report.md review:05-review-report.md; do
    stage="${pair%%:*}"
    art="$(S -i 1 start "$stage")"
    cp "$FX/factory/templates/${pair#*:}" "$FX/$art"
    [ "$stage" = implementation ] && echo "x" >> docs/product/vision.md
    assert_eq "done" "$(S -i 1 complete "$stage")" "template defaults for $stage must not trigger a checkpoint"
  done
}

test_template_high_impact_with_comment_triggers_h2() {
  mk_fixture
  run_until 1 analysis
  art="$(S -i 1 start architecture)"
  sed 's/^impact: low /impact: high /' "$FX/factory/templates/02-architecture.md" > "$FX/$art"
  assert_eq "awaiting_human:H2" "$(S -i 1 complete architecture)"
}

test_github_files_consistent() {
  "$JQ" -e 'all(.[]; .name and .color and .description)' "$(SRC .github/labels.json)" >/dev/null || fail "labels.json"
  r="$(SRC .github/rulesets/main.json)"
  assert_eq "0" "$("$JQ" -r '.rules[] | select(.type=="pull_request") | .parameters.required_approving_review_count' "$r")" \
    "single maintainer must be able to merge own PRs"
  assert_eq "0" "$("$JQ" -r '.bypass_actors | length' "$r")"
  wf="$(cat "$(SRC .github/workflows/factory-core.yml)")"
  assert_contains "$wf" "factory/tests/run.sh"
  assert_contains "$wf" "persist-credentials: false"
  # Required checks == workflow job names, exactly (a renamed job would block every merge).
  assert_eq "factory-core (ubuntu-latest)" \
    "$("$JQ" -r '[.rules[] | select(.type=="required_status_checks") | .parameters.required_status_checks[].context] | join(",")' "$r")"
  for ctx in "factory-core (ubuntu-latest)"; do
    assert_contains "$wf" "name: $ctx" "required check $ctx is a job name"
  done
  # Factory CI runs on Ubuntu only; macOS runners are reserved for iOS jobs.
  assert_contains "$wf" "runs-on: ubuntu-latest"
  assert_not_contains "$wf" "runs-on: macos" "factory-core must not use macOS runners"
  assert_not_contains "$wf" "macos-latest]" "factory-core must not use macOS runners"
  grep -qx '.factory/' "$(SRC .gitignore)" || fail ".factory/ must be gitignored"
}

test_stack_profile_has_contract_keys() {
  s="$(SRC factory/stack.json)"
  for k in stack gates has_ui source_paths test_paths fingerprint_paths dependency_manifests skills; do
    "$JQ" -e "has(\"$k\")" "$s" >/dev/null || fail "stack.json missing $k"
  done
  g="$("$JQ" -r '.gates.fast' "$s")"
  [ -x "$(SRC "$g")" ] || fail "fast gate not executable: $g"
}
