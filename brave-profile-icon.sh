#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

REAL_APP="/Applications/Brave Browser.app"
BRAVE_TEAM_ID="KL8N8XSYF4"
SOURCE_APP=""

BASE="$HOME/Library/Application Support/BraveProfiles"
APPS_DIR="$BASE/apps.noindex"
ICONS_DIR="$BASE/icons"
LAUNCHER_DIR="$HOME/Applications"
TOOL="$BASE/icon-tool"
MASTER_APP="$BASE/master.noindex/Brave Browser.app"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TOOL_SOURCE="$SCRIPT_DIR/icon-tool.swift"
LAUNCH_SCRIPT="$SCRIPT_DIR/brave-profile-launch.sh"

USAGE="usage: $(basename "$0") <Name> [#colour] [label]"
FIRST_COLOUR="#3366CC"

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

stored_colour() {
  local file="$ICONS_DIR/$1.colour" value=""
  if [ -n "$1" ] && [ -f "$file" ] && [ ! -L "$file" ]; then
    value="$(head -c 7 "$file")"
  fi
  if [[ "$value" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
    printf '%s' "$value"
  else
    printf '%s' "$FIRST_COLOUR"
  fi
}

pick_colour() {
  local start="$1" answer code=0 part
  local values=()
  tty -s || fail "no colour was given, and there is no terminal to pick one at. $USAGE"
  echo "Opening the colour window of macOS. It may open behind this window." >&2
  answer="$(osascript -e 'on run argv' \
    -e 'try' -e 'tell me to activate' -e 'end try' \
    -e 'set picked to choose color default color {(item 1 of argv) as integer, (item 2 of argv) as integer, (item 3 of argv) as integer}' \
    -e 'return ((item 1 of picked) as text) & " " & ((item 2 of picked) as text) & " " & ((item 3 of picked) as text)' \
    -e 'end run' "$((16#${start:1:2} * 257))" "$((16#${start:3:2} * 257))" "$((16#${start:5:2} * 257))" 2>&1)" || code=$?
  if [ "$code" -ne 0 ]; then
    if [[ "$answer" == *"(-128)"* ]]; then
      fail "no colour was chosen. Nothing was changed."
    fi
    fail "the colour window could not be opened. Give the colour as #3366CC instead."
  fi
  [[ "$answer" =~ ^([0-9]{1,5})\ ([0-9]{1,5})\ ([0-9]{1,5})$ ]] \
    || fail "the colour window gave no colour. Give the colour as #3366CC instead."
  for part in "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"; do
    [ "$((10#$part))" -le 65535 ] || fail "the colour window gave no colour. Give the colour as #3366CC instead."
    values+=("$(((10#$part + 128) / 257))")
  done
  printf '#%02X%02X%02X' "${values[0]}" "${values[1]}" "${values[2]}"
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

if [ "${1:-}" = "--pick" ]; then
  [ $# -le 2 ] || fail "$USAGE"
  NAME="${2:-}"
  if [ -n "$NAME" ]; then
    [[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] \
      || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."
  fi
  pick_colour "$(stored_colour "$NAME")"
  echo
  exit 0
fi

[ $# -ge 1 ] && [ $# -le 3 ] || fail "$USAGE"

NAME="$1"
COLOUR="${2:-}"
LABEL="${3:-$NAME}"

[[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] \
  || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."
[ -z "$COLOUR" ] || [[ "$COLOUR" =~ ^#[0-9A-Fa-f]{6}$ ]] || fail "the colour must look like #3366CC."
[[ "$LABEL" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,11}$ ]] \
  || fail "the label may only hold letters, digits, spaces and dashes, 12 characters at most."

COPY_APP="$APPS_DIR/Brave $NAME.app"
LAUNCHER_APP="$LAUNCHER_DIR/Brave $NAME.app"
NAME_FILE="$LAUNCHER_APP/Contents/Resources/profile-name"
PICTURE="$ICONS_DIR/$NAME.png"
COLOUR_FILE="$ICONS_DIR/$NAME.colour"
BADGE="$BASE/logos/$NAME.png"

[ -f "$TOOL_SOURCE" ] || fail "icon-tool.swift must sit next to this script."
[ -f "$LAUNCH_SCRIPT" ] || fail "brave-profile-launch.sh must sit next to this script."
pick_source || fail "no Brave app passed its signature check. Looked at $MASTER_APP and $REAL_APP. Run brave-profile-update.sh to fetch one."
SOURCE_ICON="$SOURCE_APP/Contents/Resources/app.icns"
[ -f "$SOURCE_ICON" ] || fail "Brave's icon was not found at $SOURCE_ICON."
[ -d "$COPY_APP" ] || fail "no Brave copy for \"$NAME\". Run the installer first."

if [ ! -f "$NAME_FILE" ] || [ "$(head -c 64 "$NAME_FILE")" != "$NAME" ]; then
  fail "\"$LAUNCHER_APP\" is not a launcher made by the installer. It is left alone."
fi

if pgrep -f "$COPY_APP/Contents/MacOS/Brave Browser" >/dev/null; then
  fail "quit Brave $NAME first, so its app copy can be replaced."
fi

if [ -z "$COLOUR" ]; then
  COLOUR="$(pick_colour "$(stored_colour "$NAME")")"
  echo "Chosen colour: $COLOUR"
fi

if [ ! -x "$TOOL" ] || [ "$TOOL_SOURCE" -nt "$TOOL" ]; then
  [ -x /usr/bin/swiftc ] || fail "the Swift compiler is missing. Install it with: xcode-select --install"
  echo "Building the icon tool. This takes a few seconds."
  swiftc -O "$TOOL_SOURCE" -o "$TOOL"
fi

mkdir -p "$ICONS_DIR"
if [ -f "$BADGE" ]; then
  echo "Adding the logo from $BADGE. The label is left out."
  "$TOOL" make "$SOURCE_ICON" "$PICTURE" "$COLOUR" "$LABEL" "$BADGE"
else
  "$TOOL" make "$SOURCE_ICON" "$PICTURE" "$COLOUR" "$LABEL"
fi
rm -f "$COLOUR_FILE"
printf '%s\n' "$COLOUR" > "$COLOUR_FILE"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ICONSET="$WORK/app.iconset"
mkdir "$ICONSET"
for size in 16 32 128 256 512; do
  double=$((size * 2))
  sips -z "$size" "$size" "$PICTURE" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z "$double" "$double" "$PICTURE" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$WORK/app.icns"

cp "$WORK/app.icns" "$LAUNCHER_APP/Contents/Resources/app.icns"
cp "$LAUNCH_SCRIPT" "$LAUNCHER_APP/Contents/MacOS/launch"
chmod 644 "$LAUNCHER_APP/Contents/Resources/app.icns"
chmod 755 "$LAUNCHER_APP/Contents/MacOS/launch"
touch "$LAUNCHER_APP"

echo "Replacing the app copy with a fresh one that carries the new icon."
"$LAUNCHER_APP/Contents/MacOS/launch" --refresh

echo "Done. Open Brave $NAME to see the new icon."
