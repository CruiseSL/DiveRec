#!/bin/bash
# Include the exact upstream archives so the DMG can be rebuilt without the network.
set -euo pipefail
cd "$(dirname "$0")/.."
git diff --quiet HEAD -- || { echo "Commit tracked changes before packaging." >&2; exit 1; }
Scripts/encoder.sh --fetch-only
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
name="DiveRec-$version"
stage="$(mktemp -d "$PWD/.work/source.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/$name/.work/sources"
git archive --format=tar HEAD | tar -xf - -C "$stage/$name"
cp .work/sources/{ffmpeg-9.1.tar.xz,x264.tar.gz,pkgconf.tar.xz} "$stage/$name/.work/sources/"
git rev-parse HEAD > "$stage/$name/REVISION"
COPYFILE_DISABLE=1 tar -czf "build/$name-source.tar.gz" -C "$stage" "$name"
shasum -a 256 "build/$name-source.tar.gz"
