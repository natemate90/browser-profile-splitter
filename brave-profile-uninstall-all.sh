#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

BASE="$HOME/Library/Application Support/BraveProfiles"
LAUNCHER_DIR="$HOME/Applications"
TRASH_DIR="$HOME/.Trash"
AGENT_FILE="$HOME/Library/LaunchAgents/local.brave-profiles.update.plist"
HANDLERS_FILE="$HOME/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"

APPS_DIR="$BASE/apps.noindex"
DATA_DIR="$BASE/data"
ROUTER_DATA="$BASE/router"
ROUTER_APP="$LAUNCHER_DIR/Brave Link Router.app"
ROUTER_PROGRAM="$ROUTER_APP/Contents/MacOS/brave-link-router"
ROUTER_ID="local.brave-profiles.link-router"
LAUNCHER_ID_PREFIX="local.brave-profile."
NAME_RULE='^[A-Za-z0-9][A-Za-z0-9 -]{0,30}$'
STAMP_GLOB='[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]'
TRASHED_FOLDERS="apps.noindex master.noindex icons logos previous.noindex update.lock"
TRASHED_FILES="icon-tool launcher.log update.log update.log.1"
HELPER_ITEMS="router notices tmp.noindex brave-profile-update.sh update-status update-agent.err update-run.lock update-busy-since update-reopen-message"
DEFAULT_APP_SCRIPT='ObjC.import("AppKit"); function run(argv) { try { var found = $.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.URLWithString(argv[0])); return ObjC.unwrap(found.path) || ""; } catch (problem) { return ""; } }'

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
UPDATE_UNINSTALL="$SCRIPT_DIR/brave-profile-update-uninstall.sh"
ROUTER_UNINSTALL="$SCRIPT_DIR/router/uninstall.sh"

DRY_RUN=0
DELETE_DATA=0
ONLY=""
STAMP="$(date '+%Y%m%d-%H%M%S')"
DEFAULT_STATE="unknown"
PROBLEMS=0
ROUTER_FOUND=0

ITEM_PATHS=()
ITEM_PARENTS=()
ITEM_KINDS=()
GONE_LINES=()
KEEP_LINES=()
SKIP_LINES=()
DATA_NAMES=()
BLOCK_LINES=()

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

usage() {
  echo "usage: $(basename "$0") [--dry-run] [--delete-data] [--profile <Name>]" >&2
  exit 2
}

present() {
  [ -e "$1" ] || [ -L "$1" ]
}

real_folder() {
  [ ! -L "$1" ] && [ -d "$1" ] && [ -O "$1" ]
}

no_link_on_the_way() {
  [ "$(cd "$1" 2>/dev/null && pwd -P)" = "$1" ]
}

same_spelling() {
  local path="$1" parent="$2" entry
  for entry in "$parent"/* "$parent"/.[!.]*; do
    if [ "$entry" = "$path" ]; then return 0; fi
  done
  return 1
}

checked() {
  local path="$1" parent="$2" kind="$3" name
  name="${path##*/}"
  if [ -z "$name" ] || [ "$name" = "." ] || [ "$name" = ".." ]; then return 1; fi
  [ "$path" = "$parent/$name" ] || return 1
  real_folder "$parent" || return 1
  no_link_on_the_way "$parent" || return 1
  same_spelling "$path" "$parent" || return 1
  [ ! -L "$path" ] || return 1
  [ -O "$path" ] || return 1
  if [ "$kind" = "folder" ]; then
    [ -d "$path" ] || return 1
  else
    [ -f "$path" ] || return 1
  fi
}

add_item() {
  local path="$1" parent="$2" kind="$3"
  present "$path" || return 0
  same_spelling "$path" "$parent" || return 0
  if checked "$path" "$parent" "$kind"; then
    ITEM_PATHS+=("$path")
    ITEM_PARENTS+=("$parent")
    ITEM_KINDS+=("$kind")
  else
    SKIP_LINES+=("$path (a link, not yours, or not a plain $kind)")
  fi
}

