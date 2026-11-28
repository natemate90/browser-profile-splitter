#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

LABEL="local.brave-profiles.update"
BASE="$HOME/Library/Application Support/BraveProfiles"
LAUNCHER_DIR="$HOME/Applications"
AGENT_DIR="$HOME/Library/LaunchAgents"
AGENT_FILE="$AGENT_DIR/$LABEL.plist"
UPDATER="$BASE/brave-profile-update.sh"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UPDATER_SOURCE="$SCRIPT_DIR/brave-profile-update.sh"
LAUNCH_SOURCE="$SCRIPT_DIR/brave-profile-launch.sh"
AGENT_SOURCE="$SCRIPT_DIR/$LABEL.plist"

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."
[ $# -eq 0 ] || fail "usage: $(basename "$0")"
[[ "$HOME" =~ ^/Users/[A-Za-z0-9._-]+$ ]] || fail "the home folder has an unexpected path: $HOME"

for file in "$UPDATER_SOURCE" "$LAUNCH_SOURCE" "$AGENT_SOURCE"; do
  [ -f "$file" ] && [ ! -L "$file" ] || fail "$file must sit next to this script."
done
bash -n "$UPDATER_SOURCE" || fail "brave-profile-update.sh has a syntax error."
bash -n "$LAUNCH_SOURCE" || fail "brave-profile-launch.sh has a syntax error."

mkdir -p "$BASE" "$AGENT_DIR"
[ ! -L "$BASE" ] && [ -O "$BASE" ] || fail "$BASE is a link or is not yours."

cp "$UPDATER_SOURCE" "$UPDATER.new"
chmod 700 "$UPDATER.new"
mv -f "$UPDATER.new" "$UPDATER"
echo "Installed the updater at $UPDATER"

shopt -s nullglob
for launcher in "$LAUNCHER_DIR"/Brave\ *.app; do
  name_file="$launcher/Contents/Resources/profile-name"
  name="${launcher##*/Brave }"
  name="${name%.app}"
  if [ -L "$launcher" ] || [ ! -f "$name_file" ] || [ "$(head -c 64 "$name_file")" != "$name" ]; then
    echo "Left alone, not a launcher made by the installer: $launcher"
    continue
  fi
  cp "$LAUNCH_SOURCE" "$launcher/Contents/MacOS/launch.new"
  chmod 755 "$launcher/Contents/MacOS/launch.new"
  mv -f "$launcher/Contents/MacOS/launch.new" "$launcher/Contents/MacOS/launch"
  echo "Gave the new launch script to: $launcher"
done
shopt -u nullglob

sed "s|__HOME__|$HOME|g" "$AGENT_SOURCE" > "$AGENT_FILE.new"
plutil -lint "$AGENT_FILE.new" >/dev/null || { rm -f "$AGENT_FILE.new"; fail "the LaunchAgent file is not valid."; }
chmod 644 "$AGENT_FILE.new"
mv -f "$AGENT_FILE.new" "$AGENT_FILE"

launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$AGENT_FILE" \
  || fail "macOS refused to load the daily run. The file is at $AGENT_FILE"

echo "Installed the daily run. It checks at 11:17 each day and at login."
echo "macOS shows a \"background item added\" notice for it. That is expected."
echo "A first check is running now. Its result goes to $BASE/update-status"
