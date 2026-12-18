<p align="center"><img src="Brand/DiveRec.svg" width="310" alt="DiveRec"></p>

<p align="center"><strong>Record your Mac screen and your voice while you demo an AI assistant.</strong></p>

<p align="center"><a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-arm64.dmg">Download for Apple silicon</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-Skydive.mp4">15-second comparison</a> · <a href="https://github.com/CruiseSL/DiveRec/releases">Releases</a></p>

DiveRec records one display, your pointer and a microphone to a local MP4. It uses **CPU encoding** so the Mac's hardware video encoder remains available to other apps. We built it to record ChatGPT Skydive demos. You can also record playback from other apps and keep separate audio files for editing. DiveRec works independently of Skydive and requires no account.

<p align="center"><img src="docs/app-en.png" width="560" alt="DiveRec showing its display, microphone and language controls"></p>

## Install

You need an Apple silicon Mac with **macOS 14 or later**. The DMG includes FFmpeg and x264. No Homebrew installation is required.

1. Download the [DMG](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-arm64.dmg) and compare its SHA-256 with [SHA256SUMS](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/SHA256SUMS) using `shasum -a 256 ~/Downloads/DiveRec-1.3.0-arm64.dmg`.
2. Open the disk image, drag DiveRec into Applications, then open the copied app.
3. This build has an **ad hoc signature**. It has no Developer ID signature or Apple notarization. macOS may block the first launch. Review [Apple's guidance](https://support.apple.com/en-us/102445) before proceeding. You can also build from the source below.
4. On your first test, allow screen recording and microphone access in **System Settings → Privacy & Security**. If macOS asks you to quit and reopen, do that before trying again. Older local versions may have separate permission entries. If permissions stop working after an update, see [how to reauthorize the installed copy](docs/BUILD.md#test-the-installed-copy).

## Record a demo

- Choose the display and microphone. DiveRec remembers explicit selections. If a device is missing, reconnect it or select another one. Use the refresh button to rescan.
- To include an assistant’s replies or other playback, check **Record system audio + separate audio files**. It is off at every launch.
- Click **10s test**, wait for the menu bar timer and say a sentence. Play the file back to check your voice. The level meter can detect a quiet signal, but cannot tell whether a voice was intelligible.
- Click **Start recording**. After the three-second countdown, start your demo. Click the menu bar timer to stop, or reopen the window and click **Stop and save**.
- Find the file in `~/Movies/DiveRec/`. **Show in Finder** selects the most recent recording. Switch between English, Simplified Chinese and the system language in the top-right menu.

The menu bar shows **Low mic** after about five seconds of low input and **Check input** if video or audio stops updating. These warnings monitor the microphone and video. Check the system audio by playing the file back.

## Which sounds are saved?

| Setting | Files in `~/Movies/DiveRec/` |
| --- | --- |
| Off (default) | One MP4 with the screen, pointer and selected microphone |
| On | A mixed MP4 plus `-mic.m4a` for your microphone and `-system.m4a` for computer playback |

The microphone is required in both modes. When enabled, system audio can include **all apps**, including notifications and calls. Hide sensitive content and use headphones to keep speaker sound out of the microphone. DiveRec has no upload feature or analytics.

During saving, DiveRec aligns and mixes audio locally and copies the video without encoding it again. Allow extra disk space for a temporary second copy of the movie. If mixing fails, keep the original microphone video and look for a `-playback.m4a` file in the same folder. When editing with the two separate files, mute the audio in the MP4 to avoid doubling it.

## Why CPU encoding?

We saw a “Slow connection” warning while making a Skydive demo. In three separate 164-second observations on one Mac, the banner was visible for about **39.4 seconds with hardware recording**, **5.0 seconds without recording**, and **0 seconds with CPU recording**. These tests used earlier builds with system audio off. The optional playback capture adds work and has not been compared with Skydive. CPU encoding can increase CPU load and power consumption. The results do not establish a cause or guarantee a fix.

[See the method, results and limitations](docs/TESTS.md) · [Download the samples](docs/skydive-samples.csv)

![Time with Skydive's Slow connection banner in three separate runs](docs/comparison.png)

## Build and test

Use an Apple silicon Mac with Xcode or the Command Line Tools and a macOS 14+ SDK. The first build downloads and checks pinned source archives, then compiles a local-only FFmpeg helper. The [complete source bundle](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-source.tar.gz) includes those archives for an offline build.

```sh
git clone https://github.com/CruiseSL/DiveRec.git
cd DiveRec
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

The tests cover device reordering, missing inputs, synthetic video, tone, silence, early stop, audio alignment and mixing. They do not record your desktop or microphone. A full FFmpeg and ffprobe on PATH enable additional decoding checks.

See [packaging and release verification](docs/BUILD.md) for signing, notarization, source archives and regenerating the comparison. Output is 30 fps H.264 (libx264, veryfast, zerolatency, 14 Mbps target) with 48 kHz AAC. Odd image dimensions are padded to even values. The built-in screen and microphone were tested on macOS 26.5.2. Reports on external hardware are welcome.

## License and feedback

[GPL-3.0-only](LICENSE) · [Third-party notices](THIRD_PARTY.md) · [Report an issue](https://github.com/CruiseSL/DiveRec/issues/new)

Please include the macOS and DiveRec versions, chip, input types and steps to reproduce. Leave out private recordings and device identifiers. This is an independent project with no affiliation with OpenAI or Apple.
