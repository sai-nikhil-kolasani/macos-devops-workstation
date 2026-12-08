#!/usr/bin/env bash
# Functional smoke tests for installed tools. Results: PASS, FAIL, SKIP (not
# required by profile / optional state), NOT TESTED (needs external resource).
# Never prints credentials. The only network use is a read-only GET of public Node.js/Python
# lifecycle JSON (skip with WS_OFFLINE=1; unverifiable status is reported WARN, never PASS).
# shellcheck disable=SC1091

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"
. "$WS_ROOT/scripts/provision.sh"

V_TSV=""
V_FAILS=0
V_WARNS=0
vrec() { # name result detail   (result: PASS | FAIL | WARN | SKIP | NOT TESTED)
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$V_TSV"
  local color
  case "$2" in PASS) color=32 ;; FAIL) color=31; V_FAILS=$((V_FAILS+1)) ;; WARN) color=33; V_WARNS=$((V_WARNS+1)) ;; *) color=90 ;; esac
  printf '  %s %s%s\n' "$(paint "$color" "$(printf '%-10s' "$2")" 1)" "$1" "${3:+ — $3}"
}

# vcheck name binary expected-substring cmd...  (functional check, not just --version)
vcheck() {
  local name="$1" bin="$2" want="$3"; shift 3
  tool_path "$bin" >/dev/null || [ -x "$bin" ] || { vrec "$name" FAIL "not found on PATH"; return; }
  local out; out="$("$@" 2>&1 | head -n3 | tr '\n' ' ' | sed -E -e "s#${HOME}#~#g" -e 's#/(private/)?var/folders/[^ ]*#<tmp>#g' -e 's#/tmp/ws-[^ ]*#<tmp>#g')"
  case "$out" in *"$want"*) vrec "$name" PASS "$(printf '%s' "$out" | cut -c1-80)" ;; *) vrec "$name" FAIL "unexpected output: $(printf '%s' "$out" | cut -c1-80)" ;; esac
}

OLLAMA_URL="http://127.0.0.1:11434/api/version"
# Checks the localhost API. With WS_START_OLLAMA=1 and nothing listening, starts a temporary
# server bound to 127.0.0.1, checks it, and stops it again (previous state restored).
validate_ollama_api() {
  if curl -fsS --max-time 2 "$OLLAMA_URL" >/dev/null 2>&1; then vrec "ollama local API" PASS "already running on 127.0.0.1:11434 (left running)"; return; fi
  if [ "${WS_START_OLLAMA:-0}" != "1" ]; then vrec "ollama local API" SKIP "server not running; rerun with --start-ollama for a temporary localhost check"; return; fi
  if lsof -nP -iTCP:11434 -sTCP:LISTEN >/dev/null 2>&1; then vrec "ollama local API" WARN "port 11434 is used by another program; not started"; return; fi
  local pid i ok=0 # i is only a loop counter
  OLLAMA_HOST=127.0.0.1:11434 ollama serve >/dev/null 2>&1 &
  pid=$!
  # shellcheck disable=SC2034
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    curl -fsS --max-time 2 "$OLLAMA_URL" >/dev/null 2>&1 && { ok=1; break; }; sleep 1
  done
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  if [ $ok -eq 1 ]; then vrec "ollama local API" PASS "temporary server on 127.0.0.1:11434, stopped afterwards, no models pulled"; else vrec "ollama local API" FAIL "temporary server did not answer within 15s"; fi
}

# Compares login names in memory only (never printed): Copilot CLI config vs GitHub CLI.
validate_copilot_auth() {
  local cfg="${COPILOT_HOME:-$HOME/.copilot}/config.json" cl gl
  [ -f "$cfg" ] || { vrec "copilot authentication" SKIP "not logged in (start 'copilot' and use /login; needs a Copilot licence)"; return; }
  cl="$(sed -nE 's/.*"lastLoggedInUser"[^{]*\{[^}]*"login"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$cfg" | head -n1)"
  [ -n "$cl" ] || cl="$(sed -nE 's/.*"login"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$cfg" | head -n1)"
  if [ -z "$cl" ]; then vrec "copilot authentication" SKIP "no login recorded (use /login inside 'copilot')"; return; fi
  gl=""; tool_path gh >/dev/null && gl="$(gh auth status -h github.com 2>&1 | sed -nE 's/.*account ([^ ]+).*/\1/p' | head -n1)"
  if [ -z "$gl" ]; then vrec "copilot authentication" PASS "login recorded (account not shown); gh not logged in, cannot compare"
  elif [ "$(printf '%s' "$cl" | tr 'A-Z' 'a-z')" = "$(printf '%s' "$gl" | tr 'A-Z' 'a-z')" ]; then vrec "copilot authentication" PASS "login recorded; same account as GitHub CLI (not shown)"
  else vrec "copilot authentication" PASS "login recorded; a different account than GitHub CLI (separate-account setup, not shown)"; fi
}

