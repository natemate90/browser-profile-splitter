#!/bin/bash
set -uo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

REPO="$(cd "$(dirname "$0")/.." && pwd)"
UPDATER_SOURCE="$REPO/brave-profile-update.sh"
LAUNCH_SOURCE="$REPO/brave-profile-launch.sh"
UPDATER=""

GOOD_TEAM="KL8N8XSYF4"
GOOD_ID="com.brave.Browser"
DMG_URL="https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg"

PARENT="$(mktemp -d "${TMPDIR:-/tmp}/brave-test.XXXXXX")"
PARENT="$(cd "$PARENT" && pwd -P)"
trap 'rm -rf "$PARENT"' EXIT

ROOT=""
BASE=""
MASTER=""
OUT=""
RC=0
PASSED=0
FAILED=0
NUMBER=0

pass() {
  PASSED=$((PASSED + 1))
  echo "ok   - $1"
}

flunk() {
  FAILED=$((FAILED + 1))
  echo "FAIL - $1"
  if [ -n "$OUT" ]; then
    echo "$OUT" | sed 's/^/         /'
  fi
}

check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    pass "$label"
  else
    flunk "$label"
  fi
}

out_has() {
  grep -qF -- "$1" <<<"$OUT"
}

file_has() {
  grep -qF -- "$2" "$1" 2>/dev/null
}

file_lacks() {
  ! grep -qF -- "$2" "$1" 2>/dev/null
}

missing() {
  [ ! -e "$1" ] && [ ! -L "$1" ]
}

no_leftovers() {
  [ -z "$(ls -A "$BASE/tmp.noindex" 2>/dev/null)" ] \
    && [ -z "$(find "$BASE/master.noindex" -maxdepth 1 -name '.*.app' 2>/dev/null)" ]
}

rewrite_line() {
  local file="$1" old="$2" new="$3" count line
  count="$(grep -cxF -- "$old" "$file")"
  if [ "$count" -ne 1 ]; then
    echo "TEST SETUP FAILED: expected this line exactly once in $file, found it $count times:" >&2
    echo "  $old" >&2
    exit 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "$old" ]; then
      printf '%s\n' "$new"
    else
      printf '%s\n' "$line"
    fi
  done < "$file" > "$file.tmp"
  mv "$file.tmp" "$file"
}

make_test_copy() {
  local source="$1" copy="$2"
  cp "$source" "$copy"
  rewrite_line "$copy" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "PATH=\"$ROOT/stubs:/usr/bin:/bin:/usr/sbin:/sbin\""
  rewrite_line "$copy" 'BASE="$HOME/Library/Application Support/BraveProfiles"' "BASE=\"$ROOT/base\""
  rewrite_line "$copy" 'REAL_APP="/Applications/Brave Browser.app"' "REAL_APP=\"$ROOT/Applications/Brave Browser.app\""
  chmod 700 "$copy"
}

lock_is_held() {
  local code=0
  lockf -k -s -t 0 "$BASE/update-run.lock" true || code=$?
  [ "$code" -eq 75 ]
}

line_count_is() {
  local count=0
  if [ -f "$1" ]; then
    count="$(grep -cF -- "$2" "$1")"
  fi
  [ "$count" -eq "$3" ]
}

master_version() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$MASTER/Contents/Info.plist" 2>/dev/null
}

master_is() {
  [ "$(master_version)" = "$1" ]
}

make_app() {
  local dir="$1" short="$2" build="$3" team="${4:-$GOOD_TEAM}" bundle="${5:-$GOOD_ID}"
  mkdir -p "$dir/Contents/MacOS" "$dir/Contents/fake"
  cat > "$dir/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>$bundle</string>
  <key>CFBundleShortVersionString</key>
  <string>$short</string>
  <key>CFBundleVersion</key>
  <string>$build</string>
</dict>
</plist>
PLIST
  printf '%s\n' "$team" > "$dir/Contents/fake/team"
  printf '%s\n' "$bundle" > "$dir/Contents/fake/identifier"
  printf 'fake binary %s\n' "$short" > "$dir/Contents/MacOS/Brave Browser"
}

make_image() {
  local fixture="$1" team="${2:-$GOOD_TEAM}"
  printf 'image=%s\nteam=%s\n' "$fixture" "$team" > "$ROOT/net/image.dmg"
}

