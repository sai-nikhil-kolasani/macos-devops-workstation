#!/usr/bin/env bash
# Read-only workstation audit. Changes nothing on the system; writes only a
# sanitized JSON snapshot into the git-ignored state directory.
# shellcheck disable=SC1091,SC2088

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"
. "$WS_ROOT/lib/settings.sh"

AUDIT_TSV=""
rec() { # category name status version detail
  printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >>"$AUDIT_TSV"
}

first_line() { head -n1 | tr -d '\r'; }

# audit_tool category name binary version-args...
audit_tool() {
  local cat="$1" name="$2" bin="$3"; shift 3
  local path; path="$(tool_path "$bin")"
  if [ -z "$path" ]; then rec "$cat" "$name" missing "" "not on PATH"; return; fi
  local v; v="$("$path" "$@" 2>&1 | first_line)"
  [ -z "$v" ] && v="unknown"
  rec "$cat" "$name" installed "$v" "$(tilde "$path")"
}

audit_system() {
  rec system macOS installed "$(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))" ""
  local arch chip mem disk status=installed
  arch="$(arch_name)"
  chip="$(sysctl -n machdep.cpu.brand_string 2>/dev/null)"; [ -z "$chip" ] && chip="$(sysctl -n hw.model 2>/dev/null)"
  mem="$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 )) GB"
  disk="$(df -h / 2>/dev/null | awk 'NR==2{print $4" available"}')"
  is_arm64 || status=incompatible
  rec system architecture "$status" "$arch" "$([ "$status" = installed ] && echo 'Apple Silicon (primary target)' || echo 'Intel: supported where practical, see docs/compatibility.md')"
  rec system chip installed "$chip" ""
  rec system memory installed "$mem" ""
  rec system storage installed "$disk" ""
  rec system shell installed "$(basename "${SHELL:-unknown}")" "login shell"
  if id -Gn 2>/dev/null | grep -qw admin; then
    rec system admin-capability installed "yes" "member of admin group; sudo not invoked"
  else
    rec system admin-capability manual "no" "standard user: privileged steps need an administrator"
  fi
  local n; n="$(printf '%s' "$PATH" | tr ':' '\n' | wc -l | tr -d ' ')"
  rec system PATH installed "$n entries" "$(tilde "$PATH" | cut -c1-200)"
  local s; s="$(sensitive_env_names)"
  rec system sensitive-env-vars installed "${s:-none}" "names only; values never read"
}