validate_profile() { # profile
  load_profile "$1"
  V_TSV="$(mktemp "${TMPDIR:-/tmp}/ws-val.XXXXXX")"
  log_step "Validating profile '$PROFILE_NAME' (real tool execution)"
  local tmp; tmp="$(mktemp -d "${TMPDIR:-/tmp}/ws-val-dir.XXXXXX")"
  trap 'rm -rf "$tmp" "$V_TSV"' EXIT
  local e p

  vcheck "xcode-select" xcode-select "/" xcode-select -p
  vcheck git git "git version" git --version
  vcheck gh gh "gh version" gh --version
  vcheck jq jq "ok" sh -c 'echo "{\"a\":\"ok\"}" | jq -r .a'
  vcheck ripgrep rg "ok" sh -c 'echo ok | rg ok'
  vcheck fzf fzf "ok" sh -c 'printf "ok\n" | fzf --filter ok'
  vcheck bat bat "ok" sh -c 'echo ok | bat -p'
  vcheck tree tree "director" sh -c 'cd "$1" && tree -L 1 .' _ "$tmp"
  vcheck wget wget "GNU Wget" wget --version
  vcheck sqlite3 sqlite3 "3" sqlite3 :memory: 'select 1+2;'
  if tool_path sqlite3 >/dev/null; then vrec "sqlite version" PASS "$(sqlite3 :memory: 'select sqlite_version();' 2>/dev/null)"; fi
  vcheck uv uv "uv " uv --version
  if tool_path uv >/dev/null; then
    if (cd "$tmp" && uv venv -q --managed-python .venv >/dev/null 2>&1 && ./.venv/bin/python -c 'print("venv-ok")' 2>/dev/null | grep -q venv-ok); then
      vrec "uv isolated venv" PASS "uv-managed Python, created and executed in temp dir"
      local pv pver pst; pv="$("$tmp/.venv/bin/python" -c 'import sys;v=sys.version_info;print("%d.%d.%d %s" % (v[0],v[1],v[2],v.releaselevel))' 2>/dev/null)"
      pver="${pv%% *}"; pst="$(python_support_status "${pver%.*}")"
      case "$pv" in
        *" final") case "$pst" in
          bugfix) vrec "python stable release" PASS "$pver (supported: bugfix)" ;;
          security) vrec "python stable release" PASS "$pver (supported: security fixes only)" ;;
          end-of-life) vrec "python stable release" FAIL "$pver is end-of-life upstream" ;;
          *) vrec "python stable release" WARN "$pver is a final release; upstream support status could not be verified ($pst)" ;;
        esac ;;
        *) vrec "python stable release" FAIL "not a final release: ${pv:-unknown}" ;;
      esac
    else vrec "uv isolated venv" FAIL "could not create/run venv (is a uv-managed Python installed? run ./bootstrap.sh --apply)"; fi
  fi
  vcheck node node "v" node --version
  vcheck npm npm "." npm --version
  if tool_path node >/dev/null; then
    local nv; nv="$(node --version)"
    local nmaj="${nv#v}"; nmaj="${nmaj%%.*}"
    case "$(node_support_status "$nmaj")" in
      active-lts) vrec "node LTS line" PASS "$nv (Active LTS)" ;;
      maintenance-lts) vrec "node LTS line" PASS "$nv (Maintenance LTS)" ;;
      current) vrec "node LTS line" WARN "$nv is a Current (non-LTS) release; preserved. See docs/compatibility.md" ;;
      eol) vrec "node LTS line" FAIL "$nv is end-of-life upstream" ;;
      *) vrec "node LTS line" WARN "$nv support status could not be verified (offline or unlisted); not reported as LTS" ;;
    esac
    vcheck "node exec" node "42" node -e 'console.log(6*7)'
  fi
  local c
  if c="$(code_bin)"; then
    vcheck "vscode cli" "$c" "." "$c" --version
    local have_list; have_list="$("$c" --list-extensions 2>/dev/null | tr 'A-Z' 'a-z')"
    for e in $(profile_extensions); do
      if printf '%s\n' "$have_list" | grep -qx "$(printf '%s' "$e" | tr 'A-Z' 'a-z')"; then vrec "extension $e" PASS ""; else vrec "extension $e" FAIL "not installed"; fi
    done
  else vrec "vscode cli" FAIL "VS Code not found"; fi

  case " $PROFILE_BREWFILES " in
    *" devops "*)
      vcheck pwsh pwsh "2" pwsh -NoProfile -Command '1+1'
      if tool_path pwsh >/dev/null; then vrec "pwsh version" PASS "$(pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>/dev/null | head -n1)"; fi
      vcheck shellcheck shellcheck "version" shellcheck --version
      vcheck bats bats "Bats" bats --version ;;
    *) vrec "devops tools" SKIP "not in profile" ;;
  esac
  case " $PROFILE_BREWFILES " in
    *" ai "*)
      vcheck ollama ollama "version" ollama --version
      validate_ollama_api ;;
    *) vrec "ai runtime" SKIP "not in profile" ;;
  esac

  # Native Apple Silicon execution
  if is_arm64; then
    local nb
    for nb in node uv gh rg; do
      if p="$(tool_path "$nb")"; then
        case "$(file -L "$p" 2>/dev/null)" in *arm64*) vrec "native arm64: $nb" PASS "" ;; *) vrec "native arm64: $nb" WARN "not an arm64 binary (Rosetta?)" ;; esac
      fi
    done
  fi
  # Git: local repository operations in a temporary fixture (no global config touched)
  if (cd "$tmp" && mkdir repo && cd repo && git init -q . && echo hi >f.txt && git add f.txt \
      && git -c user.name=Test -c user.email=test@example.invalid commit -q -m fixture && git log --oneline | grep -q fixture) >/dev/null 2>&1; then
    vrec "git local repo ops" PASS "init/add/commit/log in a temp repo"
  else vrec "git local repo ops" FAIL "could not run init/add/commit in a temp repo"; fi
  # SQLite: file-backed database
  if [ "$(sqlite3 "$tmp/t.db" 'create table t(a); insert into t values (7); select a from t;' 2>/dev/null)" = 7 ]; then vrec "sqlite file db" PASS "create/insert/select"; else vrec "sqlite file db" FAIL ""; fi
  # Existing standalone Copilot CLI (optional): executable only; authentication is never read
  if tool_path copilot >/dev/null; then
    vcheck "copilot cli" copilot "." copilot --version
    validate_copilot_auth
  else vrec "copilot cli" SKIP "optional, not installed"; fi
  vcheck ssh ssh "OpenSSH" ssh -V
  vcheck "ssh config parse" ssh "hostname" sh -c 'ssh -G localhost </dev/null 2>/dev/null | grep -m1 "^hostname"'
  for e in scp sftp ssh-keygen; do if have "$e"; then vrec "$e" PASS "present"; else vrec "$e" FAIL "missing"; fi; done
  if /bin/bash -c 'echo $BASH_VERSION' >/dev/null 2>&1; then vrec "bash readiness" PASS "$(/bin/bash -c 'echo $BASH_VERSION' | cut -c1-12)"; else vrec "bash readiness" FAIL ""; fi
  if /bin/zsh -c 'echo $ZSH_VERSION' >/dev/null 2>&1; then vrec "zsh readiness" PASS "$(/bin/zsh -c 'echo $ZSH_VERSION')"; else vrec "zsh readiness" FAIL ""; fi

  if tool_path gh >/dev/null; then
    if gh auth status >/dev/null 2>&1; then vrec "gh authentication" PASS "logged in"; else vrec "gh authentication" SKIP "not logged in (manual: gh auth login)"; fi
  fi
  vrec "external SSH connectivity" "NOT TESTED" "no authorized test server"
  rm -rf "$tmp"

  if [ "${WS_VALIDATE_NO_WRITE:-0}" != "1" ]; then
    ws_init_state
    {
      printf '{"generated":"%s","profile":"%s","failures":%d,"warnings":%d,"results":[' "$(_ts)" "$PROFILE_NAME" "$V_FAILS" "$V_WARNS"
      local first=1 n r d
      while IFS="$(printf '\t')" read -r n r d; do
        [ $first -eq 0 ] && printf ','; first=0
        printf '{"name":"%s","result":"%s","detail":"%s"}' "$(json_escape "$n")" "$r" "$(json_escape "$d")"
      done <"$V_TSV"
      printf ']}\n'
    } | redact >"$WS_REPORT_DIR/validate.json"
  fi
  rm -f "$V_TSV"
  if [ "$V_FAILS" -gt 0 ]; then log_error "$V_FAILS validation check(s) failed"; return "$EX_FAIL"; fi
  log_ok "All required validation checks passed$([ "$V_WARNS" -gt 0 ] && printf " (%s warning(s))" "$V_WARNS")"
}
