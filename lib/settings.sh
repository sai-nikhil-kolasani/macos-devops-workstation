#!/usr/bin/env bash
# macOS settings catalogue: read-only inspection plus a small set of
# user-level settings that can be changed safely with `defaults`.
# Everything else is audit-only with manual instructions. No sudo is used.
# shellcheck disable=SC2034

SETTING_IDS="filevault firewall autoupdate screenlock touchid finder_ext hidden_files tap_to_click lowpower timemachine remote_login screen_sharing devtools"

_defaults_bool() { # domain key -> on/off/unknown
  local v; v="$(defaults read "$1" "$2" 2>/dev/null)" || { echo unset; return; }
  case "$v" in 1|true|yes) echo on ;; 0|false|no) echo off ;; *) echo unknown ;; esac
}

# User-level keys that are absent simply use the macOS default (off).
_user_bool() { local s; s="$(_defaults_bool "$1" "$2")"; [ "$s" = unset ] && s=off; echo "$s"; }

_launchd_disabled() { # label -> on (enabled) / off (disabled) / unknown
  local out; out="$(launchctl print-disabled system 2>/dev/null)" || { echo unknown; return; }
  case "$(printf '%s' "$out" | grep -F "\"$1\"")" in
    *"=> disabled"*|*"=> true"*) echo off ;;
    *"=> enabled"*|*"=> false"*) echo on ;;
    *) echo unknown ;;
  esac
}

setting_current() { # id -> state string
  case "$1" in
    filevault)  local o; o="$(fdesetup status 2>/dev/null)"; case "$o" in *"is On"*) echo on ;; *"is Off"*) echo off ;; *) echo unknown ;; esac ;;
    firewall)   local o; o="$(/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null)"; case "$o" in *enabled*|*"State = 1"*|*"State = 2"*) echo on ;; *disabled*|*"State = 0"*) echo off ;; *) echo unknown ;; esac ;;
    autoupdate) _defaults_bool /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled ;;
    screenlock) local d; d="$(sysadminctl -screenLock status 2>&1)"; case "$d" in *"is on"*|*"delay is"*|*immediate*) echo on ;; *"is off"*) echo off ;; *) echo unknown ;; esac ;;
    touchid)    if have bioutil; then local o; o="$(bioutil -r -s 2>/dev/null)"; case "$o" in *"Biometrics functionality: 1"*|*"Touch ID"*) echo available ;; "") echo unknown ;; *) echo unavailable ;; esac; else echo unknown; fi ;;
    finder_ext) _user_bool NSGlobalDomain AppleShowAllExtensions ;;
    hidden_files) _user_bool com.apple.finder AppleShowAllFiles ;;
    tap_to_click) _user_bool com.apple.AppleMultitouchTrackpad Clicking ;;
    lowpower)   if have pmset; then local o; o="$(pmset -g 2>/dev/null | awk '/lowpowermode/{print $2}')"; case "$o" in 1) echo on ;; 0) echo off ;; *) echo unknown ;; esac; else echo unknown; fi ;;
    timemachine) local o; o="$(tmutil destinationinfo 2>&1)"; case "$o" in *"No destinations"*) echo off ;; *Name*) echo on ;; *) echo unknown ;; esac ;;
    remote_login) _launchd_disabled com.openssh.sshd ;;
    screen_sharing) _launchd_disabled com.apple.screensharing ;;
    devtools)   local o; o="$(DevToolsSecurity -status 2>&1)"; case "$o" in *enabled*) echo on ;; *disabled*) echo off ;; *) echo unknown ;; esac ;;
    *) echo unknown ;;
  esac
}

setting_title() {
  case "$1" in
    filevault) echo "FileVault disk encryption" ;; firewall) echo "Application firewall" ;;
    autoupdate) echo "Automatic update checks" ;; screenlock) echo "Screen lock / password after sleep" ;;
    touchid) echo "Touch ID" ;; finder_ext) echo "Show all filename extensions" ;;
    hidden_files) echo "Show hidden files in Finder" ;; tap_to_click) echo "Trackpad tap to click" ;;
    lowpower) echo "Low Power Mode" ;; timemachine) echo "Time Machine backup destination" ;;
    remote_login) echo "Remote Login (SSH server)" ;; screen_sharing) echo "Screen Sharing" ;;
    devtools) echo "Developer tools security (debugger access)" ;;
  esac
}