announce() {
  local public="$1" build="$2" url="${3:-$DMG_URL}" length="${4:-}"
  if [ -z "$length" ]; then
    length="$(stat -f %z "$ROOT/net/image.dmg")"
  fi
  printf '%s\n' "$public" > "$ROOT/net/version"
  cat > "$ROOT/net/appcast.xml" <<FEED
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item>
      <title>Brave-Browser $build</title>
      <enclosure url="$url" sparkle:version="$build" sparkle:shortVersionString="$public.0" length="$length" type="application/octet-stream"/>
      <sparkle:deltas>
        <enclosure url="https://updates-cdn.bravesoftware.com/sparkledelta/x.delta" sparkle:version="$build" sparkle:shortVersionString="$public.0" sparkle:deltaFrom="1.1" length="5"/>
      </sparkle:deltas>
    </item>
    <item>
      <title>Brave-Browser 192.144</title>
      <enclosure url="https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/192.144/Brave-Browser-arm64.dmg" sparkle:version="192.144" sparkle:shortVersionString="1.92.144.0" length="145648209" type="application/octet-stream"/>
    </item>
  </channel>
</rss>
FEED
}

write_stubs() {
  local dir="$ROOT/stubs"
  mkdir -p "$dir"

  cat > "$dir/codesign" <<'STUB'
#!/bin/bash
target="${@: -1}"
mode=verify
strict=0
for arg in "$@"; do
  case "$arg" in
    -dv) mode=show ;;
    -R=*) strict=1 ;;
  esac
done
if [ -f "$target" ]; then
  team="$(sed -n 's/^team=//p' "$target" | head -n 1)"
  identifier="image"
  bad=0
  loose=0
else
  [ -d "$target/Contents/fake" ] || exit 1
  team="$(cat "$target/Contents/fake/team")"
  identifier="$(cat "$target/Contents/fake/identifier")"
  bad=0
  loose=0
  [ ! -e "$target/Contents/fake/bad-signature" ] || bad=1
  [ ! -e "$target/Contents/fake/not-notarized" ] || loose=1
fi
if [ "$mode" = "show" ]; then
  echo "Identifier=$identifier" >&2
  echo "TeamIdentifier=$team" >&2
  exit 0
fi
[ "$bad" -eq 0 ] || exit 1
if [ "$strict" -eq 1 ]; then
  [ "$team" = "KL8N8XSYF4" ] && [ "$loose" -eq 0 ] || exit 3
fi
exit 0
STUB

  cat > "$dir/spctl" <<'STUB'
#!/bin/bash
target="${@: -1}"
[ -d "$target/Contents/fake" ] || { echo "$target: rejected" >&2; exit 3; }
if [ -e "$target/Contents/fake/not-notarized" ]; then
  echo "$target: rejected" >&2
  echo "source=Unnotarized Developer ID" >&2
  exit 3
fi
echo "$target: accepted" >&2
echo "source=Notarized Developer ID" >&2
echo "origin=Developer ID Application: Test Maker (v1) ($(cat "$target/Contents/fake/team"))" >&2
STUB

  cat > "$dir/curl" <<STUB
#!/bin/bash
root="$ROOT"
STUB
  cat >> "$dir/curl" <<'STUB'
url="${@: -1}"
out=""
previous=""
for arg in "$@"; do
  [ "$previous" != "-o" ] || out="$arg"
  previous="$arg"
done
printf '%s\n' "$url" >> "$root/curl.calls"
printf '%s\n' "$*" >> "$root/curl.args"
case " $* " in
  *" --progress-bar "*) echo "######## 100.0%" >&2 ;;
esac
if [ -f "$root/net/fail" ]; then
  if [ ! -f "$root/net/fail-times" ]; then
    exit "$(cat "$root/net/fail")"
  fi
  left="$(cat "$root/net/fail-times")"
  if [ "$left" -gt 0 ]; then
    echo "$((left - 1))" > "$root/net/fail-times"
    exit "$(cat "$root/net/fail")"
  fi
fi
case "$url" in
  *.dmg)
    if [ -f "$root/net/fail-image" ]; then
      exit "$(cat "$root/net/fail-image")"
    fi
    ;;
esac
case "$url" in
  https://versions.brave.com/latest/release-macos-arm64.version) cat "$root/net/version" ;;
  https://updates.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/appcast.xml) cat "$root/net/appcast.xml" ;;
  https://updates-cdn.bravesoftware.com/*.dmg) cp "$root/net/image.dmg" "$out" ;;
  *) exit 22 ;;
esac
STUB

  cat > "$dir/hdiutil" <<STUB
