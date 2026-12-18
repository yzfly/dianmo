# 点墨跨平台开发版

## 试用范围

[到 GitHub Releases 下载跨平台开发版](https://github.com/yzfly/dianmo/releases/tag/v0.2.15-linux.2)。标签沿用最先发布的 Linux 版本。Linux 的文件使用 `SHA256SUMS.txt` 校验，iOS 分发签名包使用 `SHA256SUMS-iOS-AppStore.txt` 校验，Android、未签名 IPA 和 Windows 开发包使用 `SHA256SUMS-Android-iOS-Windows.txt` 校验。

| 设备 | 安装与切换 | 触屏与键盘 |
|---|---|---|
| Linux AMD64、ARM64 | 选对应架构的 DEB、RPM 或 AppImage，打开「点墨」。[使用步骤](../README.md#linux-开发版) | 独立触屏键盘，可直接输入或暂存复制。实体键盘沿用系统行为，也可在点墨写字板里打拼音 |
| Windows 10/11 x64、ARM64 | 解压对应架构的开发包，运行 `Dianmo-Preview.cmd`。试用实例使用单独的设置目录。先退出其他正在运行的点墨实例，避免两个触屏键盘同时弹出 | 保留 Rime、双拼、九宫格、悬浮、电脑键盘和语音球。实体键盘沿用前台应用和系统输入法 |
| Android 8 及以上 | 安装开发签名 APK，打开点墨，按页内两步启用并选择点墨。基础版与语音版使用相同应用 ID 和签名，任选其一 | 触屏和实体键盘可以混用。全拼模式用小写字母组字，空格选首项，1–9 选词，回车输入原文，Esc 取消。组合键交还系统 |
| iOS / iPadOS 16 及以上 | [选择 IPA](../README.md#android-和-ios-开发版)。App Store 分发签名包无法直接侧载。自行签名时，请用未签名包，分别签署主程序和键盘扩展。安装后进入「设置 › 通用 › 键盘 › 键盘 › 添加新键盘」，选择点墨，长按地球键切换 | 无需完全访问。外接键盘保留系统行为。安全输入框及禁用第三方键盘的应用由系统接管 |

移动端点「九键」或「全拼」切换拼音布局，点「英」或「中」切换语言。按键松手上屏。滑动候选栏可看更多候选，点左侧编码提交原文。空格选首项，未组字时左右滑动空格移动光标，长按退格连续删除。点「123」进数字页，点「返回」回到之前的布局。

Linux 和移动端用雾凇拼音字表和高频词生成约 8 MiB 只读索引，完整词优先，选择较短词后保留剩余编码。当前没有 Windows Rime 的整句预测、学习、双拼、剪贴板历史等功能。Android 的数字和电话框优先显示数字键，密码框关闭候选与听写。更换输入目标会清空未提交的编码。

## 离线听写

基础包不含推理库和模型，安装可选包也不会自动启用。模型为 [Qwen3-ASR-0.6B](https://huggingface.co/Qwen/Qwen3-ASR-0.6B) 的 [sherpa-onnx int8 转换版](https://k2-fsa.github.io/sherpa/onnx/qwen3-asr/pretrained.html)。短句录音最长 30 秒，结束后在本机识别。识别失败不会改用在线服务。录音只在内存中处理，取消后不会提交结果。设备内存不足可能导致识别失败。推荐先用基础版。

- Linux 安装同架构的 `dianmo-qwen` 与共用的 `dianmo-qwen-model` 两个 DEB 或 RPM 包，重新打开点墨，在「设置」里启用「离线听写」。在键盘点「听写」和「结束」。采集使用 `parec`，识别进程只接收内存管道传入的单声道 16 kHz PCM。离开输入框、关闭开关、收起键盘或点按面板字符键时取消。没有可用触屏面板时听写按钮也不可用。
- Windows 额外下载同架构的 `Dianmo-Qwen3-ASR-*.zip`，将其中的 `qwen3-asr` 文件夹放在 `dianmo.exe` 旁。打开「设置 › 语音」，选「Qwen3-ASR-0.6B」。点输入框后点麦克风或语音球开始，再点结束。切换到其他引擎即关闭。语音进程在本次识别完成后退出。移除时先退出点墨，再删除这个文件夹。请只使用可信来源的扩展包，其中包含可执行程序。
- Android 选择语音版，在点墨主应用开启「启用离线听写」，允许麦克风权限，再到键盘点「听写」和「结束」。首次识别会把约 1 GB 模型解到应用私有目录，需预留额外空间。关闭开关后不再启动，已解出的文件会保留。清除应用数据可同时移除模型和设置。
- iPhone、iPad 选择语音版，在点墨主应用打开开关，点「开始听写」并允许录音。点「结束听写」后可编辑并复制结果。[Apple 的第三方键盘限制](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html)使键盘扩展无法直接录音。扩展不包含语音模型或推理库。

## 从源码复现

从仓库根目录执行。基础构建只获取固定版本的 [雾凇拼音](https://github.com/iDvel/rime-ice/tree/da1fbe602e38f26db846fa10120ee64c2b0324c0) 字表、词库并核验 SHA-256。缓存默认在 `target/dianmo-cache`，可用绝对路径 `DIANMO_CACHE` 覆盖。语音构建再下载固定版本模型、[sherpa-onnx 1.13.8](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v1.13.8) 和 ONNX Runtime，校验后使用。产物在 `dist/`。不要将模型、调试签名或构建缓存提交到仓库。

```bash
# Linux 或 macOS，Python 3、curl、C 编译器
mobile/check.sh
cargo test --workspace --locked

# Debian / Ubuntu，请先安装下方「开发者构建」列出的编译依赖
linux/build.sh              # 独立键盘，不含语音
linux/build.sh voice        # 可选，同时生成识别进程和模型包
# 已安装交叉编译器并配置好 ARM64 目标库、头文件和 pkg-config 时
ARCH=arm64 CC=aarch64-linux-gnu-gcc linux/build.sh

# Linux x86_64，JDK 17、Android SDK platform 35、build-tools 36.0.0、
# NDK 29、zip。ANDROID_HOME 默认 ~/android-sdk
mobile/android/build.sh
mobile/android/build.sh --qwen

# Xcode 或提供 Darwin Swift SDK 的 Linux 工具链，需 clang 和 zip
mobile/ios/build.sh
mobile/ios/build.sh --qwen
SIMULATOR=1 mobile/ios/build.sh

# Windows 主程序沿用 README 的构建和 Rime 打包流程。
# 额外构建离线包需要 llvm-mingw 的 clang 在 PATH 上
scripts/qwen/windows.sh x64
scripts/qwen/windows.sh arm64
```

Windows 语音包输出为 `dist/<架构>/qwen3-asr/`。Android 开发签名保存在 `~/.local/share/dianmo-dev/debug.jks`，可通过 `DIANMO_DEBUG_KEY` 指定路径。它仅供本地测试，不能用作正式发行签名。iOS 模拟器产物在 `target/iPhoneSimulator-basic/Payload/Dianmo.app`。把两种 APK 和两种未签名 IPA 放在同一目录，运行 `python3 mobile/verify-packages.py dist` 检查 APK 签名、权限、库与模型分布，以及 iOS 扩展的访问权限。

### Linux 打包与回归

推荐安装独立版。日常使用见 [README](../README.md#linux-开发版)，下面是命令行和开发选项。几个格式任选一个。以下以 x86_64 为例，安装命令在开发包所在目录执行。

```bash
# Ubuntu / Debian，桌面依赖随包安装
sudo apt install ./dianmo_amd64.deb
# Fedora
sudo dnf install ./dianmo-0.2.15-0.2.linux.x86_64.rpm
# 不安装，直接运行
chmod +x ./Dianmo-x86_64.AppImage
./Dianmo-x86_64.AppImage
```

安装后运行 `dianmo` 或从桌面启动。无需切换输入源。独立版无需 Python。AppImage 依赖系统的 GTK 3.24+、AT-SPI 2.46+、GLib 2.68+ 和 glibc 2.34+，未内嵌桌面运行环境。系统没有 FUSE 时可尝试 `./Dianmo-x86_64.AppImage --appimage-extract-and-run`。在 Wayland 上优先使用 gtk-layer-shell，不可用时尝试 XWayland 浮窗，再退到普通窗口。直接写入需要目标控件提供焦点、文本和编辑接口。程序按焦点事件工作，不在后台轮询应用文本。窗口无法保持输入焦点或应用拒绝插入时可用写字板。

如需语音，按系统选择一行。退出再启动点墨，第一次安装后仍需在「设置」里手动启用。录音依赖 PulseAudio 或 PipeWire 的 PulseAudio 兼容服务。两种基础包都不依赖语音进程，语音包也不拉取系统输入法。

```bash
sudo apt install ./dianmo-qwen_amd64.deb ./dianmo-qwen-model_all.deb
sudo dnf install ./dianmo-qwen-0.2.15-0.1.linux.x86_64.rpm ./dianmo-qwen-model-0.2.15-0.1.linux.noarch.rpm
```

如需移除，先在设置关闭登录自启。可用 `sudo apt remove dianmo` 或 `sudo dnf remove dianmo`，语音组件另行移除 `dianmo-qwen` 和 `dianmo-qwen-model`。独立版偏好在 `~/.config/dianmo/keyboard.json`，登录启动项在 `~/.config/autostart/dianmo.desktop`。

#### 开发者构建

在 Debian / Ubuntu 开发机的源码根目录运行。基础包输出到 `dist/linux/`。额外格式复用同一份已构建的 DEB 内容，AppImage 启动器按架构校验 SHA-256。ARM64 交叉构建时将 `ARCH=arm64 CC=aarch64-linux-gnu-gcc` 传给构建脚本，准备匹配架构的开发头文件与库，通过 `PKG_CONFIG_SYSROOT_DIR` 和 `PKG_CONFIG_LIBDIR` 让 pkg-config 指向目标系统的开发包。额外格式也要指定 `ARCH=arm64`。

```bash
sudo apt install build-essential dpkg-dev python3 curl rpm squashfs-tools pkg-config \
    libgtk-3-dev libatspi2.0-dev libgtk-layer-shell-dev
linux/build.sh
linux/formats.sh             # 从基础 DEB 生成 RPM 与 AppImage
# 仅需要离线听写时执行以下三行
linux/build.sh voice
linux/voice-rpm.sh           # 语音程序 RPM
linux/voice-rpm.sh model     # 共用模型 RPM
```

回归在隔离的 Xvfb 和 D-Bus 会话启动点墨以及另一个 GTK 应用，输入固定样本，检查外部输入框、密码框和剪贴板，再清理测试目录。实际桌面输入源不变。

```bash
sudo apt install python3-gi gir1.2-gtk-3.0 gir1.2-atspi-2.0 at-spi2-core \
    fonts-noto-cjk xvfb dbus-daemon xauth xdotool rpm2cpio cpio
linux/check-app.sh
linux/check-app.sh portrait
linux/check-app.sh rpm
linux/check-app.sh appimage
linux/tests/native-voice.sh    # 模拟语音子进程，无需麦克风或模型
# 可选的 Wayland 跨应用回归，下载并校验固定版本的虚拟指针协议
sudo apt install sway wtype libwayland-dev libwayland-bin gir1.2-gtklayershell-0.1
linux/check-app.sh wayland
# 可选的 ARM64 功能回归。安装 qemu-user，并准备已安装 GTK 3、AT-SPI、SVG 图标加载器的 ARM64 根目录
DIANMO_ARM_ROOT=/path/to/arm64-root linux/check-app.sh arm64
```

同机性能对比和复现步骤见[独立版性能报告](LINUX_PERFORMANCE.md)。基准脚本使用 Python 驱动虚拟桌面，最终用户只需安装上方对应的基础包。

#### 可选的系统输入法兼容包

需要在外部应用中**直接用实体键盘打点墨拼音**时，另有 `ibus-dianmo` 兼容包，需要 IBus 1.5.27 及以上。独立版不需要安装它。两者可以共存，建议一次只开一个触屏面板。没有 Fcitx5 插件。

```bash
linux/build.sh ibus
sudo apt install "./dist/linux/ibus-dianmo_$(dpkg --print-architecture).deb"
```

注销并重新登录，在系统输入源或 `ibus-setup` 中添加「点墨 Dianmo」。切换到该输入源后，用 `ibus engine` 查看当前引擎。全拼用数字键选词，Ctrl + Alt + K 收起或显示键盘，Ctrl + Alt + J 切换全拼和英文。兼容包的面板需要 X11 或支持 [layer-shell](https://github.com/wmww/gtk-layer-shell) 的 Wayland 桌面。兼容包的测试入口为 `linux/check.sh` 和 `linux/check.sh wayland`，后者需要 sway、grim、wtype 和 gir1.2-gtklayershell-0.1。

独立测试语音管道时，在 `linux/build.sh voice` 成功后可用以下命令。脚本用公开样本替代录音程序，先取消一次，再完成一次识别。需要 ffmpeg，无需麦克风。

```bash
cache=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
ffmpeg -loglevel error -y -i "$cache"/sherpa-onnx-qwen3-asr-*/test_wavs/cantonese.wav \
    -ar 16000 -ac 1 -f s16le "$cache/voice-test.pcm"
dpkg-deb -x "dist/linux/dianmo-qwen_$(dpkg --print-architecture).deb" "$cache/test-runtime"
/usr/bin/python3 -B linux/tests/check_voice.py \
    "$cache/test-runtime/usr/libexec/dianmo/qwen/worker" "$cache/model" "$cache/voice-test.pcm"
```

### 独立测试语音

只在明确要测试离线包时运行。Linux x64 示例使用模型自带的公开粤语音频，无需麦克风。

```bash
export DIANMO_CACHE="$PWD/target/dianmo-cache"
scripts/qwen/prepare.sh linux
lib="$DIANMO_CACHE/linux/lib"
cc -O2 -I"$DIANMO_CACHE" scripts/qwen/{qwen,smoke}.c -L"$lib" -lsherpa-onnx-c-api -o "$DIANMO_CACHE/smoke"
LD_LIBRARY_PATH="$lib" "$DIANMO_CACHE/smoke" "$DIANMO_CACHE/model" \
  "$DIANMO_CACHE"/sherpa-onnx-qwen3-asr-*/test_wavs/cantonese.wav
```

## 验收记录

2026-12-17 开发版。移动端交互测试运行在模拟环境。发布前重新编译了 Android 四种 ABI 和 iOS 键盘扩展的共享组字模块，复用原开发包中未改动的主程序和语音组件。重新检查了签名、权限、包结构与模型文件，未在真机重新测试。Windows 便携包使用当前分支编译的主程序，另从同架构 v0.2.15 官方安装包提取 Rime 和预编译数据，原安装包 SHA-256 已与 GitHub 发行资产核对。

| 环境 | 已验证 |
|---|---|
| Linux 独立版，Ubuntu 24.04 AMD64 | 在隔离 Xvfb、D-Bus 和 AT-SPI 会话中，未运行 IBus。DEB 与 RPM 解包后、AppImage 以提取模式运行，均在外部 GTK 3 应用中验证了全拼“你好”、九键、空格滑动、退格连删、实体键盘接续、退格和移动光标、替换选区、收起恢复及密码框暂停。412 × 892 竖屏连续 20 轮全拼通过。另测写字板拼音与复制、登录自启开关、小键盘拖动。APT 模拟安装未引入输入法框架。未在 Fedora 实机安装 |
| Linux 独立版，Wayland | 无头 Sway 1.9，禁用 XWayland 和 IBus。虚拟指针点按 nihao 和候选，外部 GTK 3 输入框收到“你好”。未验证 GNOME、KDE、各类浏览器和沙箱应用 |
| Linux 独立版构建 | AMD64 和 ARM64 的 DEB、RPM、AppImage 在本机各构建两次，六份基础包的 SHA-256 分别一致。逐字节核对同一架构三个格式的可执行文件和词库，内容一致。ARM64 的 DEB 使用 QEMU 用户模式运行原生程序，在 Xvfb 中验证全拼、九键、跨应用上屏、实体按键、手势、收起恢复、密码框暂停、写字板复制、登录自启与拖动。模拟器对操作间隔做了加长处理。ARM64 未在桌面实机运行。RPM 包通过文件摘要校验，无发行签名 |
| Linux 兼容包 X11，Ubuntu 24.04 AMD64 | Xvfb、IBus 1.5.29、GTK 3。已验证基础包注册与选择、面板上下移动、点按全拼和实体键盘接续输入“你好中国”、九键、退格连删、空格滑动、收起和恢复、切换英文、密码框透传与取消组字。转发退格与方向键时 GTK 测试客户端会报告合成事件缺少 GdkDevice，编辑结果通过断言 |
| Linux 兼容包 Wayland，Sway 1.9 | 无头合成器、gtk-layer-shell 0.8.2、GTK 3 试打框。在 1024 × 768 横屏和 412 × 892 竖屏检查布局。虚拟键盘输入 nihao，虚拟指针点击“你好”后上屏，键盘保持原输入焦点。不代表 GNOME、KDE 或实体触摸屏已验证 |
| Linux 两种架构 | 基础包、语音进程均生成 AMD64 和 ARM64 DEB。AMD64 已做 APT 模拟安装依赖解析，ARM64 用 QEMU 验证共享组字模块及语音程序空输入退出。未在 ARM64 真机运行。AMD64 的真实模型通过公开录音管道测试，未使用实际麦克风 |
| Rust 与共享模块 | 工作区 220 项测试通过。独立 C 测试覆盖全拼、九键、候选消费、退格、原文、数字、模式切换和输入长度 |
| Android 12 x86_64 | 开启系统输入法，触屏选出“你好”，模拟外接键输入 zhongguo 加空格，最终为“你好中国”。语音版首次启动开关关闭、麦克风未授权。另用同一推理模块与运行库转写公开粤语 WAV |
| iPhone 17 Pro、iPad mini 模拟器，系统 26.5 | 从系统设置添加键盘，在主应用试打区切换到点墨。全拼和九键各输入一次“你好”。iPad 横屏另验证长按连删、英文 Shift、方向键和切换数字页插入字符，结果为 A2b |
| Windows | x64 和 ARM64 均构建了主程序、独立听写进程及模型包。本轮未能连接 Surface，未验证 Windows 新版运行效果 |
| 离线语音 | Linux x64 与 Android x86_64 成功转写模型自带的 cantonese.wav，部分词与参考文本不同。静音测试无结果。未验证实际麦克风到上屏的完整流程、低内存设备的峰值或中文识别准确率 |

iOS 开发包由 Darwin SDK 交叉链接，链接器对 iOS 支持给出警告。模拟器测试使用 Mac 上 Xcode 重新编译的基础版。两种签名状态的 IPA 均未在真机安装，语音版也未在 iOS 运行。Android 与 Windows 的其他架构通过构建不代表相应硬件通过实测。此处未发布应用商店或替换用户的日用输入法。

### iOS 分发签名验收

基础版与语音版均为 0.3.0（构建号 1），是同一应用的两个变体。签名包文件名以 `-AppStore.ipa` 结尾。主应用 `io.yzfly.dianmo` 和键盘扩展 `io.yzfly.dianmo.keyboard` 分别嵌入对应的 App Store 描述文件，使用 Apple Distribution 证书签名。重新解包后已核对代码签名、权限、证书及描述文件，词库和语音模型与未签名包一致。此次仅在 GitHub 发布，未提交 App Store Connect 或 TestFlight。

### 重跑 iPad 横屏测试

在简体中文的独立 iPad 模拟器中安装基础版，启用点墨，保证屏幕键盘可用。Mac 装好 XcodeGen 后，设置 `UDID` 为该模拟器编号，执行下列命令。测试只在点墨试打区输入内容。

```bash
mkdir -p target/keyboard-tests
cp mobile/ios/tests/* target/keyboard-tests/
cd target/keyboard-tests
xcodegen generate
xcodebuild -project Touch.xcodeproj -scheme Touch \
  -destination "platform=iOS Simulator,id=$UDID" -parallel-testing-enabled NO test
```
