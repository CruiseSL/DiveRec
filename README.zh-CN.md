<p align="center"><img src="Brand/DiveRec.svg" width="310" alt="DiveRec"></p>

<p align="center"><strong>在 Mac 上演示 AI 助手，把屏幕、你的讲解和助手的回答一起录下来。</strong></p>

<p align="center"><a href="README.md">English</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-arm64.dmg">下载 Apple 芯片版</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-Skydive.mp4">15 秒实测对比</a> · <a href="https://github.com/CruiseSL/DiveRec/releases">所有版本</a></p>

DiveRec 会把选中的显示器、鼠标指针和麦克风录成一段本地 MP4。需要录下电脑播放的声音时，勾选系统声音，还能拿到两份独立音频，方便剪辑时单独调整音量。

最初做它是为了录制 ChatGPT Skydive 的演示。DiveRec 用 **CPU 编码**，把 Mac 的硬件视频编码器留给其他应用。录普通教程也能用，无需账号。

<p align="center"><img src="docs/app-zh.png" width="560" alt="DiveRec 中文界面，可选显示器、麦克风、系统声音和界面语言"></p>

## 安装

适用于搭载 Apple 芯片、运行 **macOS 14 或更高版本** 的 Mac。安装包已包含 FFmpeg 和 x264，无需安装 Homebrew。

1. 下载 [DMG](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-arm64.dmg)。可在终端运行 `shasum -a 256 ~/Downloads/DiveRec-1.3.0-arm64.dmg`，与 [SHA256SUMS](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/SHA256SUMS) 对照。
2. 打开 DMG，把 DiveRec 拖到「应用程序」，从安装后的位置打开。
3. 这个版本使用**本地临时签名（ad hoc）**，没有 Developer ID 签名，也没有经过 Apple 公证。首次打开时 macOS 可能拦截，请先阅读 [Apple 的说明](https://support.apple.com/zh-cn/102445)，确认来源可信。也可以按下方说明自行编译。
4. 首次试录时，在「系统设置 → 隐私与安全性」中允许 DiveRec 录制屏幕和使用麦克风。如果系统要求退出并重新打开，完成后再试录。旧版和新版可能各有一条权限记录。更新后若开关已打开却仍提示没有权限，见[重新授权说明](docs/BUILD.md#中文速查)。

## 先试录，再开始演示

- **选设备**。选好显示器和麦克风，DiveRec 会记住你手动选择的设备。设备拔出后可以重新连接并点刷新，也可以换一个设备。
- **选声音**。想录到助手的回答，勾选「录制系统声音并保留独立音轨」。每次启动都默认关闭。
- **试录 10 秒**。等菜单栏开始计时，说一句完整的话。用「查看文件」打开录屏，回放检查人声和系统声音。麦克风电平只能提示有没有信号，不能判断说话是否清楚。
- **开始录制**。倒数 3 秒后开始。点菜单栏计时器即可停止，也可以重新打开窗口点「停止并保存」。文件放在 `~/Movies/DiveRec/`。右上角可以切换简体中文、English 或跟随系统。

麦克风连续约 5 秒音量过低时，菜单栏会显示「音量低」。画面或麦克风数据停止更新时，会显示「检查录制」。系统声音请通过回放确认。

## 会保存哪些文件

| 系统声音 | 文件 |
| --- | --- |
| 关闭（默认） | 一个 MP4，包含屏幕、鼠标指针和所选麦克风的声音 |
| 开启 | 一个混音 MP4、一份麦克风音频 `-mic.m4a` 和一份系统声音 `-system.m4a` |

两种模式都需要麦克风。开启系统声音后，**其他应用的播放声、通知和通话也可能被录入**。录制前请隐藏敏感内容，建议戴耳机避免扬声器声音又被麦克风收进去。DiveRec 没有上传或用户行为统计功能。

保存时，DiveRec 在本机对齐音频、混音，直接复制视频，无需重新压缩画面。请为临时视频预留一份额外的磁盘空间。混音失败时会保留带麦克风声音的原始视频，同目录里也可能有 `-playback.m4a`。用两份独立音频剪辑时，请先把 MP4 自带的声音静音，避免叠音。

## 为什么用 CPU 编码

录制 Skydive 演示时，我们遇到了「弱网」提示。在同一台 Mac 上，三次独立测试各取约 164 秒，旧版硬件编码时提示累计约 **39.4 秒**，单独使用 Skydive 时约 **5.0 秒**，旧版 CPU 编码时为 **0 秒**。

每种条件只测了一次，时间和语音输入也有差别，无法据此确定原因。CPU 编码可能增加处理器负载和耗电。上述测试都没单独采集系统声音，开启新选项后会增加负载，还没有与 Skydive 做同样的对照。

[测试方法与局限](docs/TESTS.md#中文) · [脱敏采样数据](docs/skydive-samples.csv)

![三种录制条件下 Skydive 弱网提示的出现时间](docs/comparison.png)

## 从源码构建

需要 Apple 芯片 Mac、Xcode 或命令行工具和 macOS 14 以上 SDK。首次构建会下载固定版本的依赖并校验哈希，再编译仅支持本地输入输出的 FFmpeg。也可以下载含上游源码的[完整源码包](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-1.3.0-source.tar.gz)，解压后从 `Scripts/build.sh` 开始离线构建。

```sh
git clone https://github.com/CruiseSL/DiveRec.git
cd DiveRec
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

自动测试覆盖设备顺序变化、设备断开、模拟画面、测试音、静音、提前停止、音频对齐和混音，不采集真实桌面或麦克风。系统路径里有完整的 FFmpeg 和 ffprobe 时还会做解码检查。签名、打包、公证和对比视频生成见[构建说明](docs/BUILD.md)。

视频为 H.264，30 帧/秒，libx264 使用 veryfast 和 zerolatency，目标码率 14 Mbps。宽高为奇数时补齐到偶数。音频为 48 kHz AAC。实机使用 macOS 26.5.2 和内建设备，欢迎反馈其他设备上的结果。

## 许可与反馈

[GPL-3.0-only](LICENSE) · [第三方组件](THIRD_PARTY.md) · [提交问题](https://github.com/CruiseSL/DiveRec/issues/new)

反馈请附上 macOS 与 DiveRec 版本、芯片型号、输入设备类型和复现步骤。请勿附上私人录屏或设备唯一标识。DiveRec 是独立项目，与 OpenAI 和 Apple 均无隶属关系。