audit_core() {
  if xcode-select -p >/dev/null 2>&1; then
    rec core "Xcode CLT" installed "$(pkgutil --pkg-info=com.apple.pkg.CLTools_Executables 2>/dev/null | awk '/version:/{print $2}')" "$(tilde "$(xcode-select -p)")"
  else rec core "Xcode CLT" missing "" "run: xcode-select --install (GUI prompt)"; fi
  local brew; brew="$(command -v brew 2>/dev/null)"
  [ -z "$brew" ] && for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && brew="$b" && break; done
  if [ -n "$brew" ]; then
    local note=""; command -v brew >/dev/null 2>&1 || note=" (installed but not on PATH)"
    rec core Homebrew installed "$("$brew" --version 2>/dev/null | first_line)" "$(tilde "$brew")$note"
  else rec core Homebrew missing "" ""; fi
  # /usr/bin/git is a shim that triggers an installer prompt when CLT is absent
  if xcode-select -p >/dev/null 2>&1 || [ "$(command -v git)" != "/usr/bin/git" ]; then audit_tool core Git git --version
  else rec core Git missing "" "/usr/bin/git shim requires Xcode CLT"; fi
  audit_tool core "GitHub CLI" gh --version
  audit_tool core "Copilot CLI" copilot --version
  local code; code="$(command -v code 2>/dev/null)"
  if [ -n "$code" ]; then rec core "VS Code" installed "$(code --version 2>/dev/null | first_line)" "$(tilde "$code")"
  elif [ -d "/Applications/Visual Studio Code.app" ]; then rec core "VS Code" installed "app present" "'code' launcher not on PATH"
  else rec core "VS Code" missing "" ""; fi
  audit_tool core python3 python3 --version
  audit_tool core uv uv --version
  if have node; then
    local nv major; nv="$(node --version 2>/dev/null)"; major="${nv#v}"; major="${major%%.*}"
    case "$major" in
      ''|*[!0-9]*) rec core node unknown "$nv" "" ;;
      *) case "$(node_support_status "$major")" in
           active-lts) rec core node installed "$nv" "Active LTS" ;;
           maintenance-lts) rec core node installed "$nv" "Maintenance LTS" ;;
           current) rec core node incompatible "$nv" "Current (non-LTS) release" ;;
           eol) rec core node incompatible "$nv" "end-of-life upstream" ;;
           *) rec core node unknown "$nv" "support status not verified" ;;
         esac ;;
    esac
  else rec core node missing "" ""; fi
  audit_tool core npm npm --version
  audit_tool core pwsh pwsh --version
  if tool_path sqlite3 >/dev/null; then rec core sqlite3 installed "$(sqlite3 :memory: 'select sqlite_version();' 2>/dev/null)" "$(tilde "$(tool_path sqlite3)")"; else rec core sqlite3 missing "" "not on PATH"; fi
  audit_tool core jq jq --version
  audit_tool core wget wget --version
  audit_tool core tree tree --version
  audit_tool core ripgrep rg --version
  audit_tool core fzf fzf --version
  audit_tool core bat bat --version
  audit_tool core shellcheck shellcheck --version
  audit_tool core bats bats --version
  audit_tool core Ollama ollama --version
  # Loopback only; no external connection.
  if have curl && curl -fsS --max-time 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
    rec core "Ollama API" installed "running" "127.0.0.1:11434"
  else rec core "Ollama API" unknown "not running" "start with: ollama serve (or the app)"; fi
}

audit_extensions() {
  have code || return 0
  local exts e; exts="$(code --list-extensions 2>/dev/null | tr 'A-Z' 'a-z')"
  for e in ms-python.python ms-python.vscode-pylance charliermarsh.ruff redhat.vscode-yaml github.vscode-github-actions ms-vscode-remote.remote-ssh ms-vscode.powershell github.copilot-chat; do
    if printf '%s\n' "$exts" | grep -qx "$e"; then rec extension "$e" installed "" ""; else rec extension "$e" missing "" ""; fi
  done
}

audit_ssh() {
  audit_tool ssh ssh ssh -V
  local t; for t in scp sftp ssh-keygen ssh-add; do
    if have "$t"; then rec ssh "$t" installed "present" "$(tilde "$(command -v "$t")")"; else rec ssh "$t" missing "" ""; fi
  done
  local d="$HOME/.ssh"
  if [ -d "$d" ]; then
    local p; p="$(stat -f %Lp "$d" 2>/dev/null)"
    if [ "$p" = "700" ]; then rec ssh "~/.ssh permissions" installed "$p" ""; else rec ssh "~/.ssh permissions" manual "$p" "expected 700: chmod 700 ~/.ssh"; fi
    local n; n="$(find "$d" -maxdepth 1 -type f -name 'id_*' ! -name '*.pub' 2>/dev/null | wc -l | tr -d ' ')"
    rec ssh "identity files" "$([ "$n" -gt 0 ] && echo installed || echo missing)" "$n" "names counted only; contents never read"
    if [ -f "$d/config" ]; then
      local cp; cp="$(stat -f %Lp "$d/config" 2>/dev/null)"
      if ssh -G localhost >/dev/null 2>&1; then rec ssh "config parses" installed "$cp" "ssh -G localhost (no connection made)"; else rec ssh "config parses" incompatible "$cp" "ssh -G reported an error"; fi
      if grep -qi '^[[:space:]]*UseKeychain' "$d/config"; then rec ssh "Keychain config" installed "" "UseKeychain set"; else rec ssh "Keychain config" missing "" "UseKeychain not set (optional)"; fi
    else rec ssh "ssh config" missing "" "optional (~/.ssh/config)"; fi
  else rec ssh "~/.ssh" missing "" "created on demand by scripts/ssh-setup.sh"; fi
  ssh-add -l >/dev/null 2>&1; local rc=$?
  case $rc in 0) rec ssh "agent identities" installed "loaded" "" ;; 1) rec ssh "agent identities" missing "agent running, none loaded" "" ;; *) rec ssh "agent identities" unknown "agent not reachable" "" ;; esac
}

