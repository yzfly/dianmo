import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
common = dict(CFBundleDisplayName="点墨", CFBundleDevelopmentRegion="zh_CN",
              CFBundleInfoDictionaryVersion="6.0", CFBundleShortVersionString="0.3.0",
              CFBundleVersion="1", MinimumOSVersion="16.0", UIDeviceFamily=[1, 2],
              CFBundleSupportedPlatforms=[sys.argv[3]])
bundle = "io.yzfly.dianmo"
host = dict(common, CFBundleName="Dianmo", CFBundleExecutable="Dianmo",
            CFBundleIdentifier=bundle, CFBundlePackageType="APPL", UILaunchScreen={},
            UISupportedInterfaceOrientations=["UIInterfaceOrientation" + value for value in
                ("Portrait", "PortraitUpsideDown", "LandscapeLeft", "LandscapeRight")])
if sys.argv[2] == "voice":
    host["NSMicrophoneUsageDescription"] = "仅在你开始听写时录音，由 Qwen3-ASR 在本机识别。"
keyboard = dict(common, CFBundleName="Keyboard", CFBundleExecutable="Keyboard",
                CFBundleIdentifier=bundle + ".keyboard", CFBundlePackageType="XPC!",
                NSExtension=dict(NSExtensionPointIdentifier="com.apple.keyboard-service",
                    NSExtensionPrincipalClass="DianmoKeyboard",
                    NSExtensionAttributes=dict(IsASCIICapable=True, PrimaryLanguage="zh-Hans",
                        PrefersRightToLeft=False, RequestsOpenAccess=False)))
for path, info in [(app, host), (app / "PlugIns/Keyboard.appex", keyboard)]:
    (path / "Info.plist").write_bytes(plistlib.dumps(info))