launcher_name() {
  local app="$1" id name
  real_folder "$app" || return 1
  real_folder "$app/Contents" || return 1
  real_folder "$app/Contents/Resources" || return 1
  [ -f "$app/Contents/Info.plist" ] && [ ! -L "$app/Contents/Info.plist" ] || return 1
  [ -f "$app/Contents/Resources/profile-name" ] && [ ! -L "$app/Contents/Resources/profile-name" ] || return 1
  name="$(head -c 64 "$app/Contents/Resources/profile-name")"
  [[ "$name" =~ $NAME_RULE ]] || return 1
  id="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Contents/Info.plist" 2>/dev/null || true)"
  [ "$id" = "$LAUNCHER_ID_PREFIX${name// /-}" ] || return 1
  printf '%s' "$name"
}

is_running() {
  pgrep -f "$1" >/dev/null 2>&1
}

trash_name() {
  local path="$1" rel ext=""
  case "$path" in
    "$BASE"/*) rel="${path#"$BASE"/}" ;;
    "$LAUNCHER_DIR"/*) rel="launcher ${path#"$LAUNCHER_DIR"/}" ;;
    *) rel="${path##*/}" ;;
  esac
  rel="${rel//\// }"
  case "$rel" in
    *.app)
      ext=".app"
      rel="${rel%.app}"
      ;;
  esac
  printf '%s' "BraveProfiles $rel $STAMP$ext"
}

remove_item() {
  local path="$1" parent="$2" kind="$3" target try=1
  present "$path" || return 0
  if ! checked "$path" "$parent" "$kind"; then
    echo "Left alone, it changed since the list was made: $path"
    PROBLEMS=$((PROBLEMS + 1))
    return 0
  fi
  target="$TRASH_DIR/$(trash_name "$path")"
  while present "$target"; do
    try=$((try + 1))
    target="$TRASH_DIR/$try $(trash_name "$path")"
  done
  if real_folder "$TRASH_DIR" && mv "$path" "$target" 2>/dev/null; then
    echo "Moved to the Trash: $path"
    echo "  It is now: $target"
  elif rm -rf "$path" 2>/dev/null; then
    echo "Deleted for good, the Trash did not take it: $path"
  else
    echo "Could not remove: $path"
    PROBLEMS=$((PROBLEMS + 1))
  fi
}

ask_word() {
  local word="$1" question="$2" answer=""
  if ! tty -s; then
    echo "There is no terminal to ask at."
    return 1
  fi
  printf '%s' "$question"
  IFS= read -r answer || answer=""
  [ "$answer" = "$word" ]
}

handler_from_file() {
  local index scheme id found=""
  [ -f "$HANDLERS_FILE" ] || return 0
  for ((index = 0; index < 600; index++)); do
    /usr/libexec/PlistBuddy -c "Print :LSHandlers:$index" "$HANDLERS_FILE" >/dev/null 2>&1 || break
    scheme="$(/usr/libexec/PlistBuddy -c "Print :LSHandlers:$index:LSHandlerURLScheme" "$HANDLERS_FILE" 2>/dev/null || true)"
    if [ "$scheme" != "http" ] && [ "$scheme" != "https" ]; then continue; fi
    id="$(/usr/libexec/PlistBuddy -c "Print :LSHandlers:$index:LSHandlerRoleAll" "$HANDLERS_FILE" 2>/dev/null || true)"
    id="$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')"
    [ -n "$id" ] || continue
    if [ "$id" = "$ROUTER_ID" ]; then
      echo "router"
      return 0
    fi
    found="other"
  done
  echo "$found"
}

