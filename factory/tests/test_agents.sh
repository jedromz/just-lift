# Phase 2: agent definitions, workflow skills and their integration with the core.
# Static checks read the source tree; simulations replay the orchestrator command
# sequences from .claude/skills/deliver-issue/pipeline.md in a disposable fixture.

SRC() { echo "$FX_SRC_ROOT/$1"; }
AGENTS_DIR="$FX_SRC_ROOT/.claude/agents"
SKILLS_DIR="$FX_SRC_ROOT/.claude/skills"

fm() { # file key -> front matter value
  awk -v k="$2" 'NR==1 && $0!="---" {exit} NR>1 && $0=="---" {exit}
    NR>1 { i=index($0,":"); if (i>0 && substr($0,1,i-1)==k) { v=substr($0,i+1); gsub(/^[ \t"]+|[ \t"]+$/,"",v); print v; exit } }' "$1"
}
skill_text() { cat "$SKILLS_DIR"/*/SKILL.md "$SKILLS_DIR"/deliver-issue/pipeline.md; }

test_every_role_has_a_matching_agent() {
  for role in $("$JQ" -r '.roles | keys[]' "$(SRC factory/policy.json)"); do
    f="$AGENTS_DIR/$role.md"
    [ -f "$f" ] || fail "no agent for role $role"
    assert_eq "$role" "$(fm "$f" name)" "agent name must equal the policy role (guard-paths keys on agent_type)"
    [ -n "$(fm "$f" description)" ] || fail "$role: empty description"
    [ -n "$(fm "$f" tools)" ] || fail "$role: tools must be explicit"
    case "$(fm "$f" model)" in sonnet|opus|haiku|inherit) ;; *) fail "$role: unexpected model" ;; esac
    [ "$(fm "$f" maxTurns)" -ge 10 ] 2>/dev/null || fail "$role: maxTurns must bound the run"
  done
  for f in "$AGENTS_DIR"/*.md; do
    n="$(fm "$f" name)"
    "$JQ" -e --arg r "$n" '.roles | has($r)' "$(SRC factory/policy.json)" >/dev/null || fail "agent $n is not a policy role"
  done
}

test_agents_cannot_spawn_agents_and_reviewer_is_read_only() {
  for f in "$AGENTS_DIR"/*.md; do
    tools=",$(fm "$f" tools | tr -d ' '),"
    assert_not_contains "$tools" ",Agent," "$(basename "$f") must not spawn agents"
    assert_not_contains "$tools" ",Task," "$(basename "$f") must not spawn agents"
  done
  t=",$(fm "$AGENTS_DIR/code-reviewer.md" tools | tr -d ' '),"
  assert_not_contains "$t" ",Edit," "reviewer must not edit code"
  for r in product-analyst ux-designer; do
    assert_not_contains ",$(fm "$AGENTS_DIR/$r.md" tools | tr -d ' ')," ",Bash," "$r needs no shell"
  done
}

test_agents_state_boundaries_and_handoff() {
  for f in "$AGENTS_DIR"/*.md; do
    b="$(cat "$f")"; n="$(basename "$f" .md)"
    assert_contains "$b" "RESULT: done | blocked" "$n: handoff block"
    assert_contains "$b" '`factory/bin/event`' "$n: must forbid event writes (TD-1)"
    assert_contains "$b" "## Done when" "$n: completion criteria"
    assert_contains "$b" "## Boundaries" "$n: boundaries"
    assert_not_contains "$b" "--owner" "$n: agents never act as the state owner"
  done
  for r in developer qa-engineer; do
    assert_contains "$(cat "$AGENTS_DIR/$r.md")" "gates" "$r runs the stack gate"
  done
  assert_contains "$(cat "$AGENTS_DIR/developer.md")" "at most 5 times" "impl_gate_runs budget"
  "$JQ" -e '.gate_on_stop_roles | index("developer")' "$(SRC factory/policy.json)" >/dev/null || fail "developer gated on stop"
}

test_skills_frontmatter() {
  for s in new-issue deliver-issue resume-issue factory-status; do
    f="$SKILLS_DIR/$s/SKILL.md"
    [ -f "$f" ] || fail "missing skill $s"
    assert_eq "$s" "$(fm "$f" name)"
    [ -n "$(fm "$f" description)" ] || fail "$s: description"
  done
  for s in new-issue deliver-issue resume-issue; do
    assert_eq "true" "$(fm "$SKILLS_DIR/$s/SKILL.md" disable-model-invocation)" "$s mutates; user-invoked only"
  done
  st="$(cat "$SKILLS_DIR/factory-status/SKILL.md")"
  assert_not_contains "$st" "factory/bin/state" "factory-status is read-only"
  [ -x "$(SRC factory/bin/status)" ] || fail "factory/bin/status missing"
  assert_contains "$(cat "$SKILLS_DIR/resume-issue/SKILL.md")" "reconcile" "resume reconciles first"
}

test_skills_spawn_only_existing_agents() {
  names="$(skill_text | tr '\n' ' ' | grep -oE '[Ss]pawn +`[a-z-]+`' | sed -E 's/[Ss]pawn +`(.*)`/\1/' | sort -u)"
  [ -n "$names" ] || fail "no agent spawns found"
  for n in $names; do [ -f "$AGENTS_DIR/$n.md" ] || fail "skill spawns unknown agent $n"; done
  for role in $("$JQ" -r '.stages[] | select(.role != "orchestrator") | .role' "$(SRC factory/policy.json)"); do
    printf '%s\n' "$names" | grep -qx "$role" || fail "no skill delegates to $role"
  done
  printf '%s\n' "$names" | grep -qx devops-engineer || fail "CI failures are not delegated"
}

test_skills_use_only_real_commands_and_names() {
  p="$(SRC factory/policy.json)"; t="$(skill_text)"
  cmds="init claim release show get next dir start complete fail skip invalidate reconcile budget await flag resolve set-status"
  for c in $(printf '%s' "$t" | grep -oE '`S [a-z-]+' | awk '{print $2}' | sort -u); do
    case " $cmds " in *" $c "*) ;; *) fail "unknown state command in skills: $c" ;; esac
  done
  for st in $(printf '%s' "$t" | grep -oE 'S (start|complete|fail|invalidate) [a-z]+' | awk '{print $3}' | sort -u); do
    "$JQ" -e --arg s "$st" '[.stages[].id] | index($s)' "$p" >/dev/null || fail "unknown stage in skills: $st"
  done
  for b in $(printf '%s' "$t" | grep -oE 'budget (consume|grant) [a-z_]+' | awk '{print $3}' | sort -u); do
    "$JQ" -e --arg b "$b" '.budgets | has($b)' "$p" >/dev/null || fail "unknown budget in skills: $b"
  done
  for c in $(printf '%s' "$t" | grep -oE -- '--checkpoint [A-Z0-9]+' | awk '{print $2}' | sort -u); do
    "$JQ" -e --arg c "$c" '.human_checkpoints | has($c)' "$p" >/dev/null || fail "unknown checkpoint: $c"
  done
  for r in $(printf '%s' "$t" | grep -oE -- '--resolution [a-z]+' | awk '{print $2}' | sort -u); do
    case "$r" in approved|answered|rejected) ;; *) fail "unknown resolution $r" ;; esac
  done
  for s in $(printf '%s' "$t" | grep -oE 'set-status [a-z_]+' | awk '{print $2}' | sort -u); do
    case "$s" in pr_open|in_progress|done|cancelled) ;; *) fail "unknown status $s" ;; esac
  done
  gcmds="$(printf '%s' "$t" | grep -oE 'factory/bin/gh [a-z]+ [a-z]+' | awk '{print $2" "$3}' | sort -u)"
  [ -n "$gcmds" ] || fail "no GitHub wrapper calls found"
  while IFS= read -r g; do
    "$JQ" -e --arg g "$g" '.github.gh_allowed | index($g)' "$p" >/dev/null || fail "'$g' not in policy.github.gh_allowed"
  done <<<"$gcmds"
  . "$(SRC factory/lib/common.sh)"; . "$(SRC factory/lib/events.sh)"
  for e in $(printf '%s' "$t" | grep -oE 'factory/bin/event -i <N> [a-z_]+' | awk '{print $4}' | sort -u); do
    case "$FX_EVENT_TYPES" in *" $e "*) ;; *) fail "unknown event type $e" ;; esac
  done
  for l in $(printf '%s' "$t" | grep -oE '(factory|type):[a-z-]+' | sort -u); do
    "$JQ" -e --arg l "$l" 'map(.name) | index($l)' "$(SRC .github/labels.json)" >/dev/null || fail "unknown label $l"
  done
}

test_skills_respect_single_writer_and_merge_rules() {
  t="$(skill_text)"
  assert_contains "$(printf '%s' "$t" | tr -s '\n ' '  ')" "never in parallel tool calls, never backgrounded, never from an agent"
  assert_not_contains "$t" "pr merge"
  assert_not_contains "$t" "git push"
  raw="$(printf '%s\n' "$t" | grep -E '(^|[^/a-z])gh (pr|issue|run|api|auth) ' || true)"
  assert_eq "" "$raw" "GitHub only through factory/bin/gh"
}

test_settings_allow_status() {
  allow="$("$JQ" -r '.permissions.allow[]' "$(SRC .claude/settings.json)")"
  printf '%s\n' "$allow" | grep -qxF 'Bash(factory/bin/status *)' || fail "status not allowlisted"
}

# --- pipeline simulations (fixture) ------------------------------------------

A() { # write a stage artifact at the path `start` printed: A <path> k=v...
  local f="$FX/$1"; shift; write_artifact "$f" "$@"
}
code_change() { echo "change $1" >> "$FX/docs/product/vision.md"; }

impl_round() { # issue reason
  S -i "$1" budget consume developer_invocations --reason "$2" >/dev/null || fail "consume developer"
  a="$(S -i "$1" start implementation)"; A "$a" notes=ok; code_change "$2"
  assert_eq done "$(S -i "$1" complete implementation)"
}
qa_round() { # issue verdict -> echoes artifact path
  a="$(S -i "$1" start qa)"
  if [ "$2" = pass ]; then A "$a" verdict=pass findings_blocker=0 findings_major=0 findings_minor=1
  else A "$a" verdict=fail findings_blocker=1 findings_major=0 findings_minor=0; fi
  assert_eq done "$(S -i "$1" complete qa)"
  echo "$a"
}
review_round() { # issue verdict -> echoes artifact path
  a="$(S -i "$1" start review)"
  if [ "$2" = pass ]; then A "$a" verdict=pass findings_blocker=0 findings_major=0 findings_minor=2 impact_classification_agrees=yes
  else A "$a" verdict=changes_requested findings_blocker=0 findings_major=1 findings_minor=0 impact_classification_agrees=yes; fi
  S -i "$1" complete review >/dev/null
  echo "$a"
}
upstream() { # issue
  a="$(S -i "$1" start analysis)"; A "$a" open_business_questions=0; S -i "$1" complete analysis >/dev/null
  a="$(S -i "$1" start architecture)"; A "$a" impact=low; S -i "$1" complete architecture >/dev/null
}

test_pipeline_fix_loops_pr_ci_and_finish() {
  mk_fixture
  S init 7 demo >/dev/null
  assert_eq skipped "$(S -i 7 get .stages.ux.status)" "docs-only stack has no UI"
  upstream 7
  assert_eq implementation "$(S -i 7 next)"
  impl_round 7 initial
  assert_contains "$(qa_round 7 fail)" "04-qa-r1.md"
  S -i 7 budget consume qa_rounds --reason "qa r1 failed" >/dev/null
  S -i 7 invalidate implementation --reason "QA r1: 1 blocker, 0 major" >/dev/null
  assert_eq implementation "$(S -i 7 next)" "QA failure sends the issue back to the developer"
  impl_round 7 "qa r1"
  assert_eq 2 "$(S -i 7 get .stages.implementation.attempt)"
  assert_contains "$(qa_round 7 pass)" "04-qa-r2.md" "QA rounds never overwrite reports"
  assert_contains "$(review_round 7 changes)" "05-review-r1.md"
  S -i 7 budget consume review_rounds --reason "review r1" >/dev/null
  S -i 7 invalidate implementation --reason "review r1: 0 blocker, 1 major" >/dev/null
  assert_eq invalidated "$(S -i 7 get .stages.qa.status)" "fixes after review are re-verified by QA"
  impl_round 7 "review r1"
  assert_contains "$(qa_round 7 pass)" "04-qa-r3.md"
  assert_contains "$(review_round 7 pass)" "05-review-r2.md"
  assert_eq pr "$(S -i 7 next)"
  S -i 7 start pr >/dev/null; assert_eq done "$(S -i 7 complete pr)"
  S -i 7 start ci >/dev/null
  "$FX/factory/bin/event" -i 7 ci_result conclusion=failure run_id=101
  assert_eq "ci_flaky_reruns 1/1" "$(S -i 7 budget consume ci_flaky_reruns --reason 101)"
  assert_eq running "$(S -i 7 get .stages.ci.status)" "a flaky rerun keeps the ci stage running"
  S -i 7 budget consume ci_fixes --reason "test failure" >/dev/null
  S -i 7 fail ci --reason "code defect" >/dev/null
  S -i 7 invalidate implementation --reason "CI: test failure" >/dev/null
  assert_eq invalidated "$(S -i 7 get .stages.pr.status)"
  assert_eq implementation "$(S -i 7 next)"
  impl_round 7 ci; qa_round 7 pass >/dev/null; review_round 7 pass >/dev/null
  S -i 7 start pr >/dev/null; S -i 7 complete pr >/dev/null
  S -i 7 start ci >/dev/null
  "$FX/factory/bin/event" -i 7 ci_result conclusion=success run_id=102
  assert_eq done "$(S -i 7 complete ci)"
  assert_eq complete "$(S -i 7 next)"
  S -i 7 set-status pr_open --reason "CI green; awaiting H5 merge" >/dev/null
  # /resume-issue on an open PR whose checks went red again
  S -i 7 set-status in_progress --reason "checks failing" >/dev/null
  S -i 7 invalidate ci --reason "checks failing" >/dev/null
  assert_eq ci "$(S -i 7 next)"
  S -i 7 start ci >/dev/null; S -i 7 complete ci >/dev/null
  S -i 7 set-status pr_open >/dev/null
  S -i 7 set-status done --reason "merged by PO" >/dev/null
  assert_eq done "$(S -i 7 get .status)"
  assert_eq "" "$(git status --porcelain -- docs)" "every transition is committed"
  assert_eq "4/8" "$(S -i 7 budget show | awk '$1=="developer_invocations"{print $2}')"
  assert_contains "$("$FX/factory/bin/metrics" -i 7 --format text)" "#7"
}

test_pipeline_qa_budget_escalates_and_po_grant_resumes() {
  mk_fixture
  S init 8 demo >/dev/null; upstream 8
  for k in 1 2; do
    impl_round 8 "r$k"; qa_round 8 fail >/dev/null
    S -i 8 budget consume qa_rounds --reason "qa r$k" >/dev/null
    S -i 8 invalidate implementation --reason "QA r$k" >/dev/null
  done
  impl_round 8 r3; qa_round 8 fail >/dev/null
  assert_rc 3 S -i 8 budget consume qa_rounds --reason "qa r3"
  assert_eq "blocked:escalated" "$(S -i 8 next)"
  assert_eq ESC "$(S -i 8 get .awaiting.checkpoint)"
  S -i 8 budget grant qa_rounds 1 --reason "PO: one more round" >/dev/null
  assert_eq "qa_rounds 3/3" "$(S -i 8 budget consume qa_rounds --reason "qa r3")" "redo the step that escalated"
  S -i 8 invalidate implementation --reason "QA r3" >/dev/null
  assert_eq implementation "$(S -i 8 next)"
}

test_pipeline_h1_answer_reruns_analysis() {
  mk_fixture
  S init 9 demo >/dev/null
  a="$(S -i 9 start analysis)"; A "$a" open_business_questions=2
  assert_eq "awaiting_human:H1" "$(S -i 9 complete analysis)"
  assert_eq "blocked:awaiting_human" "$(S -i 9 next)"
  S -i 9 resolve --resolution answered --note "PO answered both" >/dev/null
  S -i 9 invalidate analysis --reason "PO answered H1" >/dev/null
  assert_eq analysis "$(S -i 9 next)"
  a="$(S -i 9 start analysis)"; A "$a" open_business_questions=0
  assert_eq done "$(S -i 9 complete analysis)"
  assert_eq 2 "$(S -i 9 get .stages.analysis.attempt)"
}

test_pipeline_h2_review_disagreement_then_changes() {
  mk_fixture
  S init 10 demo >/dev/null; upstream 10; impl_round 10 initial; qa_round 10 pass >/dev/null
  a="$(S -i 10 start review)"
  A "$a" verdict=changes_requested findings_blocker=0 findings_major=1 findings_minor=0 impact_classification_agrees=no
  assert_eq "awaiting_human:H2" "$(S -i 10 complete review)"
  S -i 10 resolve --resolution approved --note "PO keeps low impact" >/dev/null
  # then the review verdict is applied as usual
  S -i 10 budget consume review_rounds --reason "review r1" >/dev/null
  S -i 10 invalidate implementation --reason "review r1" >/dev/null
  assert_eq implementation "$(S -i 10 next)"
}

test_pipeline_challenge_bounce_is_budgeted() {
  mk_fixture
  S init 11 demo >/dev/null
  a="$(S -i 11 start analysis)"; A "$a" open_business_questions=0; S -i 11 complete analysis >/dev/null
  S -i 11 start architecture >/dev/null
  S -i 11 budget consume challenge_bounces --reason "architecture -> analysis" >/dev/null
  S -i 11 fail architecture --reason "challenge to analysis" >/dev/null
  S -i 11 invalidate analysis --reason "challenge from architecture" >/dev/null
  assert_eq analysis "$(S -i 11 next)"
  a="$(S -i 11 start analysis)"; A "$a" open_business_questions=0; S -i 11 complete analysis >/dev/null
  S -i 11 start architecture >/dev/null
  assert_rc 3 S -i 11 budget consume challenge_bounces --reason "second bounce"
  assert_eq escalated "$(S -i 11 get .status)"
}

test_pipeline_push_failure_waits_for_human() {
  mk_fixture
  S init 12 demo >/dev/null; upstream 12; impl_round 12 initial
  qa_round 12 pass >/dev/null; review_round 12 pass >/dev/null >/dev/null
  S -i 12 flag --checkpoint H3 --reason "protected paths: factory" >/dev/null
  S -i 12 start pr >/dev/null
  S -i 12 fail pr --reason "scoped token unavailable" >/dev/null
  S -i 12 await --checkpoint ESC --reason "scoped token unavailable" >/dev/null
  assert_eq "blocked:awaiting_human" "$(S -i 12 next)"
  S -i 12 resolve --resolution approved --note "token configured" >/dev/null
  assert_eq pr "$(S -i 12 next)" "a failed pr stage is retried after the human fix"
  assert_eq H3 "$(S -i 12 get '.flags[0].checkpoint')"
}

test_resume_takeover_after_human_confirmation() {
  mk_fixture
  S init 13 demo >/dev/null
  assert_rc 75 "$FX/factory/bin/state" -i 13 --owner cc-new claim
  "$FX/factory/bin/state" -i 13 --owner o1 release
  "$FX/factory/bin/state" -i 13 --owner cc-new claim
  assert_eq analysis "$("$FX/factory/bin/state" -i 13 --owner cc-new reconcile)"
}

test_status_is_read_only() {
  mk_fixture
  S init 14 demo >/dev/null
  before="$(git rev-parse HEAD) $(shasum "$(delivery 14-demo)/state.json")"
  out="$("$FX/factory/bin/status")"
  assert_contains "$out" "#14 demo"
  assert_contains "$out" "next: analysis"
  assert_contains "$out" "claimed by o1"
  out="$("$FX/factory/bin/status" 14)"
  assert_contains "$out" "last events:"
  assert_contains "$out" "issue_started"
  assert_contains "$("$FX/factory/bin/status" 99)" "no delivery for issue #99"
  assert_rc 64 "$FX/factory/bin/status" abc
  assert_eq "$before" "$(git rev-parse HEAD) $(shasum "$(delivery 14-demo)/state.json")"
}
