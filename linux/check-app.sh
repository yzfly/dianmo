#!/usr/bin/env bash
# Regression against the external application. No desktop input daemon.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d /tmp/dianmo-check.XXXXXXXX)
trap 'rm -rf "$dir"' EXIT
export HOME=$dir XDG_RUNTIME_DIR=$dir/run XDG_CONFIG_HOME=$dir/config XDG_CACHE_HOME=$dir/cache
mkdir -m700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY IBUS_ADDRESS IBUS_ADDRESS_FILE DBUS_SESSION_BUS_ADDRESS SWAYSOCK NO_AT_BRIDGE
export GTK_IM_MODULE=gtk-im-context-simple GDK_BACKEND=x11 GSETTINGS_BACKEND=memory
export DIANMO_FIXTURE=1
arch=$(dpkg --print-architecture)
case ${1:-deb} in
    deb|portrait|wayland)
        file="dist/linux/dianmo_$arch.deb"
        if dpkg-deb -f "$file" Depends | grep -Eiq 'ibus|fcitx|qwen|python'; then exit 1; fi
        dpkg-deb -x "$file" "$dir" ;;
    arm64)
        : "${DIANMO_ARM_ROOT:?Set DIANMO_ARM_ROOT to a trusted ARM64 root with GTK 3 and AT-SPI installed}"
        test -f "$DIANMO_ARM_ROOT/lib/ld-linux-aarch64.so.1"
        command -v qemu-aarch64 >/dev/null
        dpkg-deb -x dist/linux/dianmo_arm64.deb "$dir"
        export DIANMO_EMULATED=1 ;;
    rpm)
        rpm2cpio dist/linux/dianmo-0.2.15-0.2.linux."$(uname -m)".rpm | (cd "$dir" && cpio -idm --quiet) ;;
    appimage)
        export APPIMAGE_EXTRACT_AND_RUN=1
        export DIANMO_PROGRAM=$PWD/dist/linux/Dianmo-$(uname -m).AppImage ;;
    *) echo 'usage: linux/check-app.sh [deb|rpm|appimage|portrait|wayland|arm64]' >&2; exit 2 ;;
esac
if [[ ${1:-deb} != appimage ]]; then
    export DIANMO_PROGRAM=$dir/usr/bin/dianmo
    test -x "$dir/usr/bin/dianmo"
    if [[ ${1:-} == arm64 ]]; then export DIANMO_PROGRAM=$dir/usr/libexec/dianmo-app/dianmo; fi
    test ! -e "$dir/usr/libexec/dianmo-app/qwen"
    test ! -e "$dir/usr/share/ibus"
fi
if [[ ${1:-deb} == wayland ]]; then
    export GDK_BACKEND=wayland WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1
    export WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
    dbus-run-session -- bash linux/tests/wayland-app.sh
    exit
fi
screen=1024x768
if [[ ${1:-deb} == portrait ]]; then screen=412x892; fi
xvfb-run -a -s "-screen 0 ${screen}x24" dbus-run-session -- bash linux/tests/standalone.sh "$screen"
