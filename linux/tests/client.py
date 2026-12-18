"""Only synthetic fixture text from a private display is observed."""
import os
from pathlib import Path
import gi

gi.require_version('Gtk', '3.0')
from gi.repository import Gtk

root = Path.home()
if (root.parent != Path('/tmp') or not root.name.startswith('dianmo-check.')
        or (os.environ.get('DIANMO_FIXTURE') != '1' and
            os.environ.get('IBUS_COMPONENT_PATH') != str(root / 'usr/share/ibus/component'))):
    raise SystemExit('Use linux/check.sh in an isolated test session')

window = Gtk.Window(title='Dianmo fixture')
box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
window.add(box)
for name in ('plain', 'secret'):
    entry = Gtk.Entry()
    entry.set_size_request(500, 70)
    if name == 'secret':
        entry.set_visibility(False)
        entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
    entry.connect('changed', lambda e, dest: dest.write_text(e.get_text()), root / name)
    box.add(entry)
# In Xvfb the window manager is simulated by xdotool. Start on a
# non-editable widget so the test click always generates a real focus event,
# even if initial focus is assigned before the accessibility bridge is up.
if os.environ.get('DIANMO_FIXTURE') == '1' and os.environ.get('GDK_BACKEND') == 'x11':
    idle = Gtk.Button(label='fixture')
    box.add(idle)
    idle.grab_focus()
window.show_all()
Gtk.main()
