#!/bin/bash
set -uo pipefail

PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

REPO="$(cd "$(dirname "$0")/.." && pwd)"

PARENT="$(mktemp -d "${TMPDIR:-/tmp}/brave-test.XXXXXX")"
PARENT="$(cd "$PARENT" && pwd -P)"
trap 'rm -rf "$PARENT"' EXIT

cat > "$PARENT/make-picture.py" <<'PICTURE'
import struct, sys, zlib
kind, width, height, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
if kind == "png":
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    rows = (b"\x00" + b"\x33\x66\xcc" * width) * height
    head = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
else:
    row = (b"\xcc\x66\x33" * width) + b"\x00" * ((4 - (width * 3) % 4) % 4)
    body = row * height
    info = struct.pack("<IiiHHIIiiII", 40, width, height, 1, 24, 0, len(body), 2835, 2835, 0, 0)
    data = b"BM" + struct.pack("<IHHI", 54 + len(body), 0, 0, 54) + info + body
open(out, "wb").write(data)
PICTURE

ROOT=""
FAKE_HOME=""
BASE=""
APPS=""
NEW=""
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

line_is() {
  grep -qxF -- "$2" "$1" 2>/dev/null
}

missing() {
  [ ! -e "$1" ] && [ ! -L "$1" ]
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

write_stubs() {
  local dir="$ROOT/stubs"
  mkdir -p "$dir"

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
found=""
target=""
while IFS=$'\t' read -r address file elsewhere; do
  if [ "$address" = "$url" ]; then
    found="$file"
    target="$elsewhere"
  fi
done < "$root/net/map"
[ -n "$found" ] || exit 22
if [ -n "$target" ]; then
  : > "$out"
  printf '302 %s' "$target"
else
  cp "$root/net/$found" "$out"
  printf '200 '
fi
STUB

  cat > "$dir/mktemp" <<STUB
#!/bin/bash
exec /usr/bin/mktemp -d "$ROOT/work.XXXXXXXX"
STUB

  cat > "$dir/sips" <<STUB
#!/bin/bash
if [ "\$1" = "-g" ]; then
  exec /usr/bin/sips "\$@"
fi
/usr/bin/sips "\$@" >/dev/null 2>&1 && exit 0
echo "copied" >> "$ROOT/sips.copied"
cp "\$4" "\${@: -1}"
STUB

  cat > "$dir/tty" <<STUB
#!/bin/bash
[ -f "$ROOT/terminal" ]
STUB

  cat > "$dir/open" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/open.calls"
STUB

  chmod 700 "$dir"/*

  cat > "$ROOT/scripts/brave-profile-install.sh" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ROOT/install.calls"
[ ! -f "$ROOT/install-fails" ] || exit 1
mkdir -p "$APPS/Brave \$1.app"
STUB

  cat > "$ROOT/scripts/brave-profile-icon.sh" <<STUB
#!/bin/bash
if [ "\$1" = "--pick" ]; then
  printf '%s\n' "\$*" >> "$ROOT/pick.calls"
  [ ! -f "$ROOT/pick-cancelled" ] || exit 1
  echo "#112233"
  exit 0
fi
printf '%s|%s|%s\n' "\$1" "\$2" "\$3" >> "$ROOT/icon.calls"
if [ -f "$BASE/logos/\$1.png" ]; then
  echo "logo present" >> "$ROOT/icon.calls"
fi
STUB
}

serve() {
  printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}" >> "$ROOT/net/map"
}

picture() {
  python3 -I "$PARENT/make-picture.py" "$2" "$3" "$4" "$ROOT/net/$1"
}

logo_width() {
  sips -g pixelWidth "$BASE/logos/Work.png" 2>/dev/null | sed -n 's/^ *pixelWidth: //p'
}

logo_is() {
  [ "$(logo_width)" = "$1" ] \
    && [ "$(sips -g format "$BASE/logos/Work.png" 2>/dev/null | sed -n 's/^ *format: //p')" = "png" ]
}

only_these_hosts() {
  [ -z "$(grep -vE "^https://(www\.)?example\.com/" "$ROOT/curl.calls")" ]
}

nothing_set_up() {
  missing "$ROOT/install.calls" && missing "$ROOT/icon.calls" && missing "$ROOT/open.calls" \
    && missing "$BASE/logos"
}

scene() {
  NUMBER=$((NUMBER + 1))
  ROOT="$PARENT/t$NUMBER"
  FAKE_HOME="$ROOT/home"
  BASE="$FAKE_HOME/Library/Application Support/BraveProfiles"
  APPS="$FAKE_HOME/Applications"
  mkdir -p "$ROOT/net" "$ROOT/scripts" "$APPS" "$ROOT/cwd"
  : > "$ROOT/net/map"
  write_stubs
  NEW="$ROOT/scripts/brave-profile-new.sh"
  cp "$REPO/brave-profile-new.sh" "$NEW"
  rewrite_line "$NEW" 'PATH=/usr/bin:/bin:/usr/sbin:/sbin' "PATH=\"$ROOT/stubs:/usr/bin:/bin:/usr/sbin:/sbin\""
  rewrite_line "$NEW" 'BASE="$HOME/Library/Application Support/BraveProfiles"' "BASE=\"$BASE\""
  rewrite_line "$NEW" 'LAUNCHER_DIR="$HOME/Applications"' "LAUNCHER_DIR=\"$APPS\""
  chmod 700 "$ROOT/scripts"/*.sh
  OUT=""
  RC=0
  echo
  echo "== $1"
}

run_new() {
  local input="$1"
  shift
  OUT="$(cd "$ROOT/cwd" && printf '%b' "$input" | HOME="$FAKE_HOME" bash "$NEW" "$@" 2>&1)"
  RC=$?
}

good_site() {
  picture touch.png png 180 180
  picture icon192.png png 192 192
  picture icon512.png png 512 512
  picture small.png png 32 32
  cat > "$ROOT/net/page.html" <<'PAGE'
<!doctype html>
<html><head><title>Example</title>
<link rel="icon" href="/favicon.ico">
<link rel="icon" type="image/png" sizes="32x32" href="/small.png">
<LINK REL="Apple-Touch-Icon" href="/touch.png">
<link rel="icon" sizes="192x192" href="img/icon192.png">
<link rel="manifest" href="/site.webmanifest">
</head><body><p>unclosed
PAGE
  cat > "$ROOT/net/manifest.json" <<'JSON'
{"name":"Example","icons":[{"src":"icons/icon512.png","sizes":"512x512","type":"image/png"},{"src":"/small.png","sizes":"32x32"}]}
JSON
  serve "https://example.com/" page.html "https://www.example.com/start/"
  serve "https://www.example.com/start/" page.html
  serve "https://www.example.com/touch.png" touch.png
  serve "https://www.example.com/start/img/icon192.png" icon192.png
  serve "https://www.example.com/site.webmanifest" manifest.json
  serve "https://www.example.com/icons/icon512.png" icon512.png
  serve "https://www.example.com/small.png" small.png
}

scene "Flags only, no logo"
run_new "" --name "Work" --colour "#3366CC" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "the installer ran with the name" line_is "$ROOT/install.calls" "Work"
check "the icon script ran with name, colour and label" line_is "$ROOT/icon.calls" "Work|#3366CC|Work"
check "the new profile was opened" line_is "$ROOT/open.calls" "$APPS/Brave Work.app"
check "it prints the step that is left" out_has "Join your sync chain"
check "nothing was fetched" missing "$ROOT/curl.calls"
check "no logo was stored" missing "$BASE/logos"

scene "A long name gets a label that fits"
run_new "" --name "Client A and a long tail" --colour "#3366CC" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "the label is cut to 12 characters" line_is "$ROOT/icon.calls" "Client A and a long tail|#3366CC|Client A and"

scene "The profile already exists"
mkdir -p "$BASE/data/Work"
run_new "" --name "Work" --colour "#3366CC" --yes
check "the run stops" [ "$RC" -eq 1 ]
check "it says the profile exists" out_has "a profile named \"Work\" already exists"
check "nothing was set up" nothing_set_up

scene "Bad values and missing values"
run_new "" --name "../Work" --colour "#3366CC" --yes
check "a name with a path in it stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --colour "blue" --yes
check "a colour that is no hex code stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --colour "#3366CC" --label "Far too long a label" --yes
check "a label that is too long stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --colour "#3366CC" --logo "http://example.com" --yes
check "an address without https stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --colour "#3366CC" --logo "/no/such/file.png" --yes
check "a logo file that does not exist stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --colour "#3366CC"
check "no --yes and no terminal stops the run" [ "$RC" -eq 1 ]
run_new "" --name "Work" --yes
check "no colour and no terminal stops the run" [ "$RC" -eq 1 ]
run_new "" --colour "#3366CC" --yes
check "no name and no terminal stops the run" [ "$RC" -eq 1 ]
check "nothing was set up" nothing_set_up
check "nothing was fetched" missing "$ROOT/curl.calls"

scene "Logo from a website"
good_site
run_new "" --name "Work" --colour "#3366CC" --logo "example.com" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "the largest square PNG is stored as the logo" logo_is 512
check "the logo was in place before the icon script ran" file_has "$ROOT/icon.calls" "logo present"
check "the summary names the size and the source" out_has "512 x 512 pixels, fetched from https://www.example.com/icons/icon512.png"
check "it says the logo is the company's" out_has "A company's logo belongs to that company."
check "only that site was asked" only_these_hosts
check "the 32 pixel icon was never fetched" file_lacks "$ROOT/curl.calls" "small.png"
check "the favicon without sizes was never fetched" file_lacks "$ROOT/curl.calls" "favicon.ico"
check "curl follows no redirect by itself" file_lacks "$ROOT/curl.args" "--location"
check "every request is limited to https, TLS 1.2 and a size" [ "$(grep -cF -- "-q --globoff --proto =https --proto-redir =https --tlsv1.2 --fail --silent --show-error --max-redirs 0 --connect-timeout 20 --max-time 45 --max-filesize" "$ROOT/curl.args")" -eq "$(grep -c . "$ROOT/curl.args")" ]

scene "Links that leave the site, and text that tries to run"
picture touch.png png 180 180
picture other.png png 512 512
cat > "$ROOT/net/page.html" <<'PAGE'
<html><head>
<link rel="apple-touch-icon" sizes="512x512" href="https://cdn.other.example/big.png">
<link rel="apple-touch-icon" sizes="400x400" href="//other.example/big.png">
<link rel="apple-touch-icon" sizes="300x300" href="http://example.com/plain.png">
<link rel="apple-touch-icon" sizes="300x300" href="data:image/png;base64,AAAA">
<link rel="apple-touch-icon" sizes="300x300" href="file:///etc/hosts">
<link rel="apple-touch-icon" sizes="*" href="/$(touch pwned-one).png">
<link rel="apple-touch-icon" sizes="250x250" href="/`touch pwned-two`.png">
<link rel="apple-touch-icon" sizes="240x240" href="/a.png; touch pwned-three">
<link rel="apple-touch-icon" sizes="230x230" href="-o /tmp/pwned-four">
<link rel="apple-touch-icon" sizes="220x220" href="https://example.com.other.example/big.png">
<link rel="apple-touch-icon" sizes="180x180" href="/touch.png">
<link rel="manifest" href="https://other.example/site.webmanifest">
</head></html>
PAGE
serve "https://example.com/" page.html
serve "https://example.com/touch.png" touch.png
serve "https://cdn.other.example/big.png" other.png
serve "https://other.example/big.png" other.png
serve "https://example.com.other.example/big.png" other.png
run_new "" --name "Work" --colour "#3366CC" --logo "https://example.com/" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "the icon from the site itself is stored" logo_is 180
check "only that site was asked" only_these_hosts
check "no text from the page was run" [ -z "$(find "$ROOT" /tmp/pwned-four -name 'pwned*' 2>/dev/null)" ]
check "no request starts with an option" [ -z "$(grep -v '^https://' "$ROOT/curl.calls")" ]

scene "The page sends us to another site"
picture other.png png 512 512
cat > "$ROOT/net/page.html" <<'PAGE'
<html><head><link rel="apple-touch-icon" href="/touch.png"></head></html>
PAGE
serve "https://example.com/" page.html "https://other.example/landing"
serve "https://other.example/touch.png" other.png
serve "https://example.com/apple-touch-icon.png" other.png "https://other.example/apple-touch-icon.png"
run_new "" --name "Work" --colour "#3366CC" --logo "example.com" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "it says no logo was found" out_has "No logo: no square PNG icon of at least 128 pixels was found on example.com."
check "the other site was never asked" only_these_hosts
check "no logo was stored" missing "$BASE/logos"
check "the profile is set up with the label" line_is "$ROOT/icon.calls" "Work|#3366CC|Work"

scene "Files that are not a square PNG of 128 pixels or more"
picture wide.png png 400 200
picture photo.png bmp 300 300
picture tiny.png png 64 64
picture real.png png 256 256
echo "<html>not a picture</html>" > "$ROOT/net/text.png"
cp "$ROOT/net/real.png" "$ROOT/net/huge.png"
dd if=/dev/zero bs=1048576 count=4 >> "$ROOT/net/huge.png" 2>/dev/null
cat > "$ROOT/net/page.html" <<'PAGE'
<html><head>
<link rel="apple-touch-icon" sizes="900x900" href="/huge.png">
<link rel="apple-touch-icon" sizes="800x800" href="/wide.png">
<link rel="apple-touch-icon" sizes="700x700" href="/photo.png">
<link rel="apple-touch-icon" sizes="600x600" href="/tiny.png">
<link rel="apple-touch-icon" sizes="500x500" href="/text.png">
</head></html>
PAGE
serve "https://example.com/" page.html
for name in huge wide photo tiny text; do
  serve "https://example.com/$name.png" "$name.png"
done
run_new "" --name "Work" --colour "#3366CC" --logo "example.com" --yes
check "the run succeeds" [ "$RC" -eq 0 ]
check "all five were fetched and refused" [ "$(grep -c . "$ROOT/curl.calls")" -eq 7 ]
check "it says no logo was found" out_has "No logo: no square PNG icon"
check "no logo was stored" missing "$BASE/logos"

scene "Logo from a PNG file"
picture mine.png png 300 300
picture photo.jpg bmp 300 300
run_new "" --name "Work" --colour "#3366CC" --logo "$ROOT/net/photo.jpg" --yes
check "a file that is not a PNG stops the run" [ "$RC" -eq 1 ]
check "nothing was set up" nothing_set_up
run_new "" --name "Work" --colour "#3366CC" --logo "$ROOT/net/mine.png" --yes
check "the run succeeds with a PNG" [ "$RC" -eq 0 ]
check "the file is stored as the logo" logo_is 300
check "nothing was fetched" missing "$ROOT/curl.calls"

scene "A logo is already there"
mkdir -p "$BASE/logos"
echo "old logo" > "$BASE/logos/Work.png"
picture mine.png png 300 300
run_new "" --name "Work" --colour "#3366CC" --logo "$ROOT/net/mine.png" --yes
check "a second logo stops the run" [ "$RC" -eq 1 ]
check "the old logo is untouched" line_is "$BASE/logos/Work.png" "old logo"
check "the installer did not run" missing "$ROOT/install.calls"
run_new "" --name "Work" --colour "#3366CC" --yes
check "without --logo the old one is used" [ "$RC" -eq 0 ]
check "the old logo is untouched" line_is "$BASE/logos/Work.png" "old logo"

scene "Questions, all answered with Enter where that is allowed"
touch "$ROOT/terminal"
run_new "Work\n\n\n\nyes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "the colour window was asked for" line_is "$ROOT/pick.calls" "--pick Work"
check "the icon script got the picked colour and the name as label" line_is "$ROOT/icon.calls" "Work|#112233|Work"
check "the new profile was opened" line_is "$ROOT/open.calls" "$APPS/Brave Work.app"

scene "Questions with wrong answers first"
touch "$ROOT/terminal"
touch "$ROOT/pick-cancelled"
run_new "bad/name\nClient A\n\nblue\n3366cc\n/no/such/file.png\n\nFar too long a label\nLab\nyes\n"
check "the run succeeds" [ "$RC" -eq 0 ]
check "the name was asked again" out_has "The name may only hold letters, digits, spaces and dashes"
check "a cancelled colour window asks again" [ "$(grep -cF "No valid colour yet." <<<"$OUT")" -eq 2 ]
check "the logo was asked again" out_has "That cannot be used: there is no such file."
check "the label was asked again" out_has "The label may only hold letters, digits, spaces and dashes"
check "the icon script got the typed values" line_is "$ROOT/icon.calls" "Client A|#3366cc|Lab"

scene "Questions, then no at the end"
touch "$ROOT/terminal"
run_new "Work\n#3366CC\n\n\nno\n"
check "the run stops" [ "$RC" -eq 1 ]
check "the summary was shown" out_has "This will be set up:"
check "nothing was set up" nothing_set_up

scene "The installer fails"
touch "$ROOT/install-fails"
run_new "" --name "Work" --colour "#3366CC" --yes
check "the run stops" [ "$RC" -eq 1 ]
check "the icon script did not run" missing "$ROOT/icon.calls"
check "nothing was opened" missing "$ROOT/open.calls"

COPIED="$(find "$PARENT" -name sips.copied | grep -c . || true)"
if [ "$COPIED" -gt 0 ]; then
  echo
  echo "Note: sips could not write here. In $COPIED scenes the conversion to PNG was replaced by a plain copy."
fi

echo
echo "$PASSED passed, $FAILED failed."
[ "$FAILED" -eq 0 ]
