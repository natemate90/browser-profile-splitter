#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
export LC_ALL=C

BRAVE_TEAM_ID="KL8N8XSYF4"
BRAVE_BUNDLE_ID="com.brave.Browser"
BRAVE_REQUIREMENT='anchor apple generic and identifier "com.brave.Browser" and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "KL8N8XSYF4" and notarized'
IMAGE_REQUIREMENT='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "KL8N8XSYF4" and notarized'

VERSION_URL="https://versions.brave.com/latest/release-macos-arm64.version"
FEED_URL="https://updates.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/appcast.xml"
DOWNLOAD_PATTERN='^https://updates-cdn\.bravesoftware\.com/sparkle/Brave-Browser/stable-arm64/([0-9]{1,6}\.[0-9]{1,6})/Brave-Browser-arm64\.dmg$'

MAX_VERSION_BYTES=64
MAX_FEED_BYTES=1048576
MAX_IMAGE_BYTES=1073741824
MIN_FREE_KB=3145728
LOCK_STUCK_SECONDS=7200
RETRY_WAITS="5 15 45"

BASE="$HOME/Library/Application Support/BraveProfiles"
REAL_APP="/Applications/Brave Browser.app"
MASTER_DIR="$BASE/master.noindex"
MASTER_APP="$MASTER_DIR/Brave Browser.app"
APPS_DIR="$BASE/apps.noindex"
TMP_ROOT="$BASE/tmp.noindex"
LOCK_FILE="$BASE/update-run.lock"
BUSY_FILE="$BASE/update-busy-since"
MESSAGE_FILE="$BASE/update-reopen-message"
STATUS_FILE="$BASE/update-status"
LOG_FILE="$BASE/update.log"

CHECK_ONLY=0
HOLDING_LOCK=0
MOUNTED=0
FINISHED=0
STATUS_WRITTEN=0
ERR_LINE=0
WORK=""
MNT=""
INCOMING=""
PREVIOUS=""
PROBLEMS=""
LATEST=""
FEED=""
FEED_BUILD=""
FEED_URL_FOUND=""
FEED_LENGTH=""
MASTER_SHORT=""
MASTER_OK=0
NEW_SHORT=""

clean_text() {
  printf '%s' "$1" | tr -cd '[:print:]' | cut -c1-300
}

log() {
  [ "$CHECK_ONLY" -eq 0 ] || return 0
  [ -d "$BASE" ] || return 0
  if [ -f "$LOG_FILE" ] && [ -n "$(find "$LOG_FILE" -size +1024 2>/dev/null)" ]; then
    mv -f "$LOG_FILE" "$LOG_FILE.1" 2>/dev/null || true
  fi
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$(clean_text "$1")" >> "$LOG_FILE" 2>/dev/null || true
}

say() {
  printf '%s\n' "$1"
  log "$1"
}

status_value() {
  [ -f "$STATUS_FILE" ] || return 0
  sed -n "s/^$1=//p" "$STATUS_FILE" 2>/dev/null | head -n 1
}

write_status() {
  local result="$1" text="$2" now_epoch now_text
  local success success_epoch error error_time temp
  [ "$CHECK_ONLY" -eq 0 ] || return 0
  now_epoch="$(date +%s)"
  now_text="$(date '+%Y-%m-%d %H:%M:%S')"
  success="$(status_value last_success)"
  success_epoch="$(status_value last_success_epoch)"
  error="$(status_value last_error)"
  error_time="$(status_value last_error_time)"
  if [ "$result" = "ok" ]; then
    success="$now_text"
    success_epoch="$now_epoch"
  else
    error="$text"
    error_time="$now_text"
  fi
  [[ "$success_epoch" =~ ^[0-9]{1,12}$ ]] || success_epoch=""
  temp="$STATUS_FILE.$$"
  if ! {
    printf 'last_check=%s\n' "$now_text"
    printf 'last_check_epoch=%s\n' "$now_epoch"
    printf 'last_result=%s\n' "$result"
    printf 'last_message=%s\n' "$(clean_text "$text")"
    printf 'last_success=%s\n' "$(clean_text "$success")"
    printf 'last_success_epoch=%s\n' "$success_epoch"
    printf 'last_error=%s\n' "$(clean_text "$error")"
    printf 'last_error_time=%s\n' "$(clean_text "$error_time")"
    printf 'latest_version=%s\n' "$LATEST"
    printf 'master_version=%s\n' "$MASTER_SHORT"
  } > "$temp" 2>/dev/null || ! mv -f "$temp" "$STATUS_FILE" 2>/dev/null; then
    rm -f "$temp" 2>/dev/null
    echo "Warning: the status file could not be written: $STATUS_FILE" >&2
    log "Warning: the status file could not be written."
    return 0
  fi
  STATUS_WRITTEN=1
}

