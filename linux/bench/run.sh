#!/usr/bin/env bash
# Compare real DEB payloads on a disposable desktop, never the user's session.
set -euo pipefail
cd "$(dirname "$0")/../.."
dir=$(mktemp -d /tmp/dianmo-perf.XXXXXXXX)
trap 'rm -rf "$dir"' EXIT
export HOME=$dir XDG_RUNTIME_DIR=$dir/run XDG_CONFIG_HOME=$dir/config XDG_CACHE_HOME=$dir/cache
mkdir -m700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY IBUS_ADDRESS IBUS_ADDRESS_FILE DBUS_SESSION_BUS_ADDRESS SWAYSOCK NO_AT_BRIDGE
export GTK_IM_MODULE=gtk-im-context-simple GDK_BACKEND=x11 GSETTINGS_BACKEND=memory
if [[ $# -eq 0 ]]; then set -- "dist/linux/dianmo_$(dpkg --print-architecture).deb"; fi
n=0
for file in "$@"; do
    n=$((n+1))
    dpkg-deb -x "$file" "$dir/$n"
done
xvfb-run -a -s '-screen 0 1024x768x24' dbus-run-session -- bash -c 'exec /usr/bin/python3 -B linux/bench/desktop.py "$@" > "$HOME/result.json"' _ "$@" >&2
cat "$dir/result.json"
