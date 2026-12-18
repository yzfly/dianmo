"""Black-box benchmark: X server pixels for first paint, GTK signals for text."""
import ctypes as c
import hashlib
import json
import os
import platform
import select
import statistics
import subprocess
import sys
import time
from pathlib import Path

home = Path.home()
if not home.name.startswith('dianmo-perf.') or home.parent != Path('/tmp'):
    raise SystemExit('Use linux/bench/run.sh')


def fixture():
    import gi
    gi.require_version('Gtk', '3.0')
    from gi.repository import Gtk

    def changed(entry):
        stamp = time.monotonic_ns()
        print(stamp, entry.get_text(), flush=True)

    window = Gtk.Window(title='Dianmo timing fixture')
    entry = Gtk.Entry()
    entry.set_size_request(440, 60)
    entry.connect('changed', changed)
    # Move focus from a non-editable widget after both AT-SPI clients
    # have joined the private bus, rather than racing initial window mapping.
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    window.add(box)
    box.add(entry)
    button = Gtk.Button(label='fixture')
    box.add(button)
    button.grab_focus()
    window.show_all()
    Gtk.main()


if sys.argv[1] == '--fixture':
    fixture()
    raise SystemExit


def bind(lib, name, result, *args):
    fn = getattr(lib, name)
    fn.restype = result
    fn.argtypes = args
    return fn


x = c.CDLL('libX11.so.6')
xt = c.CDLL('libXtst.so.6')
ptr, num, word = c.c_void_p, c.c_int, c.c_ulong
display = bind(x, 'XOpenDisplay', ptr, c.c_char_p)(None)
root = bind(x, 'XDefaultRootWindow', word, ptr)(display)
image = bind(x, 'XGetImage', ptr, ptr, word, num, num, num, num, word, num)
pixel = bind(x, 'XGetPixel', word, ptr, num, num)
destroy = bind(x, 'XDestroyImage', num, ptr)
move = bind(xt, 'XTestFakeMotionEvent', num, ptr, num, num, num, word)
button = bind(xt, 'XTestFakeButtonEvent', num, ptr, num, num, word)
flush = bind(x, 'XFlush', num, ptr)
now = time.monotonic_ns


def primary_at(px, py):
    tile = image(display, root, px, py, 1, 1, -1, 2)
    color = pixel(tile, 0, 0)
    destroy(tile)
    return color == 0x146b68


def wait_pixel(px, py, wanted=True):
    deadline = now() + 4_000_000_000
    while primary_at(px, py) != wanted:
        if now() > deadline:
            raise RuntimeError(f'pixel {px} {py} did not change to {wanted}')
        time.sleep(.0005)
    return now()


def tap(px, py):
    move(display, 0, px, py, 0)
    button(display, 1, 1, 0)
    button(display, 1, 0, 0)
    flush(display)


