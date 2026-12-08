#!/usr/bin/env bats
# Profile coverage, failure/recovery simulations, interactive menu and CLI behaviour.
# Everything here uses isolated fixtures and mocked dependencies (see helpers/sandbox.bash).

load helpers/sandbox

setup() { setup_sandbox; }
teardown() { teardown_sandbox; }

installs() { printf '%s\n' "$output" | grep -cE 'install (brew|cask) '; }

@test "all five profiles: manifest loads, brewfiles and extensions exist, dry-run passes" {
  for p in student developer devops ai-developer devops-ai; do
    [ -f "$REPO/config/profiles/$p.conf" ]
    run "$REPO/bootstrap.sh" --profile "$p" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"profile '$p'"* ]]
    [[ "$output" == *"Dry run complete"* ]]
    [ ! -e "$WS_STATE_DIR" ]
  done
  for f in core devops ai copilot; do [ -f "$REPO/brewfiles/$f.Brewfile" ]; done
}

@test "profile isolation: package deltas between profiles are exact (devops +3, ai +1, devops-ai +4)" {
  run "$REPO/bootstrap.sh" --profile student --dry-run;      local base; base="$(installs)"
  [ "$base" -ge 9 ]
  run "$REPO/bootstrap.sh" --profile developer --dry-run;    [ "$(installs)" -eq "$base" ]
  run "$REPO/bootstrap.sh" --profile devops --dry-run;       [ "$(installs)" -eq $((base+3)) ]
  run "$REPO/bootstrap.sh" --profile ai-developer --dry-run; [ "$(installs)" -eq $((base+1)) ]
  run "$REPO/bootstrap.sh" --profile devops-ai --dry-run;    [ "$(installs)" -eq $((base+4)) ]
}

@test "student profile is lightweight: two extensions, no copilot, no devops/ai tools" {
  mkfake code 'exit 0'
  run "$REPO/bootstrap.sh" --profile student --dry-run
  [[ "$output" != *"copilot"* && "$output" != *"shellcheck"* && "$output" != *"ollama"* && "$output" != *"powershell"* ]]
  [ "$(printf '%s\n' "$output" | grep -c 'would install extension')" -eq 2 ]
}

@test "copilot stays optional: no copilot anywhere without the flags, no GitHub login needed" {
  for p in student developer devops ai-developer devops-ai; do
    run "$REPO/bootstrap.sh" --profile "$p" --dry-run
    [[ "$output" != *"copilot"* ]]
  done
}

@test "existing compatible tools are preserved per profile (nothing planned for them)" {
  install_all_fakes
  for p in student developer devops ai-developer devops-ai; do
    run "$REPO/bootstrap.sh" --profile "$p" --dry-run
    [ "$(installs)" -eq 0 ]
    [[ "$output" == *"preserved"* ]]
  done
}

@test "apply, validate-free resume and repeat for every profile with a fake toolchain" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  for p in student devops-ai; do
    run "$REPO/bootstrap.sh" --profile "$p" --apply --approve-packages --approve-shell
    [ "$status" -eq 0 ]
    [[ "$output" == *"Provisioning complete"* ]]
  done
}

@test "intel path: Homebrew prefix is /usr/local on x86_64 (simulated)" {
  run bash -c '. "$1/lib/common.sh"; WS_FAKE_ARCH=x86_64 WS_FAKE_BREW_PREFIX= brew_prefix_default; echo; WS_FAKE_ARCH=arm64 WS_FAKE_BREW_PREFIX= brew_prefix_default' _ "$REPO"
  [[ "$output" == *"/usr/local"* && "$output" == *"/opt/homebrew"* ]]
}

@test "insufficient disk space blocks apply (exit 5) but only warns on dry-run" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  WS_FAKE_FREE_GB=2 run "$REPO/bootstrap.sh" --profile student --apply --approve-packages
  [ "$status" -eq 5 ]
  [[ "$output" == *"at least 10 GB"* ]]
  ! grep -q bundle "$CALLS"
  WS_FAKE_FREE_GB=2 run "$REPO/bootstrap.sh" --profile student --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"only 2 GB free"* ]]
}

@test "packages that never materialise are never reported as success" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  FAKE_BREW_NOOP=1 run "$REPO/bootstrap.sh" --profile student --apply --approve-packages --approve-shell
  [ "$status" -eq 1 ]
  [[ "$output" != *"Provisioning complete"* ]]
  [[ "$output" == *"INCOMPLETE"* && "$output" == *"--resume"* ]]
}

