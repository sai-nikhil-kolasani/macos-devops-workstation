#!/usr/bin/env bash
# macos-devops-workstation: single entry point.
# Compatible with the stock macOS Bash 3.2. Safe by default: nothing changes
# unless you pass --apply and approve the prompts.

WS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export WS_ROOT
# shellcheck disable=SC1091
. "$WS_ROOT/lib/common.sh"

usage() {
  cat <<'EOF'
Usage: ./bootstrap.sh [action] [options]

Actions:
  --audit                    Read-only inspection of this Mac (no changes)
  --profile NAME --dry-run   Show exactly what would happen (default when only --profile is given)
  --profile NAME --apply     Install the profile (asks for approval first)
  --apply                    Same, with an interactive profile menu
  (no arguments)             Interactive menu when run in a terminal
  --validate                 Run real smoke tests on installed tools (add --start-ollama to also
                             check the Ollama API with a temporary localhost-only server)
  --resume                   Continue a previous --apply from its checkpoint
  --configure WHAT           Review/apply one of: settings | git | ssh  (each needs approval;
                             add --apply to allow changes, otherwise preview only)
  --report                   Write sanitized Markdown/JSON readiness reports (git-ignored)
  --help                     This help

Profiles: student | developer | devops | ai-developer | devops-ai

Options:
  --with-copilot-cli         Also install the standalone GitHub Copilot CLI (optional)
  --with-copilot-ext         Also install the GitHub Copilot VS Code extension (optional)
  --approve-packages         Pre-approve PACKAGE installs only (never settings, Git, SSH)
  --approve-shell            Pre-approve the managed Homebrew block in ~/.zprofile only
  --approve-auth             Pre-approve starting the GitHub CLI login (--configure git) only
  --start-ollama             With --validate: start Ollama temporarily on 127.0.0.1, then stop it
  NO_COLOR=1                 Disable colors (also disabled automatically when not a terminal)

Exit codes: 0 ok | 1 failure | 2 usage | 3 unsupported platform | 4 declined | 5 blocked (manual step)
Docs: docs/getting-started.md
EOF
}

ACTION="" PROFILE="" MODE="" CONFIGURE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --audit) ACTION=audit ;;
    --validate) ACTION=validate ;;
    --resume) ACTION=resume ;;
    --report) ACTION=report ;;
    --configure) shift; [ $# -gt 0 ] || die "$EX_USAGE" "--configure needs settings|git|ssh"; ACTION=configure; CONFIGURE="$1" ;;
    --profile) shift; [ $# -gt 0 ] || die "$EX_USAGE" "--profile needs a name"; PROFILE="$1" ;;
    --dry-run) [ "$MODE" = apply ] && die "$EX_USAGE" "--dry-run and --apply are mutually exclusive"; MODE=dry ;;
    --apply) [ "$MODE" = dry ] && die "$EX_USAGE" "--dry-run and --apply are mutually exclusive"; MODE=apply ;;
    --with-copilot-cli) export WS_WITH_COPILOT_CLI=1 ;;
    --with-copilot-ext) export WS_WITH_COPILOT_EXT=1 ;;
    --approve-packages) export WS_ASSUME_PACKAGES=1 ;;
    --approve-shell) export WS_ASSUME_SHELL=1 ;;
    --approve-auth) export WS_ASSUME_AUTH=1 ;;
    --start-ollama) export WS_START_OLLAMA=1 ;;
    *) usage >&2; die "$EX_USAGE" "Unknown option: $1" ;;
  esac
  shift
done

[ -n "$PROFILE" ] && ! valid_profile "$PROFILE" && die "$EX_USAGE" "Unknown profile: $PROFILE (student|developer|devops|ai-developer|devops-ai)"

menu_profile_pick() { # sets PROFILE from a 1-5 choice
  case "$1" in 1) PROFILE=student ;; 2) PROFILE=developer ;; 3) PROFILE=devops ;; 4) PROFILE=ai-developer ;; 5) PROFILE=devops-ai ;; *) return 1 ;; esac
}

choose_profile() {
  is_interactive || die "$EX_USAGE" "No profile given and no terminal for a menu. Use --profile NAME."
  printf 'Select a profile:\n  1) student\n  2) developer\n  3) devops\n  4) ai-developer\n  5) devops-ai\n' >&2
  local a; printf '  > number [default: 2]: ' >&2; read -r a
  menu_profile_pick "${a:-2}" || die "$EX_USAGE" "Invalid choice"
}

