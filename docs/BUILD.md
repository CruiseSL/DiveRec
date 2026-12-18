# Building DiveRec / 构建与发布

[English README](../README.md) · [中文说明](../README.zh-CN.md) · [Third-party notices](../THIRD_PARTY.md)

## Build the app

Use an Apple silicon Mac with Xcode or the Command Line Tools, the macOS SDK and the standard macOS utilities. The 1.5.0 release was compiled with Swift 6.3.3 and the macOS 26.5 SDK. It targets arm64 and macOS 14.0 or later. Run these commands from the project directory.

```sh
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

- `Scripts/build.sh` creates the icon, compiles the Swift app, copies the private helper and licenses into the bundle, and signs the helper and app locally. It runs `Scripts/encoder.sh` if `build/ffmpeg` is absent or lacks the `rawvideo` demuxer used for camera frames. Run the encoder script explicitly after changing the encoder configuration or its inputs.
- `Scripts/encoder.sh` checks SHA-256 for three upstream archives in `.work/sources/`. Missing archives are downloaded over HTTPS. It compiles pkgconf, x264 and FFmpeg in a temporary directory. Only the encoder and license texts are copied to `build/`. Set `JOBS=4` for a smaller parallel build.
- The published [1.5.0 source bundle](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-source.tar.gz) includes the three archives and a `REVISION` file. Extract with `tar -xzf DiveRec-1.5.0-source.tar.gz`, then `cd DiveRec-1.5.0` and use the commands above to build that release. Keep the hidden `.work/sources/` directory to build offline. The automatic GitHub zip omits these upstream archives.
- `Scripts/check.sh` checks signatures and dynamic libraries, device selection, the level meter, synthetic recording, early stop, silence, audio alignment and failure handling. Camera tests exercise padded NV12 rows, 720p and 1080p CPU encoding with mid-take mirror changes, simulated clock jitter, a short last frame, a disconnected camera, thermal warnings and the three- and four-file layouts. If full versions of `ffmpeg` and `ffprobe` are on PATH, it also decodes the test files and compares encoded packet hashes before and after mixing. It never requests screen, camera or microphone access.

## Test the installed copy

1. Run `Scripts/package.sh`, open the disk image and drag the application into Applications. Use the copy you just installed. Quit any earlier version first.
2. Choose a display and microphone. Make a ten-second recording with no private content visible. Allow microphone and screen recording access when prompted. Replay the test in a media player.
3. Check the optional system audio box and use headphones. Play a short, recognizable sound while speaking. Confirm there is one audible MP4 and that the two M4A files have the expected sources. Restart the app and check that the box is off.
4. Enable the camera and choose a quality supported by the device. Click **Preview**, allow camera access, check framing and close the preview. Confirm that preview creates no files and releases the camera. Record a test with only the camera option enabled, then with both options enabled. Import the two silent videos and the separate microphone file together. System audio adds a fourth file. For 1.5.0, check the direction of printed text with **Mirror video** off and on in Preview. During a test take, toggle it in the reopened window and check the saved camera file, keeping a separate reference on the screen.
5. For long takes, check motion and an audio cue near both ends, watch macOS thermal pressure and stop from the menu bar or the reopened window. Reopen the app after saving to confirm both options start off. Test external hardware separately.
6. If a locally signed rebuild has a stale permission entry, quit DiveRec, remove only that copy in the relevant Privacy & Security pane and add the installed copy again. Check Screen & System Audio Recording, Microphone and Camera as applicable. If the app is in your personal Applications folder, press ⇧⌘G in the file chooser and enter `~/Applications/DiveRec.app`. Do not disable macOS security protections.

## Package and verify

```sh
Scripts/package.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
hdiutil verify "build/DiveRec-$version-arm64.dmg"
codesign --verify --strict --deep build/DiveRec.app
```

The default signature is ad hoc. The 1.5.0 release uses this signature and has no Apple notarization. For a separate Developer ID release, provide an existing signing identity and a notarytool Keychain profile. Keep the same identity set during build and packaging. Setting the profile submits the DMG to Apple. Use the same Developer ID for subsequent signed updates.

```sh
export SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
export NOTARY_PROFILE="your-keychain-profile"
Scripts/build.sh
Scripts/check.sh
Scripts/package.sh
```

## Prepare release files from a clean Git checkout

Run `Scripts/comparison.sh` with a full host FFmpeg that includes libx264. This optional documentation step regenerates the comparison PNG and silent video from the public CSV and cropped status labels. Review and commit any intended changes to the poster before creating the source bundle. Keep recordings out of the repository.

```sh
Scripts/source.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
cd build
shasum -a 256 "DiveRec-$version-arm64.dmg" "DiveRec-$version-source.tar.gz" > "DiveRec-$version-SHA256SUMS"
shasum -a 256 -c "DiveRec-$version-SHA256SUMS"
```

`Scripts/source.sh` bundles Git HEAD with the checked upstream archives. Upload the versioned checksum file as `SHA256SUMS` alongside the matching disk image and complete source bundle. Verify the release tag resolves to the revision recorded in the archive. See [the test notes](TESTS.md) for what was actually verified on hardware.

## 中文速查

1. 在 Apple 芯片 Mac 上安装 Xcode 或命令行工具。离线构建请解压完整源码包，保留隐藏目录 `.work/sources/`。进入项目目录运行 `Scripts/build.sh`，再运行 `Scripts/check.sh`。更改编码器编译参数后，先单独运行 `Scripts/encoder.sh` 再构建应用。
2. 测试脚本使用模拟设备和合成音视频，覆盖两档摄像头画质、时间戳对齐、试录收尾、模拟断开、热状态提示和不同文件组合，不采集桌面、摄像头或麦克风。若系统路径里有完整的 FFmpeg 和 ffprobe，还会解码测试文件并检查视频与麦克风的编码数据是否保持不变。
3. 运行 `Scripts/package.sh` 生成磁盘映像。把应用拖进「应用程序」，分别试录默认模式和系统声音模式。核对混音和两份独立音频。再开启摄像头，点「预览」确认构图，关闭后分别检查三份和四份素材。两份视频均无声，需要导入独立音频。1.5.0 可用印刷文字核对镜像方向，并在试录中切换开关，确认只改变后续摄像头画面。长测请核对首尾同步、热状态、停止保存和重启后的两个开关。临时签名变化后，如果屏幕、麦克风或摄像头授权失效，在对应的系统设置里仅移除该副本的旧授权，再允许安装后的应用。若要定位个人应用目录的版本，可在文件选择框按 ⇧⌘G 输入 `~/Applications/DiveRec.app`。
4. 默认使用临时签名。可选的 Developer ID 签名和公证需要自己的签名身份、钥匙串配置，设置公证配置会向 Apple 提交 DMG。1.5.0 发布版没有使用此流程。
5. 在干净的 Git 仓库运行 `Scripts/source.sh` 生成完整源码包，连同对应 DMG 和校验文件一并发布。发布时将校验文件命名为 `SHA256SUMS`。生成文档对比视频可运行 `Scripts/comparison.sh`。它使用公开采样和裁剪后的状态标签，不需要原始桌面录像。
