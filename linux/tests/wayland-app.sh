#!/usr/bin/env bash
set -euo pipefail
[[ $HOME == /tmp/dianmo-check.* && $WLR_BACKENDS == headless && $XDG_RUNTIME_DIR == "$HOME/run" ]]
pin=c11408942e2fb54d41dadb84cdf844331076ae11
curl -fsSL --retry 2 "https://raw.githubusercontent.com/swaywm/wlr-protocols/$pin/unstable/wlr-virtual-pointer-unstable-v1.xml" -o "$HOME/pointer.xml"
echo "3ff6d540be0bc5228195bf072bde42117ea17945a5c2061add5d3cf97d6bb524  $HOME/pointer.xml" | sha256sum -c -
wayland-scanner client-header "$HOME/pointer.xml" "$HOME/pointer.h"
wayland-scanner private-code "$HOME/pointer.xml" "$HOME/pointer.c"
cc -Wall -Wextra -Werror -I"$HOME" "$HOME/pointer.c" linux/tests/tap.c -lwayland-client -o "$HOME/tap"
printf 'xwayland disable\noutput * resolution 1024x768\n' > "$HOME/sway.conf"
sway -c "$HOME/sway.conf" &
server=$!
trap 'kill ${keys:-} ${client:-} ${keyboard:-} "$server" 2>/dev/null || true' EXIT
for attempt in {1..50}; do
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [[ -S $socket ]]; then export WAYLAND_DISPLAY=${socket##*/}; break 2; fi
    done
    sleep .1
done
test -n "${WAYLAND_DISPLAY:-}"
"$DIANMO_PROGRAM" &
keyboard=$!
sleep .7
/usr/bin/python3 linux/tests/client.py &
client=$!
sleep .5
wtype -s 6000 &
keys=$!
sleep .4
"$HOME/tap"
sleep .4
test "$(cat "$HOME/plain")" = 你好
echo 'Standalone Wayland direct input OK'
