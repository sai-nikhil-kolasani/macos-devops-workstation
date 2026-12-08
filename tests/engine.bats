#!/usr/bin/env bats
# Mocked unit/integration tests of the provisioning engine. No real installs.

load helpers/sandbox

setup() { setup_sandbox; }
teardown() { teardown_sandbox; }

@test "help lists every interface and exits 0" {
  run "$REPO/bootstrap.sh" --help
  [ "$status" -eq 0 ]
  for w in --audit --dry-run --apply --validate --resume --configure student developer devops ai-developer devops-ai; do
    [[ "$output" == *"$w"* ]]
  done
}

@test "usage errors exit 2" {
  run "$REPO/bootstrap.sh" --bogus;                              [ "$status" -eq 2 ]
  run "$REPO/bootstrap.sh" --profile nope --dry-run;             [ "$status" -eq 2 ]
  run "$REPO/bootstrap.sh" --profile student --dry-run --apply;  [ "$status" -eq 2 ]
  run "$REPO/bootstrap.sh";                                      [ "$status" -eq 2 ]
}

@test "no terminal and no profile gives usage error, not a hang" {
  run "$REPO/bootstrap.sh" --apply </dev/null
  [ "$status" -eq 2 ]
}

@test "profile selection: student excludes devops and ai tooling" {
  run "$REPO/bootstrap.sh" --profile student --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" != *"powershell"* ]]
  [[ "$output" != *"ollama"* ]]
  [[ "$output" == *"ms-python.python"* ]]
}

@test "profile selection: devops adds powershell/shellcheck/bats, not ollama" {
  run "$REPO/bootstrap.sh" --profile devops --dry-run
  [[ "$output" == *"powershell"* && "$output" == *"shellcheck"* && "$output" == *"bats-core"* ]]
  [[ "$output" != *"ollama"* ]]
  [[ "$output" == *"ms-vscode.powershell"* ]]
}

@test "profile selection: ai-developer adds ollama only" {
  run "$REPO/bootstrap.sh" --profile ai-developer --dry-run
  [[ "$output" == *"ollama-app"* ]]
  [[ "$output" != *"powershell"* ]]
}

@test "profile selection: devops-ai has both; copilot only when requested" {
  run "$REPO/bootstrap.sh" --profile devops-ai --dry-run
  [[ "$output" == *"ollama-app"* && "$output" == *"powershell"* ]]
  [[ "$output" != *"copilot-cli"* && "$output" != *"github.copilot"* ]]
  run "$REPO/bootstrap.sh" --profile devops-ai --dry-run --with-copilot-cli --with-copilot-ext
  [[ "$output" == *"copilot-cli"* && "$output" == *"github.copilot-chat"* ]]
}

@test "dependency ordering: clt < homebrew < shellenv < packages < python < extensions" {
  run "$REPO/bootstrap.sh" --profile developer --dry-run
  local prev=0 s pos
  for s in clt homebrew shellenv packages python extensions; do
    pos="$(printf '%s\n' "$output" | grep -n "== Stage: $s" | cut -d: -f1)"
    [ -n "$pos" ]; [ "$pos" -gt "$prev" ]; prev="$pos"
  done
}

@test "dry-run changes nothing: no state dir, no calls, no shell files" {
  install_fake_brew "$FAKEBIN"
  run "$REPO/bootstrap.sh" --profile devops-ai --dry-run
  [ "$status" -eq 0 ]
  [ ! -e "$WS_STATE_DIR" ]
  [ ! -s "$CALLS" ] || ! grep -qE 'bundle|install|write' "$CALLS"
  [ -z "$(ls -A "$HOME")" ]
}

@test "existing installations are detected and preserved" {
  install_all_fakes; install_fake_brew "$FAKEBIN"
  run "$REPO/bootstrap.sh" --profile devops-ai --dry-run
  [[ "$output" == *"nothing to install"* ]]
  [[ "$output" == *"preserved  : jq"* ]]
}

@test "apply without approval installs nothing and exits 4" {
  install_fake_brew "$FAKEBIN"
  run "$REPO/bootstrap.sh" --profile developer --apply </dev/null
  [ "$status" -eq 4 ]
  ! grep -q bundle "$CALLS"
}

