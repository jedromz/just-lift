# Event schema restrictions, redaction and secret scanning.

E() { "$FX/factory/bin/event" -i 1 "$@"; }
last() { tail -n1 "$(delivery 1-demo)/events.jsonl"; }

test_unknown_type_and_key_rejected() {
  mk_fixture; S init 1 demo >/dev/null
  assert_rc 65 E made_up_type
  assert_rc 65 E gate_result prompt="full user prompt here"
  assert_rc 65 E gate_result content="subagent output"
  assert_rc 64 E gate_result notkeyvalue
}

test_values_are_typed() {
  mk_fixture; S init 1 demo >/dev/null
  E gate_result gate=fast passed=false tests_failed=3 reason=null
  l="$(last)"
  assert_eq "false" "$("$JQ" -r '.passed | tostring' <<<"$l")"
  assert_eq "number" "$("$JQ" -r '.tests_failed | type' <<<"$l")"
  assert_eq "null" "$("$JQ" -r '.reason | type' <<<"$l")"
}

test_credentials_and_transcripts_redacted() {
  mk_fixture; S init 1 demo >/dev/null
  E stage_failed stage=qa "reason=token gh""p_abcdefghijklmnopqrstuvwxyz0123456789 leaked"
  assert_not_contains "$(last)" "ghp_abcdefghij"
  assert_contains "$(last)" "[REDACTED]"
  E stage_failed stage=qa "reason=github""_pat_11ABCDEFG0123456789_abcdefghijklmnopqrstuvwxyzABCDEFGHIJKL"
  assert_not_contains "$(last)" "github_pat_11"
  q='"'; E stage_failed stage=qa "reason={${q}role${q}:${q}assistant${q},${q}content${q}:${q}...${q}}"
  assert_not_contains "$(last)" "${q}role${q}:${q}assistant"
  E stage_failed stage=qa "reason=-----BEGIN RSA PRIVATE"" KEY----- abc"
  assert_not_contains "$(last)" "PRIVATE KEY"
}

test_long_strings_truncated() {
  mk_fixture; S init 1 demo >/dev/null
  E stage_failed stage=qa "reason=$(printf 'x%.0s' $(seq 1 1000))"
  n="$("$JQ" -r '.reason | length' <<<"$(last)")"
  [ "$n" -le 201 ] || fail "reason not truncated ($n)"
}

test_state_free_text_redacted() {
  mk_fixture; S init 1 demo >/dev/null
  S -i 1 await --checkpoint H1 --reason "see sk-""ant-api03-abcdefghijklmnopqrstuvwxyz" >/dev/null
  assert_not_contains "$(cat "$(delivery 1-demo)/state.json")" "sk-ant-api03"
}

test_secret_in_artifact_blocks_checkpoint() {
  mk_fixture; S init 1 demo >/dev/null
  S -i 1 start analysis >/dev/null
  write_artifact "$(delivery 1-demo)/01-requirements.md" open_business_questions=0 note=AKIA""ABCDEFGHIJKLMNOP
  assert_rc 66 S -i 1 complete analysis
  assert_eq "running" "$(S -i 1 get .stages.analysis.status)"
}

test_secret_in_role_path_blocks_commit() {
  mk_fixture
  run_until 1 architecture
  S -i 1 start implementation >/dev/null
  write_artifact "$(delivery 1-demo)/03-implementation.md" notes=ok
  printf '%s = "%s"\n' "pass""word" "hunter2hunter2" >> docs/product/vision.md
  assert_rc 66 S -i 1 complete implementation
  assert_not_contains "$(git log -p -1)" "hunter2hunter2"
}

test_scan_secrets_cli() {
  mk_fixture
  echo "clean text" > a.md
  printf "x\nkey: xo%sb-1234567890-abcdef\n" "x" > b.md
  assert_rc 0 "$FX/factory/bin/scan-secrets" a.md
  assert_rc 66 "$FX/factory/bin/scan-secrets" a.md b.md
  out="$("$FX/factory/bin/scan-secrets" b.md 2>&1 || true)"
  assert_contains "$out" "lines: 2"
  assert_not_contains "$out" "xoxb-" "scanner never prints the secret"
  git add b.md
  assert_rc 66 "$FX/factory/bin/scan-secrets" --staged
}

test_gate_docs_contract() {
  mk_fixture
  out="$("$FX/factory/bin/gate-docs")"
  assert_eq "true" "$("$JQ" -r .passed <<<"$(printf '%s\n' "$out" | tail -n1)")"
  printf 'bad\r\n' > docs/product/crlf.md
  rc=0; out="$("$FX/factory/bin/gate-docs")" || rc=$?
  assert_eq "1" "$rc"
  assert_eq "false" "$("$JQ" -r .passed <<<"$(printf '%s\n' "$out" | tail -n1)")"
}
