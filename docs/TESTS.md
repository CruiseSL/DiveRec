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

## What shipped

The 1.1 GUI also ran alongside Skydive for 180 seconds (287 samples) and a separate 46-second microphone check (74 samples). Neither run showed the banner. Four prompts received correct text responses across the two runs.

We installed the 1.3.0 app from its DMG on macOS 26.5.2. We checked both language settings and confirmed that playback capture was off at launch. Earlier in the build process, a 10-second microphone-only test produced a decodable MP4 with a non-silent AAC track.

In the final installed app, a 10-second test with system audio enabled produced three files. All three decoded without errors.

| Output | Measured result |
| --- | --- |
| MP4 | 3024 × 1964, libx264, 30 fps, stereo AAC. The 823 Hz test tone is present in the mix. |
| Microphone M4A | 48 kHz mono AAC, 10.02 seconds. Non-silent, low level. Speech intelligibility was not verified in this take. |
| System M4A | 48 kHz stereo AAC, 10.02 seconds. The 823 Hz test tone appears between about seconds 2 and 5, with silence on either side. |

The microphone also picked up some speaker sound. Headphones help isolate the tracks. Relaunching the app turned system audio off again. These local tests did not start Skydive. No private test files are included. The Skydive comparison above predates the optional system audio feature.

Synthetic tests covered device changes and reordering, mixing at +250 ms and −125 ms offsets, preserving the original on failure, and checking that encoded video and microphone packets survived mixing unchanged. Physical multi-display, USB and Bluetooth combinations, other OS versions and long recordings remain unverified.

## 中文

三轮测试在同一台 Apple 芯片 Mac 上先后进行。每轮从 Skydive 恢复聆听起取前 163.98 秒，约每 0.6 秒读取一次弱网提示，按首次出现到首次消失计算时长。外部测试脚本使用辅助功能，DiveRec 本身无需辅助功能权限。

旧版硬件编码出现 5 次提示，共 39.4 秒。单独用 Skydive 出现 1 次，共 5.0 秒。使用与 1.1 版一致的 CPU 编码逻辑时没有观察到提示。测试时间、提问方式和播放音量存在差异。没有测量实际网络延迟，也无法从每组一次的结果确定原因。视频用[脱敏采样](skydive-samples.csv)重放时间线，底部两张状态图截自约第 74 秒的实录。原始桌面录像和人声没有公开。

1.1 版图形应用另有 180 秒联测和 46 秒人声补录，均未见提示，四道题均正确回答。1.3.0 打包过程中先做了仅麦克风的试录，画面与声音可解码。随后从最终 DMG 安装，检查中英文界面和开关初始状态，开启系统声音试录 10 秒。混音 MP4 和两份独立 M4A 均通过完整解码检查。视频为 3024 × 1964、libx264、30 帧/秒。两份音频均为 48 kHz AAC，时长约 10.02 秒。系统音轨和混音视频里均能检测到 823 Hz 测试音。麦克风有信号，电平较低，也拾取到部分扬声器声音，本次未验证人声清晰度。重启应用后系统声音恢复关闭。

这两次本地试录没有启动 Skydive，文件未公开。此前的弱网比较未开启系统声音。自动测试覆盖模拟设备变动、系统声音提前 125 毫秒和滞后 250 毫秒两种情况、混音失败保留原文件，以及混音前后视频与麦克风编码数据的一致性。真实外接设备组合、其他系统版本和长时间录制有待验证。