# Main menu (interactive terminals only). Choosing a profile only previews it; applying needs a separate yes.
MENU_PROVISION=0
main_menu() {
  cat >&2 <<'EOM'

macOS workstation setup
  1) Student / Beginner
  2) Software Developer
  3) DevOps Engineer
  4) AI Developer
  5) DevOps + AI
  6) Audit Only (read-only)
  7) Validate Existing Installation
  8) Resume Interrupted Installation
  9) Exit
EOM
  local a; printf '  > choose 1-9: ' >&2; read -r a || exit 0
  case "$a" in
    1|2|3|4|5) menu_profile_pick "$a"; ACTION=provision; MENU_PROVISION=1 ;;
    6) ACTION=audit ;;
    7) ACTION=validate ;;
    8) ACTION=resume ;;
    9|q|Q|"") exit 0 ;;
    *) die "$EX_USAGE" "Invalid choice: $a (enter a number from 1 to 9)" ;;
  esac
}

saved_profile() { [ -f "$WS_STATE_DIR/profile" ] && cat "$WS_STATE_DIR/profile"; }

# Default action: --profile alone (or --apply alone) implies provisioning.
if [ -z "$ACTION" ]; then
  if [ -n "$PROFILE" ] || [ "$MODE" = apply ] || [ "$MODE" = dry ]; then ACTION=provision
  elif is_interactive; then main_menu
  else usage >&2; exit "$EX_USAGE"; fi
fi

case "$ACTION" in
  audit)
    require_supported_platform
    "$WS_ROOT/scripts/audit.sh"
    ;;
  provision)
    require_supported_platform
    [ -n "$PROFILE" ] || choose_profile
    WS_DRY_RUN=1; [ "$MODE" = apply ] && WS_DRY_RUN=0
    export WS_DRY_RUN
    # shellcheck disable=SC1091
    . "$WS_ROOT/scripts/provision.sh"
    if [ "$MENU_PROVISION" = 1 ]; then
      WS_DRY_RUN=1 provision "$PROFILE" || exit $?
      confirm apply "Apply profile '$PROFILE' with the plan shown above?" || { log_info "Nothing was changed."; exit "$EX_DECLINED"; }
      WS_DRY_RUN=0; export WS_DRY_RUN
    fi
    provision "$PROFILE"; exit $?
    ;;
  resume)
    require_supported_platform
    PROFILE="${PROFILE:-$(saved_profile)}"
    [ -n "$PROFILE" ] || die "$EX_USAGE" "Nothing to resume (no saved profile). Run --profile NAME --apply."
    WS_DRY_RUN=0; WS_RESUME=1; export WS_DRY_RUN WS_RESUME
    # shellcheck disable=SC1091
    . "$WS_ROOT/scripts/provision.sh"
    provision "$PROFILE"; exit $?
    ;;
  validate)
    require_supported_platform
    PROFILE="${PROFILE:-$(saved_profile)}"; PROFILE="${PROFILE:-student}"
    # shellcheck disable=SC1091
    . "$WS_ROOT/scripts/validate.sh"
    validate_profile "$PROFILE"; exit $?
    ;;
  configure)
    require_supported_platform; refuse_root
    WS_DRY_RUN=1; [ "$MODE" = apply ] && WS_DRY_RUN=0
    export WS_DRY_RUN
    [ "$WS_DRY_RUN" = 0 ] && ws_init_state
    case "$CONFIGURE" in
      settings) . "$WS_ROOT/scripts/configure-settings.sh"; configure_settings ;;
      git)      . "$WS_ROOT/scripts/configure-git.sh"; configure_git ;;
      ssh)      . "$WS_ROOT/scripts/configure-ssh.sh"; configure_ssh ;;
      *) die "$EX_USAGE" "--configure expects settings|git|ssh" ;;
    esac
    ;;
  report)
    require_supported_platform
    PROFILE="${PROFILE:-$(saved_profile)}"; PROFILE="${PROFILE:-student}"
    "$WS_ROOT/scripts/report.sh" "$PROFILE"
    ;;
esac
