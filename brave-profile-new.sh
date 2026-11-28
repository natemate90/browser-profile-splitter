#!/bin/bash
set -euo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
export LC_ALL=C

BASE="$HOME/Library/Application Support/BraveProfiles"
APPS_DIR="$BASE/apps.noindex"
DATA_DIR="$BASE/data"
LOGOS_DIR="$BASE/logos"
LAUNCHER_DIR="$HOME/Applications"

MAX_PAGE_BYTES=5242880
MAX_MANIFEST_BYTES=262144
MAX_ICON_BYTES=3145728
MAX_FILE_BYTES=20971520
MAX_LINKS=40
MAX_REDIRECTS=3
MAX_TRIES=8
MIN_PIXELS=128

NAME_RULE='^[A-Za-z0-9][A-Za-z0-9 -]{0,30}$'
LABEL_RULE='^[A-Za-z0-9][A-Za-z0-9 -]{0,11}$'
COLOUR_RULE='^#[0-9A-Fa-f]{6}$'
HOST_RULE='^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$'
URL_RULE='^https://([A-Za-z0-9.-]{1,253})(:[0-9]{1,5})?(/[A-Za-z0-9._~%/?=&+,:@!-]*)?$'
SIZE_RULE='^([0-9]{1,4})[xX]([0-9]{1,4})$'
LOWER="translate(@rel,'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz')"
ICON_LINKS="//link[@href and contains($LOWER,'icon')]"
MANIFEST_LINK="//link[@href and $LOWER='manifest']"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_SCRIPT="$SCRIPT_DIR/brave-profile-install.sh"
ICON_SCRIPT="$SCRIPT_DIR/brave-profile-icon.sh"

NAME=""
COLOUR=""
LOGO=""
LABEL=""
NAME_GIVEN=0
COLOUR_GIVEN=0
LOGO_GIVEN=0
LABEL_GIVEN=0
ASSUME_YES=0
AT_TERMINAL=0
WORK=""
ANSWER=""
SITE_ROOT=""
FETCH_FINAL=""
LOGO_FILE=""
LOGO_NOTE="none"
LOGO_PROBLEM=""
IMAGE_FORMAT=""
IMAGE_WIDTH=0
IMAGE_HEIGHT=0
CAND_SIZES=()
CAND_URLS=()
CAND_USED=()

fail() {
  echo "Stopped: $1" >&2
  exit 1
}

usage() {
  echo "usage: $(basename "$0") [--name <Name>] [--colour <#hex>] [--logo <path or address>] [--label <text>] [--yes]" >&2
  exit 2
}

