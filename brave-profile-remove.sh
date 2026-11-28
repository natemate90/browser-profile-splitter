#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENGINE="$SCRIPT_DIR/brave-profile-uninstall-all.sh"

NAME=""
DRY_RUN=0
DELETE_DATA=0

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

usage() {
  echo "usage: $(basename "$0") <Name> [--dry-run] [--delete-data]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --delete-data) DELETE_DATA=1 ;;
    -*) usage ;;
    *)
      [ -z "$NAME" ] || usage
      NAME="$1"
      ;;
  esac
  shift
done

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."
[ -n "$NAME" ] || usage
[[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ -]{0,30}$ ]] \
  || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."
[ -f "$ENGINE" ] && [ ! -L "$ENGINE" ] || fail "brave-profile-uninstall-all.sh must sit next to this script."

ARGS=(--profile "$NAME")
if [ "$DRY_RUN" -eq 1 ]; then
  ARGS+=(--dry-run)
fi
if [ "$DELETE_DATA" -eq 1 ]; then
  ARGS+=(--delete-data)
fi

exec /bin/bash "$ENGINE" "${ARGS[@]}"
