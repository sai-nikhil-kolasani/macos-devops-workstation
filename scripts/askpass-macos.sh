#!/bin/bash
# SUDO_ASKPASS helper: shows the native macOS password dialog (hidden input).
# The password goes only to sudo via stdout; it is never logged or stored.
exec /usr/bin/osascript \
  -e 'display dialog "Enter your macOS password so the official Homebrew installer can continue." default answer "" with hidden answer with title "macos-devops-workstation: administrator authentication" buttons {"Cancel", "OK"} default button "OK"' \
  -e 'text returned of result'