setting_recommended() {
  case "$1" in
    filevault|firewall|autoupdate|screenlock|finder_ext|timemachine) echo on ;;
    touchid) echo available ;; hidden_files) echo on ;; tap_to_click) echo on ;;
    lowpower) echo "off (user choice)" ;; remote_login|screen_sharing) echo "off unless needed" ;;
    devtools) echo "on for local debugging (optional)" ;;
  esac
}

setting_reason() {
  case "$1" in
    filevault) echo "Protects data at rest if the laptop is lost." ;;
    firewall) echo "Blocks unsolicited incoming connections." ;;
    autoupdate) echo "Delivers security fixes promptly." ;;
    screenlock) echo "Prevents access to an unattended Mac." ;;
    touchid) echo "Convenient, secure authentication for sudo and apps." ;;
    finder_ext) echo "Avoids confusing file.txt with file.txt.exe style names." ;;
    hidden_files) echo "Dotfiles (.ssh, .gitconfig) are common in development." ;;
    tap_to_click) echo "Windows-style single-tap clicking; personal preference." ;;
    lowpower) echo "Reduces performance to save battery; leave off for builds." ;;
    timemachine) echo "Provides recoverable backups." ;;
    remote_login) echo "Only enable if you want other machines to SSH into this Mac." ;;
    screen_sharing) echo "Only enable if you need remote desktop access." ;;
    devtools) echo "Allows debuggers without repeated password prompts." ;;
  esac
}

setting_impact() {
  case "$1" in
    filevault) echo "Needs recovery-key handling; brief initial encryption." ;;
    firewall) echo "May prompt when apps accept connections." ;;
    finder_ext|hidden_files) echo "Cosmetic; Finder must be relaunched." ;;
    tap_to_click) echo "Changes trackpad behaviour." ;;
    remote_login|screen_sharing) echo "Opens a network service on this Mac." ;;
    *) echo "Low." ;;
  esac
}

# "auto" = this repository can change it with user-level `defaults`; "manual" = instructions only.
setting_mode() {
  case "$1" in finder_ext|hidden_files|tap_to_click) echo auto ;; *) echo manual ;; esac
}

setting_perms() { case "$(setting_mode "$1")" in auto) echo "none (user preference)" ;; *) echo "administrator / System Settings (manual)" ;; esac; }

setting_manual() {
  case "$1" in
    filevault) echo "System Settings > Privacy & Security > FileVault" ;;
    firewall) echo "System Settings > Network > Firewall" ;;
    autoupdate) echo "System Settings > General > Software Update > (i) Automatic updates" ;;
    screenlock) echo "System Settings > Lock Screen" ;;
    touchid) echo "System Settings > Touch ID & Password" ;;
    lowpower) echo "System Settings > Battery > Low Power Mode" ;;
    timemachine) echo "System Settings > General > Time Machine" ;;
    remote_login) echo "System Settings > General > Sharing > Remote Login" ;;
    screen_sharing) echo "System Settings > General > Sharing > Screen Sharing" ;;
    devtools) echo "Terminal: sudo DevToolsSecurity -enable (administrator; optional)" ;;
    *) echo "" ;;
  esac
}

# Apply an "auto" setting. Honours WS_DRY_RUN via run(); backs up the plist first.
setting_apply() {
  case "$1" in
    finder_ext)   _plist_backup "$HOME/Library/Preferences/.GlobalPreferences.plist"; ws_run defaults write NSGlobalDomain AppleShowAllExtensions -bool true ;;
    hidden_files) _plist_backup "$HOME/Library/Preferences/com.apple.finder.plist"; ws_run defaults write com.apple.finder AppleShowAllFiles -bool true ;;
    tap_to_click) _plist_backup "$HOME/Library/Preferences/com.apple.AppleMultitouchTrackpad.plist"; ws_run defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true ;;
    *) return 1 ;;
  esac
}
_plist_backup() { backup_file "$1"; }
