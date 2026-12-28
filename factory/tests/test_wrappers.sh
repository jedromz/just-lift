# Scoped-token wrappers. External binaries (gh, git push, security) are stubbed:
# no network, no keychain, no real credentials are ever touched.

PAT="github_pat_""11TESTONLY0000000000_fakefakefakefakefakefakefakefakefakefake"

stubs() { # creates stub gh/security/git-push recorders in $FX/stubs
  mkdir -p "$FX/stubs"
  cat > "$FX/stubs/gh" <<'EOF'
#!/usr/bin/env bash
{ echo "ARGS:$*"; echo "GH_TOKEN_SET:${GH_TOKEN:+yes}"; echo "GITHUB_TOKEN:${GITHUB_TOKEN:-unset}";
  echo "CFG_EMPTY:$( [ -d "$GH_CONFIG_DIR" ] && [ -z "$(ls -A "$GH_CONFIG_DIR")" ] && echo yes || echo no)"; } > "$FX/stubs/gh.log"
EOF
  cat > "$FX/stubs/git-push" <<'EOF'
#!/usr/bin/env bash
{ for a in "$@"; do echo "ARG:$a"; done; echo "TOKEN_ENV:${FACTORY_PUSH_TOKEN:+yes}"; echo "PROMPT:${GIT_TERMINAL_PROMPT:-}"; } > "$FX/stubs/push.log"
EOF
  chmod +x "$FX/stubs/gh" "$FX/stubs/git-push"
  export FACTORY_GH_BIN="$FX/stubs/gh" FACTORY_GIT_BIN="$FX/stubs/git-push"
  # A `security` stub that knows no factory item (simulates "not configured").
  printf '#!/bin/sh\nexit 44\n' > "$FX/stubs/security"; chmod +x "$FX/stubs/security"
  export PATH="$FX/stubs:$PATH"
}

test_gh_fails_closed_without_scoped_token() {
  mk_fixture; stubs
  assert_rc 77 "$FX/factory/bin/gh" issue view 1
  [ ! -f "$FX/stubs/gh.log" ] || fail "gh must not run without the scoped token (no personal-credential fallback)"
}

test_gh_rejects_broad_tokens() {
  mk_fixture; stubs
  FACTORY_GH_TOKEN="gh""o_personalOAuthTokenFromGhLogin000000000" assert_rc 77 "$FX/factory/bin/gh" issue view 1
  FACTORY_GH_TOKEN="gh""p_classicPAT000000000000000000000000000" assert_rc 77 "$FX/factory/bin/gh" issue view 1
  [ ! -f "$FX/stubs/gh.log" ] || fail "gh ran with a broad token"
}

test_gh_uses_only_scoped_token_and_isolated_config() {
  mk_fixture; stubs
  GITHUB_TOKEN=should-be-removed FACTORY_GH_TOKEN="$PAT" "$FX/factory/bin/gh" pr view 3 >/dev/null
  log="$(cat "$FX/stubs/gh.log")"
  assert_contains "$log" "ARGS:pr view 3"
  assert_contains "$log" "GH_TOKEN_SET:yes"
  assert_contains "$log" "GITHUB_TOKEN:unset"
  assert_contains "$log" "CFG_EMPTY:yes"
}

test_gh_reads_keychain_item() {
  mk_fixture; stubs
  printf '#!/bin/sh\n[ "$1" = find-generic-password ] && [ "$3" = just-lift-factory-gh ] && echo "%s" && exit 0\nexit 44\n' "$PAT" > "$FX/stubs/security"
  "$FX/factory/bin/gh" issue list >/dev/null
  assert_contains "$(cat "$FX/stubs/gh.log")" "GH_TOKEN_SET:yes"
}

test_gh_subcommand_allowlist() {
  mk_fixture; stubs
  export FACTORY_GH_TOKEN="$PAT"
  assert_rc 65 "$FX/factory/bin/gh" pr merge 3
  assert_rc 65 "$FX/factory/bin/gh" repo delete x/y
  assert_rc 65 "$FX/factory/bin/gh" auth token
  assert_rc 65 "$FX/factory/bin/gh" secret list
  assert_rc 65 "$FX/factory/bin/gh" api -X PUT repos/x/y/pulls/1/merge
  assert_rc 65 "$FX/factory/bin/gh" api repos/x/y/rulesets -f name=x
  assert_rc 65 "$FX/factory/bin/gh" api --method=DELETE repos/x/y
  [ ! -f "$FX/stubs/gh.log" ] || fail "denied subcommand reached gh"
  assert_rc 0 "$FX/factory/bin/gh" api repos/x/y/pulls/1
}

push_setup() {
  git checkout -qb feat/12-demo
  git remote add origin https://github.com/example/just-lift.git
}

test_push_refusals() {
  mk_fixture; stubs; push_setup
  export FACTORY_GH_TOKEN="$PAT"
  assert_rc 65 "$FX/factory/bin/push" main
  git branch -q random-branch
  assert_rc 65 "$FX/factory/bin/push" random-branch
  assert_rc 65 "$FX/factory/bin/push" +feat/12-demo
  assert_rc 64 "$FX/factory/bin/push" feat/12-demo --force
  git remote set-url origin git@github.com:example/just-lift.git
  assert_rc 65 "$FX/factory/bin/push" feat/12-demo
  git remote set-url origin https://github.com/example/just-lift.git
  git config remote.origin.pushurl https://evil.example/x.git
  assert_rc 65 "$FX/factory/bin/push" feat/12-demo
  [ ! -f "$FX/stubs/push.log" ] || fail "refused push reached git"
}

test_push_fails_closed_without_token() {
  mk_fixture; stubs; push_setup
  assert_rc 77 "$FX/factory/bin/push"
  [ ! -f "$FX/stubs/push.log" ] || fail "push ran without scoped token"
}

test_push_resets_credential_helpers() {
  mk_fixture; stubs; push_setup
  FACTORY_GH_TOKEN="$PAT" "$FX/factory/bin/push" >/dev/null
  log="$(cat "$FX/stubs/push.log")"
  assert_contains "$log" "ARG:credential.helper="
  assert_contains "$log" "ARG:credential.https://github.com.helper="
  assert_contains "$log" "ARG:refs/heads/feat/12-demo:refs/heads/feat/12-demo"
  assert_contains "$log" "TOKEN_ENV:yes"
  assert_contains "$log" "PROMPT:0"
  assert_not_contains "$log" "$PAT" "token never appears in argv"
}
