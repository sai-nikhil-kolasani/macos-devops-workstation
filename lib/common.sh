#!/usr/bin/env bash
# Shared helpers. Must stay compatible with the stock macOS Bash 3.2, so
# only use Bash 3.2 syntax here (see tests/static.bats for the enforced list).
# shellcheck disable=SC2034

[ -n "${WS_COMMON_LOADED:-}" ] && return 0
WS_COMMON_LOADED=1

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
WS_STATE_DIR="${WS_STATE_DIR:-$WS_ROOT/.state}"
WS_LOG_DIR="$WS_STATE_DIR/logs"
WS_REPORT_DIR="$WS_STATE_DIR/reports"
WS_BACKUP_DIR="$WS_STATE_DIR/backups"
WS_CHECKPOINT_FILE="$WS_STATE_DIR/checkpoint"
WS_LOG_FILE="${WS_LOG_FILE:-$WS_LOG_DIR/run.log}"
WS_DRY_RUN="${WS_DRY_RUN:-1}"          # safe default: nothing is changed
WS_RETRIES="${WS_RETRIES:-3}"
WS_RETRY_DELAY="${WS_RETRY_DELAY:-2}"

# Exit codes
EX_OK=0 EX_FAIL=1 EX_USAGE=2 EX_UNSUPPORTED=3 EX_DECLINED=4 EX_BLOCKED=5

ws_init_state() {
  mkdir -p "$WS_LOG_DIR" "$WS_REPORT_DIR" "$WS_BACKUP_DIR" 2>/dev/null || return 1
  chmod 700 "$WS_STATE_DIR" 2>/dev/null || true
  [ -w "$WS_STATE_DIR" ]
}

# Redact common credential shapes and sensitive assignments.
redact() {
  sed -E \
    -e 's/(gh[pousr]_[A-Za-z0-9]{20,})/[REDACTED]/g' \
    -e 's/(github_pat_[A-Za-z0-9_]{20,})/[REDACTED]/g' \
    -e 's/(sk-[A-Za-z0-9_-]{16,})/[REDACTED]/g' \
    -e 's/(AKIA[0-9A-Z]{16})/[REDACTED]/g' \
    -e 's/([Bb]earer )[A-Za-z0-9._~+\/=-]{8,}/\1[REDACTED]/g' \
    -e 's/((token|password|passwd|secret|api[_-]?key)[A-Za-z0-9_]*[=:] *)[^ ]+/\1[REDACTED]/Ig' \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----.*/[REDACTED PRIVATE KEY]/g'
}

_ts() { date '+%Y-%m-%dT%H:%M:%S%z'; }

# Color only on real terminals; honors NO_COLOR and TERM=dumb.
ws_color_on() { [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ] && [ -t "${1:-2}" ]; }
paint() { # ansi-code text fd
  if ws_color_on "${3:-2}"; then printf '\033[%sm%s\033[0m' "$1" "$2"; else printf '%s' "$2"; fi
}
# True when a person can answer prompts (WS_FORCE_INTERACTIVE is honored only under WS_TESTING).
is_interactive() { [ "${WS_TESTING:-0}" = "1" ] && [ -n "${WS_FORCE_INTERACTIVE:-}" ] && return 0; [ -t 0 ]; }

_log() { # level message...
  local level="$1"; shift
  local msg; msg="$(printf '%s' "$*" | redact)"
  if [ -d "$WS_LOG_DIR" ]; then
    printf '%s [%s] %s\n' "$(_ts)" "$level" "$msg" >>"$WS_LOG_FILE" 2>/dev/null || true
  fi
  case "$level" in
    ERROR) printf '  %s %s\n' "$(paint 31 '[FAIL]' 2)" "$msg" >&2 ;;
    WARN)  printf '  %s %s\n' "$(paint 33 '[WARN]' 2)" "$msg" >&2 ;;
    OK)    printf '  %s %s\n' "$(paint 32 '[ OK ]' 1)" "$msg" ;;
    DRY)   printf '  %s %s\n' "$(paint 36 '[DRY ]' 1)" "$msg" ;;
    STEP)  printf '\n%s\n' "$(paint 1 "== $msg" 1)" ;;
    *)     printf '    %s\n' "$msg" ;;
  esac
}
log_info()  { _log INFO "$@"; }
log_ok()    { _log OK "$@"; }
log_warn()  { _log WARN "$@"; }
log_error() { _log ERROR "$@"; }
log_dry()   { _log DRY "$@"; }
log_step()  { _log STEP "$@"; }
die() { local c="$1"; shift; log_error "$*"; exit "$c"; }

