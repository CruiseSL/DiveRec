# Building DiveRec / 构建与发布

[English README](../README.md) · [中文说明](../README.zh-CN.md) · [Third-party notices](../THIRD_PARTY.md)

## Build the app

Use an Apple silicon Mac with Xcode or the Command Line Tools, the macOS SDK and the standard macOS utilities. The 1.3.0 release was built with Swift 6.3.3 and the macOS 26.5 SDK. It targets arm64 and macOS 14.0 or later. Run these commands from the project directory.

```sh
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

- `Scripts/build.sh` creates the icon, compiles the Swift app, copies the private helper and licenses into the bundle, and signs the helper and app locally. It runs `Scripts/encoder.sh` if `build/ffmpeg` is absent. Run the encoder script explicitly after changing the encoder configuration or its inputs.
- `Scripts/encoder.sh` checks SHA-256 for three upstream archives in `.work/sources/`. Missing archives are downloaded over HTTPS. It compiles pkgconf, x264 and FFmpeg in a temporary directory. Only the encoder and license texts are copied to `build/`. Set `JOBS=4` for a smaller parallel build.
- The [complete source bundle](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-source.tar.gz) includes the three archives and a `REVISION` file. Extract with `tar -xzf DiveRec-1.3.0-source.tar.gz`, then `cd DiveRec-1.3.0` and use the commands above. Keep the hidden `.work/sources/` directory to build offline. The automatic GitHub zip omits these upstream archives.
- `Scripts/check.sh` checks signatures and dynamic libraries, device selection, the level meter, synthetic recording, early stop, silence, audio alignment and failure handling. If full versions of `ffmpeg` and `ffprobe` are on PATH, it also decodes the test files and compares encoded packet hashes before and after mixing. It never requests screen or microphone access.

## Test the installed copy

1. Run `Scripts/package.sh`, open the disk image and drag the application into Applications. Use the copy you just installed. Quit any earlier version first.
2. Choose a display and microphone. Make a ten-second recording with no private content visible. Allow microphone and screen recording access when prompted. Replay the test in a media player.
3. Check the optional system audio box and use headphones. Play a short, recognizable sound while speaking. Confirm there is one audible MP4 and that the two M4A files have the expected sources. Restart the app and check that the box is off.
4. If a locally signed rebuild has a stale permission entry, quit DiveRec, remove only that copy in the relevant Privacy & Security pane and add the installed copy again. Do not disable macOS security protections.

## Package and verify

```sh
Scripts/package.sh
hdiutil verify build/DiveRec-1.3.0-arm64.dmg
codesign --verify --strict --deep build/DiveRec.app
```

The default signature is ad hoc. The published 1.3.0 app was built this way. It has no Apple notarization. For a separate Developer ID release, provide an existing signing identity and a notarytool Keychain profile. Keep the same identity set during build and packaging. Setting the profile submits the DMG to Apple. This optional route was not used for 1.3.0.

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
cd build
shasum -a 256 DiveRec-1.3.0-arm64.dmg DiveRec-1.3.0-source.tar.gz DiveRec-Skydive.mp4 > SHA256SUMS
shasum -a 256 -c SHA256SUMS
```

`Scripts/source.sh` bundles Git HEAD with the checked upstream archives. Publish the named complete source bundle beside the matching disk image. Verify the release tag resolves to the revision recorded in the archive. See [the test notes](TESTS.md) for what was actually verified on hardware.

## 中文速查

1. 在 Apple 芯片 Mac 上安装 Xcode 或命令行工具。离线构建请解压完整源码包，保留隐藏目录 `.work/sources/`。进入项目目录运行 `Scripts/build.sh`，再运行 `Scripts/check.sh`。更改编码器编译参数后，先单独运行 `Scripts/encoder.sh` 再构建应用。
2. 测试脚本使用模拟设备和合成音视频，不采集真实桌面或麦克风。若系统路径里有完整的 FFmpeg 和 ffprobe，还会解码测试文件并检查视频与麦克风的编码数据是否保持不变。
3. 运行 `Scripts/package.sh` 生成磁盘映像。把应用拖进「应用程序」，分别试录默认模式和系统声音模式。核对混音和两份独立文件，再重启确认系统声音恢复关闭。临时签名变化后，如果授权失效，可在系统设置中仅移除该副本的旧授权，重新添加安装后的应用。
4. 默认使用临时签名。可选的 Developer ID 签名和公证需要自己的签名身份、钥匙串配置，设置公证配置会向 Apple 提交 DMG。本次发行没有使用此流程。
5. 在干净的 Git 仓库运行 `Scripts/source.sh` 生成完整源码包，连同对应 DMG 和校验文件一并发布。生成文档对比视频可运行 `Scripts/comparison.sh`。它使用公开采样和裁剪后的状态标签，不需要原始桌面录像。
