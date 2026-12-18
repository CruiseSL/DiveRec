<p align="center"><img src="Brand/DiveRec.svg" width="310" alt="DiveRec"></p>

<p align="center"><strong>我们做 DiveRec，是为了解决录屏时 Skydive 频繁提示「弱网」的问题。</strong></p>

<p align="center"><a href="README.md">English</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-arm64.dmg">下载 1.5.0 · Apple 芯片版</a> · <a href="https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-Skydive.mp4">早期 Skydive 对比</a> · <a href="https://github.com/CruiseSL/DiveRec/releases">所有版本</a></p>

最初，我们想在 Mac 上录一段 ChatGPT Skydive 的演示，却发现只要先用 OpenScreen 开始录屏，Skydive 就会反复提示「弱网」，有时甚至连不上。停掉录屏，连接就恢复正常了。

于是我们写了 DiveRec，用 **CPU 编码** 来录屏，把 Mac 的硬件视频编码器留给其他应用。在[早期对照测试](docs/TESTS.md#中文)中，用 CPU 编码录了约 164 秒，期间没有出现「弱网」提示。我们还不能确定触发提示的具体原因。

DiveRec 默认把屏幕、鼠标指针和麦克风声音录成一个本地 MP4。需要后期剪辑时，还可以把摄像头画面和系统声音单独保存。录普通教程也能用，无需账号。

**1.5.0 新增摄像头左右镜像。** 预览和录制时都能切换，只翻转摄像头画面。对着镜头展示文字时，建议关闭镜像。[查看镜像测试](docs/TESTS.md#150-左右镜像检查)。

<p align="center"><img src="docs/app-zh.png" width="560" alt="DiveRec 中文界面，已勾选系统声音和独立摄像头，画质为 1080p"><br><sub>1.4.0 摄像头和声音设置 · <a href="docs/TESTS.md#30-分钟本机四轨录制">30 分钟四轨实测</a></sub></p>

## 安装

适用于搭载 Apple 芯片、运行 **macOS 14 或更高版本** 的 Mac。安装包已包含 FFmpeg 和 x264，无需安装 Homebrew。

1. 下载 [DMG](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-arm64.dmg)。可在终端运行 `shasum -a 256 ~/Downloads/DiveRec-1.5.0-arm64.dmg`，与 [SHA256SUMS](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/SHA256SUMS) 对照。
2. 打开 DMG，把 DiveRec 拖到「应用程序」，从安装后的位置打开。
3. 这个版本使用**本地临时签名（ad hoc）**，没有 Developer ID 签名，也没有经过 Apple 公证。首次打开时 macOS 可能拦截，请先阅读 [Apple 的说明](https://support.apple.com/zh-cn/102445)，确认来源可信。也可以按下方说明自行编译。
4. 首次试录时，在「系统设置 → 隐私与安全性」中允许 DiveRec 录制屏幕和使用麦克风。如果系统要求退出并重新打开，完成后再试录。旧版和新版可能各有一条权限记录。更新后若开关已打开却仍提示没有权限，见[重新授权说明](docs/BUILD.md#中文速查)。

## 先试录，再开始演示

- **选设备**。选好显示器和麦克风，DiveRec 会记住你手动选择的设备。设备拔出后可以重新连接并点刷新，也可以换一个设备。
- **选声音**。想录到助手的回答，勾选「录制系统声音并保留独立音轨」。每次启动都默认关闭。
- **选摄像头**。勾选「独立录制摄像头画面」，选摄像头和画质。首次预览或录制时需要允许摄像头权限。点「预览」检查构图，点「完成」关闭。预览时只打开摄像头，不保存画面。摄像头录制每次启动默认关闭。
- **左右镜像**。在摄像头菜单旁或「预览」窗口勾选「左右镜像」，保存的画面与预览方向一致。录制中点程序坞里的 DiveRec 图标重新打开窗口，也能随时切换。只有切换后的 `camera.mp4` 画面会左右翻转，屏幕和声音不受影响。首次默认关闭，之后记住上次选择。拍摄文字时建议关闭。
- **试录 10 秒**。等菜单栏开始计时，说一句完整的话。用「查看文件」打开录屏，回放检查人声和系统声音。麦克风电平只能提示有没有信号，不能判断说话是否清楚。
- **开始录制**。倒数 3 秒后开始。点菜单栏计时器即可停止，也可以重新打开窗口点「停止并保存」。文件放在 `~/Movies/DiveRec/`。右上角可以切换简体中文、English 或跟随系统。

麦克风连续约 5 秒音量过低时，菜单栏会显示「音量低」。画面或麦克风数据停止更新时，会显示「检查录制」。系统声音请通过回放确认。

## 会保存哪些文件

| 独立摄像头 | 系统声音 | 保存的素材 |
| --- | --- | --- |
| 关 | 关 | 一个 MP4，包含屏幕、鼠标指针和麦克风声音 |
| 关 | 开 | 一个混音 MP4，另存 `-mic.m4a` 和 `-system.m4a` |
| 开 | 关 | 同一文件夹里的 `screen.mp4`、`camera.mp4` 和 `mic.m4a` |
| 开 | 开 | 同一文件夹里的 `screen.mp4`、`camera.mp4`、`mic.m4a` 和 `system.m4a` |

**剪辑摄像头素材**　两个 MP4 都是无声视频，打开单个视频听不到人声是正常的。把同一文件夹的素材一起导入剪辑软件，起点放在时间线同一位置。摄像头按录屏时间戳对齐，短暂缺帧会重复上一帧。驱动时间戳不可用时会提示检查同步。摄像头中途断开时，应用会尽量保留已拍片段并继续录屏、录音。检查菜单栏和保存提示。

**只录屏幕和两路声音**　保存时会在本机对齐、混音，复制视频而无需再次压缩。请为临时视频留出额外空间。用单独音频剪辑时请把混音 MP4 静音。若混音失败，保留原始带麦克风的 MP4。系统声音处理失败时，请检查目录中的 `-playback.m4a` 或 `playback.m4a` 原始文件。

所有录制模式都需要麦克风。开启系统声音后，**其他应用的播放声、通知和通话也可能被录入**。请隐藏敏感内容，建议戴耳机避免回声。DiveRec 没有上传或用户行为统计功能。

## 如何控制发热

摄像头也用 CPU 编码，开启后会增加负载。首次默认 **1080p 高清**，长时间录制可先试 **720p 轻量**。两档都是 30 帧/秒，切换画质只影响摄像头，应用会记住所选档位。设备必须支持对应分辨率和帧率。

窗口和菜单栏会按 macOS 报告的热状态提示升温、偏高或过高。这里没有测量具体温度。录制中不会自动改变画质。看到过热提示时请停止并保存，让电脑降温。

## 为什么用 CPU 编码

我们在同一台 Mac 上分别测试了三种情况，每次观察约 164 秒。用我们早期的硬件编码版录屏时，Skydive 的「弱网」提示累计出现约 **39.4 秒**，单独使用 Skydive 时约 **5.0 秒**，用 CPU 编码版录屏时为 **0 秒**。

每种条件只测了一次，时间和语音输入也有差别，无法据此确定原因。CPU 编码可能增加处理器负载和耗电。这些测试没有开启摄像头和独立系统声音。四轨录制与 Skydive 同时运行的表现尚未验证。

[测试方法与局限](docs/TESTS.md#中文) · [脱敏采样数据](docs/skydive-samples.csv)

![三种录制条件下 Skydive 弱网提示的出现时间](docs/comparison.png)

## 从源码构建

需要 Apple 芯片 Mac、Xcode 或命令行工具和 macOS 14 以上 SDK。首次构建会下载固定版本的依赖并校验哈希，再编译仅支持本地输入输出的 FFmpeg。离线构建请下载 [1.5.0 完整源码包](https://github.com/CruiseSL/DiveRec/releases/download/v1.5.0/DiveRec-1.5.0-source.tar.gz)，解压后保留隐藏目录 `.work/sources/`。在源码根目录运行以下命令。

```sh
Scripts/build.sh
Scripts/check.sh
open build/DiveRec.app
```

自动测试覆盖设备变化、两档画质下的镜像切换、时间戳对齐、断开后的文件保留、热状态提示、测试音、静音、提前停止和混音，不采集桌面、摄像头或麦克风。系统路径里有完整的 FFmpeg 和 ffprobe 时还会做解码检查。签名、打包、公证和对比视频生成见[构建说明](docs/BUILD.md)。

视频为 H.264，30 帧/秒，libx264 使用 veryfast 和 zerolatency，屏幕目标码率 14 Mbps，摄像头 720p 和 1080p 分别为 3 和 6 Mbps。宽高为奇数时补齐到偶数。音频为 48 kHz AAC。1.4.0 实机测试使用 macOS 26.5.2 和内建设备。1.5.0 的镜像测试使用合成画面，欢迎反馈不同摄像头上的表现。

## 许可与反馈

[GPL-3.0-only](LICENSE) · [第三方组件](THIRD_PARTY.md) · [提交问题](https://github.com/CruiseSL/DiveRec/issues/new)

反馈请附上 macOS 与 DiveRec 版本、芯片型号、输入设备类型和复现步骤。请勿附上私人录屏或设备唯一标识。DiveRec 是独立项目，与 OpenAI 和 Apple 均无隶属关系。
