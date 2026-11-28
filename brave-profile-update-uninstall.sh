#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

LABEL="local.brave-profiles.update"
BASE="$HOME/Library/Application Support/BraveProfiles"
AGENT_FILE="$HOME/Library/LaunchAgents/$LABEL.plist"

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."
[ $# -eq 0 ] || fail "usage: $(basename "$0")"
[[ "$HOME" =~ ^/Users/[A-Za-z0-9._-]+$ ]] || fail "the home folder has an unexpected path: $HOME"

if launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1; then
  echo "Stopped the daily run."
else
  echo "The daily run was not loaded."
fi

rm -f "$AGENT_FILE"
rm -f "$BASE/brave-profile-update.sh" "$BASE/update-status" "$BASE/update-agent.err" \
  "$BASE/update-run.lock" "$BASE/update-busy-since" "$BASE/update-reopen-message"
rm -rf "$BASE/notices" "$BASE/tmp.noindex" 2>/dev/null \
  || echo "Could not remove everything under $BASE/tmp.noindex. Restart the Mac, then delete it by hand."

echo "Removed the daily run, the installed updater and the status file."
echo "Kept: the master in $BASE/master.noindex and the log $BASE/update.log"
echo "Profiles keep using the master until you delete that folder by hand."
