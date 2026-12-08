#!/usr/bin/env bash
# Review macOS settings. Every change needs separate approval; default is NO.
# Only low-risk user-level preferences are automated. Security controls
# (FileVault, firewall, updates, Gatekeeper, SIP...) are never changed here.
# shellcheck disable=SC1091

WS_ROOT="${WS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
. "$WS_ROOT/lib/common.sh"
. "$WS_ROOT/lib/settings.sh"

configure_settings() {
  require_supported_platform
  local id cur rec mode changed=0
  log_step "macOS settings review ($([ "$WS_DRY_RUN" = 1 ] && echo 'read-only; use --apply to allow changes' || echo 'changes need your approval one by one'))"
  for id in $SETTING_IDS; do
    cur="$(setting_current "$id")"; rec="$(setting_recommended "$id")"; mode="$(setting_mode "$id")"
    printf '\n  %s\n' "$(setting_title "$id")"
    printf '    current: %s | recommended: %s\n    why: %s\n    impact: %s | permission: %s\n' \
      "$cur" "$rec" "$(setting_reason "$id")" "$(setting_impact "$id")" "$(setting_perms "$id")"
    if [ "$mode" = auto ]; then
      if [ "$cur" = on ]; then log_ok "already at recommended state"; continue; fi
      if [ "$WS_DRY_RUN" = 1 ]; then log_dry "would offer to set $id to on"; continue; fi
      if confirm settings "Change '$(setting_title "$id")' to on?"; then
        setting_apply "$id" && { log_ok "changed: $id (relaunch Finder or log out to see it)"; changed=$((changed+1)); }
      else log_info "left unchanged (approval not given)"; fi
    else
      local m; m="$(setting_manual "$id")"
      [ -n "$m" ] && log_info "manual: $m"
    fi
  done
  log_ok "settings review finished; $changed change(s) applied"
}