find_default_browser() {
  local scheme app id answers=0 from_file
  DEFAULT_STATE="unknown"
  for scheme in http https; do
    app="$(osascript -l JavaScript -e "$DEFAULT_APP_SCRIPT" "$scheme://example.com/" 2>/dev/null || true)"
    [[ "$app" == /*.app ]] || continue
    [ -d "$app" ] || continue
    id="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Contents/Info.plist" 2>/dev/null || true)"
    [ -n "$id" ] || continue
    if [ "$id" = "$ROUTER_ID" ] || [ "$app" = "$ROUTER_APP" ]; then
      DEFAULT_STATE="router"
      return 0
    fi
    answers=$((answers + 1))
  done
  from_file="$(handler_from_file)"
  if [ "$from_file" = "router" ]; then
    DEFAULT_STATE="router"
  elif [ "$answers" -eq 2 ] || [ "$from_file" = "other" ]; then
    DEFAULT_STATE="other"
  fi
}

print_lines() {
  local title="$1" line
  shift
  echo
  echo "$title"
  for line in "$@"; do
    echo "  $line"
  done
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --delete-data) DELETE_DATA=1 ;;
    --profile)
      [ $# -ge 2 ] && [ -n "$2" ] || usage
      ONLY="$2"
      shift
      ;;
    *) usage ;;
  esac
  shift
done

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."
if [[ "$HOME" != /* ]] || [ ! -d "$HOME" ] || [ ! -O "$HOME" ]; then
  fail "the home folder is not valid."
fi
no_link_on_the_way "$HOME" || fail "the path of the home folder holds a link: $HOME"
if [ -n "$ONLY" ]; then
  [[ "$ONLY" =~ $NAME_RULE ]] \
    || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."
else
  [ -f "$UPDATE_UNINSTALL" ] && [ ! -L "$UPDATE_UNINSTALL" ] \
    || fail "brave-profile-update-uninstall.sh must sit next to this script."
  [ -f "$ROUTER_UNINSTALL" ] && [ ! -L "$ROUTER_UNINSTALL" ] \
    || fail "router/uninstall.sh must sit next to this script."
fi

if present "$BASE"; then
  if ! real_folder "$BASE" || ! no_link_on_the_way "$BASE"; then
    fail "$BASE is a link or is not yours. Nothing was changed."
  fi
fi
if present "$LAUNCHER_DIR"; then
  if ! real_folder "$LAUNCHER_DIR" || ! no_link_on_the_way "$LAUNCHER_DIR"; then
    fail "$LAUNCHER_DIR is a link or is not yours. Nothing was changed."
  fi
fi

shopt -s nullglob

if [ -n "$ONLY" ]; then
  for app in "$LAUNCHER_DIR"/*.app; do
    if [ "$(launcher_name "$app" || true)" = "$ONLY" ]; then
      add_item "$app" "$LAUNCHER_DIR" folder
    elif [ "$app" = "$LAUNCHER_DIR/Brave $ONLY.app" ]; then
      SKIP_LINES+=("$app (not a launcher made by the installer)")
    fi
  done
  add_item "$APPS_DIR/Brave $ONLY.app" "$APPS_DIR" folder
  add_item "$BASE/icons/$ONLY.png" "$BASE/icons" file
  add_item "$BASE/icons/$ONLY.colour" "$BASE/icons" file
  add_item "$BASE/logos/$ONLY.png" "$BASE/logos" file
  add_item "$BASE/notices/restart-$ONLY" "$BASE/notices" file
  add_item "$BASE/notices/copy-$ONLY" "$BASE/notices" file
  for old in "$BASE/previous.noindex/Brave $ONLY "$STAMP_GLOB.app; do
    add_item "$old" "$BASE/previous.noindex" folder
  done
  if present "$DATA_DIR/$ONLY" && same_spelling "$DATA_DIR/$ONLY" "$DATA_DIR"; then
    if checked "$DATA_DIR/$ONLY" "$DATA_DIR" folder; then
      DATA_NAMES+=("$ONLY")
    else
      SKIP_LINES+=("$DATA_DIR/$ONLY (a link, not yours, or not a plain folder)")
    fi
  fi
  if [ "${#ITEM_PATHS[@]}" -eq 0 ] && [ "${#DATA_NAMES[@]}" -eq 0 ] && [ "${#SKIP_LINES[@]}" -eq 0 ]; then
    fail "no profile named \"$ONLY\" was found."
  fi
  if is_running "$APPS_DIR/Brave $ONLY.app/Contents/MacOS/Brave Browser"; then
    BLOCK_LINES+=("Brave $ONLY is running. Quit it first.")
  fi
else
  GONE_LINES+=("The daily update run, the installed updater, its status files and its temp folder")
  if present "$AGENT_FILE"; then
    GONE_LINES+=("$AGENT_FILE")
  fi
  if present "$ROUTER_APP"; then
    ROUTER_FOUND=1
    GONE_LINES+=("The link router: $ROUTER_APP")
  fi
  if present "$ROUTER_DATA"; then
    if checked "$ROUTER_DATA" "$BASE" folder; then
      add_item "$ROUTER_DATA" "$BASE" folder
    else
      GONE_LINES+=("The link at $ROUTER_DATA. Only the link goes, not what it points to.")
    fi
  fi
  for app in "$LAUNCHER_DIR"/*.app; do
    [ "$app" != "$ROUTER_APP" ] || continue
    if launcher_name "$app" >/dev/null; then
      add_item "$app" "$LAUNCHER_DIR" folder
    else
      case "${app##*/}" in
        Brave\ *) SKIP_LINES+=("$app (not a launcher made by the installer)") ;;
      esac
    fi
  done
  for name in $TRASHED_FOLDERS; do
    add_item "$BASE/$name" "$BASE" folder
  done
  for name in $TRASHED_FILES; do
    add_item "$BASE/$name" "$BASE" file
  done
  if real_folder "$DATA_DIR"; then
    for folder in "$DATA_DIR"/* "$DATA_DIR"/.[!.]*; do
      name="${folder##*/}"
      if [[ "$name" =~ $NAME_RULE ]] && checked "$folder" "$DATA_DIR" folder; then
        DATA_NAMES+=("$name")
      elif [ "$name" != ".DS_Store" ]; then
        SKIP_LINES+=("$folder (not a profile data folder made by the installer)")
      fi
    done
  elif present "$DATA_DIR"; then
    SKIP_LINES+=("$DATA_DIR (a link, not yours, or not a plain folder)")
  fi
  if real_folder "$BASE"; then
    for entry in "$BASE"/* "$BASE"/.[!.]*; do
      name="${entry##*/}"
      case " $TRASHED_FOLDERS $TRASHED_FILES $HELPER_ITEMS data .DS_Store " in
        *" $name "*) ;;
        *) SKIP_LINES+=("$entry (not made by these scripts)") ;;
      esac
    done
  fi
  if real_folder "$APPS_DIR"; then
    for app in "$APPS_DIR"/*.app; do
      if is_running "$app/Contents/MacOS/Brave Browser"; then
        name="${app##*/}"
        BLOCK_LINES+=("${name%.app} is running. Quit it first.")
      fi
    done
  fi
  if is_running "$ROUTER_PROGRAM"; then
    BLOCK_LINES+=("Brave Link Router is running. Quit it with: pkill -f \"$ROUTER_PROGRAM\"")
  fi
  if [ -f "$BASE/update-run.lock" ] && [ ! -L "$BASE/update-run.lock" ]; then
    code=0
    lockf -k -s -t 0 "$BASE/update-run.lock" true || code=$?
    if [ "$code" -eq 75 ]; then
      BLOCK_LINES+=("An update run is in progress. Wait until it has finished.")
    fi
  fi
  if [ "$ROUTER_FOUND" -eq 1 ]; then
    find_default_browser
    if [ "$DEFAULT_STATE" = "router" ]; then
      BLOCK_LINES+=("Brave Link Router is still the default browser. Open System Settings, then Desktop & Dock. Set \"Default web browser\" to another browser.")
    fi
  fi
