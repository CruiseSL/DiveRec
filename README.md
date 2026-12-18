<p align="center"><img src="Brand/DiveRec.svg" width="310" alt="DiveRec"></p>

<p align="center"><strong>We built DiveRec to reduce Skydive’s “Slow connection” warnings while recording the screen on a Mac.</strong></p>

<p align="center"><a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-arm64.dmg">Download 1.5.0 for Apple silicon</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-Skydive.mp4">Earlier Skydive comparison</a> · <a href="https://github.com/CruiseSL/DiveRec/releases">Releases</a></p>

We wanted to record a ChatGPT Skydive demo. If we started recording in OpenScreen before connecting to Skydive, we kept seeing **“Slow connection”**. Sometimes Skydive couldn’t connect at all. As soon as we stopped recording, it worked again.

So we built DiveRec to encode video on the **CPU**, leaving the Mac’s hardware video encoder free for other apps. In our [early comparison](docs/TESTS.md#skydive-comparison), we saw no warning during the 164-second CPU recording. We still don’t know what caused the warning.

DiveRec records your screen, pointer and microphone to a local MP4. You can also save the camera and system audio separately for editing. It works independently of Skydive and requires no account.

**New in 1.5.0** Turn **Mirror video** on or off in Preview or while recording. Only the camera image flips. Leave it off when showing printed text. [See the mirror tests](docs/TESTS.md#150-mirror-checks).

<p align="center"><img src="docs/app-en.png" width="560" alt="DiveRec with independent 1080p camera recording and system audio selected"><br><sub>Camera and audio settings in 1.4.0 · <a href="docs/TESTS.md#30-minute-local-recording">30-minute four-track test</a></sub></p>

## Install

You need an Apple silicon Mac with **macOS 14 or later**. The DMG includes FFmpeg and x264. No Homebrew installation is required.

1. Download the [DMG](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-arm64.dmg) and compare its SHA-256 with [SHA256SUMS](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/SHA256SUMS) using `shasum -a 256 ~/Downloads/DiveRec-1.5.0-arm64.dmg`.
2. Open the disk image, drag DiveRec into Applications, then open the copied app.
3. This build has an **ad hoc signature**. It has no Developer ID signature or Apple notarization. macOS may block the first launch. Review [Apple's guidance](https://support.apple.com/en-us/102445) before proceeding. You can also build from the source below.
4. On your first test, allow screen recording and microphone access in **System Settings → Privacy & Security**. If macOS asks you to quit and reopen, do that before trying again. Older local versions may have separate permission entries. If permissions stop working after an update, see [how to reauthorize the installed copy](docs/BUILD.md#test-the-installed-copy).

## Record a demo

- Choose the display and microphone. DiveRec remembers explicit selections. If a device is missing, reconnect it or select another one. Use the refresh button to rescan.
- To include an assistant’s replies or other playback, check **Record system audio + separate audio files**. It is off at every launch.
- For a second angle, check **Record camera as a separate video**, choose the camera and quality, then click **Preview** to frame your shot. Allow camera access on first preview or recording. Preview uses just the camera and saves nothing. Click **Done** to close it. Camera recording starts off at every launch.
- Turn on **Mirror video** beside the camera selector or in **Preview**. To change direction mid-take, reopen DiveRec from the Dock. Only subsequent frames of `camera.mp4` flip horizontally. The screen and audio are unchanged. The setting starts off and is remembered. Leave it off to keep text facing the camera readable.
- Click **10s test**, wait for the menu bar timer and say a sentence. Play the file back to check your voice. The level meter can detect a quiet signal, but cannot tell whether a voice was intelligible.
- Click **Start recording**. After the three-second countdown, start your demo. Click the menu bar timer to stop, or reopen the window and click **Stop and save**.
- Find the file in `~/Movies/DiveRec/`. **Show in Finder** selects the most recent recording. Switch between English, Simplified Chinese and the system language in the top-right menu.

The menu bar shows **Low mic** after about five seconds of low input and **Check input** if video or audio stops updating. These warnings monitor the microphone and video. Check the system audio by playing the file back.

## Which files are saved?

| Separate camera | System audio | Files in `~/Movies/DiveRec/` |
| --- | --- | --- |
| Off | Off | One MP4 with the screen, pointer and microphone |
| Off | On | A mixed MP4 plus `-mic.m4a` and `-system.m4a` |
| On | Off | One folder with `screen.mp4`, `camera.mp4` and `mic.m4a` |
| On | On | One folder with `screen.mp4`, `camera.mp4`, `mic.m4a` and `system.m4a` |

**Editing a camera take** Both videos are silent. Import the files from the same folder and line up their starts in your editor. DiveRec maps camera timestamps to the screen timeline and repeats frames across short gaps. Check sync if the driver lacks a compatible timestamp and the app warns you. If the camera disconnects, DiveRec tries to keep the partial camera file while the screen and audio continue. Check the menu bar and the message after saving.

**Mixing without a camera** With system audio on, saving aligns and mixes audio locally and copies the video without encoding it again. Allow space for a temporary second copy. Mute the mixed MP4 when editing with separate audio. If mixing fails, keep the original microphone video. If system audio processing fails, look for the original `-playback.m4a` or `playback.m4a` file.

Every recording requires a microphone. When enabled, system audio can include **all apps**, including notifications and calls. Hide sensitive content and use headphones to keep speaker sound out of the microphone. DiveRec has no upload feature or analytics.

## Managing heat

Encoding a second video adds CPU load. The initial camera setting is **1080p HD**. Try **720p Light** for longer recordings. Both run at 30 fps and require a camera that supports the selected mode. DiveRec remembers the choice. The screen resolution stays the same.

The window and menu bar report thermal pressure from macOS. This is a system status, without a temperature in degrees. Quality stays fixed during the take. If you see a critical warning, stop and save to let your Mac cool.

## Why CPU encoding?

We tested three setups on the same Mac for about 164 seconds each. Skydive’s “Slow connection” warning was visible for about **39.4 seconds with hardware encoding in our earlier recorder**, **5.0 seconds without recording**, and **0 seconds with CPU recording**. These tests used earlier builds with camera and system audio off. Four-track capture alongside Skydive remains untested. CPU encoding can increase CPU load and power consumption. The results do not establish a cause or guarantee a fix.

[See the method, results and limitations](docs/TESTS.md) · [Download the samples](docs/skydive-samples.csv)

![Time with Skydive's Slow connection banner in three separate runs](docs/comparison.png)

## Build and test

Use an Apple silicon Mac with Xcode or the Command Line Tools and a macOS 14+ SDK. The first build downloads and checks pinned source archives, then compiles a local-only FFmpeg helper. For offline builds, extract the [1.5.0 source bundle](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-source.tar.gz) and keep the hidden `.work/sources/` folder. Run these commands from the project directory.

```sh
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

Tests cover device changes, mirror changes at both camera resolutions, timestamp alignment, partial files on disconnect, thermal warnings, tones, silence, early stop and mixing. They do not capture your desktop, camera or microphone. A full FFmpeg and ffprobe on PATH enable additional decoding checks.

See [packaging and release verification](docs/BUILD.md) for signing, notarization, source archives and regenerating the comparison. Output is 30 fps H.264 (libx264, veryfast, zerolatency, 14 Mbps screen target, 3 or 6 Mbps camera target) with 48 kHz AAC. Odd image dimensions are padded to even values. The 1.4.0 hardware tests used the built-in screen, microphone and camera on macOS 26.5.2. The 1.5.0 mirror tests used synthetic frames. Reports on external hardware are welcome.

## License and feedback

[GPL-3.0-only](LICENSE) · [Third-party notices](THIRD_PARTY.md) · [Report an issue](https://github.com/CruiseSL/DiveRec/issues/new)

Please include the macOS and DiveRec versions, chip, input types and steps to reproduce. Leave out private recordings and device identifiers. This is an independent project with no affiliation with OpenAI or Apple.
