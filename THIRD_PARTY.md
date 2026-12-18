# DiveRec distribution notes

DiveRec is distributed under GPL-3.0-only. Copyright © 2026 DiveRec contributors.
The application starts a separate local FFmpeg executable. No third-party runtime
is fetched when you launch or record.

| Component | Version | Use | License |
| --- | --- | --- | --- |
| [FFmpeg](https://ffmpeg.org/) | 9.1 | Private helper built with `--enable-gpl --enable-version3`, no networking | GPL version 3 or later |
| [x264](https://code.videolan.org/videolan/x264) | b35605ace3ddf7c1a5d67a2eb553f034aef41d55 | H.264 encoder linked into the helper | GPL version 2 or later |
| [pkgconf](https://github.com/pkgconf/pkgconf) | 2.3.0 | Build tool only | ISC and other permissive terms in the source tree |

Copyright in each component belongs to its respective authors. FFmpeg is a trademark
of Fabrice Bellard. No warranty is provided. See LICENSE and the bundled
FFmpeg-LICENSE.txt and x264-LICENSE.txt for the license texts.

The full source archive distributed alongside each disk image includes the
original upstream archives, build scripts, and DiveRec source. See
[the release downloads](https://github.com/CruiseSL/DiveRec/releases) and
[the build script](https://github.com/CruiseSL/DiveRec/blob/main/Scripts/encoder.sh).
The automatic GitHub source zip contains the build scripts and downloads the pinned
upstream archives on first build. The named source bundle also supports offline builds.

The Dock icon was designed with OpenAI ImageGen. The vector wordmark and stop
button are supplied as SVG paths. DiveRec is independent of OpenAI, Apple and FFmpeg.
