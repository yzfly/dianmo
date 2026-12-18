#!/usr/bin/python3
import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gio, Gtk, Pango
import voice


def main():
    settings = Gio.Settings.new('io.yzfly.dianmo')
    window = Gtk.Window(title='点墨设置')
    window.set_default_size(460, 345)
    window.set_border_width(16)
    window.connect('destroy', Gtk.main_quit)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
    scroll = Gtk.ScrolledWindow()
    scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    scroll.add(box)
    window.add(scroll)

    def label(text):
        widget = Gtk.Label(label=text, xalign=0)
        widget.set_line_wrap(True)
        widget.set_line_wrap_mode(Pango.WrapMode.WORD_CHAR)
        widget.set_max_width_chars(32)
        return widget

    def note(text):
        box.add(label(text))

    def toggle(key, text, sensitive=True):
        row = Gtk.Box(spacing=8)
        row.pack_start(label(text), True, True, 0)
        switch = Gtk.Switch(valign=Gtk.Align.CENTER)
        settings.bind(key, switch, 'active', Gio.SettingsBindFlags.DEFAULT)
        switch.set_sensitive(sensitive)
        row.pack_end(switch, False, False, 0)
        box.add(row)

    note('在系统输入源中添加「中文 · 点墨 Dianmo」，切换后试打。')
    toggle('touch', '输入时显示触屏键盘')
    note('收起后可在这里恢复，也可按 Ctrl + Alt + K。')
    from panel import backend
    if backend() is None:
        note('当前桌面缺少 layer-shell 支持，请使用实体键盘。')
    box.add(Gtk.Separator())
    installed = voice.available()
    if not installed:
        settings.set_boolean('dictation', False)
    toggle('dictation', '离线听写 · Qwen3-ASR-0.6B', installed)
    note('点「听写」开始录音，再点「结束」识别，最长 30 秒。' if installed
         else '请先安装 dianmo-qwen 和 dianmo-qwen-model。')
    entry = Gtk.Entry()
    entry.set_placeholder_text('试试输入 nihao，再按空格')
    box.add(entry)
    window.show_all()
    entry.grab_focus()
    Gtk.main()


if __name__ == '__main__':
    main()
