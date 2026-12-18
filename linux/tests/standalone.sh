#!/usr/bin/env bash
set -euo pipefail
[[ $HOME == /tmp/dianmo-check.* && $DIANMO_FIXTURE == 1 ]]
run=()
delay=0
if [[ ${DIANMO_EMULATED:-0} == 1 ]]; then
    root=$DIANMO_ARM_ROOT
    run=(qemu-aarch64 -L "$root" -E "LD_LIBRARY_PATH=$root/usr/lib/aarch64-linux-gnu:$root/lib/aarch64-linux-gnu")
    delay=.65
fi
"${run[@]}" "$DIANMO_PROGRAM" &
keyboard=$!
trap 'kill "$keyboard" ${client:-} 2>/dev/null || true' EXIT
timeout 25 xdotool search --sync --onlyvisible --name 点墨触屏键盘 >/dev/null
if [[ $delay != 0 ]]; then sleep 2; fi
/usr/bin/python3 linux/tests/client.py &
client=$!
timeout 6 xdotool search --sync --name 'Dianmo fixture' windowfocus
tap() {
    xdotool mousemove "$1" "$2" click 1
    if [[ $delay != 0 ]]; then sleep "$delay"; fi
}
expect() {
    for i in {1..25}; do
        if [[ $(cat "$HOME/${2:-plain}" 2>/dev/null || true) == "$1" ]]; then return; fi
        sleep .08
    done
    echo "expected $1, got $(cat "$HOME/${2:-plain}" || true)" >&2
    exit 1
}
visible() { xdotool search --onlyvisible --name 点墨触屏键盘 >/dev/null; }
sleep .3
tap 120 32
sleep .4
if [[ ${1:-} == 412x892 ]]; then
    tap 295 783; tap 306 642; tap 253 713; tap 25 713; tap 349 642
    xdotool search --onlyvisible --name 点墨触屏键盘 getwindowgeometry --shell | grep '^WIDTH=412$'
    tap 114 573
    expect 你好
    echo 'Standalone portrait direct input OK'
    exit
fi
# nihao with pointer taps, then real keyboard events sent to the client.
tap 736 672; tap 764 551; tap 627 614; tap 63 614; tap 866 551
tap 210 489
expect 你好
xdotool type --delay 55 abc
expect 你好abc
tap 950 672
expect 你好ab
tap 514 490
tap 258 735
tap 60 608
expect 你好aab
# Slide one position left on space, then check long-press stops on release.
xdotool mousemove 611 730 mousedown 1 sleep .1 mousemove 575 730 sleep .12 mouseup 1
tap 630 670
expect 你好abab
# Ensure at least two erases, independent of QEMU scheduling overhead.
xdotool mousemove 950 672 mousedown 1
for i in {1..120}; do
    value=$(cat "$HOME/plain")
    if [[ "$value" == 你好ab || "$value" == 你ab ]]; then break; fi
    sleep .02
done
xdotool mouseup 1
sleep .18
remaining=$(cat "$HOME/plain")
[[ "$remaining" == 你ab || "$remaining" == 你好ab ]]
sleep .2
expect "$remaining"
xdotool key ctrl+a
tap 630 670
expect b
tap 611 730
expect 'b '
tap 950 672
expect b
tap 255 735
tap 58 670
if [[ $delay != 0 ]]; then sleep 1; fi
tap 629 609; tap 121 610; tap 121 610; tap 366 550; tap 630 610
tap 210 489
expect b你好
# Collapsing doesn't change the system input source.
tap 920 488
if [[ $delay != 0 ]]; then sleep 1; fi
sleep .2
if visible; then exit 1; fi
tap 969 719
sleep .25
visible
tap 113 103
sleep .35
if visible; then exit 1; fi
xdotool type --delay 50 private
expect private secret
tap 98 32
sleep .35
visible
expect b你好
test ! -e "$XDG_CONFIG_HOME/dianmo/keyboard.json"
echo 'Standalone direct input, hardware keys, selection, T9, hiding and privacy OK'
# Verify local physical-key composition, explicit copy and settings persistence.
tap 304 731 # return from T9 to full pinyin
tap 987 432
timeout 12 xdotool search --sync --name 点墨设置 windowfocus
sleep .3
if [[ $delay != 0 ]]; then sleep 1; fi
xdotool type --delay 100 nihao
xdotool key space
if [[ $delay != 0 ]]; then sleep 1; fi
sleep .2
tap 52 232
/usr/bin/python3 - <<'PY'
import gi
gi.require_version('Gtk', '3.0')
gi.require_version('Gdk', '3.0')
from gi.repository import Gdk, Gtk
assert Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD).wait_for_text() == '你好'
PY
tap 29 57
tap 29 84
sleep .3
test -f "$XDG_CONFIG_HOME/autostart/dianmo.desktop"
grep -q '"dictation": false' "$XDG_CONFIG_HOME/dianmo/keyboard.json"
tap 29 84
test ! -f "$XDG_CONFIG_HOME/autostart/dianmo.desktop"
tap 311 230
sleep .35
xdotool search --onlyvisible --name 点墨触屏键盘 getwindowgeometry --shell | grep '^WIDTH=760$'
xdotool mousemove 190 429 mousedown 1 mousemove 225 310 sleep .2 mouseup 1
sleep .25
xdotool search --onlyvisible --name 点墨触屏键盘 getwindowgeometry --shell | grep -E '^Y=28[0-9]$'
echo 'Scratchpad, clipboard, autostart and dragging OK'
