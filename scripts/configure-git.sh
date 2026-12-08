#!/usr/bin/env bash
# Interactive Git / GitHub setup. Nothing is written without approval.
# Never uploads SSH keys, never authenticates extra accounts, never commits or pushes.
# shellcheck disable=SC1091

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"

ask() { # prompt -> stdout (empty when not interactive)
  local a=""; if [ -t 0 ]; then printf '  > %s: ' "$1" >&2; read -r a; fi; printf '%s' "$a"
}

configure_git() {
  have git || die "$EX_BLOCKED" "git not found. Install Xcode Command Line Tools first."
  log_step "Git & GitHub setup ($([ "$WS_DRY_RUN" = 1 ] && echo 'preview only' || echo 'interactive'))"
  log_info "Git commit identity, GitHub CLI login, Copilot CLI login and SSH keys are four separate things (see docs/git-github.md)."

  local cur_name cur_email; cur_name="$(git config --global user.name 2>/dev/null)"; cur_email="$(git config --global user.email 2>/dev/null)"
  if [ -n "$cur_name" ] && [ -n "$cur_email" ]; then log_ok "global commit identity already set (preserved, not shown)"
  elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would ask for a commit name/email and set them globally after approval"
  else
    local n e; n="$(ask 'Commit name (blank to skip)')"; e="$(ask 'Commit email, e.g. you@example.com (blank to skip)')"
    if [ -n "$n" ] && [ -n "$e" ] && confirm git "Set global git user.name/user.email?"; then
      git config --global user.name "$n" && git config --global user.email "$e" && log_ok "global identity set"
    else log_info "identity not changed"; fi
  fi

  local helper; helper="$(git config --global credential.helper 2>/dev/null)"
  if [ -n "$helper" ]; then log_ok "credential helper already configured (preserved)"
  elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer: git config --global credential.helper osxkeychain"
  elif confirm git "Store HTTPS credentials in the macOS Keychain (credential.helper osxkeychain)?"; then
    git config --global credential.helper osxkeychain && log_ok "osxkeychain helper set"
  fi

  if [ -z "$(git config --global init.defaultBranch 2>/dev/null)" ]; then
    if [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer: git config --global init.defaultBranch main"
    elif confirm git "Use 'main' as the default branch for new repositories?"; then git config --global init.defaultBranch main; fi
  fi

  if have gh; then
    if gh auth status >/dev/null 2>&1; then log_ok "GitHub CLI is authenticated (account not shown)"
    elif [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer: gh auth login (interactive browser/device flow)"
    elif confirm auth "Run 'gh auth login' now? (interactive; opens GitHub in your browser)"; then
      if [ -t 0 ]; then gh auth login
      else
        # No terminal (assistant session): official browser/device flow; enter the printed code on github.com.
        log_info "Copy the one-time code shown below into the browser page that opens (github.com/login/device)."
        # A throwaway GIT_CONFIG_GLOBAL keeps gh from editing your real global Git config (credential helper is offered separately).
        local scratch rc; scratch="$(mktemp "${TMPDIR:-/tmp}/ws-gitcfg.XXXXXX")"
        printf '\n' | GIT_CONFIG_GLOBAL="$scratch" gh auth login --hostname github.com --git-protocol https --web; rc=$?
        rm -f "$scratch"; [ $rc -eq 0 ] || log_warn "gh auth login did not complete (rc=$rc); run it again or use: gh auth login in a Terminal window"
      fi
    else log_info "skipped. Later: gh auth login"; fi
  else log_warn "gh not installed (profile install provides it)"; fi
  log_info "Copilot CLI: authenticate separately by running 'copilot' and using /login (requires a Copilot licence). Not automated."
  log_info "Repo-specific identity: inside a repo run  git config user.email 'you@example.com'  (local, not --global)."
}
