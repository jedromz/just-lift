# Hook logic, exercised with synthetic hook input (unit level). Whether Claude
# Code actually invokes the hooks and honours their decisions is verified
# separately in Phase 3 (see factory/docs/enforcement-matrix.md).

H() { "$FX/.claude/hooks/core/$1"; }
decision() { "$JQ" -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null <<<"$1" || echo none; }

gp() { # path [agent] -> decision
  local out
  out="$(hook_json Write "$("$JQ" -nc --arg p "$1" '{file_path:$p, content:"x"}')" "${2:-}" | H guard-paths.sh)"
  [ -n "$out" ] && decision "$out" || echo none
}
gb() { # command [agent] -> decision
  local out
  out="$(hook_json Bash "$("$JQ" -nc --arg c "$1" '{command:$c}')" "${2:-}" | H guard-bash.sh)"
  [ -n "$out" ] && decision "$out" || echo none
}

test_paths_main_session() {
  mk_fixture
  assert_eq ask  "$(gp "$FX/.claude/settings.json")"
  assert_eq ask  "$(gp "$FX/factory/policy.json")"
  assert_eq ask  "$(gp "$FX/.github/workflows/ci.yml")"
  assert_eq ask  "$(gp "$FX/CLAUDE.md")"
  assert_eq none "$(gp "$FX/docs/product/vision.md")"
  assert_eq none "$(gp "docs/product/relative.md")"
}

test_paths_state_and_secret_files_denied_for_everyone() {
  mk_fixture
  assert_eq deny "$(gp "$FX/docs/delivery/1-demo/state.json")"
  assert_eq deny "$(gp "$FX/docs/delivery/1-demo/events.jsonl" developer)"
  assert_eq deny "$(gp "$FX/.git/config")"
  assert_eq deny "$(gp "$FX/.env")"
  assert_eq deny "$(gp "$FX/sub/.env.local" developer)"
  assert_eq deny "$(gp "$FX/certs/dist.p12")"
}

test_paths_role_allowlists() {
  mk_fixture
  assert_eq none "$(gp "$FX/docs/delivery/1-demo/01-requirements.md" product-analyst)"
  assert_eq none "$(gp "$FX/docs/product/vision.md" product-analyst)"
  assert_eq deny "$(gp "$FX/docs/delivery/1-demo/02-architecture.md" product-analyst)"
  assert_eq none "$(gp "$FX/docs/delivery/1-demo/05-review-r2.md" code-reviewer)"
  assert_eq deny "$(gp "$FX/docs/delivery/1-demo/03-implementation.md" code-reviewer)"
  assert_eq deny "$(gp "$FX/docs/product/vision.md" code-reviewer)"
  assert_eq none "$(gp "$FX/docs/product/vision.md" developer)"   # docs-only stack source path
  assert_eq deny "$(gp "$FX/factory/policy.json" developer)"
  assert_eq none "$(gp "$FX/.github/workflows/ci.yml" devops-engineer)"
  assert_eq deny "$(gp "$FX/docs/product/vision.md" devops-engineer)"
  assert_eq deny "$(gp "/etc/hosts" developer)"
}

test_paths_unknown_subagent() {
  mk_fixture
  assert_eq deny "$(gp "$FX/.claude/settings.json" general-purpose)"
  assert_eq none "$(gp "$FX/notes.md" general-purpose)"
}

test_paths_traversal_and_symlinks() {
  mk_fixture
  assert_eq deny "$(gp "$FX/docs/../.claude/settings.json")"
  mkdir -p .claude docs/product
  ln -s "$FX/.claude" docs/product/sneaky
  assert_eq ask  "$(gp "$FX/docs/product/sneaky/settings.json")"
  assert_eq deny "$(gp "$FX/docs/product/sneaky/settings.json" product-analyst)"
}

test_paths_fail_closed_on_bad_input() {
  mk_fixture
  rc=0; printf 'not json' | H guard-paths.sh >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc"
  rc=0; printf 'not json' | H guard-bash.sh >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc"
}

test_bash_github_and_credentials() {
  mk_fixture
  assert_eq deny "$(gb 'gh pr merge 12 --squash')"
  assert_eq deny "$(gb 'gh auth token')"
  assert_eq deny "$(gb "bash -c 'gh api repos/x/y/pulls/1/merge -X PUT'")"
  assert_eq deny "$(gb 'cd sub && gh issue list')"
  assert_eq none "$(gb 'factory/bin/gh pr view 12')"
  assert_eq deny "$(gb 'git push origin main')"
  assert_eq deny "$(gb 'git -C . push -f origin feat/x')"
  assert_eq none "$(gb 'factory/bin/push feat/12-x')"
  assert_eq deny "$(gb 'git -c credential.helper= fetch')"
  assert_eq deny "$(gb 'git config user.name x')"
  assert_eq none "$(gb 'git config --get remote.origin.url')"
  assert_eq deny "$(gb 'security find-generic-password -s just-lift-factory-gh -w')"
  assert_eq deny "$(gb 'printenv')"
  assert_eq deny "$(gb 'env')"
  assert_eq deny "$(gb 'echo $FACTORY_GH_TOKEN')"
  assert_eq deny "$(gb 'echo ${GH_TOKEN}')"
  assert_eq deny "$(gb 'curl -s https://example.com')"
}

test_bash_destructive_git() {
  mk_fixture
  assert_eq deny "$(gb 'git reset --hard HEAD~1')"
  assert_eq deny "$(gb 'git clean -fdx')"
  assert_eq deny "$(gb 'git commit --no-verify -m x')"
  assert_eq deny "$(gb 'git branch -D main')"
  assert_eq none "$(gb 'git commit -m "add vision"')"
  assert_eq none "$(gb 'git status && git diff --stat')"
  assert_eq none "$(gb 'set -euo pipefail; ls')"
}

