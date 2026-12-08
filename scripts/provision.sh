#!/usr/bin/env bash
# Provisioning engine: plan + ordered, idempotent stages.
# Stage order is the dependency order: clt -> homebrew -> shellenv -> packages -> python -> extensions.
# shellcheck disable=SC1091

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"

STAGES="clt homebrew shellenv packages python extensions"
WS_WITH_COPILOT_CLI="${WS_WITH_COPILOT_CLI:-0}"
WS_WITH_COPILOT_EXT="${WS_WITH_COPILOT_EXT:-0}"
WS_RESUME="${WS_RESUME:-0}"
HOMEBREW_INSTALL_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

# Like run(), but streams redacted output (for long installs).
run_stream() {
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would run: $*"; return 0; fi
  log_info "run: $*"
  "$@" 2>&1 | redact | tee -a "$WS_LOG_FILE"
  return "${PIPESTATUS[0]}"
}

brew_bin() {
  local b; b="$(tool_path brew)" && { printf '%s' "$b"; return 0; }
  b="$(brew_prefix_default)/bin/brew"
  [ -x "$b" ] && { printf '%s' "$b"; return 0; }
  return 1
}

brew_env() { export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_ENV_HINTS=1; }

profile_brewfiles() { # name list incl. optional copilot
  local f out="$PROFILE_BREWFILES"
  [ "$WS_WITH_COPILOT_CLI" = "1" ] && out="$out copilot"
  printf '%s' "$out"
}

# brewfile_entries <name> -> kind|name|cmd|app
brewfile_entries() {
  sed -nE 's/^(brew|cask)[[:space:]]+"([^"]+)"[[:space:]]*(#[[:space:]]*(.*))?$/\1|\2|\4/p' \
    "$WS_ROOT/brewfiles/$1.Brewfile" | while IFS='|' read -r kind name meta; do
      local cmd app
      cmd="$(printf '%s' "$meta" | sed -nE 's/.*cmd=([^ ]+).*/\1/p')"
      app="$(printf '%s' "$meta" | sed -nE 's/.*app=(.*)$/\1/p')"
      printf '%s|%s|%s|%s\n' "$kind" "$name" "$cmd" "$app"
    done
}

entry_present() { # kind name cmd app
  local kind="$1" name="$2" cmd="$3" app="$4"
  [ -n "$cmd" ] && tool_path "$cmd" >/dev/null && return 0
  if [ -n "$app" ] && { [ -d "${WS_APPS_DIR:-/Applications}/$app" ] || [ -d "$HOME/Applications/$app" ]; }; then return 0; fi
  local b; b="$(brew_bin)" || return 1
  if [ "$kind" = cask ]; then "$b" list --cask "$name" >/dev/null 2>&1; else "$b" list --formula "$name" >/dev/null 2>&1; fi
}

# missing_entries: prints "kind|name" for every Brewfile entry not already present.
missing_entries() {
  local bf kind name cmd app
  for bf in $(profile_brewfiles); do
    brewfile_entries "$bf" | while IFS='|' read -r kind name cmd app; do
      entry_present "$kind" "$name" "$cmd" "$app" || printf '%s|%s\n' "$kind" "$name"
    done
  done
}

code_bin() {
  tool_path code && return 0
  local c="${WS_APPS_DIR:-/Applications}/Visual Studio Code.app/Contents/Resources/app/bin/code"
  [ -x "$c" ] && { printf '%s' "$c"; return 0; }
  return 1
}

# ---------- plan ----------
show_plan() {
  log_step "Plan: profile '$PROFILE_NAME' — $PROFILE_DESC"
  log_info "mode: $([ "$WS_DRY_RUN" = 1 ] && echo 'DRY RUN (nothing will be changed)' || echo APPLY)"
  if xcode-select -p >/dev/null 2>&1; then log_info "clt        : present (preserved)"; else log_info "clt        : MISSING -> manual: xcode-select --install"; fi
  if brew_bin >/dev/null; then log_info "homebrew   : present (preserved, no upgrade)"; else log_info "homebrew   : will install via official installer (asks for your password)"; fi
  log_info "shellenv   : managed block in ~/.zprofile only if brew is not already on PATH (needs your approval)"
  local m; m="$(missing_entries)"
  if [ -z "$m" ]; then log_info "packages   : nothing to install"; else
    printf '%s\n' "$m" | while IFS='|' read -r k n; do log_info "packages   : install $k $n"; done
  fi
  local bf kind name cmd app
  for bf in $(profile_brewfiles); do
    brewfile_entries "$bf" | while IFS='|' read -r kind name cmd app; do
      entry_present "$kind" "$name" "$cmd" "$app" && log_info "preserved  : $name"
    done
  done
  log_info "python     : uv-managed Python installed only if none exists"
  log_info "extensions : $(profile_extensions | tr '\n' ' ')"
  log_info "not done   : no upgrades, no model downloads, no settings/Git/SSH changes (separate --configure steps)"
}

profile_extensions() {
  local e out="$PROFILE_EXTENSIONS"
  [ "$WS_WITH_COPILOT_EXT" = "1" ] && out="$out github.copilot-chat"
  for e in $out; do echo "$e"; done
}