fi

shopt -u nullglob

for ((i = 0; i < ${#DATA_NAMES[@]}; i++)); do
  if [ "$DELETE_DATA" -eq 1 ]; then
    ITEM_PATHS+=("$DATA_DIR/${DATA_NAMES[i]}")
    ITEM_PARENTS+=("$DATA_DIR")
    ITEM_KINDS+=("folder")
  else
    KEEP_LINES+=("Profile data of ${DATA_NAMES[i]}, with its logins, history and bookmarks: $DATA_DIR/${DATA_NAMES[i]}")
  fi
done
KEEP_LINES+=("The regular Brave in /Applications and its own data. They are never touched.")

if [ "${#GONE_LINES[@]}" -gt 0 ]; then
  print_lines "Deleted for good:" "${GONE_LINES[@]}"
fi
if [ "${#ITEM_PATHS[@]}" -gt 0 ]; then
  print_lines "Moved to the Trash, or deleted for good when the Trash does not take it:" "${ITEM_PATHS[@]}"
fi
print_lines "Kept:" "${KEEP_LINES[@]}"
if [ "${#SKIP_LINES[@]}" -gt 0 ]; then
  print_lines "Left alone:" "${SKIP_LINES[@]}"
fi
if [ "$ROUTER_FOUND" -eq 1 ] && [ "$DEFAULT_STATE" = "unknown" ]; then
  print_lines "Default browser:" "It could not be read. You are asked to confirm it before the router is removed."
fi
if [ "${#BLOCK_LINES[@]}" -gt 0 ]; then
  print_lines "This stops the run:" "${BLOCK_LINES[@]}"
fi
echo

if [ "$DRY_RUN" -eq 1 ]; then
  echo "Dry run. Nothing was changed."
  exit 0
fi
if [ "${#BLOCK_LINES[@]}" -gt 0 ]; then
  fail "see the list above. Nothing was changed."
fi
if [ "${#GONE_LINES[@]}" -eq 0 ] && [ "${#ITEM_PATHS[@]}" -eq 0 ]; then
  echo "There is nothing to remove."
  exit 0
fi

if ! ask_word yes "Type yes to go on, or anything else to stop: "; then
  fail "you did not type yes. Nothing was changed."
fi

if [ "$ROUTER_FOUND" -eq 1 ] && [ "$DEFAULT_STATE" = "unknown" ]; then
  echo
  echo "The default browser could not be read."
  echo "Open System Settings, then Desktop & Dock."
  echo "\"Default web browser\" must name a browser other than Brave Link Router."
  if ! ask_word yes "Type yes when another browser is the default: "; then
    fail "the default browser was not confirmed. Nothing was changed."
  fi
fi

if [ "$DELETE_DATA" -eq 1 ] && [ "${#DATA_NAMES[@]}" -gt 0 ]; then
  echo
  echo "These profile data folders will be removed. They hold logins, history and bookmarks."
  for ((i = 0; i < ${#DATA_NAMES[@]}; i++)); do
    size="$(du -sh "$DATA_DIR/${DATA_NAMES[i]}" 2>/dev/null | cut -f 1 | tr -d ' ' || true)"
    echo "  ${DATA_NAMES[i]}  ${size:-size unknown}  $DATA_DIR/${DATA_NAMES[i]}"
  done
  echo "They go to the Trash when macOS allows it. Otherwise they are deleted for good."
  if ! ask_word delete "Type delete to remove them, or anything else to stop: "; then
    fail "you did not type delete. Nothing was changed. Run it without --delete-data to keep the data."
  fi
fi

echo
if [ -z "$ONLY" ]; then
  if /bin/bash "$UPDATE_UNINSTALL" >/dev/null; then
    echo "Removed the daily update run and the installed updater."
  else
    echo "The daily update run could not be removed. See the message above."
    PROBLEMS=$((PROBLEMS + 1))
  fi
  for ((i = 0; i < ${#ITEM_PATHS[@]}; i++)); do
    if [ "${ITEM_PATHS[i]}" = "$ROUTER_DATA" ]; then
      remove_item "${ITEM_PATHS[i]}" "${ITEM_PARENTS[i]}" "${ITEM_KINDS[i]}"
    fi
  done
  if present "$ROUTER_APP" || present "$ROUTER_DATA"; then
    if /bin/bash "$ROUTER_UNINSTALL" >/dev/null; then
      echo "Removed the link router."
    else
      echo "The link router could not be removed. See the message above."
      PROBLEMS=$((PROBLEMS + 1))
    fi
  fi
fi

for ((i = 0; i < ${#ITEM_PATHS[@]}; i++)); do
  remove_item "${ITEM_PATHS[i]}" "${ITEM_PARENTS[i]}" "${ITEM_KINDS[i]}"
done

if [ -z "$ONLY" ]; then
  rmdir "$DATA_DIR" 2>/dev/null || true
  rmdir "$BASE" 2>/dev/null || true
fi

echo
if [ "$DELETE_DATA" -eq 0 ] && [ "${#DATA_NAMES[@]}" -gt 0 ]; then
  echo "Kept the profile data. It holds logins, history and bookmarks:"
  for ((i = 0; i < ${#DATA_NAMES[@]}; i++)); do
    echo "  $DATA_DIR/${DATA_NAMES[i]}"
  done
fi
echo "Empty the Trash to free the disk space."
if [ "$PROBLEMS" -gt 0 ]; then
  fail "$PROBLEMS item(s) could not be removed. See the lines above."
fi
echo "Done."