test_bash_protected_path_writes() {
  mk_fixture
  assert_eq ask  "$(gb 'echo x > .claude/settings.json')"
  assert_eq deny "$(gb 'echo x > .claude/settings.json' developer)"
  assert_eq ask  "$(gb "sed -i '' 's/a/b/' factory/policy.json")"
  assert_eq ask  "$(gb 'cp /tmp/x scripts/gate.sh')"
  assert_eq deny "$(gb 'tee -a .github/workflows/ci.yml < x' qa-engineer)"
  assert_eq ask  "$(gb "cat > $FX/CLAUDE.md <<'EOF'")"
  assert_eq deny "$(gb 'echo {} >> docs/delivery/1-demo/events.jsonl')"
  assert_eq deny "$(gb 'rm docs/delivery/1-demo/state.json')"
  assert_eq deny "$(gb 'echo x > .git/hooks/pre-commit')"
  assert_eq none "$(gb 'cat factory/policy.json | head')"
  assert_eq none "$(gb 'factory/bin/state -i 1 --owner o show')"
  assert_eq none "$(gb 'factory/tests/run.sh > /tmp/out.txt')"
  assert_eq none "$(gb 'grep -r TODO .claude/hooks')"
}

test_record_event_keeps_only_metadata() {
  mk_fixture
  S init 1 demo >/dev/null
  secret="gh""p_""abcdefghijklmnopqrstuvwxyz0123456789"
  hook_json Agent '{"subagent_type":"developer","prompt":"secret prompt text"}' "" PostToolUse \
    | "$JQ" -c --arg s "$secret" '. + {tool_response:{status:"completed", content:[{type:"text", text:("output with " + $s)}], totalTokens:12345, totalDurationMs:4200, totalToolUseCount:7}}' \
    | H record-event.sh
  l="$(tail -n1 "$(delivery 1-demo)/events.jsonl")"
  assert_eq "subagent_completed" "$("$JQ" -r .type <<<"$l")"
  assert_eq "developer" "$("$JQ" -r .agent_type <<<"$l")"
  assert_eq "4200" "$("$JQ" -r .duration_ms <<<"$l")"
  assert_eq "7" "$("$JQ" -r .tool_uses <<<"$l")"
  assert_not_contains "$l" "12345" "final-request totalTokens is not recorded as usage"
  assert_not_contains "$l" "secret prompt"
  assert_not_contains "$l" "output with"
  hook_json Bash '{"command":"rm -rf x"}' "" PermissionRequest | H record-event.sh
  l="$(tail -n1 "$(delivery 1-demo)/events.jsonl")"
  assert_eq "permission_prompt" "$("$JQ" -r .type <<<"$l")"
  assert_not_contains "$l" "rm -rf"
}

test_record_event_noop_without_active_delivery() {
  mk_fixture
  rc=0; hook_json Agent '{"subagent_type":"x"}' "" PostToolUse | H record-event.sh || rc=$?
  assert_eq 0 "$rc"
}

stop_json() { "$JQ" -nc --arg a "$1" --argjson act "$2" --arg cwd "$FX" '{hook_event_name:"SubagentStop", cwd:$cwd, agent_type:$a, agent_id:"x", stop_hook_active:$act}'; }

test_subagent_gate_blocks_once() {
  mk_fixture
  S init 1 demo >/dev/null
  printf 'bad\r\n' > docs/product/crlf.md
  out="$(stop_json developer false | H subagent-gate.sh)"
  assert_eq "block" "$("$JQ" -r .decision <<<"$out")"
  assert_eq "" "$(stop_json developer true | H subagent-gate.sh)" "never blocks twice (stop_hook_active)"
  assert_eq "" "$(stop_json code-reviewer false | H subagent-gate.sh)" "only gated roles"
  assert_contains "$(cat "$(delivery 1-demo)/events.jsonl")" '"type":"gate_result"'
  rm docs/product/crlf.md
  assert_eq "" "$(stop_json developer false | H subagent-gate.sh)" "green gate does not block"
}

test_session_context_summarises_active_delivery() {
  mk_fixture
  S init 1 demo >/dev/null
  out="$(printf '{"hook_event_name":"SessionStart"}' | H session-context.sh)"
  assert_contains "$out" "#1 demo"
  assert_contains "$out" "analysis"
}

test_bash_state_mutation_reserved_for_orchestrator() {   # TD-1 single active writer
  mk_fixture
  for c in 'factory/bin/state -i 1 --owner x complete qa' \
           'FACTORY_OWNER=x factory/bin/state -i 1 budget consume qa_rounds' \
           './factory/bin/state --owner x -i 1 invalidate implementation --reason r' \
           'factory/bin/state -i 1 show && factory/bin/state -i 1 --owner x start review' \
           'factory/bin/event -i 1 gate_result gate=fast passed=true'; do
    assert_eq deny "$(gb "$c" developer)" "subagent: $c"
  done
  for c in 'factory/bin/state -i 1 show' 'factory/bin/state -i 1 next --all' \
           'factory/bin/state -i 1 get .status' 'factory/bin/state -i 1 budget show' 'factory/bin/state -i 1 dir'; do
    assert_eq none "$(gb "$c" qa-engineer)" "subagent read: $c"
  done
  assert_eq none "$(gb 'factory/bin/state -i 1 --owner x complete qa')" "orchestrator may mutate"
  assert_eq none "$(gb 'factory/bin/event -i 1 ci_result conclusion=success')" "orchestrator may record events"
}
