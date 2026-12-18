#!/bin/bash
# Build a local-only, static FFmpeg helper. No libraries from the host package manager.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
src="$root/.work/sources"
mkdir -p "$src" build
fetch() {
  local file="$src/$1" expected="$2" url="$3"
  if [[ ! -f "$file" ]]; then
    curl --fail --location --proto '=https' --proto-redir '=https' --retry 2 "$url" -o "$file.part"
    mv "$file.part" "$file"
  fi
  local actual
  actual="$(shasum -a 256 "$file" | cut -d' ' -f1)"
  [[ "$actual" == "$expected" ]] || { echo "Checksum mismatch: $file" >&2; exit 1; }
}
fetch ffmpeg-9.1.tar.xz 1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433 https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz
x264=b35605ace3ddf7c1a5d67a2eb553f034aef41d55
fetch x264.tar.gz cd71a7515b0e9a012e1ac9b1f8415bebcaf6fc97d4db32286642ac4c0fbe24f9 "https://code.videolan.org/videolan/x264/-/archive/$x264/x264-$x264.tar.gz"
fetch pkgconf.tar.xz 3a9080ac51d03615e7c1910a0a2a8df08424892b5f13b0628a204d3fcce0ea8b https://distfiles.ariadne.space/pkgconf/pkgconf-2.3.0.tar.xz
[[ "${1:-}" == --fetch-only ]] && exit 0
scratch="$(mktemp -d /private/tmp/diverec-encoder.XXXXXXXX)"
cleanup() {
  if [[ -f "$scratch/ffmpeg-9.1/ffbuild/config.log" ]]; then
    cp "$scratch/ffmpeg-9.1/ffbuild/config.log" "$root/.work/config.log"
  fi
  rm -rf -- "$scratch"
}
trap cleanup EXIT
cd "$scratch"
tar -xf "$src/ffmpeg-9.1.tar.xz"
tar -xf "$src/x264.tar.gz"
tar -xf "$src/pkgconf.tar.xz"
export MACOSX_DEPLOYMENT_TARGET=14.0
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
jobs="${JOBS:-8}"
prefix="$scratch/local"
(
  cd pkgconf-2.3.0
  ./configure --prefix="$prefix" --disable-shared --enable-static --disable-dependency-tracking
  make -j"$jobs"
  make install
)
ln -sf pkgconf "$prefix/bin/pkg-config"
export PATH="$prefix/bin:$PATH" PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" PKG_CONFIG_PATH=""
export PKG_CONFIG_ALLOW_SYSTEM_CFLAGS=1 PKG_CONFIG_ALLOW_SYSTEM_LIBS=1
export CPATH="$prefix/include" LIBRARY_PATH="$prefix/lib"
(
  cd "x264-$x264"
  ./configure --prefix="$prefix" --disable-cli --enable-static --disable-opencl --bit-depth=8 --chroma-format=420
  make -j"$jobs"
  make install
)
cd ffmpeg-9.1
./configure --disable-autodetect --disable-everything --disable-doc --disable-network \
  --disable-ffplay --disable-ffprobe --disable-debug --enable-static --disable-shared \
  --enable-gpl --enable-version3 --enable-libx264 --pkg-config-flags=--static \
  --enable-avfoundation --enable-pthreads --enable-indev=avfoundation,lavfi \
  --enable-protocol=file,pipe --enable-demuxer=mov,rawvideo --enable-muxer=mp4,ipod --enable-encoder=libx264,aac \
  --enable-parser=aac,h264 --enable-bsf=aac_adtstoasc --enable-decoder=aac,rawvideo,wrapped_avframe,pcm_f32le,pcm_f32be,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be \
  --enable-filter=asplit,amix,adelay,asetpts,atrim,apad,volume,alimiter,aresample,asetnsamples,astats,ametadata,scale,format,aformat,testsrc2,sine,anullsrc,anull,null,setsar,pad
make -j"$jobs" ffmpeg
./ffmpeg -hide_banner -devices 2>&1 | grep -q avfoundation
./ffmpeg -hide_banner -encoders 2>&1 | grep -q libx264
./ffmpeg -hide_banner -h demuxer=avfoundation 2>&1 | grep -q audio_device_id
./ffmpeg -hide_banner -demuxers 2>&1 | grep ' rawvideo ' >/dev/null
if otool -L ffmpeg | tail -n +2 | grep -Ev '^[[:space:]]*(/System/Library/|/usr/lib/)'; then
  echo "Non-system library found" >&2
  exit 1
fi
install -m 755 ffmpeg "$root/build/ffmpeg"
cp COPYING.GPLv3 "$root/build/FFmpeg-LICENSE.txt"
cp "../x264-$x264/COPYING" "$root/build/x264-LICENSE.txt"
echo 'Built build/ffmpeg'