fail() {
  say "Failed: $1"
  write_status failed "$1"
  exit 1
}

fail_network() {
  say "Could not reach Brave: $1"
  write_status network "could not reach Brave: $1"
  exit 1
}

finish_ok() {
  say "$1"
  write_status ok "$1"
  FINISHED=1
  exit 0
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

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null || true
}

short_version() {
  local value
  value="$(plist_value "$1" CFBundleShortVersionString)"
  if [[ "$value" =~ ^[0-9]{1,6}(\.[0-9]{1,6}){3}$ ]]; then
    printf '%s' "$value"
  fi
}

add_problem() {
  if [ -z "$PROBLEMS" ]; then
    PROBLEMS="$1"
  else
    PROBLEMS="$PROBLEMS; $1"
  fi
}

verify_app() {
  local app="$1" mode="$2" assess details short build bundle
  PROBLEMS=""

  if [ -L "$app" ] || [ ! -d "$app" ]; then
    add_problem "app folder (it is a link or not a folder)"
    return 1
  fi
  if [ -L "$app/Contents" ] || [ ! -d "$app/Contents" ] \
    || [ -L "$app/Contents/Info.plist" ] || [ ! -f "$app/Contents/Info.plist" ]; then
    add_problem "app folder (its Info.plist is missing or is a link)"
    return 1
  fi

  if assess="$(spctl --assess --type execute -vv "$app" 2>&1)"; then
    if ! grep -qx "source=Notarized Developer ID" <<<"$assess" \
      || ! grep -Eq "^origin=Developer ID Application: .* \($BRAVE_TEAM_ID\)$" <<<"$assess"; then
      add_problem "Gatekeeper (accepted, but not as notarized Developer ID software from Brave)"
    fi
  else
    add_problem "Gatekeeper (spctl did not accept the app)"
  fi

  local said
  if ! said="$(codesign --verify --deep "$app" 2>&1)"; then
    add_problem "code signature (codesign --verify --deep)"
    log "codesign said about $app: $(head -c 600 <<<"$said" | tr '\n' ' ')"
  fi

  if ! said="$(codesign --verify -R="$BRAVE_REQUIREMENT" "$app" 2>&1)"; then
    add_problem "signing requirement (Brave's Developer ID plus Apple's notarization)"
    log "codesign said about the requirement on $app: $(head -c 600 <<<"$said" | tr '\n' ' ')"
  fi

  details="$(codesign -dv "$app" 2>&1)" || details=""
  if ! grep -qx "TeamIdentifier=$BRAVE_TEAM_ID" <<<"$details"; then
    add_problem "team id (it is not $BRAVE_TEAM_ID)"
  fi

  bundle="$(plist_value "$app" CFBundleIdentifier)"
  if [ "$bundle" != "$BRAVE_BUNDLE_ID" ] || ! grep -qx "Identifier=$BRAVE_BUNDLE_ID" <<<"$details"; then
    add_problem "bundle id (it is not $BRAVE_BUNDLE_ID)"
  fi

  short="$(short_version "$app")"
  build="$(plist_value "$app" CFBundleVersion)"
  [[ "$build" =~ ^[0-9]{1,6}\.[0-9]{1,6}$ ]] || build=""
  if [ -z "$short" ] || [ -z "$build" ]; then
    add_problem "version (the app's version numbers cannot be read)"
  elif [ "$mode" = "new" ]; then
    if [ "${short#*.}" != "$LATEST" ] || [ "$build" != "$FEED_BUILD" ]; then
      add_problem "version (the app is $short build $build, announced was $LATEST build $FEED_BUILD)"
    fi
    if [ "$MASTER_OK" -eq 1 ] && ! is_newer "$short" "$MASTER_SHORT"; then
      add_problem "no downgrade (the app is $short, the master already is $MASTER_SHORT)"
    fi
  fi
  NEW_SHORT="$short"

  [ -z "$PROBLEMS" ]
}

