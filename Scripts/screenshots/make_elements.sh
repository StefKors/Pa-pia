#!/bin/bash
# Export single parts of Pápia, such as a badge or a word row, on a transparent background.
# The app draws them itself, in a simulator. See README.md next to this script.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${SCREENSHOT_OUT:-$ROOT/Screenshots}/elements"
DERIVED="${SCREENSHOT_DERIVED:-${TMPDIR:-/tmp}/papia-screenshots}"
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Papia.app"
BUNDLE="com.stefkors.Pa-pia"
SIMULATOR="Assets iPhone 18 Pro Max"
BUILD=1
BOOTED=""

log() { printf '\033[1m▸ %s\033[0m\n' "$*"; }
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
trap '[[ -z "$BOOTED" ]] || xcrun simctl shutdown "$BOOTED" 2>/dev/null || true' EXIT

usage() {
  cat <<'EOF'
Usage: Scripts/screenshots/make_elements.sh [options]

Exports single parts of Pápia as transparent PNGs to Screenshots/elements, and
flat shapes as PDF too. Parts that differ in dark mode are in light/ and dark/.

Options:
  --no-build    Reuse the app already in $SCREENSHOT_DERIVED.
  -h, --help    Show this help.

Environment:
  SCREENSHOT_OUT       Output root (default: ./Screenshots)
  SCREENSHOT_DERIVED   DerivedData path (default: $TMPDIR/papia-screenshots)
EOF
}

case "${1:-}" in
  "") ;;
  --no-build) BUILD=0 ;;
  -h | --help) usage; exit 0 ;;
  *) die "Unknown option '$1' (try --help)" ;;
esac
python3 -c 'import PIL' 2>/dev/null || die "Pillow is required (python3 -m pip install --user Pillow)"

if [[ "$BUILD" -eq 1 ]]; then
  mkdir -p "$DERIVED"
  log "Building Pápia (log: $DERIVED/build.log)"
  rm -rf "$APP"
  if ! xcodebuild -project "$ROOT/Papia.xcodeproj" -scheme "Pápia" -configuration Debug \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DERIVED" \
      -skipMacroValidation -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO build >"$DERIVED/build.log" 2>&1; then
    grep -E "error:" "$DERIVED/build.log" >&2 || tail -40 "$DERIVED/build.log" >&2
    die "Build failed; see $DERIVED/build.log"
  fi
fi
[[ -d "$APP" ]] || die "No app at $APP; run without --no-build"

UDID="$(xcrun simctl list devices available | grep -E "$SIMULATOR \([0-9A-F]" | grep -oE '[0-9A-F-]{36}' | head -1 || true)"
[[ -n "$UDID" ]] || die "No simulator called $SIMULATOR; run make_screenshots.sh once to create it"
if xcrun simctl boot "$UDID" 2>/dev/null; then BOOTED="$UDID"; fi
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl uninstall "$UDID" "$BUNDLE" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"

log "Drawing the elements"
SIMCTL_CHILD_PAPIA_SCREENSHOT_STATE=empty SIMCTL_CHILD_PAPIA_ELEMENTS=1 \
  xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" >/dev/null
DRAWN="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Documents/elements"
for _ in $(seq 1 120); do
  [[ ! -e "$DRAWN/done" ]] || break
  sleep 0.5
done
[[ -e "$DRAWN/done" ]] || die "The app did not finish drawing"

log "Trimming"
rm -rf "$OUT"
mkdir -p "$OUT"
python3 - "$DRAWN" "$OUT" <<'PY'
import shutil, sys
from pathlib import Path
from PIL import Image

drawn, out = map(Path, sys.argv[1:])

def trimmed(path):
    image = Image.open(path).convert("RGBA")
    box = image.getchannel("A").getbbox()
    if not box:
        sys.exit(f"{path.name} is empty")
    if box[0] == 0 or box[1] == 0 or box[2] == image.width or box[3] == image.height:
        sys.exit(f"{path.name} is cut off at the edge")
    image = image.crop(box)
    # A new image has none of the metadata of the drawn one.
    return Image.frombytes("RGBA", image.size, image.tobytes())

count = 0
for path in sorted((drawn / "light").glob("*.png")):
    light, dark = trimmed(path), trimmed(drawn / "dark" / path.name)
    same = light.size == dark.size and light.tobytes() == dark.tobytes()
    for image, folder in [(light, "")] if same else [(light, "light"), (dark, "dark")]:
        (out / folder).mkdir(exist_ok=True)
        image.save(out / folder / path.name, optimize=True)
        pdf = drawn / (folder or "light") / f"{path.stem}.pdf"
        if pdf.exists():
            shutil.copyfile(pdf, out / folder / pdf.name)
        count += 1
print(f"{count} elements")
PY
log "Done. Elements: $OUT"
