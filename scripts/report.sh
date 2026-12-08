#!/usr/bin/env bash
# Generate sanitized local readiness reports (Markdown + JSON) in the git-ignored state dir.
# Usage: scripts/report.sh [profile]
# shellcheck disable=SC1091

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"

PROFILE="${1:-student}"
ws_init_state
have jq || die "$EX_BLOCKED" "jq is required for reports (included in the core profile; macOS 15+ ships it)."

"$WS_ROOT/scripts/audit.sh" >/dev/null
AUDIT="$WS_REPORT_DIR/audit.json"
VAL="$WS_REPORT_DIR/validate.json"
TESTS="$WS_REPORT_DIR/tests.txt"        # optional: pasted/captured summary of real test runs
DEC="$WS_STATE_DIR/decisions.log"
[ -f "$VAL" ] || echo '{"results":[],"failures":null}' >"$VAL"

OUT_JSON="$WS_REPORT_DIR/readiness.json"
OUT_MD="$WS_REPORT_DIR/readiness.md"

decisions_json() { if [ -f "$DEC" ]; then awk -F'\t' '{printf "%s\t%s\t%s\n",$1,$2,$3}' "$DEC" | jq -R -s 'split("\n")|map(select(length>0)|split("\t")|{time:.[0],decision:.[1],item:.[2]})'; else echo '[]'; fi; }

jq -n --arg profile "$PROFILE" --arg gen "$(_ts)" \
  --slurpfile audit "$AUDIT" --slurpfile val "$VAL" \
  --argjson decisions "$(decisions_json)" \
  --arg tests "$( [ -f "$TESTS" ] && redact <"$TESTS" || echo 'no test summary recorded' )" \
  '{generated:$gen, profile:$profile, audit:$audit[0].items, validation:$val[0], decisions:$decisions, tests:$tests,
    notTested:["External SSH connectivity (no authorized server)","Clean-machine installation (not run on a pristine Mac)","Intel Macs and other macOS versions","Copilot CLI authentication (manual, licence required)"]}' \
  | redact >"$OUT_JSON"

{
  echo "# Workstation readiness report (local, sanitized)"
  echo
  echo "Generated: $(_ts) · Profile: \`$PROFILE\`"
  echo
  echo "## Installed tools and versions"
  jq -r '.audit[]|select(.category=="core" or .category=="system")|"- **\(.name)**: \(.status) \(.version) \(if .detail!="" then "(\(.detail))" else "" end)"' "$OUT_JSON"
  echo
  echo "## SSH readiness"
  jq -r '.audit[]|select(.category=="ssh")|"- \(.name): \(.status) \(.version)"' "$OUT_JSON"
  echo
  echo "## GitHub readiness"
  jq -r '.audit[]|select(.category=="git")|"- \(.name): \(.status) \(.version)"' "$OUT_JSON"
  echo
  echo "## macOS settings (audit)"
  jq -r '.audit[]|select(.category=="setting")|"- \(.name): \(.version) — \(.detail)"' "$OUT_JSON"
  echo
  echo "## Functional validation (real tool execution)"
  jq -r '.validation.results[]|"- \(.result): \(.name) \(if .detail!="" then "— \(.detail)" else "" end)"' "$OUT_JSON"
  echo
  echo "## Approved / declined changes"
  jq -r 'if (.decisions|length)==0 then "- none recorded" else .decisions[]|"- \(.decision): \(.item)" end' "$OUT_JSON"
  echo
  echo "## Test results"
  jq -r '.tests' "$OUT_JSON"
  echo
  echo "## Not tested"
  jq -r '.notTested[]|"- "+.' "$OUT_JSON"
} | redact >"$OUT_MD"

log_ok "Reports written: $(tilde "$OUT_MD") and $(tilde "$OUT_JSON")"
