#!/usr/bin/python3
from itertools import count

import gi

gi.require_version('IBus', '1.0')
gi.require_version('Gtk', '3.0')
gi.require_version('Gdk', '3.0')
from gi.repository import Gdk, Gio, IBus
import keyboard as kb
import panel
import voice

text = IBus.Text.new_from_string
M = IBus.ModifierType
Purpose = IBus.InputPurpose
SPECIAL = {kb.DELETE: IBus.KEY_BackSpace, kb.ENTER: IBus.KEY_Return,
           kb.LEFT: IBus.KEY_Left, kb.RIGHT: IBus.KEY_Right}


class Engine(IBus.Engine):
    __gtype_name__ = 'DianmoEngine'

    def __init__(self, **kwargs):
        super().__init__(has_focus_id=True, **kwargs)
        self.state = kb.create()
        self.settings = Gio.Settings.new('io.yzfly.dianmo')
        self.changed = self.settings.connect('changed', self.preference)
        self.voice = voice.Voice(self.render, self.commit)
        self.layer = panel.backend()
        self.panel = None
        self.identified = False
        self.focused = self.private = self.inhibit = False
        self.monitor = None
        self.screen = Gdk.Screen.get_default()
        self.screen_handler = self.screen.connect('size-changed', self.screen_changed)
        self.offset = 0
        self.page_size = 5
        self.connect('destroy', self.cleanup)

    def screen_changed(self, *_):
        self.monitor = None
        self.render()

    def cleanup(self, *_):
        self.screen.disconnect(self.screen_handler)
        self.settings.disconnect(self.changed)
        self.voice.cancel()
        if self.panel:
            self.panel.destroy()
            self.panel = None

    def do_focus_in_id(self, path, client):
        if client.lower().startswith('fake'):
            self.do_focus_out()
            return
        self.identified = True
        self.focused = True
        self.render()

    def do_focus_out_id(self, path):
        self.do_focus_out()

    def do_focus_in(self):
        # During startup IBus can send FocusIn before querying FocusId.
        # Wait for a caret or a key before showing UI for an anonymous client.
        self.focused = True
        self.identified = False

    def do_focus_out(self):
        self.focused = False
        self.do_reset()
        self.private = self.inhibit = False

    def do_disable(self):
        self.do_focus_out()

    def do_reset(self):
        kb.key(self.state, '重输'.encode())
        self.offset = 0
        self.voice.cancel()
        self.render()

    def do_set_content_type(self, purpose, hints):
        self.private = (purpose in (Purpose.PASSWORD, Purpose.PIN)
                        or bool(hints & IBus.InputHints.PRIVATE))
        self.inhibit = bool(hints & IBus.InputHints.INHIBIT_OSK)
        self.do_reset()

    def do_set_cursor_location(self, x, y, w, h):
        if self.focused and not self.identified and (x or y or h):
            self.identified = True
            self.render()
        if self.layer == 'x11' and (x or y):
            monitor = Gdk.Display.get_default().get_monitor_at_point(x, y)
            if monitor != self.monitor:
                self.monitor = monitor
                self.render()

    def preference(self, *_):
        self.voice.cancel()
        self.offset = 0
        self.render()

    def hide_panel(self):
        self.settings.set_boolean('touch', False)

    def visible(self):
        return (self.focused and self.identified and not self.private and not self.inhibit and self.layer
                and self.settings.get_boolean('touch'))

    def voice_enabled(self):
        return self.visible() and self.settings.get_boolean('dictation') and voice.available()

    def dictate(self):
        if self.voice_enabled() and not kb.code(self.state):
            self.voice.press()

    def commit(self, value):
        if self.focused and not self.private and value:
            self.commit_text(text(value))

    def page_range(self):
        return range(self.offset, min(self.offset + self.page_size, kb.count(self.state)))

    def can_page(self, step):
        return 0 <= self.offset + step * self.page_size < kb.count(self.state)

    def page(self, step):
        if self.can_page(step):
            self.offset += step * self.page_size
            self.render()

    def do_page_up(self):
        self.page(-1)

    def do_page_down(self):
        self.page(1)

    def do_candidate_clicked(self, index, button, state):
        self.select(self.offset + index)

    def select(self, index):
        if self.focused and not self.private and index in self.page_range():
            self.apply(kb.pick(self.state, index))

    def tap(self, label):
        if self.focused and not self.private:
            self.voice.cancel()
            if label == '空格' and kb.count(self.state):
                self.select(self.offset)
            else:
                self.apply(kb.key(self.state, label.encode()))

    def apply(self, action):
        self.offset = 0
        if action == kb.TEXT:
            self.commit(kb.output(self.state).decode())
        elif action in SPECIAL:
            for flags in (0, M.RELEASE_MASK):
                self.forward_key_event(SPECIAL[action], 0, flags)
        self.render()

    def render(self):
        if self.panel and not self.visible():
            self.panel.hide()
        if not self.focused:
            return
        display = Gdk.Display.get_default()
        monitor = self.monitor or display.get_primary_monitor() or display.get_monitor(0)
        size = 3 if self.visible() and monitor.get_workarea().width < 600 else 5
        if size != self.page_size:
            self.page_size = size
            self.offset = 0
        code = kb.code(self.state).decode()
        self.update_preedit_text(text(code), len(code), bool(code))
        if self.visible():
            if not self.panel:
                self.panel = panel.Panel(self, self.layer)
            self.panel.update(monitor)
        if not self.visible() and kb.count(self.state):
            table = IBus.LookupTable.new(self.page_size, 0, True, False)
            for i in range(kb.count(self.state)):
                table.append_candidate(text(kb.choice(self.state, i).decode()))
            table.set_cursor_pos(self.offset)
            self.update_lookup_table(table, True)
        else:
            self.hide_lookup_table()

    def do_process_key_event(self, key, keycode, flags):
        if (not self.focused or self.private or flags & (M.RELEASE_MASK | M.FORWARD_MASK)):
            return False
        self.identified = True
        modifiers = flags & (M.CONTROL_MASK | M.MOD1_MASK | M.SUPER_MASK | M.META_MASK
                             | M.HYPER_MASK | M.MOD4_MASK | M.SHIFT_MASK | M.MOD5_MASK)
        if modifiers == (M.CONTROL_MASK | M.MOD1_MASK) and key in (IBus.KEY_k, IBus.KEY_K):
            self.settings.set_boolean('touch', not self.settings.get_boolean('touch'))
            return True
        if modifiers == (M.CONTROL_MASK | M.MOD1_MASK) and key in (IBus.KEY_j, IBus.KEY_J):
            self.tap('英' if kb.mode(self.state) == kb.PINYIN else '全拼')
            return True
        if self.voice.process:
            self.voice.cancel()
            self.render()
            if key == IBus.KEY_Escape:
                return True
        if modifiers:
            return False
        if kb.code(self.state):
            if key in (IBus.KEY_Page_Up, IBus.KEY_Page_Down):
                self.page(1 if key == IBus.KEY_Page_Down else -1)
                return True
            if key == IBus.KEY_space and kb.count(self.state):
                self.select(self.offset)
                return True
            command = {IBus.KEY_BackSpace: '⌫', IBus.KEY_Escape: '重输',
                       IBus.KEY_Return: '回车', IBus.KEY_KP_Enter: '回车',
                       IBus.KEY_space: '空格'}.get(key)
            if command:
                self.tap(command)
                return True
            if kb.mode(self.state) == kb.PINYIN and ord('1') <= key <= ord('5'):
                self.select(self.offset + key - ord('1'))
                return True
        if ((kb.mode(self.state) == kb.PINYIN and ord('a') <= key <= ord('z'))
                or (kb.mode(self.state) == kb.T9 and ord('2') <= key <= ord('9'))):
            self.tap(chr(key))
            return True
        if kb.code(self.state):
            if 32 <= key <= 126:
                self.tap(chr(key))
                return True
            if key in (IBus.KEY_Left, IBus.KEY_Right, IBus.KEY_Tab, IBus.KEY_Home, IBus.KEY_End):
                self.do_reset()
        return False


def main():
    IBus.init()
    bus = IBus.Bus()
    if not bus.is_connected():
        raise SystemExit('IBus 未启动')
    bus.connect('disconnected', lambda *_: IBus.quit())
    factory = IBus.Factory.new(bus.get_connection())
    # Factory.add_engine constructs the GObject in C, losing the Python
    # constructor's has-focus-id flag. We need the client ID to reject the
    # daemon's synthetic focus when, for example, GTK enters a password field.
    ids = count(1)

    def create_engine(_, name):
        if name == 'dianmo':
            return Engine(engine_name=name, connection=bus.get_connection(),
                          object_path=f'/org/freedesktop/IBus/Dianmo/{next(ids)}')

    factory.connect('create-engine', create_engine)
    bus.request_name('org.freedesktop.IBus.Dianmo', 0)
    IBus.main()


if __name__ == '__main__':
    main()
