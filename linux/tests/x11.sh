#!/usr/bin/env bash
set -euo pipefail
[[ $HOME == /tmp/dianmo-check.* && $IBUS_COMPONENT_PATH == "$HOME/usr/share/ibus/component" ]]
ibus-daemon --panel=disable --config=disable --emoji-extension=disable --cache=none &
daemon=$!
trap 'kill "$daemon" ${client:-} 2>/dev/null || true' EXIT
sleep .5
test "$(gsettings get io.yzfly.dianmo dictation)" = false
ibus list-engine | grep 'dianmo -'
ibus engine dianmo || test "$(ibus engine)" = dianmo
/usr/bin/python3 linux/tests/client.py &
client=$!
timeout 6 xdotool search --sync --name 'Dianmo fixture' windowfocus
tap() { xdotool mousemove "$1" "$2" click 1; }
type_text() { xdotool type --delay 48 "$1"; }
expect() {
    local got
    for attempt in {1..20}; do
        sleep .08
        got=$(cat "$HOME/${2:-plain}" 2>/dev/null || true)
        if [[ $got == "$1" ]]; then return; fi
    done
    echo "expected $1, got $got" >&2
    exit 1
}
visible() { xdotool search --onlyvisible --name '点墨触屏键盘' >/dev/null; }
tap 130 30
sleep .4
visible
tap 92 490
sleep .2
xdotool search --onlyvisible --name '点墨触屏键盘' getwindowgeometry --shell | grep '^Y=0$'
tap 92 32
sleep .2
# Touch full spelling and select on the panel, then use the hardware keyboard.
tap 736 672; tap 764 551; tap 627 614; tap 63 614; tap 866 551
tap 210 489
expect 你好
type_text zhongguo
xdotool key space
expect 你好中国
# T9, backspace, English and cursor movement.
tap 65 670
type_text 64426
tap 715 735
expect 你好中国你好
tap 886 554
expect 你好中国你
tap 305 734
tap 242 733
tap 56 610; tap 625 672
expect 你好中国你ab
xdotool mousemove 610 732 mousedown 1 mousemove 577 732 sleep .15 mouseup 1
tap 56 610
expect 你好中国你aab
xdotool mousemove 961 673 mousedown 1 sleep .75 mouseup 1
sleep .1
[[ $(cat "$HOME/plain") != 你好中国你aab ]]
tap 243 733
xdotool key ctrl+a BackSpace
type_text ni
xdotool key Escape
type_text nihao
xdotool key 1
expect 你好
tap 935 490
sleep .25
if visible; then exit 1; fi
type_text zhongguo
xdotool key space
expect 你好中国
xdotool key ctrl+alt+j
type_text x
expect 你好中国x
xdotool key BackSpace ctrl+alt+j
expect 你好中国
xdotool key ctrl+alt+k
sleep .25
visible
type_text ni
tap 120 103
sleep .25
if visible; then exit 1; fi
type_text nihao
expect nihao secret
tap 130 30
sleep .25
visible
expect 你好中国
echo 'X11 + IBus input and privacy OK'
