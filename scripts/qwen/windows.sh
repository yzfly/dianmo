#!/usr/bin/env bash
# Build a sidecar under dist for the corresponding Windows app.
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
    x64) arch=x86_64 ;;
    arm64) arch=aarch64 ;;
    *) echo "Usage: $0 x64|arm64" >&2; exit 2 ;;
esac
export DIANMO_CACHE=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
scripts/qwen/prepare.sh "$1"
lib="$DIANMO_CACHE/$1/lib"
dest="dist/$1/qwen3-asr"
mkdir -p "$dest"
"$arch-w64-mingw32-clang" -O2 -s -I"$DIANMO_CACHE" scripts/qwen/{windows,qwen}.c \
    "$lib/sherpa-onnx-c-api.lib" -lwinmm -o "$dest/dianmo-qwen.exe"
cp "$lib"/{sherpa-onnx-c-api,onnxruntime}.dll "$dest"
cp -r "$DIANMO_CACHE/model" "$dest/"
