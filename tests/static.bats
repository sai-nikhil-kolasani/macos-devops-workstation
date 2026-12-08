#!/usr/bin/env bats
# Static checks: syntax, ShellCheck, Bash 3.2 compatibility, privacy and scope hygiene.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

shell_files() { ls "$REPO"/bootstrap.sh "$REPO"/lib/*.sh "$REPO"/scripts/*.sh "$REPO"/tests/helpers/*.bash; }
publishable() {
  find "$REPO" -type f -not -path '*/.git/*' -not -path '*/.state/*' -not -name '.DS_Store' -not -name 'static.bats' -not -name 'safety.bats'
}

@test "every shell file passes bash -n" {
  for f in $(shell_files); do /bin/bash -n "$f"; done
}

@test "shellcheck passes" {
  command -v shellcheck >/dev/null || skip "shellcheck not installed"
  # shellcheck disable=SC2046
  shellcheck -x -S warning $(shell_files)
}

@test "no Bash 4+ features (stock macOS ships Bash 3.2)" {
  # shellcheck disable=SC2046
  run grep -nE 'declare -A|mapfile|readarray|\$\{[A-Za-z_]+(,,|\^\^)\}|\|&|coproc' $(shell_files)
  [ "$status" -ne 0 ]
}

@test "bootstrap entry point needs nothing beyond stock macOS" {
  run grep -nE '^[^#]*\b(python3|jq|node|npm|pwsh|gh|brew)\b' "$REPO/bootstrap.sh"
  [ "$status" -ne 0 ]
}

@test "no machine-specific paths, emails, tokens or private keys in publishable files" {
  # shellcheck disable=SC2046
  run grep -rInE '/Users/[A-Za-z0-9._-]+|/home/[a-z]+/|[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.(com|org|net|io)|gh[pousr]_[A-Za-z0-9]{20,}|BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}' $(publishable)
  local bad; bad="$(printf '%s\n' "$output" | grep -vE '@example\.(com|org)|noreply\.github\.com' || true)"
  [ -z "$bad" ]
}

@test "scope: no excluded infrastructure tooling in manifests or scripts" {
  run grep -rniE '\b(docker|kubectl|kubernetes|helm|terraform|ansible|minikube|awscli|azure-cli|gcloud)\b' "$REPO"/brewfiles "$REPO"/lib "$REPO"/scripts "$REPO"/bootstrap.sh "$REPO"/config
  [ "$status" -ne 0 ]
}

@test "runtime artifacts are git-ignored" {
  cd "$REPO"
  [ -d .git ] || skip "not a git repository"
  run git check-ignore .state/logs/run.log .state/checkpoint x.log y.bak
  [ "$status" -eq 0 ]
}

@test "dangerous commands are absent from scripts" {
  run grep -nE 'rm -rf /|csrutil disable|spctl --master-disable|--master-disable|sudo brew|NOPASSWD|curl[^|]*\|[[:space:]]*(ba)?sh' "$REPO"/bootstrap.sh "$REPO"/lib/*.sh "$REPO"/scripts/*.sh
  [ "$status" -ne 0 ]
}

@test "LICENSE is the unmodified MIT text with the confirmed copyright line" {
  [ -f "$REPO/LICENSE" ]
  head -n1 "$REPO/LICENSE" | grep -qx 'MIT License'
  grep -qF 'Copyright (c) 2026 nikhil-kolasani' "$REPO/LICENSE"
  grep -qF 'Permission is hereby granted, free of charge, to any person obtaining a copy' "$REPO/LICENSE"
  grep -qF 'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND' "$REPO/LICENSE"
}

@test "CI workflows: minimal permissions and every action pinned to a full commit SHA" {
  for f in "$REPO"/.github/workflows/*.yml; do
    grep -qE '^permissions:' "$f"
    if grep -E '^\s*-?\s*uses:' "$f" | grep -vE '@[0-9a-f]{40}( |$)'; then echo "unpinned action in $f"; return 1; fi
  done
}

@test "no personal or employer identifiers in the publishable file set (including hidden files)" {
  [ -z "${CI:-}" ] || skip "CI runner account name (for example \"runner\") is not a personal identifier"
  local pat; pat="$(whoami)"
  # shellcheck disable=SC2046
  run grep -rIiF -e "$pat" $(publishable)
  [ "$status" -ne 0 ]
}