unmount_image() {
  [ "$MOUNTED" -eq 1 ] || return 0
  if hdiutil detach "$MNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MNT" -force -quiet >/dev/null 2>&1; then
    MOUNTED=0
    return 0
  fi
  log "Warning: the disk image at $MNT could not be unmounted."
  echo "Warning: the disk image at $MNT could not be unmounted." >&2
  return 1
}

cleanup() {
  local code=$?
  trap - EXIT
  set +e
  if unmount_image; then
    if [ -n "$WORK" ] && [[ "$WORK" == "$TMP_ROOT"/work.* ]]; then
      rm -rf "$WORK"
    fi
  fi
  if [ -n "$INCOMING" ] && [[ "$INCOMING" == "$MASTER_DIR"/.incoming-* ]]; then
    rm -rf "$INCOMING"
  fi
  if [ -n "$PREVIOUS" ] && [ -d "$PREVIOUS" ]; then
    if [ ! -e "$MASTER_APP" ]; then
      mv "$PREVIOUS" "$MASTER_APP" && log "Put the old master back."
    else
      rm -rf "$PREVIOUS" 2>/dev/null || log "Could not remove $PREVIOUS. You can delete it by hand."
    fi
  fi
  if [ "$code" -ne 0 ] && [ "$HOLDING_LOCK" -eq 1 ] && [ "$STATUS_WRITTEN" -eq 0 ]; then
    say "Failed: the updater stopped unexpectedly (exit code $code, line $ERR_LINE)."
    write_status failed "the updater stopped unexpectedly (exit code $code, line $ERR_LINE)."
  fi
  exit "$code"
}

clear_leftovers() {
  local item
  shopt -s nullglob
  for item in "$TMP_ROOT"/work.*; do
    if [ -d "$item/mnt" ]; then
      hdiutil detach "$item/mnt" -force -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$item" 2>/dev/null || log "Could not remove the leftover $item."
  done
  for item in "$MASTER_DIR"/.incoming-*; do
    rm -rf "$item" 2>/dev/null || log "Could not remove the leftover $item."
  done
  for item in "$MASTER_DIR"/.previous-*; do
    if [ ! -e "$MASTER_APP" ] && [ -d "$item" ] && [ ! -L "$item" ]; then
      mv "$item" "$MASTER_APP" && say "Put back the master that an interrupted run had moved aside."
    else
      rm -rf "$item" 2>/dev/null || log "Could not remove the leftover $item."
    fi
  done
  shopt -u nullglob
}

curl_reason() {
  case "$1" in
    5 | 6) echo "the host name could not be found" ;;
    7) echo "no connection could be made" ;;
    22) echo "the server answered with an error" ;;
    23) echo "the file could not be written" ;;
    28) echo "it took too long" ;;
    35 | 51 | 58 | 59 | 60 | 77 | 83 | 90 | 91) echo "the secure connection could not be trusted" ;;
    47) echo "the server tried to send us somewhere else" ;;
    63) echo "the answer was larger than allowed" ;;
    *) echo "curl error $1" ;;
  esac
}

fetch_text() {
  local wait code=0 text
  for wait in 0 $RETRY_WAITS; do
    if [ "$wait" -ne 0 ]; then
      echo "No answer from Brave. Trying again in $wait seconds." >&2
      sleep "$wait"
    fi
    code=0
    text="$(curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --silent --show-error \
      --max-redirs 0 --connect-timeout 20 --max-time 60 --max-filesize "$2" "$1" 2>/dev/null \
      | head -c "$(($2 + 1))")" || code=$?
    if [ "$code" -eq 0 ]; then
      printf '%s' "$text"
      return 0
    fi
  done
  return "$code"
}

request_image() {
  local out="$1"
  shift
  curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 --fail "$@" \
    --max-redirs 0 --connect-timeout 30 --max-time 3600 --speed-limit 20480 --speed-time 120 \
    --max-filesize "$MAX_IMAGE_BYTES" -o "$out" "$FEED_URL_FOUND"
}