clean_text() {
  printf '%s' "$1" | tr -cd '[:print:]' | cut -c1-200
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

ask() {
  local question="$1"
  printf '%s' "$question"
  IFS= read -r ANSWER || fail "there was no answer. Nothing was changed."
  ANSWER="${ANSWER#"${ANSWER%%[![:space:]]*}"}"
  ANSWER="${ANSWER%"${ANSWER##*[![:space:]]}"}"
}

in_site() {
  local host
  host="$(lower "$1")"
  [[ "$host" =~ $HOST_RULE ]] || return 1
  [ "$host" = "$SITE_ROOT" ] || [[ "$host" == *".$SITE_ROOT" ]]
}

checked_url() {
  [[ "$1" =~ $URL_RULE ]] || return 1
  in_site "${BASH_REMATCH[1]}"
}

resolve() {
  local href base="$2" origin path url
  href="$(printf '%s' "$1" | tr -d '[:space:]')"
  href="${href%%#*}"
  [ -n "$href" ] || return 1
  [[ "$base" =~ $URL_RULE ]] || return 1
  origin="https://${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
  path="${BASH_REMATCH[3]}"
  path="${path%%\?*}"
  case "$href" in
    https://*) url="$href" ;;
    //*) url="https:$href" ;;
    /*) url="$origin$href" ;;
    *:*) return 1 ;;
    *) url="$origin${path%/*}/$href" ;;
  esac
  checked_url "$url" || return 1
  printf '%s' "$url"
}

fetch() {
  local url="$1" out="$2" max="$3" hops=0 code answer size
  FETCH_FINAL=""
  while [ "$hops" -le "$MAX_REDIRECTS" ] && checked_url "$url"; do
    rm -f "$out"
    code=0
    answer="$(curl -q --globoff --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --silent --show-error \
      --max-redirs 0 --connect-timeout 20 --max-time 45 --max-filesize "$max" \
      -o "$out" -w '%{http_code} %{redirect_url}' "$url" 2>/dev/null)" || code=$?
    [ "$code" -eq 0 ] || break
    case "${answer%% *}" in
      200)
        size="$(stat -f %z "$out" 2>/dev/null || true)"
        if [ -L "$out" ] || [ ! -f "$out" ] || ! [[ "$size" =~ ^[0-9]+$ ]] \
          || [ "$size" -eq 0 ] || [ "$size" -gt "$max" ]; then
          break
        fi
        FETCH_FINAL="$url"
        return 0
        ;;
      301 | 302 | 303 | 307 | 308)
        url="${answer#* }"
        hops=$((hops + 1))
        ;;
      *) break ;;
    esac
  done
  rm -f "$out"
  return 1
}

is_png() {
  [ "$(head -c 8 "$1" 2>/dev/null | xxd -p)" = "89504e470d0a1a0a" ]
}

read_image() {
  local details
  IMAGE_FORMAT=""
  IMAGE_WIDTH=0
  IMAGE_HEIGHT=0
  details="$(sips -g format -g pixelWidth -g pixelHeight "$1" 2>/dev/null)" || return 1
  IMAGE_FORMAT="$(sed -n 's/^ *format: //p' <<<"$details" | head -n 1)"
  IMAGE_WIDTH="$(sed -n 's/^ *pixelWidth: //p' <<<"$details" | head -n 1)"
  IMAGE_HEIGHT="$(sed -n 's/^ *pixelHeight: //p' <<<"$details" | head -n 1)"
  [[ "$IMAGE_WIDTH" =~ ^[1-9][0-9]{0,5}$ ]] && [[ "$IMAGE_HEIGHT" =~ ^[1-9][0-9]{0,5}$ ]] || return 1
  [ -n "$IMAGE_FORMAT" ]
}

make_logo() {
  rm -f "$WORK/logo.png"
  sips -s format png "$1" --out "$WORK/logo.png" >/dev/null 2>&1 || return 1
  read_image "$WORK/logo.png" || return 1
  [ "$IMAGE_FORMAT" = "png" ] || return 1
  LOGO_FILE="$WORK/logo.png"
}

declared_size() {
  local best=0 i
  local tokens=()
  read -r -a tokens <<<"$1" || true
  for ((i = 0; i < ${#tokens[@]}; i++)); do
    if [[ "${tokens[i]}" =~ $SIZE_RULE ]] && [ "${BASH_REMATCH[1]}" = "${BASH_REMATCH[2]}" ]; then
      if [ "$((10#${BASH_REMATCH[1]}))" -gt "$best" ]; then
        best="$((10#${BASH_REMATCH[1]}))"
      fi
    fi
  done
  echo "$best"
}

add_candidate() {
  local size="$1" url="$2" i
  for ((i = 0; i < ${#CAND_URLS[@]}; i++)); do
    [ "${CAND_URLS[i]}" != "$url" ] || return 0
  done
  CAND_SIZES+=("$size")
  CAND_URLS+=("$url")
  CAND_USED+=(0)
}

page_value() {
  xmllint --html --nonet --xpath "$1" "$WORK/page" 2>/dev/null || true
}

manifest_value() {
  plutil -extract "$1" raw -o - "$WORK/manifest.json" 2>/dev/null || true
}

collect_from_page() {
  local page_url="$1" count i rel href size url
  count="$(page_value "count($ICON_LINKS)")"
  [[ "$count" =~ ^[0-9]{1,6}$ ]] || count=0
  [ "$count" -le "$MAX_LINKS" ] || count="$MAX_LINKS"
  for ((i = 1; i <= count; i++)); do
    rel=" $(lower "$(page_value "string(($ICON_LINKS)[$i]/@rel)")") "
    href="$(page_value "string(($ICON_LINKS)[$i]/@href)")"
    size="$(declared_size "$(page_value "string(($ICON_LINKS)[$i]/@sizes)")")"
    case "$rel" in
      *" apple-touch-icon "* | *" apple-touch-icon-precomposed "*)
        [ "$size" -gt 0 ] || size=180
        ;;
      *" icon "*)
        [ "$size" -ge "$MIN_PIXELS" ] || continue
        ;;
      *) continue ;;
    esac
    url="$(resolve "$href" "$page_url")" || continue
    add_candidate "$size" "$url"
  done
}

collect_from_manifest() {
  local page_url="$1" href url manifest_url count i size
  href="$(page_value "string(($MANIFEST_LINK)[1]/@href)")"
  [ -n "$href" ] || return 0
  url="$(resolve "$href" "$page_url")" || return 0
  fetch "$url" "$WORK/manifest.json" "$MAX_MANIFEST_BYTES" || return 0
  manifest_url="$FETCH_FINAL"
  count="$(manifest_value icons)"
  [[ "$count" =~ ^[0-9]{1,6}$ ]] || return 0
  [ "$count" -le "$MAX_LINKS" ] || count="$MAX_LINKS"
  for ((i = 0; i < count; i++)); do
    size="$(declared_size "$(manifest_value "icons.$i.sizes")")"
    [ "$size" -ge "$MIN_PIXELS" ] || continue
    url="$(resolve "$(manifest_value "icons.$i.src")" "$manifest_url")" || continue
    add_candidate "$size" "$url"
  done
}

logo_from_site() {
  local start="$1" page_url tries=0 i pick best=0 best_file="" best_url=""
  LOGO_PROBLEM=""
  CAND_SIZES=()
  CAND_URLS=()
  CAND_USED=()
  [[ "$start" =~ $URL_RULE ]] || { LOGO_PROBLEM="that is not a plain https address."; return 1; }
  if [ -z "${BASH_REMATCH[3]}" ]; then
    start="$start/"
  fi
  SITE_ROOT="$(lower "${BASH_REMATCH[1]}")"
  SITE_ROOT="${SITE_ROOT#www.}"
  [[ "$SITE_ROOT" =~ $HOST_RULE ]] || { LOGO_PROBLEM="that is not a plain https address."; return 1; }
  echo "Looking for an icon on $SITE_ROOT."
  if fetch "$start" "$WORK/page" "$MAX_PAGE_BYTES"; then
    page_url="$FETCH_FINAL"
    collect_from_page "$page_url"
    collect_from_manifest "$page_url"
  else
    page_url="$start"
    echo "The page could not be read. Trying the usual icon address."
  fi
  if [[ "$page_url" =~ $URL_RULE ]]; then
    add_candidate 0 "https://${BASH_REMATCH[1]}${BASH_REMATCH[2]}/apple-touch-icon.png"
  fi
  while [ "$tries" -lt "$MAX_TRIES" ]; do
    pick=-1
    for ((i = 0; i < ${#CAND_URLS[@]}; i++)); do
      [ "${CAND_USED[i]}" -eq 0 ] || continue
      if [ "$pick" -lt 0 ] || [ "${CAND_SIZES[i]}" -gt "${CAND_SIZES[pick]}" ]; then
        pick="$i"
      fi
    done
    [ "$pick" -ge 0 ] || break
    CAND_USED[pick]=1
    tries=$((tries + 1))
    fetch "${CAND_URLS[pick]}" "$WORK/icon-$tries.png" "$MAX_ICON_BYTES" || continue
    is_png "$WORK/icon-$tries.png" || continue
    read_image "$WORK/icon-$tries.png" || continue
    [ "$IMAGE_FORMAT" = "png" ] || continue
    [ "$IMAGE_WIDTH" -eq "$IMAGE_HEIGHT" ] && [ "$IMAGE_WIDTH" -ge "$MIN_PIXELS" ] || continue
    if [ "$IMAGE_WIDTH" -gt "$best" ]; then
      best="$IMAGE_WIDTH"
      best_file="$WORK/icon-$tries.png"
      best_url="$FETCH_FINAL"
    fi
  done
  if [ -z "$best_file" ] || ! make_logo "$best_file"; then
    LOGO_PROBLEM="no square PNG icon of at least $MIN_PIXELS pixels was found on $SITE_ROOT."
    return 1
  fi
  LOGO_NOTE="$best x $best pixels, fetched from $best_url"
  echo "Found an icon of $best x $best pixels."
  echo "A company's logo belongs to that company. Check that you may use it."
}

logo_from_file() {
  local file="$1" size
  LOGO_PROBLEM=""
  size="$(stat -L -f %z "$file" 2>/dev/null || true)"
  if ! [[ "$size" =~ ^[0-9]+$ ]] || [ "$size" -eq 0 ] || [ "$size" -gt "$MAX_FILE_BYTES" ]; then
    LOGO_PROBLEM="that file is empty or larger than 20 MB."
    return 1
  fi
  if ! is_png "$file" || ! read_image "$file" || [ "$IMAGE_FORMAT" != "png" ]; then
    LOGO_PROBLEM="that file is not a PNG picture."
    return 1
  fi
  make_logo "$file" || { LOGO_PROBLEM="that file could not be read as a picture."; return 1; }
  LOGO_NOTE="$IMAGE_WIDTH x $IMAGE_HEIGHT pixels, from the file $file"
}

take_logo() {
  local input="$1" file host
  LOGO_PROBLEM=""
  file="$input"
  case "$input" in
    "~/"*) file="$HOME/${input#\~/}" ;;
  esac
  if [ -f "$file" ]; then
    logo_from_file "$file" || return 2
    return 0
  fi
  case "$input" in
    http://*)
      LOGO_PROBLEM="only https addresses are used."
      return 2
      ;;
    https://*)
      logo_from_site "$input" || return 1
      return 0
      ;;
    /* | .* | "~"*)
      LOGO_PROBLEM="there is no such file."
      return 2
      ;;
  esac
  host="${input%%/*}"
  if [[ "$host" =~ $HOST_RULE ]]; then
    logo_from_site "https://$input" || return 1
    return 0
  fi
  LOGO_PROBLEM="that is neither a file nor a website address."
  return 2
}

short_label() {
  local text="${1:0:12}"
  while [[ "$text" == *[\ -] ]]; do
    text="${text%?}"
  done
  printf '%s' "$text"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --yes)
      ASSUME_YES=1
      shift
      continue
      ;;
    --name | --colour | --color | --logo | --label)
      [ $# -ge 2 ] || usage
      ;;
    *) usage ;;
  esac
  case "$1" in
    --name)
      NAME="$2"
      NAME_GIVEN=1
      ;;
    --colour | --color)
      COLOUR="$2"
      COLOUR_GIVEN=1
      ;;
    --logo)
      LOGO="$2"
      LOGO_GIVEN=1
      ;;
    --label)
      LABEL="$2"
      LABEL_GIVEN=1
      ;;
  esac
  shift 2
done

[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo."
if [[ "$HOME" != /* ]] || [ ! -d "$HOME" ] || [ ! -O "$HOME" ]; then
  fail "the home folder is not valid."
fi
[ -f "$INSTALL_SCRIPT" ] || fail "brave-profile-install.sh must sit next to this script."
[ -f "$ICON_SCRIPT" ] || fail "brave-profile-icon.sh must sit next to this script."
if [ -L "$BASE" ] || [ -L "$LOGOS_DIR" ]; then
  fail "$BASE or its logos folder is a link. Nothing was changed."
fi

if tty -s; then
  AT_TERMINAL=1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ "$NAME_GIVEN" -eq 1 ]; then
  [[ "$NAME" =~ $NAME_RULE ]] \
    || fail "the name may only hold letters, digits, spaces and dashes, 31 characters at most."
else
  [ "$AT_TERMINAL" -eq 1 ] || fail "give the name with --name. There is no terminal to ask at."
  echo "This sets up one Brave profile as its own app."
  while true; do
    ask "Profile name, for example Work: "
    NAME="$ANSWER"
    if [[ "$NAME" =~ $NAME_RULE ]]; then
      break
    fi
    echo "The name may only hold letters, digits, spaces and dashes, 31 characters at most."
  done
fi

COPY_APP="$APPS_DIR/Brave $NAME.app"
PROFILE_DATA="$DATA_DIR/$NAME"
LAUNCHER_APP="$LAUNCHER_DIR/Brave $NAME.app"
OLD_LOGO="$LOGOS_DIR/$NAME.png"

for target in "$LAUNCHER_APP" "$COPY_APP" "$PROFILE_DATA"; do
  if [ -e "$target" ] || [ -L "$target" ]; then
    fail "a profile named \"$NAME\" already exists: $target. Choose another name, or remove it first with brave-profile-remove.sh."
  fi
done

if [ "$COLOUR_GIVEN" -eq 1 ]; then
  [[ "$COLOUR" =~ $COLOUR_RULE ]] || fail "the colour must look like #3366CC."
else
  [ "$AT_TERMINAL" -eq 1 ] || fail "give the colour with --colour. There is no terminal to ask at."
  while true; do
    ask "Colour, for example #3366CC. Press Enter to pick one in a colour window: "
    if [ -z "$ANSWER" ]; then
      COLOUR="$(/bin/bash "$ICON_SCRIPT" --pick "$NAME" || true)"
    else
      COLOUR="#${ANSWER#\#}"
    fi
    if [[ "$COLOUR" =~ $COLOUR_RULE ]]; then
      echo "Colour: $COLOUR"
      break
    fi
    echo "No valid colour yet. It must look like #3366CC."
  done
fi

if [ -e "$OLD_LOGO" ] || [ -L "$OLD_LOGO" ]; then
  [ "$LOGO_GIVEN" -eq 0 ] \
    || fail "a logo for \"$NAME\" already exists: $OLD_LOGO. Delete it, or leave out --logo."
  [ -f "$OLD_LOGO" ] && [ ! -L "$OLD_LOGO" ] || fail "$OLD_LOGO is not a plain file. Nothing was changed."
  echo "A logo for \"$NAME\" already exists and will be used: $OLD_LOGO"
  LOGO_NOTE="the file that is already at $OLD_LOGO"
elif [ "$LOGO_GIVEN" -eq 1 ]; then
  if [ -n "$LOGO" ]; then
    code=0
    take_logo "$LOGO" || code=$?
    if [ "$code" -eq 2 ]; then
      fail "the logo \"$(clean_text "$LOGO")\" cannot be used: $LOGO_PROBLEM"
    elif [ "$code" -ne 0 ]; then
      echo "No logo: $LOGO_PROBLEM The label is used instead."
    fi
  fi
elif [ "$AT_TERMINAL" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ]; then
  while true; do
    ask "Logo: a PNG file or a website address. Press Enter for none: "
    [ -n "$ANSWER" ] || break
    code=0
    take_logo "$ANSWER" || code=$?
    if [ "$code" -eq 0 ]; then
      break
    elif [ "$code" -eq 2 ]; then
      echo "That cannot be used: $LOGO_PROBLEM"
    else
      echo "No logo: $LOGO_PROBLEM The label is used instead."
      break
    fi
  done
fi

if [ "$LABEL_GIVEN" -eq 1 ]; then
  [[ "$LABEL" =~ $LABEL_RULE ]] \
    || fail "the label may only hold letters, digits, spaces and dashes, 12 characters at most."
else
  LABEL="$(short_label "$NAME")"
  if [ "$LOGO_NOTE" = "none" ] && [ "$AT_TERMINAL" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ]; then
    while true; do
      ask "Label on the icon, 12 characters at most. Press Enter for \"$LABEL\": "
      [ -n "$ANSWER" ] || break
      if [[ "$ANSWER" =~ $LABEL_RULE ]]; then
        LABEL="$ANSWER"
        break
      fi
      echo "The label may only hold letters, digits, spaces and dashes, 12 characters at most."
    done
  fi
fi

echo
echo "This will be set up:"
echo "  Profile name: $NAME"
echo "  App to start it: $LAUNCHER_APP"
echo "  Data folder, new and empty: $PROFILE_DATA"
echo "  Colour: $COLOUR"
echo "  Logo: $LOGO_NOTE"
if [ "$LOGO_NOTE" = "none" ]; then
  echo "  Label: $LABEL"
else
  echo "  Label: not shown, the logo takes its place"
fi
echo

if [ "$ASSUME_YES" -eq 0 ]; then
  [ "$AT_TERMINAL" -eq 1 ] || fail "add --yes to run without questions. Nothing was changed."
  ask "Type yes to set it up, or anything else to stop: "
  [ "$ANSWER" = "yes" ] || fail "you did not type yes. Nothing was changed."
fi

/bin/bash "$INSTALL_SCRIPT" "$NAME" || fail "the installer stopped. See its message above."

if [ -n "$LOGO_FILE" ]; then
  mkdir -p "$LOGOS_DIR"
  cp "$LOGO_FILE" "$OLD_LOGO"
  chmod 600 "$OLD_LOGO"
  echo "Stored the logo at $OLD_LOGO"
fi

if ! /bin/bash "$ICON_SCRIPT" "$NAME" "$COLOUR" "$LABEL"; then
  echo "The profile is set up, but its icon could not be made. It has Brave's own icon."
  echo "Try again later with: ./brave-profile-icon.sh \"$NAME\" \"$COLOUR\" \"$LABEL\""
fi

if ! open "$LAUNCHER_APP"; then
  echo "The profile could not be opened from here. Open it yourself: $LAUNCHER_APP"
fi

echo
echo "Brave $NAME is set up."
echo "One step is left for you. In the new Brave window, open Settings, then Sync."
echo "Join your sync chain there with your sync code."
