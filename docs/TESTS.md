# What we measured / 测试说明

[English README](../README.md) · [中文说明](../README.zh-CN.md)

## Skydive comparison

While recording a voice-controlled demo, we saw Skydive display **Slow connection**. We ran three short sessions on one Apple silicon Mac running macOS 26.5.2 with a single 3024 × 1964 display. We measured *time with the banner visible*. We did not collect latency, bandwidth, packet loss, encoder load or server metrics.

| Setup | Banner appearances | Banner time | Longest interval |
| --- | ---: | ---: | ---: |
| Earlier recorder using VideoToolbox | 5 | 39.4 s | 19.1 s |
| Skydive without local recording | 1 | 5.0 s | 5.0 s |
| CPU recorder using libx264 | 0 | 0 s | 0 s |

![Three recording conditions and the intervals with a slow connection banner](comparison.png)

The first 163.98 seconds of each session start when listening resumed after a usage prompt. An external test harness sampled accessibility labels about every 0.6 seconds. The recorder itself does not require Accessibility permission. Count an interval from the first positive sample to the next negative sample. Short banners can be missed. The CSV retains only the condition, relative time and banner flag.

The runs took place at different times. The hardware run included two spoken questions and three synthetic ones. The other two used synthetic speech, and playback levels differed. The CPU run used the original command-line test harness with the same recording code as the 1.1 app. The diagram's two status labels are cropped stills from the recordings around second 74. The [15-second video](https://github.com/CruiseSL/DiveRec/releases/download/v1.3.0/DiveRec-Skydive.mp4) replays the [measured samples](skydive-samples.csv) on a compressed timeline. No private desktop footage or voice track is distributed.

One trial per condition cannot establish causality. A banner can appear while the assistant still responds. The CPU setting can increase load and battery use.

## Earlier releases

The 1.1 GUI also ran alongside Skydive for 180 seconds (287 samples) and a separate 46-second microphone check (74 samples). Neither run showed the banner. Four prompts received correct text responses across the two runs.

We installed the 1.3.0 app from its DMG on macOS 26.5.2. We checked both language settings and confirmed that playback capture was off at launch. Earlier in the build process, a 10-second microphone-only test produced a decodable MP4 with a non-silent AAC track.

In the final installed app, a 10-second test with system audio enabled produced three files. All three decoded without errors.

| Output | Measured result |
| --- | --- |
| MP4 | 3024 × 1964, libx264, 30 fps, stereo AAC. The 823 Hz test tone is present in the mix. |
| Microphone M4A | 48 kHz mono AAC, 10.02 seconds. Non-silent, low level. Speech intelligibility was not verified in this take. |
| System M4A | 48 kHz stereo AAC, 10.02 seconds. The 823 Hz test tone appears between about seconds 2 and 5, with silence on either side. |

The microphone also picked up some speaker sound. Headphones help isolate the tracks. Relaunching the app turned system audio off again. These local tests did not start Skydive. No private test files are included. The Skydive comparison above predates the optional system audio feature.

Synthetic tests covered device changes and reordering, mixing at +250 ms and −125 ms offsets, preserving the original on failure, and checking that encoded video and microphone packets survived mixing unchanged. Those tests covered short recordings with the built-in devices.

## DiveRec 1.4.0 camera tests

On one M3 Pro Mac with macOS 26.5.2, we installed the ad hoc signed app from its disk image. We checked English and Simplified Chinese, switched the camera quality between 720p and 1080p, and confirmed that camera and system audio both start off.

The first 10-second four-track test used the built-in display, microphone and camera. All four files decoded. The 3024 × 1964 screen video had 299 frames, the 1920 × 1080 camera video had 300, and both used libx264 at 30 fps. The 48 kHz AAC files contained the 823 Hz calibration tone. The microphone picked up the speaker about 33 ms after the playback track using the half-amplitude method below. This does not verify intelligibility or lip sync.