audit_git() {
  have git || return 0
  xcode-select -p >/dev/null 2>&1 || [ "$(command -v git)" != "/usr/bin/git" ] || return 0
  if [ -n "$(git config --global user.name 2>/dev/null)" ]; then rec git "user.name (global)" installed "set" "value not shown"; else rec git "user.name (global)" missing "" ""; fi
  if [ -n "$(git config --global user.email 2>/dev/null)" ]; then rec git "user.email (global)" installed "set" "value not shown"; else rec git "user.email (global)" missing "" ""; fi
  local h; h="$(git config --global credential.helper 2>/dev/null)"
  rec git "credential helper" "$([ -n "$h" ] && echo installed || echo missing)" "$h" ""
  if have gh; then
    if gh auth status >/dev/null 2>&1; then rec git "gh authentication" installed "logged in" "account not shown"; else rec git "gh authentication" manual "not logged in" "run: gh auth login"; fi
  fi
}

audit_settings() {
  local id cur st
  for id in $SETTING_IDS; do
    cur="$(setting_current "$id")"; st=installed
    case "$cur" in unknown|unset) st=unknown ;; esac
    rec setting "$(setting_title "$id")" "$st" "$cur" "recommended: $(setting_recommended "$id")"
  done
}

render_text() {
  local cat name status ver detail prev="" sym
  while IFS="$(printf '\t')" read -r cat name status ver detail; do
    if [ "$cat" != "$prev" ]; then printf '\n%s\n' "$(paint 1 "[$cat]" 1)"; prev="$cat"; fi
    case "$status" in
      installed) sym="$(paint 32 'INSTALLED ' 1)" ;; missing) sym="$(paint 31 'MISSING   ' 1)" ;;
      incompatible) sym="$(paint 33 'INCOMPAT  ' 1)" ;; manual) sym="$(paint 35 'MANUAL    ' 1)" ;;
      *) sym="$(paint 90 'UNKNOWN   ' 1)" ;;
    esac
    printf "  %s %-30s %s" "$sym" "$name" "$ver"
    [ -n "$detail" ] && printf '  (%s)' "$detail"
    printf '\n'
  done <"$AUDIT_TSV"
}

render_json() {
  local first=1 cat name status ver detail
  printf '{\n  "generated": "%s",\n  "items": [\n' "$(_ts)"
  while IFS="$(printf '\t')" read -r cat name status ver detail; do
    [ $first -eq 0 ] && printf ',\n'; first=0
    printf '    {"category":"%s","name":"%s","status":"%s","version":"%s","detail":"%s"}' \
      "$(json_escape "$cat")" "$(json_escape "$name")" "$status" "$(json_escape "$ver")" "$(json_escape "$detail")"
  done <"$AUDIT_TSV"
  printf '\n  ]\n}\n'
}

run_audit() {
  AUDIT_TSV="$(mktemp "${TMPDIR:-/tmp}/ws-audit.XXXXXX")"
  audit_system; audit_core; audit_extensions; audit_ssh; audit_git; audit_settings
  printf '%s\n' "$(paint 1 'macOS workstation audit (read-only)' 1)"
  render_text
  if [ "${WS_AUDIT_NO_WRITE:-0}" != "1" ]; then
    ws_init_state
    render_json | redact >"$WS_REPORT_DIR/audit.json"
    printf '\n  Snapshot: %s\n' "$(tilde "$WS_REPORT_DIR/audit.json")"
  fi
  rm -f "$AUDIT_TSV"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then run_audit; fi
