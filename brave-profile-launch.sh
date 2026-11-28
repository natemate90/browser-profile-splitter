#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

SOURCE_APP="/Applications/Brave Browser.app"
BRAVE_TEAM_ID="KL8N8XSYF4"

BASE="$HOME/Library/Application Support/BraveProfiles"
APPS_DIR="$BASE/apps.noindex"
DATA_DIR="$BASE/data"
OLD_DIR="$BASE/previous.noindex"
LOCK_DIR="$BASE/update.lock"
LOG_FILE="$BASE/launcher.log"
REAL_APP="/Applications/Brave Browser.app"

MASTER_APP="$BASE/master.noindex/Brave Browser.app"
UPDATER="$BASE/brave-profile-update.sh"
UPDATE_AGENT="local.brave-profiles.update"
STATUS_FILE="$BASE/update-status"
UPDATE_LOG="$BASE/update.log"
NOTICE_DIR="$BASE/notices"
SOURCES=()

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG_FILE" 2>/dev/null || true
}

fail() {
  log "Stopped: $1"
  echo "Stopped: $1" >&2
  exit 1
}

check_is_real_brave() {
  local details
  codesign --verify --deep "$1" >>"$LOG_FILE" 2>&1 || return 1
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

update_copy() {
  local temp_app="$APPS_DIR/.incoming-$NAME-$$.app"
  local old_app="$OLD_DIR/Brave $NAME $(date '+%Y%m%d-%H%M%S').app"

  check_is_real_brave "$SOURCE_APP" || { log "Update skipped: Brave failed its check."; return 1; }

  ditto "$SOURCE_APP" "$temp_app" || { rm -rf "$temp_app"; return 1; }

  if ! check_is_real_brave "$temp_app"; then
    rm -rf "$temp_app"
    log "Update skipped: the fresh copy failed its check."
    return 1
  fi

  if [ -x "$BASE/icon-tool" ] && [ -f "$BASE/icons/$NAME.png" ]; then
    "$BASE/icon-tool" apply "$BASE/icons/$NAME.png" "$temp_app" >>"$LOG_FILE" 2>&1 \
      || log "Could not set the custom icon on \"$NAME\"."
  fi

  mkdir -p "$OLD_DIR" || { rm -rf "$temp_app"; return 1; }

  mv "$COPY_APP" "$old_app" || { rm -rf "$temp_app"; return 1; }
  if ! mv "$temp_app" "$COPY_APP"; then
    mv "$old_app" "$COPY_APP"
    rm -rf "$temp_app"
    return 1
  fi

  rm -rf "$old_app" 2>/dev/null || log "Could not remove $old_app. You can delete it by hand."
  return 0
}

pick_sources() {
  local dotted='^[0-9]+(\.[0-9]+)*$' master_version="" real_version=""
  SOURCES=()
  if [ -d "$MASTER_APP" ] && [ ! -L "$MASTER_APP" ] && [ -O "$MASTER_APP" ]; then
    master_version="$(read_version "$MASTER_APP")"
    [[ "$master_version" =~ $dotted ]] || master_version=""
  fi
  if [ -d "$REAL_APP" ]; then
    real_version="$(read_version "$REAL_APP")"
    [[ "$real_version" =~ $dotted ]] || real_version=""
  fi
  if [ -n "$master_version" ] && [ -n "$real_version" ]; then
    if is_newer "$real_version" "$master_version"; then
      SOURCES=("$REAL_APP" "$MASTER_APP")
    else
      SOURCES=("$MASTER_APP" "$REAL_APP")
    fi
  elif [ -n "$master_version" ]; then
    SOURCES=("$MASTER_APP")
  elif [ -n "$real_version" ]; then
    SOURCES=("$REAL_APP")
  fi
}

status_value() {
  [ -f "$STATUS_FILE" ] || return 0
  sed -n "s/^$1=//p" "$STATUS_FILE" 2>/dev/null | head -n 1 | tr -cd '[:print:]' | cut -c1-300
}

show_message() {
  local text="$1" stamp="$2"
  (
    set -m
    (
      osascript -e 'on run argv' \
        -e 'display dialog (item 1 of argv) with title "Brave profiles" buttons {"OK"} default button 1 giving up after 82800' \
        -e 'end run' "$text" >/dev/null 2>&1 \
        || { rm -f "$stamp"; log "Could not show this message: $text"; }
    ) &
  ) >/dev/null 2>&1
}

show_once_a_day() {
  local text="$1" stamp="$NOTICE_DIR/$2" now key old_key="" old_time=""
  now="$(date +%s)"
  key="$(printf '%s' "${3:-$text}" | cksum | cut -d ' ' -f 1)"
  if [ -f "$stamp" ]; then
    read -r old_key old_time < "$stamp" || true
  fi
  [[ "$old_time" =~ ^[0-9]{1,12}$ ]] || old_time=0
  if [ "$old_key" = "$key" ] && [ $((now - old_time)) -lt 86400 ]; then
    return 0
  fi
  mkdir -p "$NOTICE_DIR" || return 0
  printf '%s %s\n' "$key" "$now" > "$stamp" || return 0
  log "Showing: $text"
  show_message "$text" "$stamp"
}

start_updater() {
  local gap="$1" now stamp="$NOTICE_DIR/started" last=""
  now="$(date +%s)"
  if [ -f "$stamp" ]; then
    read -r last < "$stamp" || true
  fi
  [[ "$last" =~ ^[0-9]{1,12}$ ]] || last=0
  [ $((now - last)) -ge "$gap" ] || return 0
  mkdir -p "$NOTICE_DIR" || return 0
  printf '%s\n' "$now" > "$stamp" || return 0
  if launchctl kickstart "gui/$(id -u)/$UPDATE_AGENT" >/dev/null 2>&1; then
    log "Asked the daily updater to check now."
    return 0
  fi
  if [ -f "$UPDATER" ] && [ -x "$UPDATER" ] && [ -O "$UPDATER" ] && [ ! -L "$UPDATER" ]; then
    (
      set -m
      "$UPDATER" >/dev/null 2>&1 &
    ) >/dev/null 2>&1
    log "Started the updater in the background."
  fi
}

update_watch() {
  local now result check_time success_time success_text error problem="" key="" age
  [ -f "$STATUS_FILE" ] || [ -f "$UPDATER" ] || return 0
  now="$(date +%s)"
  result="$(status_value last_result)"
  check_time="$(status_value last_check_epoch)"
  success_time="$(status_value last_success_epoch)"
  success_text="$(status_value last_success)"
  error="$(status_value last_error)"
  [[ "$check_time" =~ ^[0-9]{1,12}$ ]] || check_time=0
  [[ "$success_time" =~ ^[0-9]{1,12}$ ]] || success_time=0

  if [ "$result" = "failed" ]; then
    problem="The last Brave update failed: ${error:-no reason was recorded} Brave keeps working on the version it has. Details: $UPDATE_LOG"
  elif [ ! -f "$UPDATER" ] || [ ! -x "$UPDATER" ]; then
    problem="The Brave updater is missing, so Brave gets no updates. Run brave-profile-update-install.sh again."
  elif [ "$success_time" -gt 0 ] && [ $((now - success_time)) -gt 259200 ]; then
    problem="No Brave update check has succeeded since $success_text. Brave may be out of date."
    key="$problem"
    if [ "$result" = "network" ] && [ -n "$error" ]; then
      problem="$problem Last reason: $error"
    fi
    problem="$problem Details: $UPDATE_LOG"
  elif [ "$success_time" -eq 0 ]; then
    age="$(stat -f %m "$UPDATER" 2>/dev/null || echo "$now")"
    [[ "$age" =~ ^[0-9]{1,12}$ ]] || age="$now"
    if [ $((now - age)) -gt 259200 ]; then
      problem="The Brave updater was installed more than 3 days ago and has never finished a check. Details: $UPDATE_LOG"
    fi
  fi
  if [ -n "$problem" ]; then
    show_once_a_day "$problem" "update-problem" "${key:-$problem}"
  fi

  if [ "$result" = "network" ]; then
    if [ $((now - check_time)) -gt 900 ]; then
      start_updater 900
    fi
  elif [ $((now - check_time)) -gt 86400 ]; then
    start_updater 3600
  fi
}

restart_notice() {
  local stamp="$NOTICE_DIR/restart-$NAME" seen="" text
  is_newer "$NEWEST_VERSION" "$COPY_VERSION" || return 0
  if [ -f "$stamp" ]; then
    read -r seen < "$stamp" || true
  fi
  [ "$seen" != "$NEWEST_VERSION" ] || return 0
  mkdir -p "$NOTICE_DIR" || return 0
  printf '%s\n' "$NEWEST_VERSION" > "$stamp" || return 0
  text="Brave $NAME is still running version $COPY_VERSION. Version $NEWEST_VERSION is ready. Quit Brave $NAME and open it again to apply it."
  log "Showing: $text"
  show_message "$text" "$stamp"
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
NAME_FILE="$SELF_DIR/../Resources/profile-name"
[ -f "$NAME_FILE" ] || fail "the launcher has no profile name."
NAME="$(head -c 64 "$NAME_FILE")"

[[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] || fail "the profile name is not valid."

COPY_APP="$APPS_DIR/Brave $NAME.app"
PROFILE_DATA="$DATA_DIR/$NAME"

[ -d "$COPY_APP" ] || fail "the Brave copy for \"$NAME\" is missing. Run the installer again."

if [ ! -d "$PROFILE_DATA" ] || [ -L "$PROFILE_DATA" ] || [ ! -O "$PROFILE_DATA" ]; then
  fail "the data folder for \"$NAME\" is missing or is not yours."
fi

REFRESH_ONLY=0
if [ "${1:-}" = "--refresh" ]; then
  REFRESH_ONLY=1
fi
REFRESH_OK=0

pick_sources
NEWEST_VERSION=""
if [ "${#SOURCES[@]}" -gt 0 ]; then
  NEWEST_VERSION="$(read_version "${SOURCES[0]}")"
fi
COPY_VERSION="$(read_version "$COPY_APP")"

if pgrep -f "$COPY_APP/Contents/MacOS/Brave Browser" >/dev/null; then
  if [ "$REFRESH_ONLY" -eq 1 ]; then
    fail "quit Brave $NAME first, so its app copy can be replaced."
  fi
  open -a "$COPY_APP"
  restart_notice || true
  update_watch || true
  exit 0
fi

if [ "$REFRESH_ONLY" -eq 1 ] && [ "${#SOURCES[@]}" -eq 0 ]; then
  fail "there is no Brave app to copy from. Run brave-profile-update.sh first."
fi

UPDATE_FAILED=0

if [ "$REFRESH_ONLY" -eq 1 ] || is_newer "$NEWEST_VERSION" "$COPY_VERSION"; then
  if [ -d "$LOCK_DIR" ] && [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +10 2>/dev/null)" ]; then
    rmdir "$LOCK_DIR" 2>/dev/null || true
  fi

  if mkdir "$LOCK_DIR" 2>/dev/null; then
    trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT
    for ((n = 0; n < ${#SOURCES[@]}; n++)); do
      SOURCE_APP="${SOURCES[n]}"
      SOURCE_VERSION="$(read_version "$SOURCE_APP")"
      if [ "$REFRESH_ONLY" -eq 0 ] && ! is_newer "$SOURCE_VERSION" "$COPY_VERSION"; then
        continue
      fi
      log "Updating \"$NAME\" from $COPY_VERSION to $SOURCE_VERSION, taken from $SOURCE_APP."
      if update_copy; then
        REFRESH_OK=1
        log "Update of \"$NAME\" finished."
        break
      fi
      log "Update of \"$NAME\" from $SOURCE_APP failed."
    done
    if [ "$REFRESH_OK" -eq 0 ]; then
      UPDATE_FAILED=1
      log "Update of \"$NAME\" failed. Starting the old copy."
    fi
  else
    log "Another update is running. Starting \"$NAME\" as it is."
  fi
fi

if [ "$REFRESH_ONLY" -eq 1 ]; then
  [ "$REFRESH_OK" -eq 1 ] || fail "the app copy of \"$NAME\" could not be replaced. See $LOG_FILE."
  exit 0
fi

open -n -a "$COPY_APP" --args --user-data-dir="$PROFILE_DATA"

if [ "$UPDATE_FAILED" -eq 1 ]; then
  show_once_a_day "Brave $NAME could not be updated to $NEWEST_VERSION. It started on version $COPY_VERSION. Details: $LOG_FILE" "copy-$NAME" || true
fi
update_watch || true
