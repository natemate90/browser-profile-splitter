#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

BUNDLE_ID="local.brave-profiles.link-router"
APP_NAME="Brave Link Router"
EXECUTABLE="brave-link-router"

APP_DIR="$HOME/Applications"
APP="$APP_DIR/$APP_NAME.app"
ROUTER_DATA="$HOME/Library/Application Support/BraveProfiles/router"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE="$SCRIPT_DIR/main.swift"
PLIST="$SCRIPT_DIR/Info.plist"

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

read_bundle_id() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$1" 2>/dev/null || true
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

[ $# -eq 0 ] || fail "usage: $(basename "$0") (it takes no arguments)"

[ -n "${HOME:-}" ] && [ -d "$HOME" ] || fail "your home folder was not found."
[ -f "$SOURCE" ] || fail "main.swift must sit next to this script."
[ -f "$PLIST" ] || fail "Info.plist must sit next to this script."
[ -x /usr/bin/swiftc ] || fail "the Swift compiler is missing. Install it with: xcode-select --install"

plutil -lint "$PLIST" >/dev/null || fail "Info.plist is not a valid property list."
[ "$(read_bundle_id "$PLIST")" = "$BUNDLE_ID" ] || fail "Info.plist does not carry the id $BUNDLE_ID."
[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$PLIST" 2>/dev/null || true)" = "$EXECUTABLE" ] \
  || fail "Info.plist does not name the program $EXECUTABLE."

if [ -e "$APP" ] || [ -L "$APP" ]; then
  if [ -L "$APP" ] || [ ! -d "$APP" ]; then
    fail "\"$APP\" exists and is not an app folder. It is left alone."
  fi
  if [ "$(read_bundle_id "$APP/Contents/Info.plist")" != "$BUNDLE_ID" ]; then
    fail "\"$APP\" exists and is not this router. It is left alone."
  fi
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGED="$WORK/$APP_NAME.app"
mkdir -p "$STAGED/Contents/MacOS"

echo "Building the router. This takes a few seconds."
/usr/bin/swiftc -O "$SOURCE" -o "$STAGED/Contents/MacOS/$EXECUTABLE"
cp "$PLIST" "$STAGED/Contents/Info.plist"

chmod 755 "$STAGED" "$STAGED/Contents" "$STAGED/Contents/MacOS" "$STAGED/Contents/MacOS/$EXECUTABLE"
chmod 644 "$STAGED/Contents/Info.plist"

codesign --force --sign - "$STAGED"
codesign --verify --strict "$STAGED" || fail "the built app failed its signature check."

if pgrep -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" >/dev/null; then
  echo "Quitting the running router. macOS starts the new one at the next click."
  pkill -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -u "$(id -u)" -f "$APP/Contents/MacOS/$EXECUTABLE" >/dev/null || break
    sleep 0.5
  done
fi

mkdir -p "$APP_DIR"
if [ -d "$APP" ]; then
  rm -rf "$APP"
fi
ditto "$STAGED" "$APP"
codesign --verify --strict "$APP" || fail "the installed app failed its signature check."

mkdir -p "$ROUTER_DATA"
chmod 700 "$ROUTER_DATA"

if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$APP" || echo "Could not register the app. Open it once from Finder instead."
else
  echo "lsregister was not found. Open the app once from Finder instead."
fi

cat <<STEPS
Done. The router is at: $APP

Next steps, by hand:
1. Quit System Settings if it is open, then open it again.
2. Go to Desktop & Dock, then "Default web browser".
3. Choose "$APP_NAME" and confirm the dialog.
4. Click a link in another app, for example Mail.
5. macOS may ask once if the router may control Brave Browser. Allow it.
6. Read the result of the click here:
   $ROUTER_DATA/last-click
STEPS
