#!/usr/bin/env bash
# iPhone/iPad unsigned device IPA, or arm64 simulator with SIMULATOR=1.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DIANMO_CACHE=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
cache=$DIANMO_CACHE
variant=basic
case "${1:-}" in
    --qwen) variant=voice; scripts/qwen/prepare.sh ios ;;
    "") ;;
    *) exit 2 ;;
esac
platform=iPhoneOS
triple=arm64-apple-ios16.0
slice=ios-arm64
if [[ ${SIMULATOR:-0} == 1 ]]; then
    platform=iPhoneSimulator
    triple+=-simulator
    slice=ios-arm64_x86_64-simulator
fi
work="$PWD/target/$platform-$variant"
app="$work/Payload/Dianmo.app"
ext="$app/PlugIns/Keyboard.appex"
rm -rf "$work"
mkdir -p "$ext" dist
python3 mobile/ios/plist.py "$app" "$variant" "$platform"
python3 mobile/shared/lexicon.py "$cache/dict.bin"
cp "$cache/dict.bin" "$ext/"
if [[ $(uname) == Darwin ]]; then
    sdk=$(xcrun --sdk "$(echo "$platform" | tr A-Z a-z)" --show-sdk-path)
    cc=(xcrun clang)
else
    root=${DARWIN_SDK:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}
    sdk="$root/Developer/Platforms/$platform.platform/Developer/SDKs/$platform.sdk"
    cc=(clang -fuse-ld=lld --ld-path="$root/toolset/bin/ld64.lld" -nostdlib -lSystem -lobjc)
fi
cc+=(-target "$triple" -isysroot "$sdk" -O2 -fobjc-arc -fblocks -framework UIKit -framework Foundation -framework CoreGraphics)
"${cc[@]}" -fapplication-extension -Wl,-e,_NSExtensionMain -Imobile/shared mobile/ios/Keyboard.m \
    mobile/shared/keyboard.c -framework QuartzCore -o "$ext/Keyboard"
if [[ $variant == voice ]]; then
    if [[ $(uname) != Darwin ]]; then
        rt=ios
        if [[ $platform == iPhoneSimulator ]]; then rt=iossim; fi
        libs=("$root"/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/clang/*/lib/darwin/libclang_rt.$rt.a)
        cc+=("${libs[0]}")
    fi
    cp -R "$cache/model" "$app/"
    cc+=(-DDIANMO_QWEN -I"$cache" -Iscripts/qwen mobile/ios/Voice.m scripts/qwen/qwen.c
        -F"$cache/ios/sherpa-onnx.xcframework/$slice" -F"$cache/ios/onnxruntime.xcframework/$slice"
        -framework SherpaOnnxC -framework onnxruntime -framework AVFoundation -framework AudioToolbox
        -framework Accelerate -framework CoreML -framework CoreFoundation -lc++ -lz)
fi
"${cc[@]}" mobile/ios/App.m -framework QuartzCore -o "$app/Dianmo"
if [[ $platform == iPhoneSimulator ]]; then
    echo "$app"
else
    out="$PWD/dist/Dianmo-$variant-unsigned.ipa"
    rm -f "$out"
    (cd "$work" && zip -q -r -1 "$out" Payload)
    ls -lh "$out"
fi
