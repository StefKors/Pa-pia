#!/bin/bash
# Build a Debug copy of Pápia, capture every screenshot state and compose the results.
# See README.md next to this script.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
OUT="${SCREENSHOT_OUT:-$ROOT/Screenshots}"
DERIVED="${SCREENSHOT_DERIVED:-${TMPDIR:-/tmp}/papia-screenshots}"
SCREEN_TIME="${SCREENSHOT_TIME:-2026-12-05 09:41}"
IOS_APP="$DERIVED/Build/Products/Debug-iphonesimulator/Papia.app"
IOS_BUNDLE="com.stefkors.Pa-pia"
ICON="$ROOT/Papia/papia.icon"

# state name, then file name
STATES="empty:01-empty results:02-results filter:03-filter detail:04-detail"
ALL_DEVICES="iphone-6.9"
APPEARANCES="light dark"

BUILD=1
FRAMES=1
SELECTED=()
DEVICES=()
BOOTED=()

log()  { printf '\033[1m▸ %s\033[0m\n' "$*"; }
warn() { printf '\033[33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: Scripts/screenshots/make_screenshots.sh [options]

Builds a Debug copy of Pápia, captures every state on an iPhone 6.9"
simulator in light and dark mode, and places the captures in frames.

Options:
  --state NAME     Limit to one state; repeatable. Names:
                   empty, results, filter, detail
  --device NAME    Limit to one device; repeatable. Names: iphone-6.9
  --skip-frames    Do not run frames-cli.
  --no-build       Reuse the app already in $SCREENSHOT_DERIVED.
  -h, --help       Show this help.

Environment:
  SCREENSHOT_OUT       Output root (default: ./Screenshots)
  SCREENSHOT_DERIVED   DerivedData path (default: $TMPDIR/papia-screenshots)
  SCREENSHOT_TIME      Status bar date and time (default: 2026-12-05 09:41)
EOF
}

cleanup() {
  local udid
  for udid in ${BOOTED[@]+"${BOOTED[@]}"}; do xcrun simctl shutdown "$udid" 2>/dev/null || true; done
}
trap cleanup EXIT

# --- iPhone -------------------------------------------------------------------

# The simulators are this script's own, so it never touches the ones you use.
device_name() {
  case "$1" in
    iphone-6.9) echo "Assets iPhone 18 Pro Max" ;;
  esac
}

device_type() {
  case "$1" in
    iphone-6.9) echo "iPhone 18 Pro Max" ;;
  esac
}

device_size() {
  case "$1" in
    iphone-6.9) echo "1320x2868" ;;
  esac
}

find_simulator() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
for entries in json.load(sys.stdin)["devices"].values():
    for entry in entries:
        if entry["name"] == sys.argv[1]:
            print(entry["udid"]); sys.exit(0)' "$1"
}

create_simulator() {
  xcrun simctl list -j | python3 -c '
import json, subprocess, sys
name, wanted = sys.argv[1:]
data = json.load(sys.stdin)
kind = next((t for t in data["devicetypes"] if t["name"].startswith(wanted)), None)
if not kind: sys.exit(f"no simulator type {wanted}")
runtimes = [r for r in data["runtimes"] if r["isAvailable"] and r["name"].startswith("iOS")
            and any(t["identifier"] == kind["identifier"] for t in r["supportedDeviceTypes"])]
if not runtimes: sys.exit(f"no iOS runtime for {wanted}")
newest = max(runtimes, key=lambda r: [int(p) for p in r["version"].split(".")])
print(subprocess.check_output(["xcrun", "simctl", "create", name, kind["identifier"], newest["identifier"]], text=True).strip())
' "$1" "$2"
}

setup_simulator() {
  local key="$1" name
  name="$(device_name "$key")"
  UDID="$(find_simulator "$name")"
  if [[ -z "$UDID" ]]; then
    log "Creating simulator $name"
    UDID="$(create_simulator "$name" "$(device_type "$key")")"
  fi
  if xcrun simctl boot "$UDID" 2>/dev/null; then BOOTED+=("$UDID"); fi
  xcrun simctl bootstatus "$UDID" -b >/dev/null
  xcrun simctl uninstall "$UDID" "$IOS_BUNDLE" 2>/dev/null || true
  xcrun simctl install "$UDID" "$IOS_APP"
}

