#!/usr/bin/env bash
# Build for the host by default. Set ARCH and CC for cross builds.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
case ${1:-basic} in basic|voice|ibus) ;; *) echo "usage: $0 [basic|voice|ibus]" >&2; exit 2 ;; esac
arch=${ARCH:-$(dpkg --print-architecture)}
case $arch in
    amd64) runtime=linux ;;
    arm64) runtime=linux-arm64 ;;
    *) echo "Unsupported architecture $arch" >&2; exit 2 ;;
esac
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1797465600}
export DIANMO_CACHE=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
version=0.2.15+linux1~dev1
out=$PWD/dist/linux
mkdir -p "$out" target
stage=$(mktemp -d "$PWD/target/lnx.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
package() {
    local name=$1 cpu=$2
    mkdir -p "$stage/$name/DEBIAN" "$stage/$name/usr/share/doc/$name"
    local doc=$stage/$name/usr/share/doc/$name
    if [[ $name == dianmo-qwen-model ]]; then
        printf '%s\n' 'Qwen3-ASR-0.6B (Qwen Team), sherpa-onnx int8 conversion' \
            'https://huggingface.co/Qwen/Qwen3-ASR-0.6B' > "$doc/copyright"
    else
        install -m644 LICENSE "$doc/copyright"
    fi
    if [[ $name == ibus-dianmo || $name == dianmo ]]; then
        echo 'Dictionary: iDvel/rime-ice (GPL-3.0) https://github.com/iDvel/rime-ice' >> "$doc/copyright"
    else
        if [[ $name == dianmo-qwen ]]; then
            echo 'sherpa-onnx, https://github.com/k2-fsa/sherpa-onnx (Apache-2.0)' >> "$doc/copyright"
            cat "$DIANMO_CACHE/onnx-LICENSE" >> "$doc/copyright"
            install -m644 "$DIANMO_CACHE/onnx-ThirdPartyNotices.txt" "$doc/"
        fi
        cat /usr/share/common-licenses/Apache-2.0 >> "$doc/copyright"
    fi
    cat > "$stage/$name/DEBIAN/control" <<CONTROL
Package: $name
Version: ${5:-$version}
Architecture: $cpu
Maintainer: Dianmo <noreply@users.noreply.github.com>
Section: utils
Priority: optional
Depends: $3
Description: $4
CONTROL
    if [[ $name == dianmo ]]; then
        echo 'Recommends: fonts-noto-cjk, libgtk-layer-shell0 (>= 0.6)' >> "$stage/$name/DEBIAN/control"
    elif [[ $name == ibus-dianmo ]]; then
        echo 'Recommends: fonts-noto-cjk, gir1.2-gtklayershell-0.1 (>= 0.6)' >> "$stage/$name/DEBIAN/control"
    fi
    find "$stage/$name" -type d -exec chmod 755 {} +
    dpkg-deb --root-owner-group -Zgzip -z2 --build "$stage/$name" "$stage/${name}_${cpu}.deb"
    mv "$stage/${name}_${cpu}.deb" "$out/"
}
compile() {
    "${CC:-cc}" ${CFLAGS:-} -O2 -Wall -Wextra -Werror -Wl,-z,relro,-z,now "$@"
}
if [[ ${1:-basic} == ibus ]]; then
    name=ibus-dianmo
    app=$stage/$name/usr
    bin=$app/libexec/dianmo
    mkdir -p "$bin"
    install -Dm644 linux/dianmo.xml "$app/share/ibus/component/dianmo.xml"
    install -Dm644 linux/io.yzfly.dianmo.gschema.xml "$app/share/glib-2.0/schemas/io.yzfly.dianmo.gschema.xml"
    install -Dm644 linux/dianmo.desktop "$app/share/applications/dianmo.desktop"
    install -Dm644 docs/assets/logo.png "$app/share/pixmaps/dianmo.png"
    install -m755 linux/{engine,settings}.py "$bin/"
    install -m644 linux/{panel,voice,keyboard}.py "$bin/"
    compile -shared -fPIC -Imobile/shared mobile/shared/keyboard.c linux/bridge.c -o "$bin/core.so"
    binary=$bin/core.so
else
    name=dianmo
    app=$stage/$name/usr
    bin=$app/libexec/dianmo-app
    mkdir -p "$bin"
    mkdir -p "$app/bin"
    ln -s ../libexec/dianmo-app/dianmo "$app/bin/dianmo"
    install -Dm644 linux/app.desktop "$app/share/applications/io.yzfly.Dianmo.Keyboard.desktop"
    install -Dm644 docs/assets/logo.png "$app/share/pixmaps/io.yzfly.Dianmo.Keyboard.png"
    binary=$bin/dianmo
    pc=${PKG_CONFIG:-pkg-config}
    cflags=$("$pc" --cflags gtk+-3.0 atspi-2 gtk-layer-shell-0)
    libs=$("$pc" --libs-only-L gtk+-3.0 atspi-2)
    # Only link our direct dependencies. Resolve layer-shell on Wayland at runtime.
    compile -O3 -flto -fno-plt -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
        -ffunction-sections -fdata-sections -Wl,--gc-sections,--as-needed -s \
        -Imobile/shared $cflags linux/native/*.c mobile/shared/keyboard.c \
        $libs ${LDFLAGS:-} -lgtk-3 -lgdk-3 -latspi -lgio-2.0 -lgobject-2.0 -lglib-2.0 -ldl -o "$binary"
fi
case "$arch:$(LC_ALL=C readelf -h "$binary" | grep Machine:)" in
    amd64:*X86-64*|arm64:*AArch64*) ;;
    *) echo "Check CC for ARCH=$arch" >&2; exit 1 ;;
esac
python3 mobile/shared/lexicon.py "$DIANMO_CACHE/dict.bin"
install -m644 "$DIANMO_CACHE/dict.bin" "$bin/"
if [[ $name == ibus-dianmo ]]; then
    package ibus-dianmo "$arch" "ibus (>= 1.5.27), ibus-gtk3, python3 (>= 3.9), python3-gi, gir1.2-ibus-1.0, gir1.2-gtk-3.0, libglib2.0-bin, libc6" "Dianmo Chinese touch keyboard and IBus engine"
else
    package dianmo "$arch" "libgtk-3-0 (>= 3.24), libatspi2.0-0 (>= 2.46), at-spi2-core, libglib2.0-0 (>= 2.68), libc6 (>= 2.34)" "Standalone Dianmo touch keyboard" "0.2.15+linux2~dev1"
fi
[[ ${1:-basic} == voice ]] || exit 0

scripts/qwen/prepare.sh "$runtime"
voice=$stage/dianmo-qwen/usr/libexec/dianmo/qwen
mkdir -p "$voice/lib"
libs=$DIANMO_CACHE/$runtime/lib
cp -a "$libs"/{libsherpa-onnx-c-api,libonnxruntime}.so* "$voice/lib/"
compile -Iscripts/qwen -I"$DIANMO_CACHE" scripts/qwen/qwen.c linux/worker.c \
    -L"$voice/lib" -Wl,-rpath-link,"$voice/lib" -Wl,-rpath,'$ORIGIN/lib' -lsherpa-onnx-c-api -o "$voice/worker"
package dianmo-qwen "$arch" "dianmo-qwen-model (= $version), pulseaudio-utils, libstdc++6, libgcc-s1, libc6" "Optional offline dictation worker for Dianmo" "${version}.1"
model=$stage/dianmo-qwen-model/usr/share/dianmo
mkdir -p "$model"
cp -a --reflink=auto "$DIANMO_CACHE/model" "$model/"
find "$model" -type f -exec chmod 644 {} +
package dianmo-qwen-model all "base-files" "Qwen3-ASR-0.6B int8 model for Dianmo (sherpa-onnx)"
