#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:-build/DiveRec.app}"
helper="$app/Contents/Helpers/ffmpeg"
codesign --verify --deep --strict "$app"
[[ -x "$helper" ]]
for binary in "$app/Contents/MacOS/DiveRec" "$helper"; do
  if otool -L "$binary" | tail -n +2 | grep -Ev '^[[:space:]]*(/System/Library/|/usr/lib/|@rpath/libswift)'; then
    echo "Unexpected library in $binary" >&2
    exit 1
  fi
done
folder="$(mktemp -d "${TMPDIR:-/tmp}/diverec-check.XXXXXXXX")"
trap 'rm -rf -- "$folder"' EXIT
mkdir -p .work
swiftc -target arm64-apple-macos14.0 -module-cache-path "$PWD/.work/swift-cache" \
  Sources/Inputs.swift Sources/Capture.swift Tests/Checks.swift -o "$folder/checks"
swiftc -target arm64-apple-macos14.0 -module-cache-path "$PWD/.work/swift-cache" \
  Sources/SystemAudio.swift Tests/AudioChecks.swift -o "$folder/mix"
swiftc -target arm64-apple-macos14.0 -module-cache-path "$PWD/.work/swift-cache" \
  Sources/Inputs.swift Sources/Capture.swift Sources/SystemAudio.swift \
  Sources/CameraWriter.swift Sources/CameraCapture.swift Tests/CameraChecks.swift -o "$folder/camera"
"$folder/camera" "$folder" "$helper"
for mode in tone silence stop; do
  "$folder/checks" "$folder" "$helper" "$mode"
  if [[ "$mode" == tone ]]; then
    original=("$folder"/DiveRec-*.mp4)
    for offset in 0.25 -0.125; do
      target="$folder/test-$offset"
      cp "${original[0]}" "$target.mp4"
      "$helper" -loglevel error -nostdin -f lavfi -i sine=frequency=920:sample_rate=48000:duration=4 \
        -ac 2 -c:a aac "$target-playback.m4a"
      "$folder/mix" "$helper" "$target.mp4" "$offset"
    done
  fi
done
if command -v ffprobe >/dev/null && command -v ffmpeg >/dev/null; then
  for media in "$folder"/mirror/*.mp4 "$folder"/short/camera.mp4 "$folder"/{three,four,disconnect}/*.{m4a,mp4}; do
    ffmpeg -nostdin -xerror -v error -i "$media" -f null -
  done
  # Hash encoded packets, independent of MP4 headers and timestamps.
  stream_hash() {
    ffmpeg -nostdin -v error -i "$1" -map "0:$2:0" -c copy -f hash -hash sha256 -
  }
  for offset in 0.25 -0.125; do
    target="$folder/test-$offset"
    [[ "$(stream_hash "${original[0]}" v)" == "$(stream_hash "$target.mp4" v)" ]]
    [[ "$(stream_hash "${original[0]}" a)" == "$(stream_hash "$target-mic.m4a" a)" ]]
    ffmpeg -nostdin -xerror -v error -i "$target-mic.m4a" -i "$target-system.m4a" -map 0:a -map 1:a -f null -
  done
  echo "Video and microphone packets unchanged after mixing"
  for movie in "$folder"/*.mp4; do
    encoder="$(ffprobe -v error -select_streams v:0 -show_entries stream_tags=encoder -of default=nw=1:nk=1 "$movie")"
    [[ "$encoder" == *libx264* ]] || { echo "Expected libx264, got $encoder" >&2; exit 1; }
    ffmpeg -xerror -v error -i "$movie" -map 0:v:0 -map 0:a:0 -f null -
    ffprobe -v error -show_entries stream=codec_name,duration -of compact "$movie"
  done
else
  echo "Skipped optional file decode checks (install ffprobe and ffmpeg to enable)."
fi
