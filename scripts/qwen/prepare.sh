#!/usr/bin/env bash
# Only invoked by an explicit voice build. Cache is outside the packaged files.
set -euo pipefail
cache=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
mkdir -p "$cache"
cd "$cache"
base=https://github.com/k2-fsa/sherpa-onnx/releases/download
digest() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
fetch() {
    if ! echo "$2  $1" | digest -c - >/dev/null 2>/dev/null; then
        curl -fsSL --retry 3 --connect-timeout 20 "$3" -o "$1.part"
        echo "$2  $1.part" | digest -c -
        mv "$1.part" "$1"
    fi
}
model=sherpa-onnx-qwen3-asr-0.6B-int8-2026-03-25
fetch model.tar.bz2 393f8a14e2f5fb96746aaab342997a40641001fbd5bf9592a080a8329178ee96 "$base/asr-models/$model.tar.bz2"
if [[ ! -f "$model/.ready" ]]; then
    tar xjf model.tar.bz2
    touch "$model/.ready"
fi
mkdir -p model/tokenizer
for file in conv_frontend.onnx encoder.int8.onnx decoder.int8.onnx tokenizer/{merges.txt,tokenizer_config.json,vocab.json}; do
    ln -f "$model/$file" "model/$file"
done
fetch c-api.h 2a1b95084be8fd1deb3228fcad2fd3f7f0258b64582f7402281ec174c7b7f4ce https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/v1.13.8/sherpa-onnx/c-api/c-api.h
case "$1" in
    android) pkg=android; hash=2ff63469a71cb6009aa2e3ed5f4a670f8abdcbe4bb9ffd23776afc792a6b4f44 ;;
    linux) pkg=linux-x64-shared-no-tts-lib; hash=bf2d998c8b07012cd5098f3b92673bc1333fd9b927767d7cb664be8190d8bc0b ;;
    linux-arm64) pkg=linux-aarch64-shared-cpu-lib; hash=fb98b80628a383909bf83626daca2e0d0ffc93bf1f7d222eaaa4282b388f072f ;;
    x64) pkg=win-x64-shared-MT-Release-no-tts-lib; hash=a1253e665c4f236119c443c8932a8acfca32a546c78c05962d483c9a0eae21b7 ;;
    arm64) pkg=win-arm64-shared-MT-Release-no-tts-lib; hash=99dfc042b3d8038cdada8f952faf09d4635c3707c174d2ecf4c16bd8c0e71feb ;;
    ios)
        fetch ios.zip 6b8e769cb153343270fdccbe92e3b3db0d1c421d67fa0989ab01fdf5b2fcf2de "$base/xcframework/sherpa-onnx-v1.13.8-ios-static.xcframework.zip"
        fetch ort.zip 2c2299acbb461d26d4bac4bc85985d40e7c7177ed6072703ae0846d88b0b4599 https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip
        unzip -oq ios.zip -d ios
        unzip -oq ort.zip -d ios
        exit ;;
    *) exit 2 ;;
esac
fetch "$pkg.tar.bz2" "$hash" "$base/v1.13.8/sherpa-onnx-v1.13.8-$pkg.tar.bz2"
if [[ $1 == linux || $1 == linux-arm64 ]]; then
    ort=https://raw.githubusercontent.com/microsoft/onnxruntime/v1.28.2
    fetch onnx-LICENSE 2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c "$ort/LICENSE"
    fetch onnx-ThirdPartyNotices.txt 0e07b95f3a8d6230037707c5c4a2b554d12c4cb67369669ac255635528ffcee2 "$ort/ThirdPartyNotices.txt"
fi
mkdir -p "$1"
tar xjf "$pkg.tar.bz2" -C "$1" --strip-components=1