# ---------- stages ----------
stage_clt() {
  if xcode-select -p >/dev/null 2>&1; then log_ok "Xcode Command Line Tools present"; return 0; fi
  log_error "Xcode Command Line Tools are missing."
  log_info "Run 'xcode-select --install', finish the Apple installer dialog, then: ./bootstrap.sh --resume"
  return "$EX_BLOCKED"
}

stage_homebrew() {
  local b
  if b="$(brew_bin)"; then log_ok "Homebrew present: $("$b" --version 2>/dev/null | head -n1)"; return 0; fi
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would install Homebrew from the official installer"; return 0; fi
  confirm packages "Install Homebrew now (official installer, prompts for your password)?" || { log_warn "Homebrew install declined"; return "$EX_DECLINED"; }
  local tmp; tmp="$(mktemp "${TMPDIR:-/tmp}/brew-install.XXXXXX")" || return 1
  retry curl -fsSL --max-time 60 -o "$tmp" "$HOMEBREW_INSTALL_URL" || { rm -f "$tmp"; log_error "Could not download the Homebrew installer (network problem?). Check your connection, then run ./bootstrap.sh --resume"; return 1; }
  local rc
  if [ -t 0 ]; then
    log_info "running the official Homebrew installer (interactive; it asks for your password)"
    /bin/bash "$tmp"; rc=$?
  elif [ -x /usr/bin/osascript ] && [ -z "${WS_NO_ASKPASS:-}" ]; then
    # No terminal (e.g. run from an assistant session): use the native macOS password dialog.
    log_info "no terminal: a native macOS password dialog will appear for the Homebrew installer"
    SUDO_ASKPASS="$WS_ROOT/scripts/askpass-macos.sh" NONINTERACTIVE=1 /bin/bash "$tmp" 2>&1 | redact | tee -a "$WS_LOG_FILE"; rc="${PIPESTATUS[0]}"
  else
    log_error "no terminal and no GUI session: run ./bootstrap.sh from a Terminal window"; rm -f "$tmp"; return "$EX_BLOCKED"
  fi
  rm -f "$tmp"
  [ $rc -eq 0 ] && brew_bin >/dev/null || { log_error "Homebrew installation failed (rc=$rc)"; return 1; }
  log_ok "Homebrew installed"
}

stage_shellenv() {
  local b; b="$(brew_bin)" || { [ "$WS_DRY_RUN" = 1 ] && { log_dry "would configure brew shellenv after Homebrew install"; return 0; }; log_error "brew not found"; return 1; }
  local on_path=0; tool_path brew >/dev/null && on_path=1
  # Make brew available to the remainder of this run.
  eval "$("$b" shellenv)"
  if [ $on_path -eq 1 ]; then log_ok "brew already on PATH; no shell change needed"; return 0; fi
  local zp="$HOME/.zprofile" prefix; prefix="$(dirname "$(dirname "$b")")"
  if managed_block_present "$zp"; then log_ok "shell block already present in ~/.zprofile"; return 0; fi
  if grep -qs 'brew shellenv' "$zp" "$HOME/.zshrc" "$HOME/.bash_profile" 2>/dev/null; then log_ok "brew shellenv already configured by you (preserved)"; return 0; fi
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would ask to add a managed Homebrew block to ~/.zprofile"; return 0; fi
  if confirm shell "Add a managed Homebrew PATH block to ~/.zprofile (backup is made first)?"; then
    managed_block_apply "$zp" "eval \"\$($prefix/bin/brew shellenv)\""
    log_ok "managed block written to ~/.zprofile"
  else
    log_warn "Declined: new terminals will not find brew. Add this line to ~/.zprofile yourself: eval \"\$($prefix/bin/brew shellenv)\""
  fi
}

stage_packages() {
  local m; m="$(missing_entries)"
  if [ -z "$m" ]; then log_ok "all packages already present"; return 0; fi
  local b; b="$(brew_bin)" || { [ "$WS_DRY_RUN" = 1 ] && { log_dry "would brew-install: $(printf '%s' "$m" | tr '|\n' ' ')"; return 0; }; log_error "brew missing"; return 1; }
  brew_env
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would brew-install: $(printf '%s' "$m" | tr '|\n' ' ')"; return 0; fi
  confirm packages "Install the packages listed in the plan?" || { log_warn "package install declined"; return "$EX_DECLINED"; }
  ws_init_state
  local tmpbf="$WS_STATE_DIR/Brewfile.generated" k n
  : >"$tmpbf"
  printf '%s\n' "$m" | while IFS='|' read -r k n; do printf '%s "%s"\n' "$k" "$n" >>"$tmpbf"; done
  retry run_stream "$b" bundle --file "$tmpbf" --no-upgrade || { log_error "brew bundle failed; fix the cause then run ./bootstrap.sh --resume"; return 1; }
  log_ok "packages installed"
}