#!/bin/bash
root="$ROOT"
STUB
  cat >> "$dir/hdiutil" <<'STUB'
action="$1"
if [ "$action" = "attach" ]; then
  image="${@: -1}"
  mount=""
  previous=""
  for arg in "$@"; do
    [ "$previous" != "-mountpoint" ] || mount="$arg"
    previous="$arg"
  done
  fixture="$(sed -n 's/^image=//p' "$image" | head -n 1)"
  [ -d "$root/images/$fixture" ] || exit 1
  cp -R "$root/images/$fixture/." "$mount/"
  echo "attach" >> "$root/hdiutil.calls"
  exit 0
fi
if [ "$action" = "detach" ]; then
  mount="$2"
  [ -d "$mount" ] || exit 1
  find "$mount" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  echo "detach" >> "$root/hdiutil.calls"
  exit 0
fi
exit 1
STUB

  cat > "$dir/ditto" <<STUB
#!/bin/bash
root="$ROOT"
STUB
  cat >> "$dir/ditto" <<'STUB'
/usr/bin/ditto "$@" || exit 1
if [ -f "$root/damage-the-copy" ]; then
  touch "${@: -1}/Contents/fake/bad-signature"
fi
STUB

  cat > "$dir/osascript" <<STUB
#!/bin/bash
printf '%s\n' "\${@: -1}" >> "$ROOT/dialogs"
STUB

  cat > "$dir/pgrep" <<STUB
#!/bin/bash
grep -qxF -- "\${@: -1}" "$ROOT/running" 2>/dev/null
STUB

  cat > "$dir/launchctl" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/launchctl.calls"
[ ! -f "$ROOT/launchctl-fails" ]
STUB

  cat > "$dir/open" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/open.calls"
STUB

  cat > "$dir/tty" <<STUB
#!/bin/bash
[ -f "$ROOT/terminal" ] && [ -p /dev/stdin ]
STUB

  cat > "$dir/sleep" <<STUB
#!/bin/bash
printf '%s\n' "\$1" >> "$ROOT/sleep.calls"
STUB

  cat > "$dir/df" <<'STUB'
