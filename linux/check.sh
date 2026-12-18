#!/usr/bin/env bash
# Test the actual .deb without installing it or touching the desktop's IBus.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d /tmp/dianmo-check.XXXXXXXX)
trap 'rm -rf "$dir"' EXIT
export HOME=$dir XDG_RUNTIME_DIR=$dir/run XDG_CONFIG_HOME=$dir/config XDG_CACHE_HOME=$dir/cache
mkdir -m700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY IBUS_ADDRESS IBUS_ADDRESS_FILE DBUS_SESSION_BUS_ADDRESS SWAYSOCK
export NO_AT_BRIDGE=1 GSETTINGS_BACKEND=keyfile GDK_BACKEND=x11 GTK_IM_MODULE=ibus
export IBUS_COMPONENT_PATH=$dir/usr/share/ibus/component
export GSETTINGS_SCHEMA_DIR=$dir/usr/share/glib-2.0/schemas
dpkg-deb -x "dist/linux/ibus-dianmo_$(dpkg --print-architecture).deb" "$dir"
test ! -e "$dir/usr/libexec/dianmo/qwen"
test ! -e "$dir/usr/share/dianmo/model"
sed -i "s|/usr/|$dir/usr/|g" "$IBUS_COMPONENT_PATH/dianmo.xml"
glib-compile-schemas --strict "$GSETTINGS_SCHEMA_DIR"
/usr/bin/python3 -B linux/tests/check_voice.py
case ${1:-x11} in
    x11) xvfb-run -a -s '-screen 0 1024x768x24' dbus-run-session -- bash linux/tests/x11.sh ;;
    wayland)
        export GDK_BACKEND=wayland WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1
        export WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
        dbus-run-session -- bash linux/tests/wayland.sh ;;
    *) echo "usage: $0 [x11|wayland]" >&2; exit 2 ;;
esac
