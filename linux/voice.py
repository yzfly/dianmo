import signal
from pathlib import Path

from gi.repository import Gio, GLib

WORKER = Path(__file__).resolve().parent / 'qwen' / 'worker'
if not WORKER.is_file():
    WORKER = Path('/usr/libexec/dianmo/qwen/worker')
MODEL = Path('/usr/share/dianmo/model')
RECORDER = Path('/usr/bin/parec')


def available():
    return WORKER.is_file() and (MODEL / 'decoder.int8.onnx').is_file()


class Voice:
    """Each asynchronous completion must still own the current process."""
    def __init__(self, update, commit):
        self.update, self.commit = update, commit
        self.process = None
        self.timer = None
        self.label = '听写'

    def cancel(self):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = None
        if self.process:
            self.process.force_exit()
            self.process = None
        self.label = '听写'

    def press(self):
        if self.process:
            if self.label == '结束':
                self.stop()
            else:
                self.cancel()
        elif available():
            self.label = '结束'
            self.start([str(RECORDER), '--raw', '--format=s16le', '--rate=16000',
                        '--channels=1', '--latency-msec=50'], None)
            if self.process:
                self.timer = GLib.timeout_add(30000, self.expire)
        self.update()

    def expire(self):
        self.timer = None
        self.stop()
        self.update()
        return False

    def stop(self):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = None
        self.label = '取消'
        self.process.send_signal(signal.SIGINT)

    def start(self, argv, pcm):
        flags = Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE
        if pcm is not None:
            flags |= Gio.SubprocessFlags.STDIN_PIPE
        try:
            self.process = Gio.Subprocess.new(argv, flags)
            self.process.communicate_async(pcm, None, self.finished, pcm is None)
        except GLib.Error:
            self.cancel()
            self.label = '重试'

    def finished(self, process, result, recording):
        try:
            _, data, _ = process.communicate_finish(result)
        except GLib.Error:
            data = None
        if process != self.process:
            return
        stopped = self.label == '取消'
        self.process = None
        self.cancel()
        if not data or not data.get_size():
            self.label = '重试'
        elif recording and stopped:
            self.label = '取消'
            self.start([str(WORKER), str(MODEL)], GLib.Bytes.new(data.get_data()[:960000]))
        elif not recording and process.get_successful():
            self.commit(data.get_data().decode('utf-8'))
        else:
            self.label = '重试'
        self.update()
