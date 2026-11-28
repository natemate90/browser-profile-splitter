#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

APP_NAME="Browser Profile Splitter"
BUNDLE_ID="local.browser-profile-splitter.app"
EXECUTABLE="browser-profile-splitter"
IMAGE_NAME="Browser-Profile-Splitter.dmg"
TARGET="arm64-apple-macos14.0"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
PLIST="$SCRIPT_DIR/Info.plist"
DIST="$REPO/dist"
IMAGE="$DIST/$IMAGE_NAME"

SOURCES=(
  main.swift
  MainWindow.swift
  NewProfileSheet.swift
  Scripts.swift
)

PAYLOAD=(
  brave-profile-icon.sh
  brave-profile-install.sh
  brave-profile-launch.sh
  brave-profile-new.sh
  brave-profile-remove.sh
  brave-profile-uninstall-all.sh
  brave-profile-update-install.sh
  brave-profile-update-uninstall.sh
  brave-profile-update.sh
  icon-tool.swift
  local.brave-profiles.update.plist
  LICENSE
  router/Info.plist
  router/install.sh
  router/main.swift
  router/uninstall.sh
)

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" 2>/dev/null || true
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

[ $# -eq 0 ] || fail "usage: $(basename "$0") (it takes no arguments)"

[ -x /usr/bin/swiftc ] && xcode-select -p >/dev/null 2>&1 \
  || fail "the Swift compiler is missing. Install it with: xcode-select --install"

[ -f "$PLIST" ] || fail "Info.plist must sit next to this script."
plutil -lint "$PLIST" >/dev/null || fail "Info.plist is not a valid property list."
[ "$(plist_value CFBundleIdentifier)" = "$BUNDLE_ID" ] || fail "Info.plist does not carry the id $BUNDLE_ID."
[ "$(plist_value CFBundleExecutable)" = "$EXECUTABLE" ] || fail "Info.plist does not name the program $EXECUTABLE."

SOURCE_FILES=()
for file in "${SOURCES[@]}"; do
  [ -f "$SCRIPT_DIR/$file" ] && [ ! -L "$SCRIPT_DIR/$file" ] || fail "$file must sit next to this script."
  SOURCE_FILES+=("$SCRIPT_DIR/$file")
done
for file in "${PAYLOAD[@]}"; do
  [ -f "$REPO/$file" ] && [ ! -L "$REPO/$file" ] || fail "$file was not found in $REPO."
done

if [ -L "$DIST" ] || { [ -e "$DIST" ] && [ ! -d "$DIST" ]; }; then
  fail "\"$DIST\" exists and is not a folder. It is left alone."
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
IMAGE_ROOT="$WORK/image"
STAGED="$IMAGE_ROOT/$APP_NAME.app"
RESOURCES="$STAGED/Contents/Resources"
mkdir -p "$STAGED/Contents/MacOS" "$RESOURCES/router"

echo "Building the app. This takes a few seconds."
/usr/bin/swiftc -O -target "$TARGET" "${SOURCE_FILES[@]}" -o "$STAGED/Contents/MacOS/$EXECUTABLE"
cp "$PLIST" "$STAGED/Contents/Info.plist"

for file in "${PAYLOAD[@]}"; do
  cp -p "$REPO/$file" "$RESOURCES/$file"
done
xattr -cr "$STAGED"

codesign --force --sign - "$STAGED"
chmod -R u=rwX,go=rX "$IMAGE_ROOT"
codesign --verify --strict "$STAGED" || fail "the built app failed its signature check."

ln -s /Applications "$IMAGE_ROOT/Applications"

echo "Making the disk image."
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$IMAGE_ROOT" -format UDZO "$WORK/$IMAGE_NAME" \
  || fail "hdiutil could not make the disk image."

mkdir -p "$DIST"
chmod 755 "$DIST"
chmod 644 "$WORK/$IMAGE_NAME"
mv -f "$WORK/$IMAGE_NAME" "$IMAGE"

cat <<STEPS
Done. The disk image is at: $IMAGE

The app is not signed by a known developer and not notarized.
macOS asks before it opens the app the first time. See "The app" in docs/MANUAL.md.
STEPS