@test "apply with --approve-packages uses --no-upgrade and never sudo" {
  install_fake_brew "$FAKEBIN"
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 0 ]
  grep -q 'bundle .*--no-upgrade' "$CALLS"
  ! grep -q '^sudo' "$CALLS"
}

@test "idempotency: second apply performs no installs" {
  install_fake_brew "$FAKEBIN"
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 0 ]
  local first; first="$(grep -c bundle "$CALLS")"
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 0 ]
  [ "$(grep -c bundle "$CALLS")" -eq "$first" ]
  [[ "$output" == *"all packages already present"* ]]
}

@test "failure handling: bounded retries then exit 1 with resume guidance" {
  install_fake_brew "$FAKEBIN"
  export FAKE_BREW_FAIL="$SANDBOX/allow"   # fails until this file exists
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 1 ]
  [ "$(grep -c bundle "$CALLS")" -eq 3 ]
  [[ "$output" == *"--resume"* ]]
}

@test "resume skips completed stages and finishes" {
  install_fake_brew "$FAKEBIN"
  export FAKE_BREW_FAIL="$SANDBOX/allow"
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 1 ]
  grep -qx clt "$WS_STATE_DIR/checkpoint"; ! grep -qx packages "$WS_STATE_DIR/checkpoint"
  touch "$SANDBOX/allow"
  run "$REPO/bootstrap.sh" --resume --approve-packages </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"skip (already done): clt"* ]]
  grep -qx packages "$WS_STATE_DIR/checkpoint"
}

@test "missing Command Line Tools is a blocked exit (5) with guidance" {
  export FAKE_NO_CLT=1
  run "$REPO/bootstrap.sh" --profile developer --apply --approve-packages </dev/null
  [ "$status" -eq 5 ]
  [[ "$output" == *"xcode-select --install"* ]]
}

@test "shell config: declined => untouched; approved => single managed block with backup" {
  install_fake_brew "$SANDBOX/no-brew/bin"            # brew exists but is NOT on PATH
  install_all_fakes
  echo "# user content" >"$HOME/.zprofile"
  run "$REPO/bootstrap.sh" --profile student --apply --approve-packages </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.zprofile")" = "# user content" ]    # no TTY => no consent
  WS_TEST_ANSWER=y run "$REPO/bootstrap.sh" --profile student --apply --approve-packages
  WS_TEST_ANSWER=y run "$REPO/bootstrap.sh" --profile student --apply --approve-packages
  [ "$(grep -c 'macos-devops-workstation (managed) >>>' "$HOME/.zprofile")" -eq 1 ]
  grep -q '# user content' "$HOME/.zprofile"
  ls "$WS_STATE_DIR"/backups/.zprofile.*.bak
}

@test "approve-shell approves only the shell block, not packages" {
  install_fake_brew "$SANDBOX/no-brew/bin"; install_all_fakes
  run "$REPO/bootstrap.sh" --profile student --apply --approve-packages --approve-shell </dev/null
  [ "$status" -eq 0 ]
  grep -q 'macos-devops-workstation (managed) >>>' "$HOME/.zprofile"
  rm -rf "$WS_STATE_DIR" "$HOME/.zprofile"; rm -f "$FAKEBIN/rg"
  run "$REPO/bootstrap.sh" --profile student --apply --approve-shell </dev/null
  [ "$status" -eq 4 ]
}

@test "unsupported platform exits 3 for every action" {
  export WS_FAKE_UNAME=Linux
  for a in "--audit" "--profile student --dry-run" "--validate" "--configure ssh"; do
    # shellcheck disable=SC2086
    run "$REPO/bootstrap.sh" $a; [ "$status" -eq 3 ]
  done
}

@test "audit works on a bare system PATH (clean-machine assumption)" {
  export PATH="$FAKEBIN:/usr/bin:/bin:/usr/sbin:/sbin"
  export WS_AUDIT_NO_WRITE=1
  run "$REPO/bootstrap.sh" --audit
  [ "$status" -eq 0 ]
  [[ "$output" == *"Homebrew"*"MISSING"* || "$output" == *"MISSING"*"Homebrew"* ]]
}

@test "bootstrap runs under the stock /bin/bash 3.2" {
  run /bin/bash "$REPO/bootstrap.sh" --profile student --dry-run
  [ "$status" -eq 0 ]
}
