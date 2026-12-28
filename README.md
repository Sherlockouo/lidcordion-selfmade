# Lidcordion Self-Made

这是一个从空目录重写的 macOS 原生小型乐器游戏。它复刻视频里的核心体验：左侧键盘按音符，右侧黄色面板显示演奏状态，中间红色风箱由 MacBook 屏幕铰链的开合速度驱动。按住多个键会同时发声，合上或打开屏幕会改变气流和音量。

代码没有复制视频作者的工程。视频只提供了交互目标和视觉参考，传感器接口依据公开的 IOKit HID 资料重新实现。

## 运行

需要 macOS 14 或更新版本，以及 Xcode Command Line Tools。

```bash
cd /Users/dingfeng/repos/relax-game/lidcordion-selfmade
./run.sh
```

程序会构建 release 版本并打开原生 SwiftUI 窗口。把 MacBook 横向放置，用一只手缓慢开合屏幕，另一只手按键。窗口失去焦点时会释放所有音符，启动后会自动置前并接收键盘焦点。

## 按键

- `F G H J K L ; '` 演奏 C4 到 C5
- `T Y I O P` 演奏升音
- `C N V M B ,` 触发六组三音和弦。也可以直接点击左侧圆形按钮或右侧琴键
- `1` 到 `6` 是前六首曲目的数字键快捷方式，依次播放生日快乐、Twinkle、欢乐颂、玛丽有只小羊羔、铃儿响叮当、D 大调卡农。播放不会阻塞手动演奏，`Space` 可停止
- 在菜单栏的 `自动播放 → 曲目` 中点击曲名，即可播放 20 首内置曲目中的任意一首。曲目按各自节拍播放，包含休止、重复音和完整收尾
- 顶部提示会显示当前物理键、音名、曲名进度和后续最多 3 个物理键，自动播放时随节奏前移。手动按键会短暂显示大号键帽和音名
- `Space` 释放所有音符
- `Return` 重新扫描传感器
- `↑` 和 `↓` 按住可进入短暂 DEMO 模式模拟开合角度，录制时即使不推动机盖也能看到连续风箱动画。松开后自动回到真实 HID 传感器路径
- `Esc` 关闭窗口

键盘状态使用物理 key code 的 `Set<UInt16>` 记录。重复 keyDown 会被忽略，keyup、窗口失焦和应用失活都会清空状态，因此多个按键可以稳定地同时按下和释放。

## 传感器链路

MacBook 的铰链角度传感器通过 IOKit HID 暴露。实现匹配 Apple vendor `0x05AC`、sensor usage page `0x20`、lid-angle usage `0x8A`，读取 feature report 1 的第 1、2 字节并合成为角度。角度差分经过平滑后作为风箱速度，速度绝对值映射到音量和红色风箱宽度。

先单独检查硬件：

```bash
./tools/probe.sh
```

本机验证输出示例：

```text
SENSOR_OK vendor=0x05AC usagePage=0x20 usage=0x8A angle=115°
```

部分旧款或特定 M1/M2 机型没有这个 HID 设备。没有传感器时程序仍可启动，屏幕会显示 `SIMULATION`，使用方向键可以演示风箱和按键逻辑。

## 验证

```bash
./tools/smoke.sh
```

该检查会重新构建 release，并确认并发按键集合、重复键过滤、keyup 监听、和弦映射以及 HID 读取代码都存在。实际传感器读取需要在有铰链传感器的 MacBook 上运行 `probe.sh`。

## 文件

- `Sources/LidcordionSelfMade/main.swift` 包含 SwiftUI 画面、HID 读取、键盘状态和简易多音合成
- `tools/probe.swift` 是独立的 HID 读取探针
- `run.sh` 启动 release 应用
- `tools/smoke.sh` 执行构建和关键路径静态检查

## 参考资料

- [Apple Platform Security · lid sensors](https://help.apple.com/pdf/security/en_CA/apple-platform-security-guide-v.pdf)
- [Sam Henri Gold · LidAngleSensor](https://github.com/samhenrigold/LidAngleSensor)
- [jbranchaud · read the lid angle sensor](https://github.com/jbranchaud/til/blob/master/mac/read-the-lid-angle-sensor-for-a-macbook.md)
