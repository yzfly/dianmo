#!/usr/bin/env bash
# Usage: mobile/android/build.sh [--qwen]. Produces a development-signed APK.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DIANMO_CACHE=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
cache=$DIANMO_CACHE
sdk=${ANDROID_HOME:-$HOME/android-sdk}
ndk=${ANDROID_NDK_HOME:-$(ls -d "$sdk"/ndk/* | sort -V | tail -1)}
clang="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin"
tools="$sdk/build-tools/36.0.0"
jar="$sdk/platforms/android-35/android.jar"
src=mobile/android
variant=basic
case "${1:-}" in
    --qwen) variant=voice; scripts/qwen/prepare.sh android ;;
    "") ;;
    *) exit 2 ;;
esac
work="$PWD/target/android-$variant"
out="$PWD/dist/Dianmo-$variant.apk"
mkdir -p dist "$cache"
rm -rf "$work"
mkdir -p "$work"/{classes,dex,assets}
python3 mobile/shared/lexicon.py "$cache/dict.bin"
cp "$cache/dict.bin" "$work/assets/"
cp "$src/AndroidManifest.xml" "$work/"
if [[ $variant == voice ]]; then
    sed -i 's|<!-- VOICE_PERMISSION -->|<uses-permission android:name="android.permission.RECORD_AUDIO"/>|' "$work/AndroidManifest.xml"
    cp -r "$cache/model" "$work/assets/"
fi
for arch in arm64-v8a:aarch64 x86_64:x86_64 armeabi-v7a:armv7a x86:i686; do
    abi=${arch%:*}
    triple=${arch#*:}-linux-android
    if [[ $abi == armeabi-v7a ]]; then triple+=eabi; fi
    lib="$work/lib/$abi"
    mkdir -p "$lib"
    cc=("$clang/${triple}26-clang" -shared -fPIC -O2 -Wl,-z,max-page-size=16384 -Wl,--no-undefined)
    "${cc[@]}" -Imobile/shared "$src/keyboard_jni.c" mobile/shared/keyboard.c -landroid -o "$lib/libdianmo.so"
    if [[ $variant == voice ]]; then
        cp "$cache/android/jniLibs/$abi"/{libonnxruntime,libsherpa-onnx-c-api}.so "$lib"
        "${cc[@]}" -I"$cache" -Iscripts/qwen "$src/voice/qwen_jni.c" scripts/qwen/qwen.c \
            -L"$lib" -lsherpa-onnx-c-api -o "$lib/libdianmo_voice.so"
    fi
done
"$tools/aapt2" compile --dir "$src/res" -o "$work/resources.zip"
"$tools/aapt2" link -I "$jar" --manifest "$work/AndroidManifest.xml" -o "$work/unsigned.apk" "$work/resources.zip"
javac -source 8 -target 8 -encoding UTF-8 -classpath "$jar" -d "$work/classes" "$src"/src/io/yzfly/dianmo/*.java "$src/$variant/Voice.java"
"$tools/d8" --min-api 26 --lib "$jar" --output "$work/dex" "$work"/classes/io/yzfly/dianmo/*.class
(cd "$work" && zip -q -0 -r unsigned.apk assets lib && zip -q -j unsigned.apk dex/classes.dex)
"$tools/zipalign" -f -P 16 4 "$work/unsigned.apk" "$work/aligned.apk"
# Keep the development key across cargo clean and separate from distribution files.
key=${DIANMO_DEBUG_KEY:-"$HOME/.local/share/dianmo-dev/debug.jks"}
if [[ ! -e "$key" ]]; then
    mkdir -p -m 700 "$(dirname "$key")"
    (umask 077
    keytool -genkeypair -keystore "$key" -alias debug -keyalg RSA -keysize 2048 \
        -validity 3650 -storepass android -keypass android -dname "CN=Dianmo development")
fi
"$tools/apksigner" sign --ks "$key" --ks-pass pass:android --out "$out" "$work/aligned.apk"
"$tools/apksigner" verify "$out"
"$tools/aapt" dump permissions "$out"
ls -lh "$out"
