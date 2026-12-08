#!/usr/bin/env bats
# Safety tests: redaction, backups, managed blocks, consent for settings/Git/SSH.

load helpers/sandbox

setup() { setup_sandbox; export WS_DRY_RUN=0; }

# Call a library function in a fresh shell so it cannot shadow Bats helpers.
lib() { bash -c '. "$REPO/lib/common.sh"; ws_init_state; "$@"' _ "$@"; }
teardown() { teardown_sandbox; }

@test "redact removes tokens, bearer values, passwords and private key markers" {
  local fake_gh="ghp_$(printf 'a%.0s' {1..30})"
  printf '%s\n' "tok $fake_gh" 'Authorization: Bearer abcdefghijklmnop' 'password=hunter2' 'API_KEY: sk-abcdefghijklmnopqrstu' '-----BEGIN OPENSSH PRIVATE KEY-----' >"$SANDBOX/in.txt"
  run bash -c '. "$REPO/lib/common.sh"; redact <"$SANDBOX/in.txt"'
  [[ "$output" != *"$fake_gh"* && "$output" != *"hunter2"* && "$output" != *"abcdefghijklmnop"* && "$output" != *"sk-abcdef"* ]]
  [[ "$output" == *"[REDACTED"* ]]
}

@test "log file never stores a secret" {
  lib log_info "using password=supersecretvalue"
  ! grep -q supersecretvalue "$WS_STATE_DIR/logs/run.log"
}

@test "sensitive env detection reports names only" {
  export MY_API_TOKEN="do-not-print-me"
  run lib sensitive_env_names
  [[ "$output" == *"MY_API_TOKEN"* && "$output" != *"do-not-print-me"* ]]
}

@test "backup_file preserves content in state dir" {
  echo "original" >"$HOME/.f"
  lib backup_file "$HOME/.f"
  [ "$(cat "$WS_STATE_DIR"/backups/.f.*.bak)" = "original" ]
}

@test "managed block is idempotent, replaces in place, keeps user text" {
  printf 'before\nafter\n' >"$HOME/rc"
  lib managed_block_apply "$HOME/rc" "line-one"
  lib managed_block_apply "$HOME/rc" "line-two"
  [ "$(grep -c '>>>' "$HOME/rc")" -eq 1 ]
  grep -q line-two "$HOME/rc"; ! grep -q line-one "$HOME/rc"
  grep -q before "$HOME/rc"; grep -q after "$HOME/rc"
}

@test "retry is bounded" {
  run lib retry false
  [ "$status" -eq 1 ]
}

@test "settings: no approval => no defaults write; package approval does not cover settings" {
  run "$REPO/bootstrap.sh" --configure settings --apply --approve-packages </dev/null
  [ "$status" -eq 0 ]
  ! grep -q 'defaults write' "$CALLS"
}

@test "settings: dry-run never writes even when answers are yes" {
  WS_TEST_ANSWER=y run "$REPO/bootstrap.sh" --configure settings
  ! grep -q 'defaults write' "$CALLS"
}

@test "settings: explicit approval changes only user-level keys, with backup" {
  mkdir -p "$HOME/Library/Preferences"; echo x >"$HOME/Library/Preferences/com.apple.finder.plist"
  WS_TEST_ANSWER=y run "$REPO/bootstrap.sh" --configure settings --apply
  grep -q 'defaults write NSGlobalDomain AppleShowAllExtensions' "$CALLS"
  ! grep -qiE 'fdesetup|socketfilterfw|spctl|csrutil|sudo' "$CALLS"
  ls "$WS_STATE_DIR"/backups/com.apple.finder.plist.*.bak
}

@test "audit is read-only: no defaults write, no sudo" {
  WS_AUDIT_NO_WRITE=1 run "$REPO/bootstrap.sh" --audit
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "git config: no approval => global config untouched" {
  run "$REPO/bootstrap.sh" --configure git --apply </dev/null
  [ ! -e "$HOME/.gitconfig" ]
}

@test "ssh setup: no approval => no ~/.ssh created, no key generated" {
  run "$REPO/bootstrap.sh" --configure ssh --apply </dev/null
  [ ! -e "$HOME/.ssh" ]
}