That build reported an incomplete camera file. The camera had continued to drain its buffered frames while the timed screen and microphone recording finished. A regression test reproduced the warning with a 59-frame screen and a 60-frame camera target. The fix ignores new camera samples after a timed take's deadline, allowing it to trim the buffered tail to the actual screen frame count. The regression test now produces 59 camera frames. Other synthetic tests check 54,000 timeline positions with jitter and gaps, partial camera output on interruption, both camera resolutions and all four thermal states.

### 30-minute local recording

We installed the fixed build from its DMG and ran one continuous take with the built-in devices, both optional switches on and no Skydive session. The test controller used the normal Start recording and Stop and save buttons. Final files totaled 2.50 GB (decimal). All four started at timestamp zero and decoded in full without errors.

| File | Format | Duration |
| --- | --- | ---: |
| `screen.mp4` | 3024 × 1964, 30 fps H.264, 54,019 frames | 1,800.633 s |
| `camera.mp4` | 1920 × 1080, 30 fps H.264, 54,019 frames | 1,800.633 s |
| `mic.m4a` | 48 kHz mono AAC | 1,800.668 s |
| `system.m4a` | 48 kHz stereo AAC | 1,800.633 s |

- Both silent videos had uniform presentation timestamps, 1/30 s apart. The longest and shortest tracks differ by about 35 ms. A 1 Hz check of 48 × 32 grayscale samples found no uniform frames in either stream and no consecutive identical camera samples. Identical screen samples lasted up to seven seconds. This check cannot distinguish a static desktop from repeated frames or rule out short capture gaps.
- We played a 650 ms, 823 Hz speaker cue near 5 s and 1,790 s. Relative to system audio, the microphone detected the cues about 32 ms and 31 ms later. We measured the half-amplitude onset of the tone in 20 ms windows with a 1 ms step. The difference includes speaker and microphone latency. The two samples showed no appreciable change in relative audio timing. We did not evaluate speech quality or lip sync.
- All 898 macOS thermal-state samples, taken about every two seconds, were nominal. At ten-second intervals after startup, summed `ps` CPU usage for DiveRec and its two encoders averaged 162.9% (100% represents one logical core, 179 samples). Both encoders remained present. Relaunching reset both recording options to off.
- This was one workload on one M3 Pro. No case temperature, power or network performance was measured. Results may change with motion, other applications, external devices or a different Mac. We did not repeat the physical timed test after the fix or test the four-track mode alongside Skydive. Test recordings remain private.

## 1.5.0 mirror checks

At both 720p and 1080p, synthetic images have different left and right colors and a brighter bottom half. The test uses padded NV12 rows and runs one 18-frame H.264 recording per quality. It switches mirroring on after six frames and off after twelve. Each decoded frame must match the expected orientation, chroma order and 30 fps timestamp. The tests use no live camera, screen or microphone input.

## 中文

三轮测试在同一台 Apple 芯片 Mac 上先后进行。每轮从 Skydive 恢复聆听起取前 163.98 秒，约每 0.6 秒读取一次弱网提示，按首次出现到首次消失计算时长。外部测试脚本使用辅助功能，DiveRec 本身无需辅助功能权限。

旧版硬件编码出现 5 次提示，共 39.4 秒。单独用 Skydive 出现 1 次，共 5.0 秒。使用与 1.1 版一致的 CPU 编码逻辑时没有观察到提示。测试时间、提问方式和播放音量存在差异。没有测量实际网络延迟，也无法从每组一次的结果确定原因。视频用[脱敏采样](skydive-samples.csv)重放时间线，底部两张状态图截自约第 74 秒的实录。原始桌面录像和人声没有公开。

1.1 版图形应用另有 180 秒联测和 46 秒人声补录，均未见提示，四道题均正确回答。1.3.0 打包过程中先做了仅麦克风的试录，画面与声音可解码。随后从最终 DMG 安装，检查中英文界面和开关初始状态，开启系统声音试录 10 秒。混音 MP4 和两份独立 M4A 均通过完整解码检查。视频为 3024 × 1964、libx264、30 帧/秒。两份音频均为 48 kHz AAC，时长约 10.02 秒。系统音轨和混音视频里均能检测到 823 Hz 测试音。麦克风有信号，电平较低，也拾取到部分扬声器声音，本次未验证人声清晰度。重启应用后系统声音恢复关闭。