#!/bin/bash
echo "Filesystem 1024-blocks Used Available Capacity"
echo "/dev/fake 900000000 1000 800000000 1%"
STUB

  chmod 700 "$dir"/*
}

scene() {
  NUMBER=$((NUMBER + 1))
  ROOT="$PARENT/t$NUMBER"
  BASE="$ROOT/base"
  MASTER="$BASE/master.noindex/Brave Browser.app"
  mkdir -p "$ROOT/net" "$ROOT/images" "$ROOT/Applications" "$BASE"
  mkdir -p "$ROOT/scripts"
  write_stubs
  UPDATER="$ROOT/scripts/brave-profile-update.sh"
  make_test_copy "$UPDATER_SOURCE" "$UPDATER"
  OUT=""
  RC=0
  echo
  echo "== $1"
}

good_download() {
  make_app "$ROOT/images/good/Brave Browser.app" "159.1.101.5" "201.5"
  make_image good
  announce "1.101.5" "201.5"
}

old_master() {
  make_app "$MASTER" "158.1.100.59" "200.59"
  echo "old master" > "$MASTER/Contents/marker"
}

run_updater() {
  OUT="$(bash "$UPDATER" "$@" 2>&1 </dev/null)"
  RC=$?
}

refused_scene() {
  local label="$1" expected="$2"
  run_updater
  check "$label: the run fails" [ "$RC" -eq 1 ]
  check "$label: the message names the check \"$expected\"" out_has "$expected"
  check "$label: the old master is still in place" file_has "$MASTER/Contents/marker" "old master"
  check "$label: the status file says failed" file_has "$BASE/update-status" "last_result=failed"
  check "$label: the status file holds the reason" file_has "$BASE/update-status" "$expected"
  check "$label: nothing is left mounted or half copied" no_leftovers
}

scene "First run: no regular Brave, no master"
good_download
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master now exists at the announced version" master_is "159.1.101.5"
check "the status file says ok" file_has "$BASE/update-status" "last_result=ok"
check "the status file holds a last success time" grep -Eq '^last_success_epoch=[0-9]+$' "$BASE/update-status"
check "the image was unmounted" file_has "$ROOT/hdiutil.calls" "detach"
check "nothing is left mounted or half copied" no_leftovers
check "it said the regular Brave is not needed" out_has "not installed. That is fine."

scene "Master older than the announced version"
good_download
old_master
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master was replaced" master_is "159.1.101.5"
check "the old master is gone" missing "$MASTER/Contents/marker"
check "nothing is left mounted or half copied" no_leftovers

scene "Equal version: nothing is downloaded"
good_download
make_app "$MASTER" "159.1.101.5" "201.5"
echo "old master" > "$MASTER/Contents/marker"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "it says nothing to do" out_has "Nothing to do."
check "no disk image was requested" file_lacks "$ROOT/curl.calls" ".dmg"
check "the master is untouched" file_has "$MASTER/Contents/marker" "old master"

scene "Lower version announced: nothing is downloaded"
make_app "$ROOT/images/good/Brave Browser.app" "157.1.99.1" "199.1"
make_image good
announce "1.99.1" "199.1" "https://updates-cdn.bravesoftware.com/sparkle/Brave-Browser/stable-arm64/199.1/Brave-Browser-arm64.dmg"
old_master
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "no disk image was requested" file_lacks "$ROOT/curl.calls" ".dmg"
check "the master is untouched" master_is "158.1.100.59"

scene "Image holds an equal version though a higher one was announced"
make_app "$ROOT/images/good/Brave Browser.app" "158.1.100.59" "200.59"
make_image good
announce "1.101.5" "201.5"
old_master
refused_scene "equal version" "no downgrade"
check "equal version: the version check is named too" out_has "version (the app is 158.1.100.59 build 200.59, announced was 1.101.5 build 201.5)"

scene "Image holds a lower version"
make_app "$ROOT/images/good/Brave Browser.app" "150.1.90.1" "190.1"
make_image good
announce "1.101.5" "201.5"
old_master
refused_scene "lower version" "no downgrade"

scene "Wrong team id on the app"
good_download
printf 'EVILTEAM99\n' > "$ROOT/images/good/Brave Browser.app/Contents/fake/team"
old_master
refused_scene "wrong team" "team id (it is not KL8N8XSYF4)"
check "wrong team: the image was unmounted" file_has "$ROOT/hdiutil.calls" "detach"

scene "Wrong team id on the disk image"
good_download
make_image good "EVILTEAM99"
announce "1.101.5" "201.5"
old_master
refused_scene "image team" "disk image signature"
check "image team: the image was never opened" missing "$ROOT/hdiutil.calls"

scene "App is not notarized"
good_download
touch "$ROOT/images/good/Brave Browser.app/Contents/fake/not-notarized"
old_master
refused_scene "not notarized" "Gatekeeper"

scene "App has a broken signature"
good_download
touch "$ROOT/images/good/Brave Browser.app/Contents/fake/bad-signature"
old_master
refused_scene "broken signature" "code signature"

scene "Wrong bundle id"
make_app "$ROOT/images/good/Brave Browser.app" "159.1.101.5" "201.5" "$GOOD_TEAM" "com.evil.Browser"
make_image good
announce "1.101.5" "201.5"
old_master
refused_scene "bundle id" "bundle id (it is not com.brave.Browser)"

scene "App in the image is a link"
make_app "$ROOT/elsewhere/Brave Browser.app" "159.1.101.5" "201.5"
mkdir -p "$ROOT/images/good"
ln -s "$ROOT/elsewhere/Brave Browser.app" "$ROOT/images/good/Brave Browser.app"
make_image good
announce "1.101.5" "201.5"
old_master
refused_scene "link" "app folder (it is a link or not a folder)"

scene "Download has the wrong size"
good_download
announce "1.101.5" "201.5" "$DMG_URL" "999"
old_master
refused_scene "size" "download size"

scene "Copy is damaged after it left the image"
good_download
touch "$ROOT/damage-the-copy"
old_master
refused_scene "damaged copy" "the copy of the downloaded Brave was refused"

scene "Version from the network is not a number"
good_download
printf '1.101.5; touch %s/pwned $(touch %s/pwned)\n' "$ROOT" "$ROOT" > "$ROOT/net/version"
old_master
refused_scene "bad version" "did not answer with a version number"
check "bad version: nothing from the network was run" missing "$ROOT/pwned"

scene "Download address on another host"
good_download
announce "1.101.5" "201.5" "https://example.com/sparkle/Brave-Browser/stable-arm64/201.5/Brave-Browser-arm64.dmg"
old_master
refused_scene "other host" "is not the expected address"
check "other host: no disk image was requested" file_lacks "$ROOT/curl.calls" ".dmg"

scene "Network is down"
good_download
echo 6 > "$ROOT/net/fail"
old_master
run_updater
check "the run fails" [ "$RC" -eq 1 ]
check "it says Brave could not be reached" out_has "Could not reach Brave: versions.brave.com gave no answer after several tries, the host name could not be found."
check "the status file says network, not failed" file_has "$BASE/update-status" "last_result=network"
check "the status file holds the reason" file_has "$BASE/update-status" "last_error=could not reach Brave"
check "it tried four times" line_count_is "$ROOT/curl.calls" "release-macos-arm64.version" 4
check "it waited 5, 15 and 45 seconds between tries" [ "$(tr '\n' ' ' < "$ROOT/sleep.calls")" = "5 15 45 " ]
check "the old master is still in place" file_has "$MASTER/Contents/marker" "old master"

scene "Network comes back on the third try"
good_download
echo 6 > "$ROOT/net/fail"
echo 2 > "$ROOT/net/fail-times"
old_master
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master was replaced" master_is "159.1.101.5"
check "the status file says ok" file_has "$BASE/update-status" "last_result=ok"
check "it waited twice" [ "$(tr '\n' ' ' < "$ROOT/sleep.calls")" = "5 15 " ]

scene "Download of the disk image breaks off"
good_download
echo 18 > "$ROOT/net/fail-image"
old_master
run_updater
check "the run fails" [ "$RC" -eq 1 ]
check "the status file says network" file_has "$BASE/update-status" "last_result=network"
check "the image was asked for four times" line_count_is "$ROOT/curl.calls" ".dmg" 4
check "the old master is still in place" file_has "$MASTER/Contents/marker" "old master"
check "nothing is left mounted or half copied" no_leftovers

scene "Master older, regular Brave newer than the announced version"
good_download
old_master
make_app "$ROOT/Applications/Brave Browser.app" "159.1.101.9" "201.9"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master moves up to the announced version" master_is "159.1.101.5"
check "the status file says ok" file_has "$BASE/update-status" "last_result=ok"
check "no downgrade is reported" [ -z "$(grep -F "no downgrade" <<<"$OUT")" ]
run_updater
check "the next run has nothing to do" out_has "Nothing to do."
check "the next run downloads nothing more" line_count_is "$ROOT/curl.calls" ".dmg" 1

scene "Lock file left by a dead run"
good_download
old_master
bash -c 'echo $$' > "$BASE/update-run.lock"
echo "$(($(date +%s) - 90000))" > "$BASE/update-busy-since"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master was replaced" master_is "159.1.101.5"
check "the note about a busy lock is cleared" missing "$BASE/update-busy-since"
check "the lock is free afterwards" [ "$(lock_is_held; echo $?)" -eq 1 ]

scene "Lock held by a live run"
good_download
old_master
lockf -k -s "$BASE/update-run.lock" /bin/sleep 20 &
HOLDER=$!
TRIES=0
while ! lock_is_held && [ "$TRIES" -lt 50 ]; do
  sleep 0.1
  TRIES=$((TRIES + 1))
done
check "the other run holds the lock" lock_is_held
run_updater
check "the run ends without an error" [ "$RC" -eq 0 ]
check "it says another run is in progress" out_has "Another update run is in progress"
check "the master is untouched" master_is "158.1.100.59"
check "nothing was downloaded" missing "$ROOT/curl.calls"
check "it notes since when the lock is busy" grep -Eq '^[0-9]+$' "$BASE/update-busy-since"
check "no failure is recorded yet" missing "$BASE/update-status"
echo "$(($(date +%s) - 8000))" > "$BASE/update-busy-since"
run_updater
check "a lock busy for over 2 hours makes the run fail" [ "$RC" -eq 1 ]
check "the status file says failed" file_has "$BASE/update-status" "last_result=failed"
check "the status file says the lock seems stuck" file_has "$BASE/update-status" "another update run has held the lock since"
pkill -P "$HOLDER" 2>/dev/null
kill "$HOLDER" 2>/dev/null
wait "$HOLDER" 2>/dev/null
run_updater
check "once the other run is gone, the run succeeds" [ "$RC" -eq 0 ]
check "the master was replaced" master_is "159.1.101.5"
check "the status file says ok again" file_has "$BASE/update-status" "last_result=ok"
check "the note about a busy lock is cleared" missing "$BASE/update-busy-since"

scene "Two runs started at the same moment"
good_download
old_master
bash "$UPDATER" > "$ROOT/first.out" 2>&1 &
FIRST=$!
bash "$UPDATER" > "$ROOT/second.out" 2>&1 &
SECOND=$!
wait "$FIRST"
wait "$SECOND"
check "the master was replaced" master_is "159.1.101.5"
check "the disk image was downloaded at most once" [ "$(grep -cF ".dmg" "$ROOT/curl.calls")" -le 1 ]
check "nothing is left mounted or half copied" no_leftovers

scene "The internal option is refused when no lock is held"
good_download
old_master
run_updater --holding-lock
check "the run stops" [ "$RC" -eq 2 ]
check "the master is untouched" master_is "158.1.100.59"
check "nothing was downloaded" missing "$ROOT/curl.calls"

scene "Check mode changes nothing"
good_download
old_master
run_updater --check
check "the run succeeds" [ "$RC" -eq 0 ]
check "it says what a real run would do" out_has "would download $DMG_URL"
check "no disk image was requested" file_lacks "$ROOT/curl.calls" ".dmg"
check "the master is untouched" master_is "158.1.100.59"
check "no status file was written" missing "$BASE/update-status"
check "no log was written" missing "$BASE/update.log"
check "no lock file was made" missing "$BASE/update-run.lock"
check "no temp folder was made" no_leftovers

scene "Interrupted run left the master moved aside"
good_download
make_app "$BASE/master.noindex/.previous-4242.app" "159.1.101.5" "201.5"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master was put back" out_has "Put back the master"
check "no disk image was requested" file_lacks "$ROOT/curl.calls" ".dmg"
check "the master is in place" master_is "159.1.101.5"

scene "Regular Brave newer than the announced version, no master"
good_download
make_app "$ROOT/Applications/Brave Browser.app" "160.1.102.9" "202.9"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master is made at the announced version" master_is "159.1.101.5"
check "the status file says ok" file_has "$BASE/update-status" "last_result=ok"

scene "A profile is still running when the update lands"
good_download
old_master
make_app "$BASE/apps.noindex/Brave Work.app" "158.1.100.59" "200.59"
printf '%s\n' "$BASE/apps.noindex/Brave Work.app/Contents/MacOS/Brave Browser" > "$ROOT/running"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "a message names the running profile" file_has "$ROOT/dialogs" "Still running the old version: Work."

launcher_scene() {
  scene "$1"
  mkdir -p "$ROOT/launcher/Contents/MacOS" "$ROOT/launcher/Contents/Resources" "$BASE/data/Test"
  make_test_copy "$LAUNCH_SOURCE" "$ROOT/launcher/Contents/MacOS/launch"
  rewrite_line "$ROOT/launcher/Contents/MacOS/launch" 'SOURCE_APP="/Applications/Brave Browser.app"' "SOURCE_APP=\"$ROOT/Applications/Brave Browser.app\""
  printf 'Test' > "$ROOT/launcher/Contents/Resources/profile-name"
  make_app "$BASE/apps.noindex/Brave Test.app" "158.1.100.59" "200.59"
}

run_launcher() {
  OUT="$(bash "$ROOT/launcher/Contents/MacOS/launch" "$@" 2>&1)"
  RC=$?
}

copy_is() {
  [ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BASE/apps.noindex/Brave Test.app/Contents/Info.plist" 2>/dev/null)" = "$1" ]
}

wait_for() {
  local tries=0
  while [ ! -s "$1" ] && [ "$tries" -lt 30 ]; do
    sleep 0.1
    tries=$((tries + 1))
  done
  [ -s "$1" ]
}

dialog_count_is() {
  local count=0
  sleep 0.5
  if [ -f "$ROOT/dialogs" ]; then
    count="$(grep -c . "$ROOT/dialogs")"
  fi
  [ "$count" -eq "$1" ]
}

write_status_file() {
  local result="$1" check_age="$2" success_age="$3" error="$4" now
  now="$(date +%s)"
  {
    echo "last_check=some time"
    echo "last_check_epoch=$((now - check_age))"
    echo "last_result=$result"
    echo "last_success=2026-11-20 10:00:00"
    echo "last_success_epoch=$((now - success_age))"
    echo "last_error=$error"
  } > "$BASE/update-status"
  printf '#!/bin/bash\nexit 0\n' > "$BASE/brave-profile-update.sh"
  chmod 700 "$BASE/brave-profile-update.sh"
}

launcher_scene "Launcher: no regular Brave, no master"
run_launcher
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"
check "the launcher does not complain" [ -z "$OUT" ]
check "the copy is untouched" copy_is "158.1.100.59"
check "no message is shown" dialog_count_is 0

launcher_scene "Launcher: master is newer, no regular Brave"
make_app "$BASE/master.noindex/Brave Browser.app" "159.1.101.5" "201.5"
run_launcher
check "the copy was updated from the master" copy_is "159.1.101.5"
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"

launcher_scene "Launcher: regular Brave is newer than the master"
make_app "$BASE/master.noindex/Brave Browser.app" "159.1.101.5" "201.5"
make_app "$ROOT/Applications/Brave Browser.app" "159.1.101.9" "201.9"
run_launcher
check "the copy was updated from the regular Brave" copy_is "159.1.101.9"

launcher_scene "Launcher: newest source fails its check, the other one is used"
make_app "$BASE/master.noindex/Brave Browser.app" "159.1.101.9" "201.9" "EVILTEAM99"
make_app "$ROOT/Applications/Brave Browser.app" "159.1.101.5" "201.5"
run_launcher
check "the copy was updated from the valid source" copy_is "159.1.101.5"
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"

launcher_scene "Launcher: every source fails its check"
make_app "$BASE/master.noindex/Brave Browser.app" "159.1.101.9" "201.9" "EVILTEAM99"
run_launcher
check "the copy is untouched" copy_is "158.1.100.59"
check "the profile still starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"
check "a message says the copy could not be updated" wait_for "$ROOT/dialogs"
check "the message names the profile" file_has "$ROOT/dialogs" "Brave Test could not be updated to 159.1.101.9"

launcher_scene "Launcher: the last update failed"
write_status_file failed 60 60 "the downloaded Brave was refused. Failed checks: team id."
run_launcher
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"
check "a message is shown" wait_for "$ROOT/dialogs"
check "the message gives the reason" file_has "$ROOT/dialogs" "Failed checks: team id."
run_launcher
check "a second start the same day shows no second message" dialog_count_is 1
check "the launcher never downloads" missing "$ROOT/curl.calls"

launcher_scene "Launcher: no successful check for more than 3 days"
write_status_file ok 60 300000 ""
run_launcher
check "a message is shown" wait_for "$ROOT/dialogs"
check "the message says since when" file_has "$ROOT/dialogs" "No Brave update check has succeeded since 2026-11-20 10:00:00"

launcher_scene "Launcher: all is well"
write_status_file ok 60 60 ""
run_launcher
check "no message is shown" dialog_count_is 0
check "the updater is not started" missing "$ROOT/launchctl.calls"

launcher_scene "Launcher: last check older than 24 hours"
write_status_file ok 90000 90000 ""
run_launcher
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"
check "the daily run is asked to check now" file_has "$ROOT/launchctl.calls" "kickstart"
run_launcher
check "a second start within the hour does not ask again" [ "$(grep -c kickstart "$ROOT/launchctl.calls")" -eq 1 ]

launcher_scene "Launcher: Brave could not be reached, last success one hour ago"
write_status_file network 300 3600 "could not reach Brave: versions.brave.com gave no answer after several tries, the host name could not be found."
run_launcher
check "the profile starts" file_has "$ROOT/open.calls" "--user-data-dir=$BASE/data/Test"
check "no message is shown" dialog_count_is 0
check "5 minutes after the try, the updater is not started again" missing "$ROOT/launchctl.calls"

launcher_scene "Launcher: Brave could not be reached 20 minutes ago"
write_status_file network 1200 3600 "could not reach Brave: no connection could be made."
run_launcher
check "the daily run is asked to try again, without waiting a day" file_has "$ROOT/launchctl.calls" "kickstart"
check "no message is shown" dialog_count_is 0

launcher_scene "Launcher: Brave could not be reached for more than 3 days"
write_status_file network 1200 300000 "could not reach Brave: no connection could be made."
run_launcher
check "a message is shown" wait_for "$ROOT/dialogs"
check "the message says since when" file_has "$ROOT/dialogs" "No Brave update check has succeeded since 2026-11-20 10:00:00"
check "the message gives the last reason" file_has "$ROOT/dialogs" "Last reason: could not reach Brave: no connection could be made."

launcher_scene "Launcher: profile runs on the old version while a new one is ready"
make_app "$BASE/master.noindex/Brave Browser.app" "159.1.101.5" "201.5"
printf '%s\n' "$BASE/apps.noindex/Brave Test.app/Contents/MacOS/Brave Browser" > "$ROOT/running"
run_launcher
check "the running profile is brought forward" file_has "$ROOT/open.calls" "-a $BASE/apps.noindex/Brave Test.app"
check "a message is shown" wait_for "$ROOT/dialogs"
check "the message says to quit and reopen" file_has "$ROOT/dialogs" "Quit Brave Test and open it again"
check "the copy is not replaced while it runs" copy_is "158.1.100.59"
run_launcher
check "the message is shown once only" dialog_count_is 1

image_request() {
  grep -F -- ".dmg" "$ROOT/curl.args" | grep -qF -- "$1"
}
image_request_lacks() {
  ! image_request "$1"
}
limits_kept() {
  image_request "--proto =https --proto-redir =https --tlsv1.2 --fail" \
    && image_request "--max-redirs 0 --connect-timeout 30 --max-time 3600 --speed-limit 20480 --speed-time 120 --max-filesize 1073741824"
}

scene "Download run by hand in a terminal"
good_download
touch "$ROOT/terminal"
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the master now exists at the announced version" master_is "159.1.101.5"
check "the download asks curl for its progress bar" image_request "--progress-bar"
check "the download is not silenced" image_request_lacks "--silent"
check "the bar reaches the terminal" out_has "######## 100.0%"
check "the log file gets no progress output" file_lacks "$BASE/update.log" "####"
check "the status file gets no progress output" file_lacks "$BASE/update-status" "####"
check "every limit on the download is still there" limits_kept
check "the two small requests stay silent" [ "$(grep -vF -- ".dmg" "$ROOT/curl.args" | grep -cF -- "--silent --show-error")" -eq 2 ]

scene "Download with the output not on a terminal"
good_download
run_updater
check "the run succeeds" [ "$RC" -eq 0 ]
check "the download is silent" image_request "--silent --show-error"
check "curl is not asked for a progress bar" image_request_lacks "--progress-bar"
check "no progress output is printed" [ -z "$(grep -F "####" <<<"$OUT")" ]
check "the log file gets no progress output" file_lacks "$BASE/update.log" "####"
check "every limit on the download is still there" limits_kept

scene "Download in a terminal that fails and is tried again"
good_download
touch "$ROOT/terminal"
echo 28 > "$ROOT/net/fail-image"
run_updater
check "the run fails" [ "$RC" -eq 1 ]
check "the image was asked for four times" line_count_is "$ROOT/curl.calls" ".dmg" 4
check "the status file says the network failed" file_has "$BASE/update-status" "last_result=network"

scene "The real scripts have no test switch"
no_switch() {
  [ "$(grep -c 'PATH=' "$1")" -eq 1 ] \
    && grep -qxF 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$1" \
    && ! grep -qE 'BRAVE_PROFILES_TEST|TEST_ROOT|TEST_MODE|STUB|\$\{?PATH' "$1"
}
fixed_folders() {
  [ "$(grep -cE '^BASE=' "$1")" -eq 1 ] \
    && grep -qxF 'BASE="$HOME/Library/Application Support/BraveProfiles"' "$1" \
    && [ "$(grep -cE '^[[:space:]]*(BASE|REAL_APP|BRAVE_TEAM_ID|BRAVE_BUNDLE_ID|BRAVE_REQUIREMENT|IMAGE_REQUIREMENT|VERSION_URL|FEED_URL|DOWNLOAD_PATTERN)=' "$1")" \
      -eq "$(grep -cE '^(BASE|REAL_APP|BRAVE_TEAM_ID|BRAVE_BUNDLE_ID|BRAVE_REQUIREMENT|IMAGE_REQUIREMENT|VERSION_URL|FEED_URL|DOWNLOAD_PATTERN)=["'"'"']' "$1")" ]
}
for script in brave-profile-update.sh brave-profile-launch.sh brave-profile-install.sh brave-profile-icon.sh \
  brave-profile-update-install.sh brave-profile-update-uninstall.sh; do
  check "$script: PATH is set once, to the fixed value, and nothing reads a test variable" no_switch "$REPO/$script"
  check "$script: folders, team id and addresses are set once, from fixed text" fixed_folders "$REPO/$script"
done
OUT="$(HOME="$ROOT/fakehome" BRAVE_PROFILES_TEST_ROOT="$ROOT" bash "$UPDATER_SOURCE" --check 2>&1)"
RC=$?
check "the real updater ignores the old test variable" [ -z "$(grep -F "$ROOT/base" <<<"$OUT")" ]

echo
echo "$PASSED passed, $FAILED failed."
[ "$FAILED" -eq 0 ]
