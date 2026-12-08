#!/usr/bin/env bash
# Shared Bats helper: builds an isolated HOME, state dir and fake toolchain so
# tests never touch the real workstation. Privileged/destructive commands
# (brew, code, uv, defaults, xcode-select, sudo) are mocked and logged.

setup_sandbox() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SANDBOX="$(mktemp -d "${BATS_TMPDIR:-/tmp}/ws-test.XXXXXX")"
  export HOME="$SANDBOX/home"; mkdir -p "$HOME"
  export WS_STATE_DIR="$SANDBOX/state"
  export WS_TESTING=1 WS_RETRY_DELAY=0 WS_RETRIES=3
  export WS_APPS_DIR="$SANDBOX/no-apps"
  export WS_FAKE_BREW_PREFIX="$SANDBOX/no-brew"
  FAKEBIN="$SANDBOX/bin"; mkdir -p "$FAKEBIN"
  export CALLS="$SANDBOX/calls.log"; : >"$CALLS"
  export FAKEBIN REPO SANDBOX
  export PATH="$FAKEBIN:/usr/bin:/bin:/usr/sbin:/sbin"
  mkfake xcode-select 'if [ "$1" = "-p" ]; then [ -n "$FAKE_NO_CLT" ] && exit 2; echo /fake/clt; fi'
  mkfake defaults 'if [ "$1" = write ]; then echo "defaults $*" >>"$CALLS"; exit 0; fi; exit 1'
  mkfake sudo 'echo "sudo $*" >>"$CALLS"; exit 1'
}

teardown_sandbox() { rm -rf "$SANDBOX"; }

mkfake() { # name body
  printf '#!/bin/bash\n%s\n' "$2" >"$FAKEBIN/$1"; chmod +x "$FAKEBIN/$1"
}

# Fake brew: logs calls; "bundle" materialises fake binaries for each entry.
install_fake_brew() { # dir
  local dir="$1"; mkdir -p "$dir"
  cat >"$dir/brew" <<'EOS'
#!/bin/bash
echo "brew $*" >>"$CALLS"
case "$1" in
  --version) echo "Homebrew 9.9.9" ;;
  shellenv) echo "export WS_FAKE_SHELLENV=1" ;;
  list) exit 1 ;;
  bundle)
    [ -n "$FAKE_BREW_FAIL" ] && [ ! -f "$FAKE_BREW_FAIL" ] && exit 1
    [ -n "$FAKE_BREW_NOOP" ] && exit 0
    f="${3}"
    while IFS= read -r line; do
      n="$(printf '%s' "$line" | sed -nE 's/^(brew|cask) "([^"]+)".*/\2/p')"; [ -z "$n" ] && continue
      cmd="$(grep -hF "\"$n\"" "$REPO"/brewfiles/*.Brewfile | sed -nE 's/.*cmd=([^ ]+).*/\1/p' | head -n1)"
      [ -n "$cmd" ] && printf '#!/bin/bash\necho "%s fake"\n' "$cmd" >"$FAKEBIN/$cmd" && chmod +x "$FAKEBIN/$cmd"
    done <"$f" ;;
esac
EOS
  chmod +x "$dir/brew"
}

# Make every tool of every profile appear present.
install_all_fakes() {
  local c
  for c in gh uv node npm wget tree rg fzf bat pwsh shellcheck bats ollama code; do mkfake "$c" "echo $c fake"; done
}
