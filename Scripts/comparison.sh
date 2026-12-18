#!/bin/bash
# Documentation only. Requires a full FFmpeg installation on the maintainer's Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .work build
swiftc -O -module-cache-path "$PWD/.work/swift-cache" Scripts/Comparison.swift -o .work/comparison
.work/comparison | ffmpeg -nostdin -loglevel error -y -f rawvideo -pixel_format rgba -video_size 1440x900 \
  -framerate 20 -i - -an -map_metadata -1 -c:v libx264 -tune animation -crf 16 \
  -pix_fmt yuv420p -movflags +faststart build/DiveRec-Skydive.mp4