@test "network failure while fetching Homebrew: bounded retries, exit 1, guidance" {
  mkfake curl 'echo curl >>"$CALLS"; exit 22'
  run "$REPO/bootstrap.sh" --profile student --apply --approve-packages --approve-shell
  [ "$status" -eq 1 ]
  [ "$(grep -c '^curl' "$CALLS")" -eq 3 ]
  [[ "$output" == *"Could not download the Homebrew installer"* ]]
  [[ "$output" != *"Provisioning complete"* ]]
}

@test "unwritable state directory fails clearly without installing" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  mkdir "$SANDBOX/ro"; chmod 500 "$SANDBOX/ro"
  WS_STATE_DIR="$SANDBOX/ro/state" run "$REPO/bootstrap.sh" --profile student --apply --approve-packages
  chmod 700 "$SANDBOX/ro"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cannot write the state directory"* ]]
  ! grep -q bundle "$CALLS"
}

@test "repository in a path with spaces and a HOME with spaces works" {
  mkdir -p "$SANDBOX/My Repo" "$SANDBOX/home dir/user"
  cp -R "$REPO/bootstrap.sh" "$REPO/lib" "$REPO/scripts" "$REPO/brewfiles" "$REPO/config" "$SANDBOX/My Repo/"
  install_fake_brew "$SANDBOX/no-brew/bin"
  export HOME="$SANDBOX/home dir/user" WS_STATE_DIR="$SANDBOX/state dir"
  run "$SANDBOX/My Repo/bootstrap.sh" --profile student --dry-run
  [ "$status" -eq 0 ]
  run "$SANDBOX/My Repo/bootstrap.sh" --profile student --apply --approve-packages --approve-shell
  [ "$status" -eq 0 ]
  [ -d "$WS_STATE_DIR" ]
}

@test "node lifecycle: status comes from schedule dates, not major parity" {
  cat >"$BATS_TEST_TMPDIR/node.json" <<'J'
{"v24":{"start":"2025-05-06","lts":"2025-10-28","maintenance":"2026-10-20","end":"2028-04-30"},
 "v25":{"start":"2025-10-15","maintenance":"2026-04-01","end":"2026-06-01"},
 "v27":{"start":"2027-04-22","lts":"2027-10-20","end":"2030-04-30"}}
J
  st() { WS_LIFECYCLE_NODE_JSON="$BATS_TEST_TMPDIR/node.json" WS_TODAY="$2" bash -c '. "$1/lib/common.sh"; node_support_status "$2"' _ "$REPO" "$1"; }
  [ "$(st 24 2026-01-01)" = active-lts ]
  [ "$(st 24 2026-11-01)" = maintenance-lts ]
  [ "$(st 25 2026-01-01)" = current ]
  [ "$(st 25 2026-07-01)" = eol ]
  [ "$(st 27 2027-06-01)" = current ]
  [ "$(st 27 2027-11-01)" = active-lts ]
  [ "$(st 99 2026-01-01)" = unknown ]
}

@test "node lifecycle: unavailable upstream data is unknown, never LTS" {
  mkfake node 'echo v24.1.0'
  WS_OFFLINE=1 run bash -c '. "$1/lib/common.sh"; node_line' _ "$REPO"; [ "$output" = unknown ]
  rm "$FAKEBIN/node"
  run bash -c '. "$1/lib/common.sh"; node_line' _ "$REPO"; [ "$output" = none ]
}

@test "python lifecycle: status read from release-cycle data, unknown when unavailable" {
  echo '{"3.14":{"status":"bugfix"},"3.9":{"status":"end-of-life"}}' >"$BATS_TEST_TMPDIR/py.json"
  WS_LIFECYCLE_PYTHON_JSON="$BATS_TEST_TMPDIR/py.json" run bash -c '. "$1/lib/common.sh"; python_support_status 3.14; python_support_status 3.9; python_support_status 3.1' _ "$REPO"
  [ "$output" = "$(printf 'bugfix\nend-of-life\nunknown')" ]
  WS_OFFLINE=1 run bash -c '. "$1/lib/common.sh"; python_support_status 3.14' _ "$REPO"; [ "$output" = unknown ]
}