def cpu(pid):
    fields = Path(f'/proc/{pid}/stat').read_text().rsplit(')', 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf('SC_CLK_TCK')


def memory(pid):
    rows = Path(f'/proc/{pid}/smaps_rollup').read_text().splitlines()
    return {k[:-1]: int(size) for k, size, *_ in map(str.split, rows)
            if k in ('Rss:', 'Pss:', 'Private_Dirty:')}


def run(program, count, idle):
    wait_pixel(888, 720, False)
    start = now()
    app = subprocess.Popen([program])
    client = None
    try:
        launch = (wait_pixel(888, 720) - start) / 1e6
        report = dict(launch_ms=launch)
        if not count:
            return report
        client = subprocess.Popen([sys.executable, __file__, '--fixture'], stdout=subprocess.PIPE)
        subprocess.run(['timeout', '5', 'xdotool', 'search', '--sync', '--onlyvisible',
                        '--name', 'Dianmo timing fixture', 'windowfocus'], check=True)
        time.sleep(.25)
        tap(90, 30)
        time.sleep(.35)
        paint, commit = [], []
        for i in range(count + 3):
            if i == 3:
                begin = cpu(app.pid)
            wait_pixel(175, 474, False)
            start = now()
            tap(736, 672)  # n
            tap(764, 551)  # i
            ready = wait_pixel(175, 474)
            for pos in [(627, 614), (63, 614), (866, 551)]:
                tap(*pos)
                time.sleep(.022 + .001 * ((i * 7) % 17))
            sent = now()
            tap(210, 489)
            if not select.select([client.stdout], [], [], 2)[0]:
                raise RuntimeError(f'no commit for phrase {i}')
            stamp, text = client.stdout.readline().decode().strip().split(' ', 1)
            if text != '你好' * (i + 1):
                raise RuntimeError(f'bad commit on phrase {i}')
            if i >= 3:
                paint.append((ready - start) / 1e6)
                commit.append((int(stamp) - sent) / 1e6)
            time.sleep(.022 + .001 * ((i * 7) % 17))
        active = cpu(app.pid) - begin
        time.sleep(.45)
        before = cpu(app.pid)
        quiet = now()
        time.sleep(idle)
        elapsed = (now() - quiet) / 1e9
        idle_used = cpu(app.pid) - before
        report.update(cpu_ms_phrase=active * 1000 / count, memory_kib=memory(app.pid),
                      idle_seconds=elapsed, idle_cpu_pct=idle_used * 100 / elapsed,
                      ni_paint_ms=paint, commit_ms=commit)
        return report
    finally:
        for proc in (client, app):
            if proc:
                proc.terminate()
                proc.wait(timeout=5)


programs = []
for i, arg in enumerate(sys.argv[1:], 1):
    base = home / str(i) / 'usr/libexec/dianmo-app'
    program = base / 'dianmo'
    if not program.exists():
        program = base / 'standalone.py'
    programs.append((program, dict(sha256=hashlib.sha256(Path(arg).read_bytes()).hexdigest(),
                                   filename=Path(arg).name, samples=[])))
# Exclude cold desktop bus/font-cache creation, then interleave the builds.
for program, _ in programs:
    run(program, 0, 0)
    time.sleep(.3)
rounds = int(os.getenv('ROUNDS', 15))
phrases = int(os.getenv('PHRASES', 32))
idle = float(os.getenv('IDLE', 5))
interval = int(os.getenv('BATCH_INTERVAL', 3))
if min(rounds, phrases, idle, interval) <= 0:
    raise SystemExit('ROUNDS, PHRASES, IDLE and BATCH_INTERVAL must be positive')
for n in range(rounds):
    for program, record in (programs if n % 2 == 0 else reversed(programs)):
        sample = run(program, phrases if n % interval == 0 else 0, idle)
        record['samples'].append(sample)
        print(n, record['filename'], round(sample['launch_ms'], 1), file=sys.stderr)
for _, record in programs:
    samples = record['samples']
    summary = {}
    for key in ('launch_ms', 'ni_paint_ms', 'commit_ms', 'cpu_ms_phrase', 'idle_cpu_pct'):
        values = [v for s in samples if key in s for v in
                  (s[key] if isinstance(s[key], list) else [s[key]])]
        summary[key] = [round(statistics.median(values), 3),
                        round(sorted(values)[(len(values) * 95 - 1) // 100], 3)]
    for key in ('Rss', 'Pss', 'Private_Dirty'):
        summary[key + '_KiB'] = statistics.median(s['memory_kib'][key] for s in samples if 'memory_kib' in s)
    record['summary'] = summary
    print(record['filename'], summary, file=sys.stderr)
print(json.dumps(dict(machine=platform.machine(), kernel=platform.release(),
                      ticks_per_second=os.sysconf('SC_CLK_TCK'), rounds=rounds,
                      phrases_per_batch=phrases, batch_interval=interval,
                      results=[record for _, record in programs]), indent=2))
