#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

BUNDLE_ID="local.brave-profiles.link-router"
APP_NAME="Brave Link Router"
EXECUTABLE="brave-link-router"

APP="$HOME/Applications/$APP_NAME.app"
ROUTER_DATA="$HOME/Library/Application Support/BraveProfiles/router"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

[ $# -eq 0 ] || fail "usage: $(basename "$0") (it takes no arguments)"

[ -n "${HOME:-}" ] && [ -d "$HOME" ] || fail "your home folder was not found."

if [ -e "$APP" ] || [ -L "$APP" ]; then
  if [ -L "$APP" ] || [ ! -d "$APP" ]; then
    fail "\"$APP\" is not an app folder. It is left alone."
  fi
  FOUND_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null || true)"
  [ "$FOUND_ID" = "$BUNDLE_ID" ] || fail "\"$APP\" is not this router. It is left alone."

  if pgrep -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" >/dev/null; then
    echo "Quitting the router."
    pkill -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      pgrep -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" >/dev/null || break
      sleep 0.5
    done
    if pgrep -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" >/dev/null; then
      fail "the router is still running. Quit it in Activity Monitor and run this again."
    fi
  fi

  if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -u "$APP" || true
  fi
  rm -rf "$APP"
  echo "Removed $APP"
else
  echo "No router app found at $APP"
fi

if [ -L "$ROUTER_DATA" ]; then
  rm "$ROUTER_DATA"
  echo "Removed the link at $ROUTER_DATA"
elif [ -d "$ROUTER_DATA" ]; then
  rm -rf "$ROUTER_DATA"
  echo "Removed $ROUTER_DATA"
fi

cat <<STEPS
Done.

Check your default browser:
1. Open System Settings, then Desktop & Dock.
2. Set "Default web browser" to Brave Browser if it is not set already.
STEPS