这两次本地试录没有启动 Skydive，文件未公开。此前的弱网比较未开启系统声音。自动测试覆盖模拟设备变动、系统声音提前 125 毫秒和滞后 250 毫秒两种情况、混音失败保留原文件，以及混音前后视频与麦克风编码数据的一致性。这些均为内建设备的短测。

### 1.4.0 摄像头测试

在一台运行 macOS 26.5.2 的 M3 Pro Mac 上，从磁盘映像安装临时签名版。检查中英文界面、720p 与 1080p 切换，以及重启后摄像头和系统声音均默认关闭。

第一次四轨试录使用内建显示器、麦克风和摄像头。四份文件均通过完整解码。屏幕为 3024 × 1964、299 帧，摄像头为 1920 × 1080、300 帧，均为 libx264、30 帧/秒。两路 48 kHz AAC 都能测到 823 Hz 校准音。按下文半幅检测方法，麦克风从扬声器收到的短音比系统音轨晚约 33 毫秒。这个结果不能证明讲话清晰或口型完全同步。

这次试录提示摄像头视频可能不完整。原因是定时录制到点后，等待屏幕和麦克风结束时，后续摄像头画面仍会把缓冲区尾帧提前写出。用屏幕 59 帧、摄像头目标 60 帧的回归测试复现。修复后忽略截止时间后的新画面，按屏幕实际帧数写出剩余缓冲画面，测试得到 59 帧。其他模拟测试覆盖 54,000 个时间点的抖动与缺帧、摄像头中断后保留片段、两档画质和四档热状态。

### 30 分钟本机四轨录制

从修复版 DMG 安装后，使用内建设备，勾选摄像头和系统声音，通过「开始录制」和「停止并保存」连续录制一次，全程未启动 Skydive。最终文件共 2.50 GB。四份素材的起始时间戳均为零，均通过完整解码。

- 屏幕为 3024 × 1964，摄像头为 1920 × 1080。两路均为无声 H.264 视频，各 54,019 帧，时长均为 1,800.633 秒。视频时间戳间隔均为 1/30 秒。每秒抽取一帧并缩小到 48 × 32 灰度图，两路都没有检测到纯色画面。摄像头相邻样本没有完全相同的，屏幕相同样本最长持续 7 秒。抽样无法区分静止桌面与重复帧，也无法排除短暂缺帧。
- 麦克风为单声道，时长 1,800.668 秒。系统声音为双声道，时长 1,800.633 秒。两路均为 48 kHz AAC。四份素材的最大时长差约为 35 毫秒。
- 在约第 5 秒和第 1,790 秒播放 650 毫秒的 823 Hz 短音。用 20 毫秒窗口、1 毫秒步长检测振幅达到一半的时刻。麦克风收到短音分别比系统声音晚约 32 和 31 毫秒，包含扬声器和麦克风本身的延迟。两个时间点未发现明显的相对漂移。没有评价说话清晰度或口型同步。
- 约每两秒读取一次 macOS 热状态，898 次均为正常。启动后每 10 秒用 `ps` 采样一次，两个编码进程始终存在。DiveRec 与两个编码进程的合计 CPU 占用在 179 次采样中平均为 162.9%，其中 100% 代表一个逻辑核心。重新启动后，摄像头和系统声音均恢复关闭。
- 结果只适用于这台 M3 Pro 的这一次负载，未测量机身温度、功耗或网络表现。画面变化、其他应用、外接设备和不同机型都可能影响结果。修复后未另做 10 秒实机试录，未与 Skydive 同时测试四轨模式，试录素材不公开。

### 1.5.0 左右镜像检查

合成画面左右颜色不同，下半部分更亮，NV12 每行带有填充。720p 和 1080p 各编码一段 18 帧的 H.264 视频。前 6 帧关闭镜像，中间 6 帧开启，最后 6 帧关闭。逐帧解码检查方向、色度顺序和 30 帧/秒的时间戳。测试不采集摄像头、屏幕或麦克风。