stage_python() {
  have uv || tool_path uv >/dev/null || { [ "$WS_DRY_RUN" = 1 ] && { log_dry "would install uv-managed Python after uv"; return 0; }; log_error "uv not found after package installation; run ./bootstrap.sh --resume once packages are installed"; return 1; }
  if [ -n "$(uv python list --only-installed --managed-python 2>/dev/null | head -n1)" ]; then log_ok "a uv-managed Python is already installed"; return 0; fi
  [ "$WS_DRY_RUN" = 1 ] && { log_dry "would run: uv python install"; return 0; }
  confirm packages "Install a uv-managed Python (user-level; the system Python is left untouched)?" || { log_warn "Python install declined"; return "$EX_DECLINED"; }
  retry run_stream uv python install
}

stage_extensions() {
  local c; c="$(code_bin)" || { [ "$WS_DRY_RUN" = 1 ] && { log_dry "would install extensions after VS Code: $(profile_extensions | tr '\n' ' ')"; return 0; }; log_error "VS Code launcher not found; install VS Code (part of the plan) then run ./bootstrap.sh --resume"; return 1; }
  local have_list e; have_list="$("$c" --list-extensions 2>/dev/null | tr 'A-Z' 'a-z')"
  for e in $(profile_extensions); do
    if printf '%s\n' "$have_list" | grep -qx "$(printf '%s' "$e" | tr 'A-Z' 'a-z')"; then log_ok "extension present: $e"; continue; fi
    if [ "$WS_DRY_RUN" = 1 ]; then log_dry "would install extension: $e"; continue; fi
    retry ws_run "$c" --install-extension "$e" || { log_error "extension failed: $e"; return 1; }
  done
}

# ---------- driver ----------
preflight() { # disk space; blocks apply, warns on dry-run
  local free; free="$(free_gb)"
  case "$free" in ''|*[!0-9]*) log_warn "could not determine free disk space"; return 0 ;; esac
  if [ "$free" -ge "$WS_MIN_FREE_GB" ]; then log_info "disk space : ${free} GB free (minimum ${WS_MIN_FREE_GB} GB)"; return 0; fi
  if [ "$WS_DRY_RUN" = "1" ]; then log_warn "only ${free} GB free; apply needs at least ${WS_MIN_FREE_GB} GB"; return 0; fi
  log_error "Only ${free} GB free; at least ${WS_MIN_FREE_GB} GB is required. Free some space (Apple menu > System Settings > General > Storage) and run ./bootstrap.sh --resume"
  return "$EX_BLOCKED"
}

provision() { # profile
  require_supported_platform
  refuse_root
  load_profile "$1"
  if [ "$WS_DRY_RUN" != "1" ]; then
    ws_init_state || die "$EX_FAIL" "Cannot write the state directory ($(tilde "$WS_STATE_DIR")). Check its permissions."
    [ "$WS_RESUME" = "1" ] || checkpoint_clear
    echo "$1" >"$WS_STATE_DIR/profile"
  fi
  show_plan
  preflight || return $?
  [ "$WS_DRY_RUN" = "1" ] && log_step "Dry run: stage simulation"
  local planned; planned="$(missing_entries | grep -c .)"
  local s rc done_list="" skipped_list="" CURRENT_STAGE=""
  trap 'echo >&2; log_error "Interrupted during stage '"'"'$CURRENT_STAGE'"'"'. Safe to continue with: ./bootstrap.sh --resume"; exit 130' INT TERM
  for s in $STAGES; do
    if [ "$WS_RESUME" = "1" ] && checkpoint_done "$s"; then log_info "skip (already done): $s"; skipped_list="$skipped_list $s"; continue; fi
    log_step "Stage: $s"
    CURRENT_STAGE="$s"
    "stage_$s"; rc=$?
    if [ $rc -ne 0 ]; then
      trap - INT TERM
      log_error "Stage '$s' did not complete (exit $rc). Log: $(tilde "$WS_LOG_FILE"). After fixing, run: ./bootstrap.sh --resume"
      log_step "Summary: INCOMPLETE"
      log_info "completed:${done_list:- none}"; log_info "failed   : $s"
      return $rc
    fi
    checkpoint_mark "$s"; done_list="$done_list $s"
  done
  trap - INT TERM
  log_step "Summary"
  log_info "profile  : $PROFILE_NAME"
  log_info "stages   : completed${done_list:- none}${skipped_list:+ | resumed past$skipped_list}"
  if [ "$WS_DRY_RUN" = "1" ]; then
    log_info "packages : $planned would be installed"
    log_ok "Dry run complete. Nothing was changed."
  else
    log_info "packages : $planned planned this run (already-present tools were preserved)"
    [ "$(node_line)" = current ] && log_warn "Node.js $(node --version) is a Current (non-LTS) release line; kept as-is. See docs/compatibility.md to move to LTS."
    log_ok "Provisioning complete."
    log_info "next     : reload your shell so PATH changes apply:  exec zsh -l   (or: source ~/.zprofile)"
    log_info "next     : run ./bootstrap.sh --validate, then repeat it once from a fresh macOS Terminal window (Terminal.app, not an IDE terminal) to confirm a clean login shell finds every tool"
  fi
}