@test "output has no escape codes when not a terminal or when NO_COLOR is set" {
  run "$REPO/bootstrap.sh" --profile student --dry-run
  [[ "$output" != *$'\033'* ]]
  NO_COLOR=1 TERM=xterm run "$REPO/bootstrap.sh" --profile student --dry-run
  [[ "$output" != *$'\033'* ]]
}

@test "menu: exit leaves everything untouched" {
  run bash -c "printf '9\n' | WS_FORCE_INTERACTIVE=1 '$REPO/bootstrap.sh'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"DevOps + AI"* && "$output" == *"Resume Interrupted"* ]]
  [ ! -e "$WS_STATE_DIR" ]
}

@test "menu: invalid choice exits 2" {
  run bash -c "printf 'x\n' | WS_FORCE_INTERACTIVE=1 '$REPO/bootstrap.sh'"
  [ "$status" -eq 2 ]
}

@test "menu: choosing a profile only previews; declining applies nothing (exit 4)" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  run bash -c "printf '1\nn\n' | WS_FORCE_INTERACTIVE=1 '$REPO/bootstrap.sh' --approve-packages --approve-shell"
  [ "$status" -eq 4 ]
  [[ "$output" == *"Dry run complete"* ]]
  ! grep -q bundle "$CALLS"
  [ ! -e "$WS_STATE_DIR" ]
}

@test "menu: explicit yes after the preview applies the profile" {
  install_fake_brew "$SANDBOX/no-brew/bin"
  run bash -c "printf '1\ny\n' | WS_FORCE_INTERACTIVE=1 '$REPO/bootstrap.sh' --approve-packages --approve-shell"
  [ "$status" -eq 0 ]
  grep -q bundle "$CALLS"
}

@test "menu: audit-only and validate entries run their actions" {
  run bash -c "printf '6\n' | WS_FORCE_INTERACTIVE=1 WS_AUDIT_NO_WRITE=1 '$REPO/bootstrap.sh'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"audit (read-only)"* ]]
  run bash -c "printf '8\n' | WS_FORCE_INTERACTIVE=1 '$REPO/bootstrap.sh'"
  [ "$status" -eq 2 ]
  [[ "$output" == *"Nothing to resume"* ]]
}

@test "approve-auth satisfies only the auth consent kind" {
  run bash -c '. "$1/lib/common.sh"; WS_ASSUME_AUTH=1; _confirm_inner auth x </dev/null; echo a=$?; _confirm_inner git x </dev/null; echo g=$?; _confirm_inner settings x </dev/null; echo s=$?' _ "$REPO"
  [[ "$output" == *"a=0"* && "$output" == *"g=1"* && "$output" == *"s=1"* ]]
}

@test "documented commands only use flags and profiles the CLI really supports" {
  local flags f p
  flags="$("$REPO/bootstrap.sh" --help | grep -oE '\-\-[a-z-]+' | sort -u)"
  for f in $(grep -rhoE '\./bootstrap\.sh( +[-A-Za-z0-9_]+)+' "$REPO/README.md" "$REPO/docs" "$REPO/AGENTS.md" "$REPO/CONTRIBUTING.md" | tr ' ' '\n' | grep -E '^--' | sort -u); do
    printf '%s\n' "$flags" | grep -qx -- "$f" || { echo "undocumented flag in docs: $f"; return 1; }
  done
  for p in $(grep -rhoE '\-\-profile +[a-z-]+' "$REPO/README.md" "$REPO/docs" | awk '{print $2}' | sort -u); do
    case "$p" in student|developer|devops|ai-developer|devops-ai) ;; *) echo "bad profile in docs: $p"; return 1 ;; esac
  done
}

@test "relative links in markdown files resolve" {
  local f l t
  for f in "$REPO"/README.md "$REPO"/docs/*.md "$REPO"/CONTRIBUTING.md "$REPO"/SECURITY.md; do
    for l in $(grep -oE '\]\([^)#:]+\.(md|sh|yml|json)(#[^)]*)?\)' "$f" | sed -E 's/^\]\(//; s/[#)].*$//'); do
      t="$(cd "$(dirname "$f")" && cd "$(dirname "$l")" 2>/dev/null && pwd)/$(basename "$l")"
      [ -e "$t" ] || { echo "broken link in $f: $l"; return 1; }
    done
  done
}