fetch_image() {
  local wait code=0 bar=0
  if tty -s <&1 2>/dev/null; then
    bar=1
  fi
  for wait in 0 $RETRY_WAITS; do
    if [ "$wait" -ne 0 ]; then
      say "The download stopped. Trying again in $wait seconds."
      sleep "$wait"
    fi
    rm -f "$1"
    code=0
    if [ "$bar" -eq 1 ]; then
      request_image "$1" --progress-bar 2>&1 || code=$?
    else
      request_image "$1" --silent --show-error 2>/dev/null || code=$?
    fi
    if [ "$code" -eq 0 ]; then
      return 0
    fi
  done
  return "$code"
}

feed_value() {
  xmllint --nonet --xpath "$1" - <<<"$FEED" 2>/dev/null || true
}

ask_brave() {
  local code=0 item count

  LATEST="$(fetch_text "$VERSION_URL" "$MAX_VERSION_BYTES")" || code=$?
  if [ "$code" -ne 0 ]; then
    LATEST=""
    fail_network "versions.brave.com gave no answer after several tries, $(curl_reason "$code")."
  fi
  if ! [[ "$LATEST" =~ ^[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}$ ]]; then
    LATEST=""
    fail "versions.brave.com did not answer with a version number."
  fi

  FEED="$(fetch_text "$FEED_URL" "$MAX_FEED_BYTES")" || code=$?
  if [ "$code" -ne 0 ]; then
    fail_network "updates.bravesoftware.com gave no answer after several tries, $(curl_reason "$code")."
  fi
  if [ "${#FEED}" -gt "$MAX_FEED_BYTES" ]; then
    fail "Brave's update feed is larger than allowed."
  fi

  item="/rss/channel/item/enclosure[@*[local-name()='shortVersionString']='$LATEST.0' or @*[local-name()='shortVersionString']='$LATEST']"
  count="$(feed_value "count($item)")"
  if [ "$count" != "1" ]; then
    fail "Brave's update feed does not list version $LATEST exactly once, so there is no download address."
  fi
  FEED_URL_FOUND="$(feed_value "string($item/@url)")"
  FEED_BUILD="$(feed_value "string($item/@*[local-name()='version'])")"
  FEED_LENGTH="$(feed_value "string($item/@length)")"

  if ! [[ "$FEED_BUILD" =~ ^[0-9]{1,6}\.[0-9]{1,6}$ ]]; then
    FEED_BUILD=""
    fail "Brave's update feed gives no valid build number for version $LATEST."
  fi
  if ! [[ "$FEED_URL_FOUND" =~ $DOWNLOAD_PATTERN ]] || [ "${BASH_REMATCH[1]}" != "$FEED_BUILD" ]; then
    FEED_URL_FOUND=""
    fail "the download address in Brave's update feed is not the expected address on updates-cdn.bravesoftware.com."
  fi
  if ! [[ "$FEED_LENGTH" =~ ^[1-9][0-9]{0,11}$ ]] || [ "$FEED_LENGTH" -gt "$MAX_IMAGE_BYTES" ]; then
    FEED_LENGTH=""
    fail "Brave's update feed gives no valid size for the disk image, or it is over the limit."
  fi
}

look_at_installed() {
  local real_short=""
  MASTER_OK=0
  MASTER_SHORT=""
  if [ -e "$MASTER_APP" ] || [ -L "$MASTER_APP" ]; then
    if verify_app "$MASTER_APP" installed; then
      MASTER_OK=1
      MASTER_SHORT="$NEW_SHORT"
      say "Master: $MASTER_SHORT. It passes every check."
    else
      say "Master: present, but it fails these checks: $PROBLEMS. It will be replaced."
    fi
  else
    say "Master: none yet."
  fi
  NEW_SHORT=""
  if [ -d "$REAL_APP" ]; then
    real_short="$(short_version "$REAL_APP")"
    if [ -n "$real_short" ]; then
      say "Brave in /Applications: $real_short. It plays no part in this decision."
    else
      say "Brave in /Applications: present, but its version cannot be read. It is ignored."
    fi
  else
    say "Brave in /Applications: not installed. That is fine."
  fi
}

megabytes() {
  echo "$((($1 + 524288) / 1048576))"
}

