#!/bin/bash
set -uo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROUTER_ID="local.brave-profiles.link-router"

PARENT="$(mktemp -d "${TMPDIR:-/tmp}/brave-test.XXXXXX")"
PARENT="$(cd "$PARENT" && pwd -P)"
trap 'rm -rf "$PARENT"' EXIT

ROOT=""
FAKE_HOME=""
BASE=""
APPS=""
TRASH=""
UNINSTALL=""
REMOVE=""
BEFORE=""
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

out_lacks() {
  ! grep -qF -- "$1" <<<"$OUT"
}

missing() {
  [ ! -e "$1" ] && [ ! -L "$1" ]
}

is_link() {
  [ -L "$1" ]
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

make_test_copies() {
  local dir="$ROOT/scripts" fixed_path="PATH=\"$ROOT/stubs:/usr/bin:/bin:/usr/sbin:/sbin\""
  mkdir -p "$dir/router"
  cp "$REPO/brave-profile-uninstall-all.sh" "$REPO/brave-profile-remove.sh" \
    "$REPO/brave-profile-update-uninstall.sh" "$dir/"
  cp "$REPO/router/uninstall.sh" "$dir/router/uninstall.sh"

  UNINSTALL="$dir/brave-profile-uninstall-all.sh"
  REMOVE="$dir/brave-profile-remove.sh"
  rewrite_line "$UNINSTALL" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$fixed_path"
  rewrite_line "$UNINSTALL" 'BASE="$HOME/Library/Application Support/BraveProfiles"' "BASE=\"$BASE\""
  rewrite_line "$UNINSTALL" 'LAUNCHER_DIR="$HOME/Applications"' "LAUNCHER_DIR=\"$APPS\""
  rewrite_line "$UNINSTALL" 'TRASH_DIR="$HOME/.Trash"' "TRASH_DIR=\"$TRASH\""
  rewrite_line "$UNINSTALL" 'AGENT_FILE="$HOME/Library/LaunchAgents/local.brave-profiles.update.plist"' \
    "AGENT_FILE=\"$FAKE_HOME/Library/LaunchAgents/local.brave-profiles.update.plist\""
  rewrite_line "$UNINSTALL" 'HANDLERS_FILE="$HOME/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"' \
    "HANDLERS_FILE=\"$ROOT/handlers.plist\""

  rewrite_line "$REMOVE" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$fixed_path"

  rewrite_line "$dir/brave-profile-update-uninstall.sh" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$fixed_path"
  rewrite_line "$dir/brave-profile-update-uninstall.sh" 'BASE="$HOME/Library/Application Support/BraveProfiles"' "BASE=\"$BASE\""
  rewrite_line "$dir/brave-profile-update-uninstall.sh" 'AGENT_FILE="$HOME/Library/LaunchAgents/$LABEL.plist"' \
    "AGENT_FILE=\"$FAKE_HOME/Library/LaunchAgents/\$LABEL.plist\""
  rewrite_line "$dir/brave-profile-update-uninstall.sh" \
    '[[ "$HOME" =~ ^/Users/[A-Za-z0-9._-]+$ ]] || fail "the home folder has an unexpected path: $HOME"' \
    "[ \"\$HOME\" = \"$FAKE_HOME\" ] || fail \"the test home is not set.\""

  rewrite_line "$dir/router/uninstall.sh" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$fixed_path"
  rewrite_line "$dir/router/uninstall.sh" 'APP="$HOME/Applications/$APP_NAME.app"' "APP=\"$APPS/\$APP_NAME.app\""
  rewrite_line "$dir/router/uninstall.sh" 'ROUTER_DATA="$HOME/Library/Application Support/BraveProfiles/router"' \
    "ROUTER_DATA=\"$BASE/router\""
  rewrite_line "$dir/router/uninstall.sh" \
    'LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"' \
    "LSREGISTER=\"$ROOT/stubs/lsregister\""
  chmod 700 "$dir"/*.sh "$dir/router/uninstall.sh"
}

write_stubs() {
  local dir="$ROOT/stubs"
  mkdir -p "$dir"

  cat > "$dir/pgrep" <<STUB
#!/bin/bash
grep -qxF -- "\${@: -1}" "$ROOT/running" 2>/dev/null
STUB

  cat > "$dir/pkill" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/pkill.calls"
STUB

  cat > "$dir/launchctl" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/launchctl.calls"
STUB

  cat > "$dir/lsregister" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/lsregister.calls"
STUB

  cat > "$dir/osascript" <<STUB
#!/bin/bash
[ -f "$ROOT/default-app" ] || exit 1
cat "$ROOT/default-app"
STUB

  cat > "$dir/tty" <<STUB
#!/bin/bash
[ -f "$ROOT/terminal" ]
STUB

  cat > "$dir/mv" <<STUB
#!/bin/bash
[ ! -f "$ROOT/trash-refuses" ] || exit 1
exec /bin/mv "\$@"
STUB

  chmod 700 "$dir"/*
}

make_launcher() {
  local app="$1" id="$2" name="${3:-}"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>$id</string>
</dict>
</plist>
PLIST
  echo "launch" > "$app/Contents/MacOS/launch"
  if [ -n "$name" ]; then
    printf '%s' "$name" > "$app/Contents/Resources/profile-name"
  fi
}

make_profile() {
  local name="$1"
  make_launcher "$APPS/Brave $name.app" "local.brave-profile.${name// /-}" "$name"
  mkdir -p "$BASE/apps.noindex/Brave $name.app/Contents/MacOS" "$BASE/data/$name/Default" \
    "$BASE/icons" "$BASE/logos" "$BASE/notices"
  echo "copy of $name" > "$BASE/apps.noindex/Brave $name.app/Contents/MacOS/Brave Browser"
  echo "bookmarks of $name" > "$BASE/data/$name/Default/Bookmarks"
  echo "icon" > "$BASE/icons/$name.png"
  echo "#3366CC" > "$BASE/icons/$name.colour"
  echo "logo" > "$BASE/logos/$name.png"
  echo "1.2.3" > "$BASE/notices/restart-$name"
}

snapshot() {
  (cd "$ROOT" && find home outside -print 2>/dev/null | sort && cat home/Library/LaunchAgents/*.plist 2>/dev/null)
}

unchanged() {
  [ "$(snapshot)" = "$BEFORE" ] && missing "$ROOT/launchctl.calls" && missing "$ROOT/pkill.calls"
}

bookmarks_kept() {
  grep -qxF "bookmarks of $1" "$BASE/data/$1/Default/Bookmarks"
}

in_trash() {
  [ -n "$(find "$TRASH" -maxdepth 1 -name "$1" 2>/dev/null)" ]
}

scene() {
  NUMBER=$((NUMBER + 1))
  ROOT="$PARENT/t$NUMBER"
  FAKE_HOME="$ROOT/home"
  BASE="$FAKE_HOME/Library/Application Support/BraveProfiles"
  APPS="$FAKE_HOME/Applications"
  TRASH="$FAKE_HOME/.Trash"
  mkdir -p "$BASE" "$APPS" "$TRASH" "$FAKE_HOME/Library/LaunchAgents" "$ROOT/outside"
  write_stubs
  make_test_copies

  make_profile "Work"
  make_profile "Client A"
  mkdir -p "$BASE/master.noindex/Brave Browser.app" "$BASE/tmp.noindex/work.left" \
    "$BASE/previous.noindex/Brave Work 20300101-120000.app" "$BASE/router"
  echo "master" > "$BASE/master.noindex/Brave Browser.app/marker"
  echo "Work" > "$BASE/router/order"
  for file in icon-tool launcher.log update.log update-status brave-profile-update.sh; do
    echo "$file" > "$BASE/$file"
  done
  echo "mine" > "$BASE/my-notes.txt"
  echo "agent" > "$FAKE_HOME/Library/LaunchAgents/local.brave-profiles.update.plist"

  make_launcher "$APPS/Brave Link Router.app" "$ROUTER_ID"
  make_launcher "$APPS/Brave Lab (old shortcut).app" "local.brave-profile.Profile-1"
  make_launcher "$APPS/Brave Personal.app" "com.example.other" "Personal"
  mkdir -p "$APPS/Other.app"
  echo "other" > "$APPS/Other.app/marker"

  mkdir -p "$FAKE_HOME/Library/Application Support/BraveSoftware/Brave-Browser/Default"
  echo "regular bookmarks" > "$FAKE_HOME/Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks"

  make_launcher "$ROOT/browsers/Other Browser.app" "com.example.browser"
  printf '%s\n' "$ROOT/browsers/Other Browser.app" > "$ROOT/default-app"
  touch "$ROOT/terminal"
  echo "outside" > "$ROOT/outside/keep-me"

  BEFORE="$(snapshot)"
  OUT=""
  RC=0
  echo
  echo "== $1"
}

run_uninstall() {
  local input="$1"
  shift
  OUT="$(printf '%b' "$input" | HOME="$FAKE_HOME" bash "$UNINSTALL" "$@" 2>&1)"
  RC=$?
}

run_remove() {
  local input="$1"
  shift
  OUT="$(printf '%b' "$input" | HOME="$FAKE_HOME" bash "$REMOVE" "$@" 2>&1)"
  RC=$?
}

foreign_items_kept() {
  [ -f "$APPS/Brave Lab (old shortcut).app/Contents/Info.plist" ] \
    && [ -f "$APPS/Brave Personal.app/Contents/Resources/profile-name" ] \
    && [ -f "$APPS/Other.app/marker" ] \
    && [ -f "$BASE/my-notes.txt" ] \
    && [ -f "$FAKE_HOME/Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks" ]
}

everything_of_ours_gone() {
  missing "$APPS/Brave Work.app" && missing "$APPS/Brave Client A.app" \
    && missing "$APPS/Brave Link Router.app" && missing "$BASE/router" \
    && missing "$BASE/apps.noindex" && missing "$BASE/master.noindex" && missing "$BASE/icons" \
    && missing "$BASE/logos" && missing "$BASE/previous.noindex" && missing "$BASE/tmp.noindex" \
    && missing "$BASE/notices" && missing "$BASE/icon-tool" && missing "$BASE/launcher.log" \
    && missing "$BASE/update.log" && missing "$BASE/update-status" && missing "$BASE/brave-profile-update.sh" \
    && missing "$FAKE_HOME/Library/LaunchAgents/local.brave-profiles.update.plist"
}

scene "Dry run"
run_uninstall "" --dry-run
check "the run succeeds" [ "$RC" -eq 0 ]
check "it says nothing was changed" out_has "Dry run. Nothing was changed."
check "nothing was changed" unchanged
check "the list names a launcher" out_has "$APPS/Brave Work.app"
check "the list names the master" out_has "$BASE/master.noindex"
check "the list says the data of Work is kept" out_has "Profile data of Work, with its logins, history and bookmarks: $BASE/data/Work"
check "the list names the old shortcut as left alone" out_has "$APPS/Brave Lab (old shortcut).app (not a launcher made by the installer)"

scene "Dry run with --delete-data"
run_uninstall "" --dry-run --delete-data
check "the run succeeds" [ "$RC" -eq 0 ]
check "nothing was changed" unchanged
check "the list names the data folder for removal" out_has "  $BASE/data/Client A"

scene "Full run, data kept"
run_uninstall "yes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "everything this project made is gone" everything_of_ours_gone
check "the data of Work survives" bookmarks_kept "Work"
check "the data of Client A survives" bookmarks_kept "Client A"
check "it says where the data is" out_has "  $BASE/data/Client A"
check "apps without the installer's marks, the regular Brave data and unknown files survive" foreign_items_kept
check "the daily run was stopped" grep -qF "bootout" "$ROOT/launchctl.calls"
check "the launcher went to the Trash" in_trash "BraveProfiles launcher Brave Work *.app"
check "the master went to the Trash" in_trash "BraveProfiles master.noindex *"
check "the router folder went to the Trash" in_trash "BraveProfiles router *"
check "it says the Trash was used" out_has "Moved to the Trash: $BASE/apps.noindex"
check "it never says deleted for good for a Trash item" out_lacks "Deleted for good, the Trash did not take it"
check "the outside folder is untouched" [ -f "$ROOT/outside/keep-me" ]

scene "A launcher that was renamed"
mv "$APPS/Brave Work.app" "$APPS/Office.app"
run_uninstall "yes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "the renamed launcher is gone" missing "$APPS/Office.app"
check "apps without the installer's marks survive" foreign_items_kept
check "the data of Work survives" bookmarks_kept "Work"

scene "One profile: its launcher was renamed"
mv "$APPS/Brave Work.app" "$APPS/Office.app"
run_remove "yes\n" "Work"
check "the run succeeds" [ "$RC" -eq 0 ]
check "the renamed launcher is gone" missing "$APPS/Office.app"
check "the other launcher stays" [ -d "$APPS/Brave Client A.app" ]
check "apps without the installer's marks survive" foreign_items_kept

scene "No terminal"
rm -f "$ROOT/terminal"
run_uninstall "yes\ndelete\n" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "it says there is no terminal" out_has "There is no terminal to ask at."
check "nothing was changed" unchanged

scene "Wrong word at the first question"
run_uninstall "y\n"
check "the run stops" [ "$RC" -eq 1 ]
check "nothing was changed" unchanged

scene "No answer at the first question"
run_uninstall ""
check "the run stops" [ "$RC" -eq 1 ]
check "nothing was changed" unchanged

scene "--delete-data with a wrong word"
run_uninstall "yes\nyes\n" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "the question lists Work by name" grep -Eq "^  Work  [^ ]+  $BASE/data/Work$" <<<"$OUT"
check "the question lists Client A by name" grep -Eq "^  Client A  [^ ]+  $BASE/data/Client A$" <<<"$OUT"
check "the data of Work survives" bookmarks_kept "Work"
check "the data of Client A survives" bookmarks_kept "Client A"
check "nothing was changed" unchanged

scene "--delete-data with no answer to the second question"
run_uninstall "yes\n" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "nothing was changed" unchanged

scene "--delete-data with the word delete"
run_uninstall "yes\ndelete\n" --delete-data
check "the run succeeds" [ "$RC" -eq 0 ]
check "everything this project made is gone" everything_of_ours_gone
check "the data folder of Work is gone" missing "$BASE/data/Work"
check "the data folder of Client A is gone" missing "$BASE/data/Client A"
check "the data of Work is in the Trash" in_trash "BraveProfiles data Work *"
check "the Trash copy still holds the bookmarks" [ -n "$(find "$TRASH" -path '*BraveProfiles data Client A*/Default/Bookmarks')" ]
check "the unknown file keeps the folder in place" [ -f "$BASE/my-notes.txt" ]
check "apps without the installer's marks and the regular Brave data survive" foreign_items_kept

scene "The Trash refuses"
touch "$ROOT/trash-refuses"
run_uninstall "yes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "everything this project made is gone" everything_of_ours_gone
check "it says the item was deleted for good" out_has "Deleted for good, the Trash did not take it: $BASE/apps.noindex"
check "the data of Work survives" bookmarks_kept "Work"

scene "Links planted where folders are expected"
rm -rf "$BASE/apps.noindex" "$BASE/data/Client A" "$APPS/Brave Client A.app"
mkdir -p "$ROOT/outside/apps/Brave Work.app" "$ROOT/outside/data/Default"
echo "outside data" > "$ROOT/outside/data/Default/Bookmarks"
make_launcher "$ROOT/outside/Brave Client A.app" "local.brave-profile.Client-A" "Client A"
ln -s "$ROOT/outside/apps" "$BASE/apps.noindex"
ln -s "$ROOT/outside/data" "$BASE/data/Client A"
ln -s "$ROOT/outside/Brave Client A.app" "$APPS/Brave Client A.app"
run_uninstall "yes\ndelete\n" --delete-data
check "the run succeeds" [ "$RC" -eq 0 ]
check "the link at apps.noindex is still there" is_link "$BASE/apps.noindex"
check "what it points to is untouched" [ -d "$ROOT/outside/apps/Brave Work.app" ]
check "the link in the data folder is still there" is_link "$BASE/data/Client A"
check "the data it points to is untouched" grep -qxF "outside data" "$ROOT/outside/data/Default/Bookmarks"
check "the link in the applications folder is still there" is_link "$APPS/Brave Client A.app"
check "the launcher it points to is untouched" [ -f "$ROOT/outside/Brave Client A.app/Contents/Resources/profile-name" ]
check "the list names the link as left alone" out_has "$BASE/apps.noindex (a link, not yours, or not a plain folder)"
check "the real data folder of Work was removed as asked" missing "$BASE/data/Work"
check "nothing from outside went to the Trash" [ -z "$(find "$TRASH" -name 'keep-me')" ]
check "the outside folder is untouched" [ -f "$ROOT/outside/keep-me" ]

scene "The whole folder is a link"
mv "$BASE" "$ROOT/outside/moved-base"
ln -s "$ROOT/outside/moved-base" "$BASE"
BEFORE="$(snapshot)"
run_uninstall "yes\ndelete\n" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "it says the folder is a link" out_has "is a link or is not yours. Nothing was changed."
check "nothing was changed" unchanged

scene "A profile is running"
printf '%s\n' "$BASE/apps.noindex/Brave Client A.app/Contents/MacOS/Brave Browser" > "$ROOT/running"
run_uninstall "yes\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it names the running profile" out_has "Brave Client A is running. Quit it first."
check "it does not name the other profile" out_lacks "Brave Work is running"
check "nothing was changed" unchanged

scene "The router is running"
printf '%s\n' "$APPS/Brave Link Router.app/Contents/MacOS/brave-link-router" > "$ROOT/running"
run_uninstall "yes\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it names the router" out_has "Brave Link Router is running."
check "nothing was changed" unchanged

scene "An update run is in progress"
: > "$BASE/update-run.lock"
BEFORE="$(snapshot)"
lockf -k -s -t 0 "$BASE/update-run.lock" /bin/sleep 4 &
HOLDER=$!
/bin/sleep 1
run_uninstall "yes\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it names the update run" out_has "An update run is in progress."
check "nothing was changed" unchanged
wait "$HOLDER" 2>/dev/null

scene "The router is the default browser"
printf '%s\n' "$APPS/Brave Link Router.app" > "$ROOT/default-app"
run_uninstall "yes\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it says to choose another browser first" out_has "Brave Link Router is still the default browser."
check "nothing was changed" unchanged

scene "The settings file names the router as default"
rm -f "$ROOT/default-app"
/usr/libexec/PlistBuddy -c "Add :LSHandlers array" \
  -c "Add :LSHandlers:0:LSHandlerContentType string public.html" \
  -c "Add :LSHandlers:0:LSHandlerRoleAll string com.example.browser" \
  -c "Add :LSHandlers:1:LSHandlerURLScheme string https" \
  -c "Add :LSHandlers:1:LSHandlerRoleAll string $ROUTER_ID" "$ROOT/handlers.plist" >/dev/null 2>&1
run_uninstall "yes\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it says to choose another browser first" out_has "Brave Link Router is still the default browser."
check "nothing was changed" unchanged

scene "The settings file names another browser"
rm -f "$ROOT/default-app"
/usr/libexec/PlistBuddy -c "Add :LSHandlers array" \
  -c "Add :LSHandlers:0:LSHandlerURLScheme string http" \
  -c "Add :LSHandlers:0:LSHandlerRoleAll string com.example.browser" "$ROOT/handlers.plist" >/dev/null 2>&1
run_uninstall "yes\n"
check "the run succeeds without a second question" [ "$RC" -eq 0 ]
check "everything this project made is gone" everything_of_ours_gone

scene "The default browser cannot be read, and is not confirmed"
rm -f "$ROOT/default-app"
run_uninstall "yes\nno\n"
check "the run stops" [ "$RC" -eq 1 ]
check "it prints the instruction" out_has "must name a browser other than Brave Link Router."
check "nothing was changed" unchanged

scene "The default browser cannot be read, and is confirmed"
rm -f "$ROOT/default-app"
run_uninstall "yes\nyes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "everything this project made is gone" everything_of_ours_gone

scene "One profile: dry run"
run_remove "" "Work" --dry-run
check "the run succeeds" [ "$RC" -eq 0 ]
check "nothing was changed" unchanged
check "the list names the launcher" out_has "$APPS/Brave Work.app"
check "the list does not name the other profile" out_lacks "Client A"

scene "One profile: removed, data kept"
run_remove "yes\n" "Work"
check "the run succeeds" [ "$RC" -eq 0 ]
check "its launcher is gone" missing "$APPS/Brave Work.app"
check "its app copy is gone" missing "$BASE/apps.noindex/Brave Work.app"
check "its icon, colour, logo and old copy are gone" [ -z "$(find "$BASE/icons" "$BASE/logos" "$BASE/previous.noindex" "$BASE/notices" -name '*Work*')" ]
check "its data survives" bookmarks_kept "Work"
check "the other profile is whole" [ -f "$APPS/Brave Client A.app/Contents/Resources/profile-name" ]
check "the other profile's copy, icon and data are whole" [ -f "$BASE/apps.noindex/Brave Client A.app/Contents/MacOS/Brave Browser" ]
check "the other profile's data survives" bookmarks_kept "Client A"
check "the master, the router and the daily run stay" [ -f "$BASE/master.noindex/Brave Browser.app/marker" ]
check "the router stays" [ -d "$APPS/Brave Link Router.app" ]
check "the daily run was not touched" missing "$ROOT/launchctl.calls"

scene "One profile: --delete-data with a wrong word"
run_remove "yes\nno\n" "Work" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "nothing was changed" unchanged

scene "One profile: --delete-data with the word delete"
run_remove "yes\ndelete\n" "Work" --delete-data
check "the run succeeds" [ "$RC" -eq 0 ]
check "its data folder is gone" missing "$BASE/data/Work"
check "its data is in the Trash" in_trash "BraveProfiles data Work *"
check "the other profile's data survives" bookmarks_kept "Client A"

scene "One profile: it is running"
printf '%s\n' "$BASE/apps.noindex/Brave Work.app/Contents/MacOS/Brave Browser" > "$ROOT/running"
run_remove "yes\n" "Work"
check "the run stops" [ "$RC" -eq 1 ]
check "it names the profile" out_has "Brave Work is running. Quit it first."
check "nothing was changed" unchanged

scene "One profile: the name in another spelling, and an empty name"
run_remove "yes\ndelete\n" "work" --delete-data
check "the run stops" [ "$RC" -eq 1 ]
check "it says no such profile" out_has "no profile named \"work\" was found."
check "nothing was changed" unchanged
run_uninstall "yes\ndelete\n" --profile "" --delete-data
check "an empty name stops the run" [ "$RC" -eq 2 ]
check "nothing was changed" unchanged

scene "One profile: unknown or bad name"
run_remove "yes\n" "Lab"
check "an unknown name stops the run" [ "$RC" -eq 1 ]
check "it says no such profile" out_has "no profile named \"Lab\" was found."
run_remove "yes\n" "../Work"
check "a name with a path in it stops the run" [ "$RC" -eq 1 ]
run_remove "yes\n" "Personal"
check "a launcher with another app id is left alone" [ -f "$APPS/Brave Personal.app/Contents/Resources/profile-name" ]
check "nothing was changed" unchanged

scene "The real scripts have no test switch"
no_switch() {
  [ "$(grep -c 'PATH=' "$1")" -eq 1 ] \
    && grep -qxF 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "$1" \
    && ! grep -qE 'BRAVE_PROFILES_TEST|TEST_ROOT|TEST_MODE|STUB|\$\{?PATH' "$1"
}
fixed_folders() {
  [ "$(grep -cE '^[[:space:]]*(BASE|LAUNCHER_DIR|TRASH_DIR|AGENT_FILE|HANDLERS_FILE)=' "$1")" \
    -eq "$(grep -cE '^(BASE|LAUNCHER_DIR|TRASH_DIR|AGENT_FILE|HANDLERS_FILE)="\$HOME/' "$1")" ]
}
for script in brave-profile-uninstall-all.sh brave-profile-remove.sh brave-profile-new.sh; do
  check "$script: PATH is set once, to the fixed value, and nothing reads a test variable" no_switch "$REPO/$script"
  check "$script: its folders are set once, from fixed text" fixed_folders "$REPO/$script"
done

echo
echo "$PASSED passed, $FAILED failed."
[ "$FAILED" -eq 0 ]
