"""Non-activating on-screen keyboard, shared by the independent app and optional IBus engine."""
import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gdk, GLib, Gtk, Pango

import keyboard as kb


def backend():
    if 'X11' in Gdk.Display.get_default().__class__.__name__:
        return 'x11'
    try:
        gi.require_version('GtkLayerShell', '0.1')
        from gi.repository import GtkLayerShell
        if GtkLayerShell.is_supported():
            return GtkLayerShell
    except (ImportError, ValueError):
        pass
    return None


CSS = b"""
#dianmo { background: #e9eff4; color: #254253; }
#dianmo button {
  background: #ffffff; color: #183244; border: none; border-radius: 8px;
  box-shadow: 0 2px #cad5df; font: 19px "Noto Sans CJK SC", sans-serif;
  text-shadow: none; min-width: 0; min-height: 0; padding: 0;
}
#dianmo button.tool { background: #dae4ed; font-size: 15px; }
#dianmo button.tab { background: transparent; box-shadow: none; font-size: 17px; }
#dianmo button.code { color: #126962; background: #d1eae6; font-size: 16px; }
#dianmo button.primary { background: #146b68; color: white; }
#dianmo button:active { background: #9acbc8; color: #123b44; }
#dianmo button:disabled { color: #94a7b5; }
"""