set_status_bar() {
  # simctl wants the offset too, or the clock moves with the Mac's time zone.
  local offset
  offset="$(date -j -f '%Y-%m-%d %H:%M' "$SCREEN_TIME" '+%z')" || die "SCREENSHOT_TIME must look like 2026-12-05 09:41"
  local bar=(--batteryState discharging --batteryLevel 100 --wifiBars 3)
  [[ "$1" != iphone* ]] || bar+=(--cellularBars 4)
  xcrun simctl status_bar "$UDID" override "${bar[@]}"
  # Last and on its own: another override can put today's date back.
  xcrun simctl status_bar "$UDID" override --time "${SCREEN_TIME/ /T}:00.000${offset:0:3}:${offset:3}"
}

capture_ios() {
  local key="$1" appearance="$2" state="$3" file="$4" shot previous attempt settled=0
  shot="$DERIVED/shots/$key-$appearance-$state.png"
  previous="$shot.previous"
  rm -f "$shot" "$previous"
  SIMCTL_CHILD_PAPIA_SCREENSHOT_STATE="$state" xcrun simctl launch --terminate-running-process \
    "$UDID" "$IOS_BUNDLE" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null || die "Could not launch $state"
  # The home indicator fades a moment after launch.
  sleep 3
  # Set the status bar now, with the app in front, or the clock can change back.
  set_status_bar "$key"
  sleep 1
  # Take the picture once the screen has stopped moving.
  for attempt in $(seq 1 20); do
    xcrun simctl io "$UDID" screenshot "$shot" >/dev/null 2>&1 || die "Could not capture $state"
    if [[ -f "$previous" ]] && cmp -s "$shot" "$previous"; then settled=1; break; fi
    mv "$shot" "$previous"
    sleep 0.7
  done
  [[ "$settled" -eq 1 ]] || die "$key $appearance $state never stopped moving"
  xcrun simctl terminate "$UDID" "$IOS_BUNDLE" 2>/dev/null || die "$state crashed: the app was no longer running"
  finish_png "$shot" "$OUT/$key/$appearance/$file.png" "$(device_size "$key")" || die "Bad capture for $state"
}

frame_ios() {
  local folder="$1"; shift
  local color=()
  [[ "$folder" != iphone* ]] || color=(-c Silver)
  mkdir -p "$OUT/frames/$folder"
  frames ${color[@]+"${color[@]}"} -o "$OUT/frames/$folder" "$@" >"$DERIVED/frames.log" 2>&1 || { cat "$DERIVED/frames.log" >&2; die "frames-cli failed for $folder"; }
  local source framed
  for source in "$@"; do
    framed="$OUT/frames/$folder/$(basename "$source" .png)_framed.png"
    [[ -s "$framed" ]] || die "frames-cli made no frame for $source"
    python3 -c 'import sys; from PIL import Image; Image.open(sys.argv[1]).save(sys.argv[1], optimize=True)' "$framed"
  done
}

# --- Shared ------------------------------------------------------------------

# Check a capture is not blank and has the expected size, then save it as a small PNG.
finish_png() {
  mkdir -p "$(dirname "$2")"
  python3 - "$1" "$2" "$3" <<'PY'
import sys
from PIL import Image
source, target, size = sys.argv[1:]
image = Image.open(source)
if size:
    image = image.convert("RGB")
    if "%dx%d" % image.size != size:
        sys.exit("%s is %dx%d, expected %s" % (target, *image.size, size))
    # Leave out the status bar: a launch screen is one flat colour below it.
    body = image.crop((0, 200, image.width, image.height - 100))
else:
    image = image.convert("RGBA")
    solid = image.getchannel("A").point(lambda a: 255 if a == 255 else 0).getbbox()
    if not solid:
        sys.exit("%s is transparent" % target)
    if solid[2] - solid[0] < 400:
        sys.exit("%s is only %d pixels wide; is the window on a Retina display?" % (target, solid[2] - solid[0]))
    body = image.crop(solid).convert("RGB")
body = body.resize((400, 400))
common = max(count for count, _ in body.getcolors(160000)) / 160000
if common > 0.985:
    sys.exit("%s looks blank (%.1f%% one colour)" % (target, common * 100))
# A new image has none of the capture's metadata, such as the time and the display profile.
clean = Image.frombytes(image.mode, image.size, image.tobytes())
clean.save(target, optimize=True)
PY
}

