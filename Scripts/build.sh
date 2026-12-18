#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -m)" == arm64 ]] || { echo "This release targets Apple silicon." >&2; exit 1; }
if [[ ! -x build/ffmpeg ]] || ! build/ffmpeg -hide_banner -demuxers 2>&1 | grep ' rawvideo ' >/dev/null; then
  Scripts/encoder.sh
fi
mkdir -p build .work
scratch="$(mktemp -d "$PWD/.work/app.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
icons="$scratch/DiveRec.iconset"
app="$scratch/DiveRec.app"
resources="$app/Contents/Resources"
mkdir -p "$icons" "$resources" "$app/Contents/MacOS" "$app/Contents/Helpers"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Brand/DiveRec.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size * 2))" "$((size * 2))" Brand/DiveRec.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$resources/DiveRec.icns"
plutil -lint Resources/Info.plist Resources/*.lproj/InfoPlist.strings Resources/DiveRec.entitlements
swiftc -O -target arm64-apple-macos14.0 -module-cache-path "$PWD/.work/swift-cache" \
  -file-prefix-map "$PWD"=. Sources/*.swift -o "$app/Contents/MacOS/DiveRec"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/*.lproj "$resources/"
cp Brand/DiveRecStop.svg LICENSE THIRD_PARTY.md build/*-LICENSE.txt "$resources/"
cp build/ffmpeg "$app/Contents/Helpers/"
identity="${SIGN_IDENTITY:--}"
sign=(--force --sign "$identity" --timestamp=none)
if [[ "$identity" != "-" ]]; then
  sign=(--force --sign "$identity" --timestamp --options runtime)
fi
codesign "${sign[@]}" --entitlements Resources/DiveRec.entitlements "$app/Contents/Helpers/ffmpeg"
codesign "${sign[@]}" --entitlements Resources/DiveRec.entitlements "$app"
codesign --verify --strict --deep "$app"
if [[ -e build/DiveRec.app ]]; then mv build/DiveRec.app "$scratch/previous.app"; fi
mv "$app" build/DiveRec.app
echo "Built build/DiveRec.app"
