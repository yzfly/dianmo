<div align="center">

<img src="docs/assets/logo.png" width="96" height="96" alt="点墨图标">

# 点墨 Dianmo

*A touch-first Chinese keyboard for Linux, Windows, Android, iPhone and iPad.*

**指尖一点，落字成墨**

触屏优先的中文输入法。Linux、Android 和 iOS / iPadOS 提供开发版，Windows 版已发布。

[![Release](https://img.shields.io/github/v/release/yzfly/dianmo?label=Release)](https://github.com/yzfly/dianmo/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)
[![Linux](https://img.shields.io/badge/Linux-DEB%20%7C%20RPM%20%7C%20AppImage-146b68.svg)](#linux-开发版)
[![Platform: Windows 10/11](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6.svg)](#安装)
[![Rust](https://img.shields.io/badge/Rust-2024%20edition-orange.svg?logo=rust)](https://www.rust-lang.org)

[Linux 安装](#linux-开发版) · [各平台进展](#跨平台开发版) · [Windows 安装](#安装) · [功能](#功能) · [使用技巧](#使用技巧) · [常见问题](#常见问题) · [从源码构建](#从源码构建)

<img src="docs/assets/kb-02-pinyin-composing.png" alt="点墨宽屏键盘：全拼输入「ni hao」" width="100%">

<sub>Surface 横屏下的宽屏布局：常驻数字行、电脑按键、右侧编辑区，候选词就在键盘上。</sub>

</div>

## 跨平台开发版

| 平台 | 触屏与实体键盘 | 当前交付 |
|---|---|---|
| **Linux** | 打开点墨即可使用触屏键盘。支持全拼、九键、悬浮、自动展开和实体键盘写字板 | AMD64、ARM64 的 [DEB、RPM、AppImage](#linux-开发版)，无需更换系统输入法 |
| Windows 10 / 11 | 宽屏、悬浮、九宫格、双拼和电脑键盘。实体键盘沿用系统输入法 | [正式版](#安装) · [x64 便携版](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-Windows-x64.zip) · [ARM64 便携版](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-Windows-arm64.zip) |
| Android 8+ | 系统输入法，支持外接键盘打拼音、数字选词和快捷键透传 | [基础版 APK](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-basic.apk) · [语音版 APK](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-voice.apk)（开发签名） |
| iPhone / iPad，iOS 16+ | 原生键盘扩展，外接键盘保留系统行为，听写放在主应用 | [分发签名版与未签名版](#android-和-ios-开发版) · 均不能直接侧载 |

**Qwen3-ASR-0.6B 离线听写默认关闭。** 基础版不带模型。安装语音包、开启开关、点按录音是三个独立步骤。Windows 便携开发版可选 [x64 听写包](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-Qwen3-ASR-x64.zip) · [ARM64 听写包](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-Qwen3-ASR-arm64.zip)。Windows 正式版不含本次开发功能。

[跨平台预发布](https://github.com/yzfly/dianmo/releases/tag/v0.2.15-linux.2) · [Android、未签名 IPA、Windows 校验值](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/SHA256SUMS-Android-iOS-Windows.txt) · [各平台安装、构建与测试说明](docs/CROSS_PLATFORM.md) · [离线听写](docs/CROSS_PLATFORM.md#离线听写) · [验收记录](docs/CROSS_PLATFORM.md#验收记录)

## Linux 开发版

**安装一个点墨基础包，打开就能打字。** 不用添加系统输入源，不用更换原来的输入法。普通打字无需下载语音模型。Linux 独立版使用原生程序，运行时无需 Python。

<img src="docs/assets/linux-standalone.png" width="100%" alt="Linux 独立版点墨键盘，向另一个应用输入 nihao，点选“你好”即可上屏">

在同一台 AMD64 虚拟桌面上，启动到键盘可见的中位时间从 145 ms 降到 64 ms，首选出现从 10.93 ms 降到 4.12 ms，按比例分摊共享内存后的占用从 40.4 MiB 降到 21.1 MiB。详见[测试条件和原始数据](docs/LINUX_PERFORMANCE.md)。

### 我该下载哪个包

[Linux 独立版 v0.2.15-linux.2](https://github.com/yzfly/dianmo/releases/tag/v0.2.15-linux.2) 提供以下安装包。普通打字只需下载一个基础包。

| 电脑或系统 | 选一个基础包 | 怎么打开 |
|---|---|---|
| Ubuntu、Debian 等 | [dianmo_amd64.deb](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/dianmo_amd64.deb) 或 [dianmo_arm64.deb](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/dianmo_arm64.deb) | 用系统的软件安装器打开，安装后在应用菜单搜索「点墨」 |
| Fedora 等 RPM 系统 | [dianmo-0.2.15-0.2.linux.x86_64.rpm](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/dianmo-0.2.15-0.2.linux.x86_64.rpm) 或 [dianmo-0.2.15-0.2.linux.aarch64.rpm](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/dianmo-0.2.15-0.2.linux.aarch64.rpm) | 用系统的软件安装器打开，安装后搜索「点墨」 |
| 想先试用，不安装 | [Dianmo-x86_64.AppImage](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-x86_64.AppImage) 或 [Dianmo-aarch64.AppImage](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-aarch64.AppImage) | 在文件属性中允许作为程序执行，再双击打开。需要系统已有 GTK 3 和 AT-SPI 2 等桌面组件，缺少组件时建议用上面的安装包 |

大部分 Intel、AMD 电脑选 **amd64 / x86_64**，ARM 设备选 **arm64 / aarch64**。不确定时运行 `uname -m`。开发包未签名，请使用可信来源并核对 [SHA-256 校验值](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/SHA256SUMS.txt)。

### 第一次打字

1. 打开「点墨」，点一下想输入文字的地方。键盘顶部显示「直接输入」后，在键盘上点 `nihao`，再点「你好」。
2. 想单手输入，点「九键」，按 `64426`。长按退格可以连删，未组字时左右滑动空格移动光标。
3. 键盘挡住输入框时点「移到顶部」。点「收起」保留一个小按钮，点它即可恢复。设置里可以选择自动展开、使用小尺寸悬浮键盘、登录后启动。X11 下可拖动小键盘顶部移动位置。
4. **没有显示「直接输入」时**，点墨会把文字暂存在键盘上。点「复制」，回到应用粘贴。点「设置」可打开写字板，使用实体键盘输入拼音，按空格选词。普通应用里的实体键盘继续按原来的方式工作。

点墨通过桌面无障碍接口识别可编辑控件。不读取输入框正文，不监听全局按键，复制暂存内容时才会写入剪贴板。识别到密码框时暂停输入和听写。请勿在写字板中输入密码。浏览器、终端、沙箱应用及部分桌面可能不提供直接写入能力，暂存内容退出后清除。

### 离线听写（可选）

**Qwen3-ASR-0.6B 默认关闭。** 需要时安装同一包格式的 `dianmo-qwen` 识别程序和 `dianmo-qwen-model` 通用模型包（约 814 MiB）。重开点墨，在「设置」里开启听写。点「完成」，再点一个支持直接输入的文本框，点「听写」开始，点「结束」后在本机识别。最长 30 秒，切换输入框、收起键盘或关闭开关会取消本次任务。需要可用的麦克风和桌面录音服务。

### 兼容性与卸载

- 已在 Ubuntu 24.04 的 X11 虚拟桌面和 Sway 1.9 的 Wayland 会话验证跨应用输入。ARM64 版在 QEMU 模拟环境中验证了全拼、九键和跨应用输入。GNOME、KDE、实体触屏和麦克风仍需实机验证。各桌面允许的窗口行为不同，部分环境只能使用普通窗口和写字板。
- 在设置里关闭登录自启、退出点墨，再用系统的软件管理器卸载。AppImage 直接删除文件即可。语音组件可单独卸载。
- [命令行安装、源码构建、可选兼容插件和测试记录](docs/CROSS_PLATFORM.md#linux-打包与回归)

## Android 和 iOS 开发版

Android 基础版与语音版使用相同的开发签名，任选一个安装。

**iPhone 和 iPad 用户请注意**，以下 IPA 均不能从 GitHub 下载后直接安装。目前没有 App Store 或 TestFlight 下载入口。

| iOS / iPadOS 16+ | 下载 | 用途 |
|---|---|---|
| Apple Distribution 签名 | [基础版 IPA](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-basic-AppStore.ipa) · [语音版 IPA](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-voice-AppStore.ipa) | 使用[App Store Connect 分发签名](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/)，主应用与键盘扩展均已验签。[校验值](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/SHA256SUMS-iOS-AppStore.txt) |
| 未签名 | [基础版 IPA](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-basic-unsigned.ipa) · [语音版 IPA](https://github.com/yzfly/dianmo/releases/download/v0.2.15-linux.2/Dianmo-voice-unsigned.ipa) | 供开发者使用自己的证书和描述文件分别签署主应用与键盘扩展 |

移动端支持横滑选词、长按退格连删和滑动空格移动光标。Android 还支持外接键盘组字与数字选词。[安装和试用步骤](docs/CROSS_PLATFORM.md#试用范围)

<p align="center">
  <img src="docs/assets/android-pinyin.png" width="24%" alt="Android 12 点墨全拼">
  <img src="docs/assets/iphone-t9.png" width="24%" alt="iPhone 点墨九键">
  <img src="docs/assets/ipad-numbers.png" width="48%" alt="iPad mini 横屏数字布局">
</p>

---

**下文介绍 Windows 桌面版。** [返回 Linux 安装说明](#linux-开发版)

## 为什么做点墨

Surface 拆掉键盘后只剩触屏，而 Windows 上的中文输入是为实体键盘设计的：

- **系统触摸键盘不顺手**：又宽又大，两只手要大范围移动；没有九宫格，双拼也不方便。
- **候选框是给鼠标用的**：第三方输入法的候选词在一个小浮窗里，手指很难点中。
- **语音输入要靠实体键**：微信输入法、豆包输入法的语音都要按住 Ctrl+Win、右 Alt 这类按键才能开始，纯触屏用不了。
- **选字、复制、粘贴很难受**：Windows 触屏上的选区把手小、长按菜单难点。

手机屏幕更小，输入却更好用：候选词就在键盘上、按键有反馈、手势多、一键语音、键盘弹出时页面自动让位。点墨把这些搬到了 Windows 上。

## 功能

### 手机式键盘

- **四种布局**：全拼、小鹤双拼（键面小字标注韵母）、九宫格拼音、English，另有符号面板（中文 / 英文 / 表情）和数字面板。
- 拼音引擎是 [librime](https://github.com/rime/librime)，词库和方案来自 [雾凇拼音 rime-ice](https://github.com/iDvel/rime-ice)，开箱即用，词库在打包时已预编译，首次启动不用等。
- 候选条横向滑动，点右侧箭头展开成全屏候选网格；按键有放大气泡；两只拇指同时打字不丢键。
- 输入框获得焦点时弹出，离开时收起；数字、电话输入框自动切到数字面板，网址、邮箱输入框的工具栏上给出 `.com` `/` `@` `@qq.com` 这类快捷输入。

<table>
  <tr>
    <td width="50%"><img src="docs/assets/kb-03-shuangpin-idle.png" alt="小鹤双拼"></td>
    <td width="50%"><img src="docs/assets/kb-wide-t9.png" alt="九宫格"></td>
  </tr>
  <tr>
    <td align="center"><sub>小鹤双拼：键面标注韵母</sub></td>
    <td align="center"><sub>九宫格输入布局可选左侧（图示）或右侧（默认），数字区在另一侧</sub></td>
  </tr>
</table>

### Surface 宽屏布局

键盘宽度超过约 1100 DIP（如 Surface 横屏）时，自动换成五行的宽屏布局，把多出来的宽度用来放更多的键，而不是把每个键拉宽：

- **常驻数字行**：数字直接点就上屏，不用长按，也不用切到 123 面板。
- **电脑按键**：Esc、Tab、大写、Ctrl、Win、Alt、Fn、方向键都在键盘上。
- **修饰键三种按法**：点一下是单次（只作用于下一个键）；双击锁定，再点一下松开；按住修饰键，用另一根手指点别的键，就是真正的组合键。可以叠加，例如 Ctrl+Shift+T。锁定的 Ctrl / Alt / Win 会一直按着，比如锁定 Alt 后连点 Tab，可以在任务切换界面里一个个往后选，解锁时切过去。
- **快捷键提示**：按下 Ctrl 或 Win 后，字母键下方用小字提示常用组合（全选、复制、粘贴、撤销、保存、查找……）。
- **Fn 层**：数字行变成 F1–F12，方向键变成 Home / End / PgUp / PgDn，⌫ 变成 Del。

<table>
  <tr>
    <td width="50%"><img src="docs/assets/kb-wide-ctrl-hints.png" alt="Ctrl 键面提示"></td>
    <td width="50%"><img src="docs/assets/kb-wide-fn-layer.png" alt="Fn 层"></td>
  </tr>
  <tr>
    <td align="center"><sub>按下 Ctrl：键面提示常用快捷键</sub></td>
    <td align="center"><sub>Fn 层：F1–F12、Home / End / PgUp / PgDn</sub></td>
  </tr>
</table>

### 电脑键盘模式

一块触屏版的笔记本键盘（六行，含 F1–F12、PrtSc、倒 T 方向键）。这个模式下点墨不组字，每个键的按下和抬起直接发给系统，和插了一块实体键盘一样：

- 目标应用当前的输入法（微信输入法、搜狗、微软拼音……）照常工作；
- 按住键会自动连发；按住 Alt 连点 Tab 可以停在任务切换界面；
- 适合终端、快捷键很多的软件，以及想继续用自己习惯的输入法的时候。

<img src="docs/assets/kb-pc-keyboard.png" alt="电脑键盘模式" width="100%">

### 编辑与剪贴板

- **右侧编辑区**（宽屏，可在设置里关掉）：撤销、重做、选择、全选、复制、粘贴、剪切、删词、清空、剪贴板。
- **单指选字**：长按键盘上的「选择」或「复制」，原地松手会全选并复制。要复制一段时，先把光标放到起点，再从「选择」或「复制」键横划选字、竖划选行。划过头可以往回划，松手即复制。
- **粘贴**：轻点「粘贴」使用系统剪贴板；长按「粘贴」打开历史，点一条即可粘贴。
- **触控板**：长按空格，整块键区变成触控板，拖动手指移动光标；这时用另一根手指点一下就开始选择，再拖动扩大选区。
- **选择栏**：按字、按词、按行扩选，选到行首 / 行尾、全选，然后复制、剪切、粘贴或删除。
- **剪贴板**：复制后候选条变成剪贴板卡片，点一张就粘贴；「全部」打开剪贴板历史，长按卡片可以固定或删除。
- **跳过敏感内容**：密码框里的复制、密码管理器标记为不记录的内容，都不进历史。

<table>
  <tr>
    <td width="50%"><img src="docs/assets/kb-trackpad.png" alt="长按空格进入触控板"></td>
    <td width="50%"><img src="docs/assets/kb-select-bar.png" alt="选择栏"></td>
  </tr>
  <tr>
    <td align="center"><sub>长按空格：触控板，另一指点一下开始选择</sub></td>
    <td align="center"><sub>选择栏：按字 / 词 / 行扩选</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/assets/kb-clipboard-bar.png" alt="剪贴板卡片栏"></td>
    <td width="50%"><img src="docs/assets/kb-clipboard-panel.png" alt="剪贴板历史面板"></td>
  </tr>
  <tr>
    <td align="center"><sub>复制后：剪贴板卡片，点一下就粘贴</sub></td>
    <td align="center"><sub>剪贴板历史：长按固定或删除</sub></td>
  </tr>
</table>

### 语音

默认使用已安装的语音工具。开发版也可单独安装 Qwen3-ASR-0.6B 离线包，在「设置 › 语音」中手动选中才会使用。

- **微信输入法**（默认，推荐）：点麦克风键开始，再点一下结束，识别准、带标点。
- **豆包输入法**：暂时用不了。实测豆包输入法 0.9 不响应模拟的按键（右 Alt+空格、按住右 Alt 都没反应），点墨调不起它的语音，等它支持后再接通。
- 也支持第三方的「豆包语音」小工具，以及手动选择 Windows 自带的语音输入（Win+H）。
- **语音球模式**：整个键盘缩成一个悬浮球，点一下说话、再点一下结束，长按展开键盘。以语音为主的时候，这是点墨最小的形态。
- 语音进行时麦克风键和语音球会亮起；引擎没装好或没有开始收音时，会直接告诉你原因。

<img src="docs/assets/kb-voice-ball.png" alt="语音球：点一下说话，长按展开键盘" width="300">

<sub>语音球模式：键盘缩成屏幕边上的小球，第一次进入时提示用法。</sub>

### 悬浮键盘与底部停靠

- **悬浮键盘**：在键盘工具栏点「悬浮」，再拖动底部横条，把键盘移到顺手的位置。点「停靠」即可回到屏幕底部。「设置 › 键盘 › 悬浮键盘」也会同步更新。

- **不抢焦点**：点键盘不会让正在打字的应用失去焦点和光标。
- **点输入框自动弹出**：手指点到可以打字的地方就弹出，点别处自动收起（用鼠标点不会弹出）。在设置「常规 › 点几下弹出」里可以改成**双击**：在同一个输入框上快速点两下才弹出，翻页、滚动时碰到输入框不会误弹；键盘已经出来时，点一下就能换到别的输入框。默认仍是单击。
- **不遮挡**：停靠时开启「为键盘留出屏幕空间」，最大化的窗口会自动缩上去，就像手机把页面顶上去；有应用全屏时，键盘自动退到它后面。
- **管理员窗口也能用**：点墨通过「以最高权限运行」的计划任务启动，在管理员 PowerShell 等窗口里也能自动弹出、正常打字（需要安装时同意一次管理员权限）。
- **悬浮球**：键盘收起后，屏幕边缘有一个小球，点一下呼出键盘；可以拖到左边或右边；闲置时缩小变淡，并且离屏幕边缘留一点距离，从边上拖它不会误触系统的边缘手势。
- **和系统触摸键盘不打架**：点墨运行时关掉系统触摸键盘的自动弹出，退出时恢复原样。

### 设置、新手引导、深浅色

设置窗口有常规、键盘、输入、语音、剪贴板、关于六页，即改即生效，手指可以滚动；语音引擎、管理员窗口支持这些状态都有提示，有问题的地方给「一键修复」。第一次启动有四屏新手引导（选布局、选语音引擎、常用手势）。键盘和设置窗口都有浅色、深色两套主题，可以跟随系统。

「键盘」页可以选择按键音的音色和音量。「输入」页可以调整候选字号、全角标点和模糊音，导入、导出或清空用户词库，也可以在小鹤、自然码、微软和搜狗双拼之间切换。

<table>
  <tr>
    <td width="50%"><img src="docs/assets/shot-settings-general.png" alt="设置：常规"></td>
    <td width="50%"><img src="docs/assets/shot-settings-voice-dark.png" alt="设置：语音（深色）"></td>
  </tr>
  <tr>
    <td align="center"><sub>设置 › 常规：键盘 / 语音球 / 电脑键盘三种输入模式</sub></td>
    <td align="center"><sub>设置 › 语音（深色）：检测已安装的引擎</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/assets/shot-onboarding.png" alt="新手引导"></td>
    <td width="50%"><img src="docs/assets/shot-about.png" alt="关于"></td>
  </tr>
  <tr>
    <td align="center"><sub>首次启动的新手引导</sub></td>
    <td align="center"><sub>关于：检查更新、反馈问题、导出诊断包</sub></td>
  </tr>
</table>

<details>
<summary>深色键盘</summary>

<img src="docs/assets/kb-20-dark-composing.png" alt="深色主题下的全拼输入" width="100%">

</details>

### 轻

在 Surface Pro 9（i7-1265U，2880×1920，200% 缩放）上实测：

| 项目 | 数据 |
|---|---|
| 空闲 CPU | 0（没有轮询、没有常驻动画，有事件才处理） |
| 内存（私有） | 键盘显示时约 25–35 MB；收起 5 秒后释放渲染资源，约 15 MB；设置窗口关掉后回到打开前（多 2–3 MB） |
| 每次按键 | 拼音引擎处理平均 2–3 ms，全拼实测最长 4.9 ms |
| 启动 | 从启动到键盘可见约 0.2–0.3 秒 |
| 体积 | 安装包 20.8 MB，装好后约 49 MB（大部分是预编译的词库）；程序本身只依赖系统 DLL |

## 安装

**通过 WinGet 安装**。点墨的包标识是 `yzfly.Dianmo`。社区源收录后，运行下面的命令，WinGet 会自动选择 ARM64 或 x64 安装包。

```powershell
winget install --id yzfly.Dianmo --exact --source winget
```

如果 WinGet 提示找不到软件包，可查看[社区源收录进度](https://github.com/microsoft/winget-pkgs/pull/491680)，或按下面的说明直接下载安装包。

**直接下载安装包**

在 Windows「设置 › 系统 › 关于」查看「系统类型」，从[最新发布页](https://github.com/yzfly/dianmo/releases/latest)选择对应的安装包。

| 系统类型 | 安装包 |
|---|---|
| 基于 ARM 的处理器（如骁龙） | `Dianmo-ARM64-Setup-<版本>.exe` |
| 基于 x64 的处理器（Intel、AMD） | `DianmoSetup-<版本>.exe` |

1. 双击下载的安装包。
2. 安装包还没有代码签名，Windows SmartScreen 可能提示「Windows 已保护你的电脑」：点 **更多信息 → 仍要运行**。
3. 安装过程中会请求**一次**管理员权限：用来注册「以最高权限运行」的计划任务，这样点墨才能在管理员窗口里输入。拒绝也能正常安装和使用，只是不能给管理员窗口打字，以后可以在「设置 › 常规」里一键修复。
4. 装好后点墨自动启动，并打开新手引导。桌面和开始菜单有「点墨」，开始菜单还有「点墨设置」。

点墨安装在当前用户的 `%LOCALAPPDATA%\Dianmo`，不写系统目录。开机自启默认关闭，可在「设置 › 常规」里打开。「设置 › 关于」里可以检查更新，有新版时会下载与当前点墨架构匹配的安装包。在 ARM 电脑上已安装 x64 版的用户，可手动运行一次 ARM64 安装包，沿用已有设置与用户词库。

**卸载**：在 Windows「设置 › 应用」（应用和功能）里找到「点墨」卸载。卸载时会询问是否保留个人数据（设置、词库、固定的剪贴板条目），并恢复系统触摸键盘的设置。

**系统要求**：x64 支持 Windows 10 1903 及以上或 Windows 11。ARM64 版在 Windows 11 上验证。建议有触摸屏。目前主要在 Surface Pro 9（Windows 10 21H2）上开发和实测，其他设备欢迎[反馈](https://github.com/yzfly/dianmo/issues)。

## 使用技巧

**手势**

| 操作 | 效果 |
|---|---|
| 长按或上滑一个键 | 输入键面右上角的小字（符号；手机布局里第一行是数字） |
| 长按有多个副字符的键 | 弹出小面板，左右滑动选择 |
| 退格向左滑 | 清空正在输入的拼音 |
| 按住退格 | 连续删除，越删越快 |
| 按住九宫格退格下方的摇杆，向上下左右推 | 移动光标，回到按下处暂停，松手结束。组字时此键显示「重输」 |
| 空格左右滑 | 移动光标 |
| 长按空格 | 变成触控板，拖动移动光标 |
| 触控板中，另一根手指点一下 | 开始选择；再点一下按词扩选；划选后松手复制 |
| 输入中点标点 | 先上屏第一个候选，再输入标点 |
| 输入中按回车 | 原样上屏拼音或字母 |
| 长按 Tab | Esc |
| 点「复制」但没选中文字 | 自动进入选择模式 |

**修饰键（Shift / Ctrl / Alt / Win / Fn）**

| 按法 | 效果 |
|---|---|
| 点一下 | 单次：只作用于下一个键 |
| 双击 | 锁定：一直有效，再点一下松开 |
| 按住，另一根手指点其他键 | 组合键，和实体键盘一样 |
| Win 点一下 / 长按 | 点一下 = 打开开始菜单；长按 = 亮起，用来组合（截图：点 ⇧、Win、S） |
| 关闭窗口 | 点 Alt、Fn、F4 |

**悬浮球与托盘**

| 位置 | 操作 |
|---|---|
| 悬浮球（键盘模式） | 点一下或长按：呼出键盘；拖动：贴到左边或右边 |
| 悬浮球（语音球模式） | 点一下：开始 / 结束语音；长按：展开键盘 |
| 托盘图标 | 单击：显示或隐藏键盘 |
| 托盘菜单 | 显示 / 隐藏键盘、布局 ▸、语音引擎 ▸、输入模式 ▸（键盘 / 语音球 / 电脑键盘）、设置…、关于点墨、退出点墨 |

语音球模式下点输入框不会自动弹出键盘；想退出语音球，长按球展开键盘后，点工具栏最前面的「退出语音模式」，或在托盘「输入模式」里切回「键盘」。

<img src="docs/assets/gestures.png" alt="几个常用手势" width="480">

## 常见问题

<details>
<summary><b>点麦克风没反应 / 语音不出字？</b></summary>

- **先确认装了对应的输入法**：选「微信输入法」就要装好微信输入法，选「豆包输入法」就要装好豆包输入法。「设置 › 语音」里会显示每个引擎的检测状态和原因。
- **豆包输入法**：要在它的设置里设好「免按模式」语音快捷键，并打开「全局语音快捷键」，否则在别的输入法的窗口里按不出语音。
- **管理员窗口里用不了第三方输入法的语音**：微信输入法、豆包输入法以普通权限运行，收不到发往管理员窗口的快捷键（Windows 权限隔离）。点墨会直接提示，请在普通窗口里说话。
- **微信输入法偶尔对快捷键没反应**：在任务管理器里结束微信输入法的进程，再在普通窗口里切换到微信输入法一次即可恢复。
- 点墨不会在失败时自动换成 Windows 自带的语音输入；想用它，在托盘「语音引擎」里手动选「系统语音」。

</details>

<details>
<summary><b>会和 Windows 自带的触摸键盘同时弹出来吗？</b></summary>

不会。点墨运行时会关掉系统触摸键盘的自动弹出，退出时恢复原来的设置；即使点墨意外退出，原来的设置也记着，下次正常退出或卸载时会恢复。

</details>

<details>
<summary><b>为什么需要管理员权限？</b></summary>

Windows 不允许普通权限的程序往管理员权限的窗口（比如管理员 PowerShell）里打字，也收不到这些窗口的焦点变化。点墨在安装时注册一个「以最高权限运行」的计划任务，之后每次通过这个任务启动，不会每次都弹 UAC。只有注册这个任务时需要你确认一次；拒绝的话点墨照样能用，只是不能给管理员窗口输入。

</details>

<details>
<summary><b>隐私：点墨会上传我的输入吗？</b></summary>

不会。拼音转换、词库、剪贴板都在本机处理，点墨不联网，唯一的例外是检查更新（访问 GitHub 的 Releases 接口，可以在「设置 › 关于」里关掉自动检查）。

- 剪贴板历史只在内存里，退出就没了；只有你手动固定的条目会存到本机的 `%APPDATA%\Dianmo\clips.txt`。
- 密码框里的复制、密码管理器标记为不记录的内容不会进历史；剪贴板历史也可以在设置里关掉。
- 「导出诊断包」只包含日志和设置，不含剪贴板和词库内容，路径里的用户名会被替换掉。
- 选择第三方语音工具时，录音遵循对应软件的隐私政策。手动启用 Qwen3-ASR-0.6B 后在本机识别，不上传录音。

</details>

<details>
<summary><b>已知限制</b></summary>

- 文字通过模拟键盘输入上屏，应用里没有内嵌的拼音预编辑（拼音显示在点墨的候选条上）。
- 只读扫描码的程序（部分游戏、远程桌面）可能收不到点墨打出的中文；可以试试「电脑键盘」模式。

</details>

遇到问题请到 [Issues](https://github.com/yzfly/dianmo/issues) 反馈。最方便的方式是「设置 › 关于 › 反馈问题」，它会自动填好版本、系统和屏幕信息；也可以「导出诊断包」，把桌面上的 zip 拖进 issue。

## 从源码构建

在与安装包架构相同的 Windows 机器上运行以下 PowerShell 命令。需要 Rust stable 和 [llvm-mingw](https://github.com/mstorsjo/llvm-mingw)，并将 llvm-mingw 的 `bin` 加入 `PATH`。

```powershell
$arch = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
switch ($arch) {
  'arm64' { $target = 'aarch64-pc-windows-gnullvm'; $prefix = 'Dianmo-ARM64-Setup' }
  'x64'   { $target = 'x86_64-pc-windows-gnullvm';  $prefix = 'DianmoSetup' }
  default { throw "不支持的架构 $arch" }
}
rustup target add $target
cargo build --locked --release --target $target -p dianmo -p dianmo-setup
cargo build --locked --release --target $target -p dianmo-rime --example probe
$bin = "target\$target\release"
$stage = "dist\$arch\Dianmo"
powershell -ExecutionPolicy Bypass -File scripts\rime\fetch.ps1 -Arch $arch -RepoData data\rime
powershell -ExecutionPolicy Bypass -File scripts\rime\stage.ps1 -Arch $arch -Out $stage `
  -Probe "$bin\examples\probe.exe" -Verify
Copy-Item "$bin\dianmo.exe" $stage -Force
$version = (cargo metadata --no-deps --format-version 1 | ConvertFrom-Json).packages |
  Where-Object name -eq 'dianmo' | Select-Object -ExpandProperty version
& "$bin\dianmo-pack.exe" "$bin\dianmo-setup.exe" $stage "dist\$prefix-$version.exe" --version $version
```

两个安装包采用同一版雾凇拼音词库源文件。x64 用 librime 1.17.0 编译词典，ARM64 用 1.18.0 编译。两个版本的预编译索引格式不同。

**维护者发布**：将每个架构的 `dianmo.exe`、`dianmo-setup.exe`、`dianmo-pack.exe` 和 `probe.exe` 放在 ZIP 根目录，以 `bin-x64.zip`、`bin-arm64.zip` 上传到同一 GitHub Release 草稿。运行 Actions 中的 **Package and verify Windows installers**，填写草稿标签（例如 `v0.2.4`）。工作流在两种原生 Windows 环境中编译词典、生成安装包，并验证安装、启动、中文候选和卸载。下载通过验证的 `installer-x64` 与 `installer-arm64` 产物，将里面的两个 EXE 上传到草稿，移除两个构建用 ZIP，再发布。

**在 Linux 上检查 Windows 代码**

下面的命令测试 Rust 逻辑并检查 Windows 目标。Linux 独立键盘的构建入口是 [linux/build.sh](linux/build.sh)。

```bash
cargo test --workspace
cargo check --workspace --target x86_64-pc-windows-gnullvm
# 渲染键盘预览图（需要 Noto Sans CJK 和 DejaVu Sans 字体）
cargo run -p dianmo-ui --example preview -- /tmp/dianmo-preview
```

**项目结构**

| 目录 | 说明 |
|---|---|
| `linux` | 独立触屏键盘、可选 IBus 插件、听写进程及 DEB、RPM、AppImage 打包 |
| `mobile` | Android 输入法、iOS 键盘扩展和 Linux 共用的离线组字模块 |
| `scripts/qwen` | Qwen3-ASR-0.6B 资源校验、离线识别接口和构建脚本 |
| `crates/dianmo-core` | 纯逻辑：引擎 / 上屏接口，手机输入法规则的状态机 |
| `crates/dianmo-ui` | 纯逻辑：键盘界面（布局、候选条、手势）、设置窗口、关于、新手引导，通过 `Canvas` 绘制 |
| `crates/dianmo-rime` | 运行时加载 `rime.dll`，实现拼音引擎；词库预编译 |
| `crates/dianmo-win` | Windows 平台层：不抢焦点的窗口、Direct2D 绘制、SendInput、焦点监听、AppBar、托盘、悬浮球 |
| `crates/dianmo` | 主程序：把以上组装起来；语音、剪贴板、设置、安装 / 卸载、检查更新、诊断 |
| `crates/dianmo-setup` | 安装包 `DianmoSetup-<版本>.exe` 和打包工具 `dianmo-pack` |
| `scripts/rime` | 下载和整理 Rime 数据 |
| `scripts/surface` | Surface 实机构建与测试脚本 |

设计与技术选型见 [docs/DESIGN.md](docs/DESIGN.md)，产品部件清单见 [docs/PRODUCT.md](docs/PRODUCT.md)，版本变化见 [CHANGELOG.md](CHANGELOG.md)。

## 路线图

- TSF 输入法客户端：应用内嵌的预编辑，更可靠的输入框识别
- 安装包代码签名

## 社区改动参考

- [可选双击输入框唤起键盘](https://github.com/Enderlessss/dianmo-branch-doubleclickfeaturetest)：由 [@Enderlessss](https://github.com/Enderlessss) 在 [issue #1](https://github.com/yzfly/dianmo/issues/1) 分享。增加「单击 / 双击」设置，默认保持单击；双击模式要求同一输入框内两次触摸，键盘已经显示时仍可单击切换输入框。

  这个功能已经参考该分支并入主仓库（设置项、`auto_show_click` 配置、输入框 id 与触点序号、重新计数的时机都沿用了它的做法），并在判定上做了加固：按触点的按下时间计算间隔、跟随系统双击时间，一次触摸被合成鼠标和 Raw Input 各报一次时不会误算成双击。感谢 @Enderlessss！从 [v0.2.3](https://github.com/yzfly/dianmo/releases/tag/v0.2.3) 起随官方安装包发布。

## 致谢

点墨站在这些开源项目的肩膀上：

- [librime](https://github.com/rime/librime)：中州韵输入法引擎，负责拼音到汉字的转换（随包附带官方 Windows 版 `rime.dll`）
- [雾凇拼音 rime-ice](https://github.com/iDvel/rime-ice)：词库和输入方案
- [OpenCC](https://github.com/BYVoid/OpenCC)：开放中文转换（librime 内置，用于 emoji 和简繁转换）
- [windows-rs](https://github.com/microsoft/windows-rs)：微软官方的 Rust Windows API 绑定
- [miniz_oxide](https://github.com/Frommi/miniz_oxide)：纯 Rust 的压缩库，用于安装包
- [tiny-skia](https://github.com/RazrFalcon/tiny-skia)、[ab_glyph](https://github.com/alexheretic/ab-glyph)：开发时渲染键盘预览图
- [Qwen3-ASR](https://github.com/QwenLM/Qwen3-ASR)、[ONNX 转换](https://github.com/Wasser1462/Qwen3-ASR-onnx)、[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)、[ONNX Runtime](https://github.com/microsoft/onnxruntime) 为可选离线听写提供模型与本地推理
- [Rust](https://www.rust-lang.org)：让点墨小巧、快速、省电

## 许可证与作者

[GPL-3.0](LICENSE)（GPL-3.0-or-later）· 开发者 **云中江树**（GitHub [@yzfly](https://github.com/yzfly)）

第三方组件和数据遵循各自的许可证。