fetch_and_swap() {
  local image size free details code=0

  mkdir -p "$MASTER_DIR" "$TMP_ROOT" || fail "could not create folders under $BASE."
  free="$(df -k "$BASE" 2>/dev/null | awk 'NR==2 {print $4}')"
  if ! [[ "$free" =~ ^[0-9]+$ ]] || [ "$free" -lt "$MIN_FREE_KB" ]; then
    fail "less than 3 GB is free on the disk. Nothing was downloaded."
  fi

  WORK="$(mktemp -d "$TMP_ROOT/work.XXXXXXXX")" || fail "could not create a private temp folder."
  MNT="$WORK/mnt"
  image="$WORK/Brave-Browser-arm64.dmg"
  mkdir "$MNT" || fail "could not create a private temp folder."

  say "Downloading $(megabytes "$FEED_LENGTH") MB from $FEED_URL_FOUND. This can take a few minutes."
  fetch_image "$image" || code=$?
  if [ "$code" -ne 0 ]; then
    fail_network "the download from updates-cdn.bravesoftware.com failed after several tries, $(curl_reason "$code")."
  fi
  if [ -L "$image" ] || [ ! -f "$image" ]; then
    fail "the download did not produce a file."
  fi
  size="$(stat -f %z "$image" 2>/dev/null || true)"
  if [ "$size" != "$FEED_LENGTH" ]; then
    fail "check failed: download size (got ${size:-nothing} bytes, Brave announced $FEED_LENGTH)."
  fi

  details="$(codesign -dv "$image" 2>&1)" || details=""
  if ! codesign --verify --strict -R="$IMAGE_REQUIREMENT" "$image" >/dev/null 2>&1 \
    || ! grep -qx "TeamIdentifier=$BRAVE_TEAM_ID" <<<"$details"; then
    fail "check failed: disk image signature (the image is not signed by Brave's team $BRAVE_TEAM_ID and notarized). It was not opened."
  fi

  if ! hdiutil attach -readonly -nobrowse -noautoopen -quiet -mountpoint "$MNT" "$image" </dev/null >/dev/null 2>&1; then
    fail "check failed: disk image (macOS could not open the downloaded image)."
  fi
  MOUNTED=1

  if ! verify_app "$MNT/Brave Browser.app" new; then
    fail "the downloaded Brave was refused. Failed checks: $PROBLEMS."
  fi
  say "The app in the disk image passes every check. It is $NEW_SHORT."

  INCOMING="$MASTER_DIR/.incoming-$$.app"
  if ! ditto "$MNT/Brave Browser.app" "$INCOMING" >/dev/null 2>&1; then
    fail "could not copy the app out of the disk image."
  fi
  if ! verify_app "$INCOMING" new; then
    fail "the copy of the downloaded Brave was refused. Failed checks: $PROBLEMS."
  fi

  if [ -e "$MASTER_APP" ] || [ -L "$MASTER_APP" ]; then
    PREVIOUS="$MASTER_DIR/.previous-$$.app"
    mv "$MASTER_APP" "$PREVIOUS" || fail "could not move the old master aside. It is still in place."
  fi
  if ! mv "$INCOMING" "$MASTER_APP"; then
    if [ -n "$PREVIOUS" ]; then
      mv "$PREVIOUS" "$MASTER_APP" || true
    fi
    fail "could not put the new master in place. The old master was put back."
  fi
  INCOMING=""
  MASTER_SHORT="$NEW_SHORT"
  MASTER_OK=1
  if [ -n "$PREVIOUS" ]; then
    rm -rf "$PREVIOUS" 2>/dev/null || log "Could not remove $PREVIOUS. You can delete it by hand."
  fi
}

note_running_profiles() {
  local app name text names=""
  shopt -s nullglob
  for app in "$APPS_DIR"/Brave\ *.app; do
    name="${app##*/Brave }"
    name="${name%.app}"
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] || continue
    is_newer "$MASTER_SHORT" "$(short_version "$app")" || continue
    if pgrep -f "$app/Contents/MacOS/Brave Browser" >/dev/null 2>&1; then
      names="${names:+$names, }$name"
    fi
  done
  shopt -u nullglob
  if [ -n "$names" ]; then
    text="Brave ${MASTER_SHORT#*.} is ready. Still running the old version: $names. Quit and reopen each of these profiles to apply it."
    say "$text"
    printf '%s\n' "$text" > "$MESSAGE_FILE" 2>/dev/null || log "Warning: the message about reopening profiles could not be saved."
  fi
}

