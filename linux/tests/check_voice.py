"""Test the real Gio subprocess pipeline with synthetic input. No microphone."""
import sys
import tempfile
import time
from pathlib import Path

from gi.repository import GLib

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import voice


def wait(condition, seconds=5):
    deadline = time.monotonic() + seconds
    context = GLib.MainContext.default()
    while not condition():
        context.iteration(False)
        time.sleep(0.01)
        assert time.monotonic() < deadline, 'subprocess timeout'


with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    voice.RECORDER = root / 'record'
    voice.RECORDER.write_text('''#!/usr/bin/python3
import signal, sys
from pathlib import Path
signal.signal(signal.SIGINT, lambda *_: sys.exit(0))
src = Path(__file__).with_name("sample")
sys.stdout.buffer.write(src.read_bytes())
sys.stdout.buffer.flush()
src.with_name('ready').touch()
signal.pause()
''')
    voice.RECORDER.chmod(0o700)
    real = len(sys.argv) == 4
    if real:
        voice.WORKER, voice.MODEL, sample = map(lambda arg: Path(arg).resolve(), sys.argv[1:])
        (root / 'sample').write_bytes(sample.read_bytes())
    else:
        voice.MODEL = root
        (root / 'decoder.int8.onnx').touch()
        (root / 'sample').write_bytes(b'fixture')
        voice.WORKER = root / 'worker'
        voice.WORKER.write_text('#!/bin/sh\ncat\n')
        voice.WORKER.chmod(0o700)

    commits = []
    job = voice.Voice(lambda: None, commits.append)
    assert job.process is None
    job.press()
    wait((root / 'ready').exists)
    job.cancel()
    assert job.process is None and job.timer is None
    (root / 'ready').unlink()
    job.press()
    wait((root / 'ready').exists)
    job.press()
    wait(lambda: job.process is None, seconds=90)
    assert len(commits) == 1 and commits[0]
    if not real:
        assert commits == ['fixture']
    print('Voice stop, cancellation and pipe OK')
