#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

REAL_APP="/Applications/Brave Browser.app"
SOURCE_APP=""
BRAVE_TEAM_ID="KL8N8XSYF4"
EXISTING_DATA="$HOME/Library/Application Support/BraveSoftware/Brave-Browser"

BASE="$HOME/Library/Application Support/BraveProfiles"
APPS_DIR="$BASE/apps.noindex"
DATA_DIR="$BASE/data"
LAUNCHER_DIR="$HOME/Applications"
MASTER_APP="$BASE/master.noindex/Brave Browser.app"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LAUNCH_SCRIPT="$SCRIPT_DIR/brave-profile-launch.sh"

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

check_is_real_brave() {
  local details
  codesign --verify --deep "$1" || return 1
  details="$(codesign -dv "$1" 2>&1)" || return 1
  grep -qx "TeamIdentifier=$BRAVE_TEAM_ID" <<<"$details" || return 1
}

read_version() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1/Contents/Info.plist" \
    2>/dev/null || true
}

is_newer() {
  local dotted='^[0-9]+(\.[0-9]+)*$'
  [[ "$1" =~ $dotted ]] && [[ "$2" =~ $dotted ]] || return 1
  local IFS=.
  local a=($1) b=($2) i x y
  for ((i = 0; i < ${#a[@]} || i < ${#b[@]}; i++)); do
    x=$((10#${a[i]:-0}))
    y=$((10#${b[i]:-0}))
    if ((x > y)); then return 0; fi
    if ((x < y)); then return 1; fi
  done
  return 1
}

pick_source() {
  local master_ok=0 real_ok=0
  SOURCE_APP=""
  if [ -d "$MASTER_APP" ] && [ ! -L "$MASTER_APP" ] && [ -O "$MASTER_APP" ] \
    && check_is_real_brave "$MASTER_APP"; then
    master_ok=1
  fi
  if [ -d "$REAL_APP" ] && check_is_real_brave "$REAL_APP"; then
    real_ok=1
  fi
  if [ "$master_ok" -eq 1 ] && [ "$real_ok" -eq 1 ]; then
    if is_newer "$(read_version "$REAL_APP")" "$(read_version "$MASTER_APP")"; then
      SOURCE_APP="$REAL_APP"
    else
      SOURCE_APP="$MASTER_APP"
    fi
  elif [ "$master_ok" -eq 1 ]; then
    SOURCE_APP="$MASTER_APP"
  elif [ "$real_ok" -eq 1 ]; then
    SOURCE_APP="$REAL_APP"
  fi
  [ -n "$SOURCE_APP" ]
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

[ $# -ge 1 ] && [ $# -le 2 ] || fail "usage: $(basename "$0") <Name> [existing profile folder]"

NAME="$1"
FROM_PROFILE="${2:-}"

[[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] \
  || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."

if [ -n "$FROM_PROFILE" ]; then
  [[ "$FROM_PROFILE" =~ ^(Default|Profile\ [0-9]{1,3})$ ]] \
    || fail "the profile folder must be \"Default\" or look like \"Profile 1\"."
  [ -d "$EXISTING_DATA/$FROM_PROFILE" ] || fail "no profile folder \"$FROM_PROFILE\" found."
fi

COPY_APP="$APPS_DIR/Brave $NAME.app"
PROFILE_DATA="$DATA_DIR/$NAME"
LAUNCHER_APP="$LAUNCHER_DIR/Brave $NAME.app"

[ -f "$LAUNCH_SCRIPT" ] || fail "brave-profile-launch.sh must sit next to this script."
pick_source || fail "no Brave app passed its signature check. Looked at $MASTER_APP and $REAL_APP. Run brave-profile-update.sh to fetch one."
echo "Using Brave $(read_version "$SOURCE_APP") from $SOURCE_APP."

for target in "$COPY_APP" "$PROFILE_DATA" "$LAUNCHER_APP"; do
  if [ -e "$target" ] || [ -L "$target" ]; then
    fail "\"$target\" already exists. Remove it yourself first if you want to start over."
  fi
done

if [ -n "$FROM_PROFILE" ]; then
  if pgrep -f "$REAL_APP/Contents/MacOS/Brave Browser" >/dev/null; then
    fail "quit Brave first, so the profile is not copied while it is in use."
  fi
fi

mkdir -p "$APPS_DIR" "$DATA_DIR" "$LAUNCHER_DIR"
mkdir "$PROFILE_DATA"

if [ -n "$FROM_PROFILE" ]; then
  echo "Copying profile \"$FROM_PROFILE\". The original stays where it is."
  ditto "$EXISTING_DATA/$FROM_PROFILE" "$PROFILE_DATA/Default"
fi

TEMP_APP="$APPS_DIR/.incoming-$NAME-$$.app"
echo "Copying the Brave app. This takes a few seconds."
ditto "$SOURCE_APP" "$TEMP_APP"
if ! check_is_real_brave "$TEMP_APP"; then
  rm -rf "$TEMP_APP"
  fail "the copy of Brave failed its signature check."
fi
mv "$TEMP_APP" "$COPY_APP"

mkdir -p "$LAUNCHER_APP/Contents/MacOS" "$LAUNCHER_APP/Contents/Resources"

cp "$LAUNCH_SCRIPT" "$LAUNCHER_APP/Contents/MacOS/launch"
printf '%s' "$NAME" > "$LAUNCHER_APP/Contents/Resources/profile-name"
cp "$SOURCE_APP/Contents/Resources/app.icns" "$LAUNCHER_APP/Contents/Resources/app.icns"

cat > "$LAUNCHER_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Brave $NAME</string>
  <key>CFBundleIdentifier</key>
  <string>local.brave-profile.${NAME// /-}</string>
  <key>CFBundleExecutable</key>
  <string>launch</string>
  <key>CFBundleIconFile</key>
  <string>app</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
PLIST

chmod 755 "$LAUNCHER_APP" "$LAUNCHER_APP/Contents" "$LAUNCHER_APP/Contents/MacOS" \
  "$LAUNCHER_APP/Contents/Resources" "$LAUNCHER_APP/Contents/MacOS/launch"
chmod 644 "$LAUNCHER_APP/Contents/Info.plist" "$LAUNCHER_APP/Contents/Resources/app.icns" \
  "$LAUNCHER_APP/Contents/Resources/profile-name"

echo "Done. Start this profile with: $LAUNCHER_APP"