case "${1:-}" in
  "") ;;
  --check) CHECK_ONLY=1 ;;
  --holding-lock) HOLDING_LOCK=1 ;;
  *)
    echo "usage: $(basename "$0") [--check]" >&2
    exit 2
    ;;
esac
[ $# -le 1 ] || { echo "usage: $(basename "$0") [--check]" >&2; exit 2; }

if [ "$(id -u)" -eq 0 ]; then
  echo "Stopped: do not run this with sudo." >&2
  exit 2
fi
if [[ "$HOME" != /* ]] || [ ! -d "$HOME" ] || [ ! -O "$HOME" ]; then
  echo "Stopped: the home folder is not valid." >&2
  exit 2
fi
if [ "$(uname -m)" != "arm64" ]; then
  echo "Stopped: this updater only fetches Brave for Apple Silicon Macs." >&2
  exit 2
fi

if [ "$CHECK_ONLY" -eq 0 ] && [ "$HOLDING_LOCK" -eq 0 ]; then
  SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
  mkdir -p "$BASE"
  if [ -L "$BASE" ] || [ ! -O "$BASE" ]; then
    echo "Stopped: $BASE is a link or is not yours." >&2
    exit 2
  fi
  code=0
  lockf -k -s -t 0 "$LOCK_FILE" /bin/bash "$SELF" --holding-lock || code=$?
  case "$code" in
    0)
      if [ -f "$MESSAGE_FILE" ]; then
        text="$(clean_text "$(head -c 400 "$MESSAGE_FILE")")"
        rm -f "$MESSAGE_FILE"
        if [ -n "$text" ] && [ ! -t 1 ]; then
          osascript -e 'on run argv' \
            -e 'display dialog (item 1 of argv) with title "Brave profiles" buttons {"OK"} default button 1 giving up after 3600' \
            -e 'end run' "$text" >/dev/null 2>&1 \
            || log "Warning: the message about reopening profiles could not be shown."
        fi
      fi
      exit 0
      ;;
    75)
      now="$(date +%s)"
      since="$(head -c 16 "$BUSY_FILE" 2>/dev/null || true)"
      since="${since%%[!0-9]*}"
      if [ -z "$since" ]; then
        since="$now"
        printf '%s\n' "$now" > "$BUSY_FILE" 2>/dev/null || true
      fi
      if [ $((now - since)) -gt "$LOCK_STUCK_SECONDS" ]; then
        text="another update run has held the lock since $(date -r "$since" '+%Y-%m-%d %H:%M'). It seems stuck. Restart the Mac if this message comes back."
        say "Failed: $text"
        write_status failed "$text"
        exit 1
      fi
      say "Another update run is in progress. Nothing was done."
      exit 0
      ;;
    1 | 2 | 130 | 143)
      exit "$code"
      ;;
    *)
      text="the lock could not be taken, or the run was killed (code $code)."
      say "Failed: $text"
      write_status failed "$text"
      exit 1
      ;;
  esac
fi

trap 'ERR_LINE=$LINENO' ERR
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if [ "$HOLDING_LOCK" -eq 1 ]; then
  code=0
  lockf -k -s -t 0 "$LOCK_FILE" true || code=$?
  if [ "$code" -ne 75 ]; then
    HOLDING_LOCK=0
    echo "Stopped: --holding-lock is for the updater's own use. Run it without that option." >&2
    exit 2
  fi
  rm -f "$BUSY_FILE" "$MESSAGE_FILE"
  clear_leftovers
else
  echo "Check only. Nothing will be changed."
fi

ask_brave
say "Latest stable Brave for Apple Silicon: $LATEST (build $FEED_BUILD)."
look_at_installed

if [ "$MASTER_OK" -eq 1 ] && ! is_newer "$LATEST" "${MASTER_SHORT#*.}"; then
  finish_ok "Nothing to do. The master is not older than $LATEST."
fi

if [ "$CHECK_ONLY" -eq 1 ]; then
  echo "A run without --check would download $FEED_URL_FOUND ($(megabytes "$FEED_LENGTH") MB), check it and make it the master."
  echo "Check only. Nothing was changed."
  FINISHED=1
  exit 0
fi

fetch_and_swap
unmount_image || true
note_running_profiles
finish_ok "Updated. The master is now Brave $MASTER_SHORT."