run_xcodebuild() {
  local name="$1"; shift
  log "Building for $name (log: $DERIVED/build-$name.log)"
  if ! xcodebuild -project "$ROOT/Papia.xcodeproj" -scheme "Pápia" -configuration Debug -derivedDataPath "$DERIVED" \
      -skipMacroValidation -skipPackagePluginValidation "$@" build >"$DERIVED/build-$name.log" 2>&1; then
    grep -E "error:" "$DERIVED/build-$name.log" >&2 || tail -40 "$DERIVED/build-$name.log" >&2
    die "Build failed; see $DERIVED/build-$name.log"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --state)
      [[ $# -ge 2 && " $(echo $STATES) " == *" $2:"* ]] || die "Unknown state '${2:-}' (try --help)"
      SELECTED+=("$2"); shift 2 ;;
    --device)
      [[ $# -ge 2 && " $ALL_DEVICES " == *" $2 "* ]] || die "Unknown device '${2:-}' (try --help)"
      DEVICES+=("$2"); shift 2 ;;
    --skip-frames) FRAMES=0; shift ;;
    --no-build) BUILD=0; shift ;;
    -h | --help) usage; exit 0 ;;
    *) die "Unknown option '$1' (try --help)" ;;
  esac
done
[[ ${#DEVICES[@]} -gt 0 ]] || DEVICES=($ALL_DEVICES)

python3 -c 'import PIL' 2>/dev/null || die "Pillow is required (python3 -m pip install --user Pillow)"
if [[ "$FRAMES" -eq 1 ]] && ! command -v frames >/dev/null; then
  warn "frames-cli is not installed; skipping the framed versions"
  FRAMES=0
fi
mkdir -p "$DERIVED/shots" "$OUT"

if [[ "$BUILD" -eq 1 ]]; then
  rm -rf "$IOS_APP"
  run_xcodebuild ios -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
fi
[[ -d "$IOS_APP" ]] || die "No app at $IOS_APP; run without --no-build"

"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" "$ICON" --export-image \
  --output-file "$OUT/app-icon-1024.png" --platform iOS --rendition Default --width 1024 --height 1024 --scale 1 \
  >"$DERIVED/icon.log" 2>&1 || { cat "$DERIVED/icon.log" >&2; die "Could not export the app icon"; }
python3 -c 'import sys; from PIL import Image; i = Image.open(sys.argv[1]).convert("RGBA"); Image.frombytes("RGBA", i.size, i.tobytes()).save(sys.argv[1], optimize=True)'   "$OUT/app-icon-1024.png"

for key in "${DEVICES[@]}"; do
  setup_simulator "$key"
  for appearance in $APPEARANCES; do
    xcrun simctl ui "$UDID" appearance "$appearance"
    CAPTURED=()
    for entry in $STATES; do
      state="${entry%%:*}" file="${entry#*:}"
      if [[ ${#SELECTED[@]} -gt 0 && " ${SELECTED[*]} " != *" $state "* ]]; then continue; fi
      log "$key $appearance: $state"
      capture_ios "$key" "$appearance" "$state" "$file"
      CAPTURED+=("$OUT/$key/$appearance/$file.png")
    done
    [[ "$FRAMES" -eq 0 ]] || frame_ios "$key/$appearance" "${CAPTURED[@]}"
  done
done

log "Done. Images: $OUT"
