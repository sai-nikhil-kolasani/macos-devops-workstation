#!/usr/bin/env bash
# SSH client readiness and optional key generation (consent required).
# Never reads private key contents, never uploads keys, never connects to hosts.
# shellcheck disable=SC1091,SC2088

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"

configure_ssh() {
  have ssh || die "$EX_BLOCKED" "ssh client not found"
  log_step "SSH setup ($([ "$WS_DRY_RUN" = 1 ] && echo 'preview only' || echo 'interactive'))"
  local d="$HOME/.ssh" p
  if [ -d "$d" ]; then
    p="$(stat -f %Lp "$d" 2>/dev/null)"
    if [ "$p" = 700 ]; then log_ok "~/.ssh permissions are 700"
    elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer: chmod 700 ~/.ssh (currently $p)"
    elif confirm ssh "Set ~/.ssh permissions to 700 (currently $p)?"; then chmod 700 "$d" && log_ok "fixed"; fi
  elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer to create ~/.ssh with mode 700"
  elif confirm ssh "Create ~/.ssh with mode 700?"; then mkdir -p "$d" && chmod 700 "$d"; fi

  if ssh -G localhost >/dev/null 2>&1; then log_ok "ssh configuration parses (no connection made)"; else log_warn "ssh configuration has errors: run 'ssh -G localhost'"; fi

  local key="$d/id_ed25519"
  if [ -e "$key" ]; then log_ok "an ed25519 identity already exists (preserved; contents not read)"
  elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer: ssh-keygen -t ed25519 (passphrase set by you)"
  elif confirm ssh "Generate a new ed25519 key at ~/.ssh/id_ed25519? You will be asked for a passphrase (recommended)."; then
    mkdir -p "$d" && chmod 700 "$d"
    ssh-keygen -t ed25519 -f "$key" -C "workstation-key" && log_ok "key created. Public key: ~/.ssh/id_ed25519.pub (upload only if you choose to)"
  fi

  local cfg="$d/config"
  if managed_block_present "$cfg" || grep -qi '^[[:space:]]*UseKeychain' "$cfg" 2>/dev/null; then log_ok "agent/Keychain config already present (preserved)"
  elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer a managed block in ~/.ssh/config: AddKeysToAgent yes, UseKeychain yes"
  elif confirm ssh "Add a managed block to ~/.ssh/config (AddKeysToAgent, UseKeychain)? A backup is made."; then
    mkdir -p "$d" && chmod 700 "$d"
    managed_block_apply "$cfg" "Host *
  AddKeysToAgent yes
  UseKeychain yes"
    chmod 600 "$cfg"; log_ok "ssh config updated"
  fi
  log_info "To load your key: ssh-add --apple-use-keychain ~/.ssh/id_ed25519"
  log_info "Upload the PUBLIC key yourself (e.g. gh ssh-key add ~/.ssh/id_ed25519.pub). Not automated."
  log_info "External SSH connectivity: NOT TESTED (no authorized server)."
}
