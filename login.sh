#!/bin/bash
set -euo pipefail
label=local.actonkeeper.mac
domain="gui/$(id -u)"
agent="$HOME/Library/LaunchAgents/$label.plist"
binary="$HOME/Applications/ActonKeeper.app/Contents/MacOS/ActonKeeper"
case "${1:-}" in
  enable)
    test -x "$binary" || { echo "Install ActonKeeper.app in ~/Applications first"; exit 1; }
    mkdir -p "$HOME/Library/LaunchAgents"
    if [[ -e "$agent" ]]; then echo "Agent already exists: $agent"; exit 1; fi
    plutil -create xml1 "$agent"
    plutil -insert Label -string "$label" "$agent"
    plutil -insert ProgramArguments -json '[]' "$agent"
    plutil -insert ProgramArguments.0 -string "$binary" "$agent"
    plutil -insert RunAtLoad -bool true "$agent"
    plutil -insert KeepAlive -json '{"SuccessfulExit":false}' "$agent"
    plutil -insert LimitLoadToSessionType -string Aqua "$agent"
    plutil -lint "$agent"
    launchctl bootstrap "$domain" "$agent"
    ;;
  disable)
    launchctl bootout "$domain/$label" 2>/dev/null || true
    rm -f "$agent"
    ;;
  *) echo "Usage: $0 enable|disable"; exit 1 ;;
esac