have() { command -v "$1" >/dev/null 2>&1; }

# Find a real executable on PATH, ignoring other tools' private caches
# (for example a bundled ripgrep inside ~/Library/Caches).
tool_path() {
  local d old="$IFS"; IFS=:
  for d in $PATH; do
    case "$d" in */Library/Caches/*) continue ;; esac
    if [ -x "$d/$1" ] && [ -f "$d/$1" ]; then IFS="$old"; printf '%s' "$d/$1"; return 0; fi
  done
  IFS="$old"; return 1
}

# OS / arch helpers (overridable in tests)
os_name()   { printf '%s' "${WS_FAKE_UNAME:-$(uname -s)}"; }
arch_name() { printf '%s' "${WS_FAKE_ARCH:-$(uname -m)}"; }
is_macos()  { [ "$(os_name)" = "Darwin" ]; }
is_arm64()  { [ "$(arch_name)" = "arm64" ]; }
macos_major() { local v; v="${WS_FAKE_MACOS_VERSION:-$(sw_vers -productVersion 2>/dev/null)}"; printf '%s' "${v%%.*}"; }
brew_prefix_default() { if [ -n "${WS_FAKE_BREW_PREFIX:-}" ]; then echo "$WS_FAKE_BREW_PREFIX"; elif is_arm64; then echo /opt/homebrew; else echo /usr/local; fi; }

require_supported_platform() {
  is_macos || die "$EX_UNSUPPORTED" "Unsupported platform: $(os_name). This repository supports macOS only."
  local m; m="$(macos_major)"
  case "$m" in ''|*[!0-9]*) return 0 ;; esac
  [ "$m" -ge 13 ] || log_warn "macOS $m is older than the documented minimum (13); results are unsupported."
}

# Free space (whole GB) on the volume holding $HOME; WS_FAKE_FREE_GB overrides it in tests.
free_gb() {
  if [ -n "${WS_FAKE_FREE_GB:-}" ]; then printf '%s' "$WS_FAKE_FREE_GB"; return 0; fi
  df -Pk "$HOME" 2>/dev/null | awk 'NR==2{printf "%d", $4/1048576}'
}
# Minimum free space for a full profile (Homebrew + VS Code + Ollama app + a Python build).
WS_MIN_FREE_GB="${WS_MIN_FREE_GB:-10}"

# Upstream lifecycle data (read-only HTTPS GET of public JSON; never fatal).
# WS_OFFLINE=1 skips lookups; WS_LIFECYCLE_NODE_JSON / WS_LIFECYCLE_PYTHON_JSON point at local files (tests).
NODE_SCHEDULE_URL="${NODE_SCHEDULE_URL:-https://raw.githubusercontent.com/nodejs/Release/main/schedule.json}"
PYTHON_CYCLE_URL="${PYTHON_CYCLE_URL:-https://peps.python.org/api/release-cycle.json}"
ws_today() { printf '%s' "${WS_TODAY:-$(date +%Y-%m-%d)}"; }
lifecycle_fetch() { # url local-override-file -> JSON on stdout, nonzero if unavailable
  local out
  if [ -n "${2:-}" ]; then out="$(cat "$2" 2>/dev/null)" || return 1
  else
    [ "${WS_OFFLINE:-0}" = 1 ] && return 1
    have curl || return 1
    out="$(curl -fsS --max-time 5 "$1" 2>/dev/null)" || return 1
  fi
  have jq || return 1
  printf '%s' "$out" | jq -e 'type=="object"' >/dev/null 2>&1 || return 1
  printf '%s' "$out"
}

# Node.js support status for a major version, from the official schedule (dates only, so it also
# works for the post-v26 single-release-per-year model, where entries have no "maintenance" date).
# prints: active-lts | maintenance-lts | current | eol | unreleased | unknown
node_support_status() { # major
  local json; json="$(lifecycle_fetch "$NODE_SCHEDULE_URL" "${WS_LIFECYCLE_NODE_JSON:-}")" || { echo unknown; return; }
  printf '%s' "$json" | jq -r --arg k "v$1" --arg t "$(ws_today)" '
    .[$k] as $e
    | if $e == null or ($e.start // "") == "" or ($e.end // "") == "" then "unknown"
      elif $t >= $e.end then "eol"
      elif $t < $e.start then "unreleased"
      elif ($e.lts // "") != "" and $t >= $e.lts then (if ($e.maintenance // "") != "" and $t >= $e.maintenance then "maintenance-lts" else "active-lts" end)
      else "current" end' 2>/dev/null || echo unknown
}

# Installed Node.js: prints lts|current|eol|unknown|none (lts = active or maintenance LTS)
node_line() {
  have node || tool_path node >/dev/null || { echo none; return; }
  local v m; v="$(node --version 2>/dev/null)"; m="${v#v}"; m="${m%%.*}"
  case "$m" in ''|*[!0-9]*) echo unknown; return ;; esac
  case "$(node_support_status "$m")" in
    active-lts|maintenance-lts) echo lts ;; current) echo current ;; eol) echo eol ;; *) echo unknown ;;
  esac
}

# Python feature-release status from the official PEP release cycle data.
# prints: bugfix | security | end-of-life | prerelease | feature | unknown
python_support_status() { # "major.minor"
  local json; json="$(lifecycle_fetch "$PYTHON_CYCLE_URL" "${WS_LIFECYCLE_PYTHON_JSON:-}")" || { echo unknown; return; }
  printf '%s' "$json" | jq -r --arg k "$1" '.[$k].status // "unknown"' 2>/dev/null || echo unknown
}

# Never run package managers as root.
refuse_root() { [ "$(id -u)" -ne 0 ] || die "$EX_USAGE" "Do not run this as root or with sudo. Privileged steps prompt on their own."; }

# Run a command (named ws_run so it never shadows Bats' run). In dry-run mode only describe it.
ws_run() {
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would run: $*"; return 0; fi
  log_info "run: $*"
  local out rc
  out="$("$@" 2>&1)"; rc=$?
  [ -n "$out" ] && printf '%s\n' "$out" | redact >>"$WS_LOG_FILE"
  if [ $rc -ne 0 ]; then log_error "command failed (rc=$rc): $* (see $WS_LOG_FILE)"; fi
  return $rc
}

# Bounded retry for transient failures (network etc.).
retry() {
  local n=1 max="$WS_RETRIES"
  while :; do
    "$@" && return 0
    [ "$n" -ge "$max" ] && { log_error "giving up after $n attempts: $*"; return 1; }
    log_warn "attempt $n/$max failed; retrying in ${WS_RETRY_DELAY}s"
    sleep "$WS_RETRY_DELAY"; n=$((n+1))
  done
}

# Consent. Never auto-approves: non-interactive stdin means "no".
# WS_ASSUME_PACKAGES=1 (--approve-packages) only satisfies kind=packages;
# WS_ASSUME_SHELL=1 (--approve-shell) only satisfies kind=shell.
_confirm_inner() { # kind prompt
  local kind="$1" prompt="$2" ans
  if [ "$kind" = "packages" ] && [ "${WS_ASSUME_PACKAGES:-0}" = "1" ]; then return 0; fi
  if [ "$kind" = "shell" ] && [ "${WS_ASSUME_SHELL:-0}" = "1" ]; then return 0; fi
  if [ "$kind" = "auth" ] && [ "${WS_ASSUME_AUTH:-0}" = "1" ]; then return 0; fi
  if [ "${WS_TESTING:-0}" = "1" ] && [ "${WS_TEST_ANSWER:-}" != "" ]; then ans="$WS_TEST_ANSWER"
  elif is_interactive; then printf '  ? %s [y/N] ' "$prompt" >&2; read -r ans
  else log_warn "No terminal for approval; defaulting to NO: $prompt"; return 1; fi
  case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

confirm() { # kind prompt; records the decision (no secrets) for the readiness report
  local rc; _confirm_inner "$@"; rc=$?
  if [ "$WS_DRY_RUN" != "1" ] && [ -d "$WS_STATE_DIR" ]; then
    printf '%s\t%s\t%s\n' "$(_ts)" "$([ $rc -eq 0 ] && echo approved || echo declined)" "$1: $2" >>"$WS_STATE_DIR/decisions.log"
  fi
  return $rc
}

# Checkpoints
checkpoint_done() { [ -f "$WS_CHECKPOINT_FILE" ] && grep -qx "$1" "$WS_CHECKPOINT_FILE"; }
checkpoint_mark() { [ "$WS_DRY_RUN" = "1" ] && return 0; ws_init_state; checkpoint_done "$1" || echo "$1" >>"$WS_CHECKPOINT_FILE"; }
checkpoint_clear() { rm -f "$WS_CHECKPOINT_FILE"; }

# Backups: copy an existing file into the backup dir with a timestamp.
backup_file() { # path
  local f="$1"
  [ -e "$f" ] || return 0
  [ "$WS_DRY_RUN" = "1" ] && { log_dry "would back up $f"; return 0; }
  ws_init_state
  local dest; dest="$WS_BACKUP_DIR/$(basename "$f").$(date +%Y%m%d%H%M%S).bak"
  cp -p "$f" "$dest" && chmod 600 "$dest" && log_info "backup: $dest"
}

# Managed block in a text file; idempotent, replaces in place.
MB_BEGIN="# >>> macos-devops-workstation (managed) >>>"
MB_END="# <<< macos-devops-workstation (managed) <<<"
managed_block_present() { [ -f "$1" ] && grep -qF "$MB_BEGIN" "$1"; }
managed_block_apply() { # file content
  local f="$1" content="$2"
  if [ "$WS_DRY_RUN" = "1" ]; then log_dry "would write managed block to $f"; return 0; fi
  [ -e "$f" ] && backup_file "$f"
  {
    if [ -f "$f" ]; then
      awk -v b="$MB_BEGIN" -v e="$MB_END" '$0==b{skip=1;next} $0==e{skip=0;next} !skip' "$f"
    fi
    printf '%s\n%s\n%s\n' "$MB_BEGIN" "$content" "$MB_END"
  } >"$f.ws.new" && mv "$f.ws.new" "$f"
}

# Report which sensitive variables are set (names only, never values).
sensitive_env_names() {
  env | cut -d= -f1 | grep -E '(TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|CREDENTIAL)' | sort | tr '\n' ' '
}

json_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr '\n\t' '  '; }

# Replace $HOME with ~ in text destined for reports.
tilde() { printf '%s' "${1//$HOME/~}"; }

# Profiles
valid_profile() { case "$1" in student|developer|devops|ai-developer|devops-ai) return 0 ;; *) return 1 ;; esac; }
load_profile() { # name
  valid_profile "$1" || die "$EX_USAGE" "Unknown profile: $1 (student|developer|devops|ai-developer|devops-ai)"
  PROFILE_DESC="" PROFILE_BREWFILES="" PROFILE_EXTENSIONS="" PROFILE_COPILOT_DEFAULT=0
  # shellcheck disable=SC1090
  . "$WS_ROOT/config/profiles/$1.conf"
  PROFILE_NAME="$1"
}