class Panel(Gtk.Window):
    def __init__(self, engine, layer):
        super().__init__(title='点墨触屏键盘')
        self.engine = engine
        self.layer = layer
        self.at_top = False
        self.anchor = None
        self.set_name('dianmo')
        self.set_decorated(False)
        self.set_accept_focus(False)
        self.set_focus_on_map(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        if layer == 'window':
            self.set_decorated(True)
            self.set_skip_taskbar_hint(False)
            self.set_accept_focus(True)
        elif layer == 'x11':
            self.set_type_hint(Gdk.WindowTypeHint.DOCK)
            self.set_keep_above(True)
        else:
            layer.init_for_window(self)
            layer.set_layer(self, layer.Layer.TOP)
            layer.set_anchor(self, layer.Edge.BOTTOM, True)
            layer.set_keyboard_mode(self, layer.KeyboardMode.NONE)
        self.connect('delete-event', self.close_panel)
        self.connect('hide', self.cancel_hold)
        self.connect('configure-event', self.position)
        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, homogeneous=True)
        self.box.set_border_width(7)
        if hasattr(engine, 'toolbar'):
            self.outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
            self.outer.pack_start(engine.toolbar, False, False, 0)
            self.outer.pack_start(self.box, True, True, 0)
            self.add(self.outer)
        else:
            self.add(self.box)
        self.style = Gtk.CssProvider()
        self.style.load_from_data(CSS)
        self.layout = None
        self.timer = None
        self.held = None
        self.monitor = None

    def close_panel(self, *_):
        self.engine.hide_panel()
        return True

    def swap_edge(self):
        self.anchor = None
        self.at_top = not self.at_top
        if self.layer not in ('x11', 'window'):
            layer = self.layer
            layer.set_anchor(self, layer.Edge.BOTTOM, not self.at_top)
            layer.set_anchor(self, layer.Edge.TOP, self.at_top)
        self.engine.render()

    def position(self, *_):
        if self.layer == 'x11' and self.monitor:
            rect = self.monitor.get_workarea()
            width, height = self.get_size()
            x = rect.x + (rect.width - width) // 2
            y = rect.y if self.at_top else rect.y + rect.height - height
            if getattr(self.engine, 'floating', False):
                if self.anchor:
                    x = max(rect.x, min(self.anchor[0], rect.x + rect.width - width))
                    y = max(rect.y, min(self.anchor[1], rect.y + rect.height - height))
                else:
                    y += 22 if self.at_top else -22
            if self.get_position() != (x, y):
                self.move(x, y)
        return False

    def button(self, row, title, action, style='', width=0):
        button = Gtk.Button(label=title, can_focus=False)
        button.get_child().set_ellipsize(Pango.EllipsizeMode.END)
        button.set_size_request(width, -1)
        context = button.get_style_context()
        context.add_provider(self.style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        if style:
            context.add_class(style)
        row.pack_start(button, not width, True, 0)
        if title in ('⌫', '空格'):
            button.add_events(Gdk.EventMask.POINTER_MOTION_MASK | Gdk.EventMask.TOUCH_MASK)
            button.connect('touch-event', self.touch, title)
            button.connect('button-press-event', self.press, title)
            button.connect('motion-notify-event', self.slide)
            button.connect('button-release-event', self.release)
            button.connect('grab-broken-event', self.cancel_hold)
        else:
            button.connect('clicked', lambda _: action())
        return button

    def touch(self, button, event, title):
        if event.type == Gdk.EventType.TOUCH_BEGIN:
            self.press(button, event, title)
        elif event.type == Gdk.EventType.TOUCH_UPDATE:
            self.slide(button, event)
        elif event.type == Gdk.EventType.TOUCH_END:
            self.release(button, event)
        else:
            button.unset_state_flags(Gtk.StateFlags.ACTIVE)
            self.cancel_hold()
        return True

    def press(self, button, event, title):
        if event.type == Gdk.EventType.BUTTON_PRESS and event.button != 1:
            return False
        self.cancel_hold()
        self.held = title
        self.start_x = event.x_root
        self.moved = False
        if title == '⌫':
            self.timer = GLib.timeout_add(420, self.repeat)
        button.set_state_flags(Gtk.StateFlags.ACTIVE, False)
        return True

    def repeat(self):
        self.moved = True
        self.engine.tap('⌫')
        self.timer = GLib.timeout_add(75, self.repeat) if self.held else None
        return False

    def slide(self, _, event):
        if self.held == '空格' and not kb.code(self.engine.state):
            dx = event.x_root - self.start_x
            if abs(dx) >= 20:
                self.moved = True
                self.start_x = event.x_root
                self.engine.tap('→' if dx > 0 else '←')
        return False

    def release(self, button, event):
        button.unset_state_flags(Gtk.StateFlags.ACTIVE)
        title = self.held
        self.cancel_hold()
        if (title and not self.moved and 0 <= event.x < button.get_allocated_width()
                and 0 <= event.y < button.get_allocated_height()):
            self.engine.tap(title)
        return True

    def cancel_hold(self, *_):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = None
        self.held = None

    def build(self, width, height):
        self.cancel_hold()
        for child in self.box.get_children():
            child.destroy()
        self.get_style_context().add_provider(self.style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        engine = self.engine
        state = engine.state
        self.top = Gtk.Box(spacing=4)
        self.box.pack_start(self.top, True, True, 0)
        for n in range(4):
            row = Gtk.Box(homogeneous=True, spacing=5)
            self.box.pack_start(row, True, True, 0)
            for label in kb.row(state, n).decode().split():
                style = 'primary' if label == '回车' else 'tool' if label in (
                    '⌫', '123', '英', '中', '九键', '全拼', '重输', '返回', '符号', '⇧', '⇩') else ''
                self.button(row, label, lambda k=label: engine.tap(k), style)
        if hasattr(self.engine, 'toolbar'):
            height += 44
        self.set_size_request(width, height)
        if self.layer == 'x11':
            self.resize(width, height)
        self.set_default_size(width, height)

    def update(self, monitor):
        area = monitor.get_workarea()
        width = min(area.width, 1024)
        height = min(358, max(204, int(area.height * 0.41)))
        if getattr(self.engine, 'floating', False):
            width = min(760, max(min(width, 400), int(width * .77)))
            height = min(300, height)
        if monitor != self.monitor:
            self.monitor = monitor
            if self.layer not in ('x11', 'window'):
                self.layer.set_monitor(self, monitor)
        engine = self.engine
        state = engine.state
        layout = (width, height, kb.mode(state))
        if layout != self.layout:
            self.layout = layout
            self.build(width, height)
        for item in self.top.get_children():
            item.destroy()
        add = self.button
        top = self.top
        if kb.code(state):
            add(top, kb.code(state).decode(), lambda: engine.tap('回车'), 'code', min(130, width // 5))
            if kb.count(state):
                for index in engine.page_range():
                    add(top, kb.choice(state, index).decode(), lambda i=index: engine.select(i),
                        'primary' if index == engine.offset else 'tab')
                for title, step in [('‹', -1), ('›', 1)]:
                    b = add(top, title, lambda d=step: engine.page(d), 'tool', min(50, width // 10))
                    b.set_sensitive(engine.can_page(step))
            add(top, '清空', lambda: engine.tap('重输'), 'tool', min(64, width // 8))
        else:
            if self.layer != 'window':
                add(top, '移到底部' if self.at_top else '移到顶部', self.swap_edge, 'code')
            for label in ('符号', '←', '→'):
                add(top, label, lambda k=label: engine.tap(k), 'tab')
            if engine.voice_enabled():
                add(top, engine.voice.label, engine.dictate, 'primary')
            add(top, '收起', engine.hide_panel, 'tool')
        self.show_all()
        self.position()
