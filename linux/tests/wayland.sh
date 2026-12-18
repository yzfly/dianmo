#!/usr/bin/env bash
set -euo pipefail
[[ $HOME == /tmp/dianmo-check.* && $WLR_BACKENDS == headless ]]
printf 'xwayland disable\noutput * resolution 1024x768\n' > "$HOME/sway.conf"
sway -c "$HOME/sway.conf" &
server=$!
trap 'kill "$server" ${daemon:-} ${client:-} 2>/dev/null || true' EXIT
for attempt in {1..50}; do
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [[ -S $socket ]]; then export WAYLAND_DISPLAY=${socket##*/}; break 2; fi
    done
    sleep .1
done
test -n "${WAYLAND_DISPLAY:-}"
ibus-daemon --panel=disable --config=disable --emoji-extension=disable --cache=none &
daemon=$!
sleep .5
ibus engine dianmo || test "$(ibus engine)" = dianmo
/usr/bin/python3 linux/tests/client.py &
client=$!
sleep .8
# Leave the virtual keyboard connected until the input context has focus.
wtype -s 700 -d 90 nihao -s 1500 -k space -s 500 &
keys=$!
sleep 1.65
grim "$HOME/desktop.png"
wait "$keys"
test "$(cat "$HOME/plain")" = 你好
# Confirm the bottom layer has a full-width panel, not a tiny GTK fallback.
# Only the fixture on this isolated display is captured.
cd "$HOME"
/usr/bin/python3 - <<'PY'
import gi
gi.require_version('GdkPixbuf', '2.0')
from gi.repository import GdkPixbuf

shot = GdkPixbuf.Pixbuf.new_from_file('desktop.png')
assert (shot.get_width(), shot.get_height()) == (1024, 768)
pixels = shot.get_pixels()
def rgb(x, y):
    start = y * shot.get_rowstride() + x * shot.get_n_channels()
    return pixels[start:start+3].hex()
assert rgb(154, 476) == '146b68', 'first candidate missing'
assert rgb(884, 726) == '146b68', 'enter key missing'
print('Wayland + IBus input and layer dimensions OK')
PY
