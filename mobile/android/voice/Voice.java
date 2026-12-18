package io.yzfly.dianmo;

import android.Manifest;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Handler;
import android.os.Looper;
import android.view.inputmethod.InputConnection;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.Toast;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.Executors;
import java.util.concurrent.Executor;

final class Voice {
    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences("prefs", 0); }
    private static boolean allowed(Context c) {
        return prefs(c).getBoolean("qwen", false)
            && c.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
    }
    static void settings(Main host, LinearLayout page) {
        Switch toggle = new Switch(host);
        toggle.setText("启用离线听写 · Qwen3-ASR-0.6B\n仅点听写时录音，最长 30 秒。首次识别需约 1 GB 额外空间。");
        toggle.setChecked(prefs(host).getBoolean("qwen", false));
        toggle.setOnCheckedChangeListener((button, checked) -> {
            prefs(host).edit().putBoolean("qwen", checked).apply();
            if (checked && !allowed(host)) host.requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, 1);
        });
        page.addView(toggle);
    }
    private static native byte[] decode(String dir, float[] audio, int n);
    private static final Executor worker = Executors.newSingleThreadExecutor();
    private static final Handler ui = new Handler(Looper.getMainLooper());
    private static class Session { volatile boolean stop, cancelled, decoding; }
    private Session current;

    String label(Ime host) {
        if (!allowed(host)) return null;
        if (current == null) return "听写";
        return current.stop || current.decoding ? "取消" : "结束";
    }
    void cancel() {
        if (current != null) current.cancelled = true;
        current = null;
    }
    void toggle(Ime host) {
        if (!allowed(host)) { cancel(); host.render(); return; }
        if (current != null) {
            if (current.stop || current.decoding) cancel();
            else current.stop = true;
            host.render();
            return;
        }
        Session session = new Session();
        current = session;
        host.render();
        worker.execute(() -> {
            byte[] result = null;
            if (session.cancelled || !allowed(host)) return;
            try {
                float[] pcm = new float[16000 * 30];
                int n = capture(host, session, pcm);
                session.decoding = true;
                ui.post(() -> { if (current == session) host.render(); });
                if (n > 0 && !session.cancelled && allowed(host)) {
                    File model = unpack(host, session);
                    if (!session.cancelled && allowed(host)) {
                        System.loadLibrary("dianmo_voice");
                        result = decode(model.getAbsolutePath(), pcm, n);
                    }
                }
            } catch (IOException | RuntimeException | LinkageError ignored) {
                // No transcript, microphone data or fallback service in error paths.
            }
            final byte[] text = result;
            ui.post(() -> {
                if (current != session) return;
                current = null;
                host.render();
                if (!allowed(host) || !host.isInputViewShown()) return;
                InputConnection target = host.getCurrentInputConnection();
                if (text != null && target != null)
                    target.commitText(new String(text, StandardCharsets.UTF_8), 1);
                else Toast.makeText(host, "听写失败，请检查麦克风权限和可用空间", Toast.LENGTH_SHORT).show();
            });
        });
    }
    private static int capture(Ime host, Session session, float[] samples) throws IOException {
        int channel = AudioFormat.CHANNEL_IN_MONO;
        int format = AudioFormat.ENCODING_PCM_16BIT;
        int min = AudioRecord.getMinBufferSize(16000, channel, format);
        if (min <= 0) throw new IOException();
        AudioRecord mic = new AudioRecord(MediaRecorder.AudioSource.MIC, 16000, channel, format, Math.max(min, 8192));
        try {
            mic.startRecording();
            short[] block = new short[1024];
            int n = 0;
            while (!session.cancelled && !session.stop && allowed(host) && n < samples.length) {
                int got = mic.read(block, 0, Math.min(samples.length - n, block.length));
                if (got <= 0) throw new IOException();
                for (int i = 0; i < got; ++i) samples[n++] = block[i] / 32768f;
            }
            return n;
        } finally { mic.release(); }
    }
    private static File unpack(Context host, Session session) throws IOException {
        File dest = new File(host.getNoBackupFilesDir(), "qwen-20260325");
        for (String name : new String[]{"conv_frontend.onnx", "encoder.int8.onnx", "decoder.int8.onnx",
                "tokenizer/merges.txt", "tokenizer/vocab.json", "tokenizer/tokenizer_config.json"}) {
            File file = new File(dest, name);
            if (file.isFile()) continue;
            file.getParentFile().mkdirs();
            File tmp = new File(dest, "install.tmp");
            try (InputStream in = host.getAssets().open("model/" + name);
                 OutputStream out = new FileOutputStream(tmp)) {
                byte[] buffer = new byte[262144];
                int n;
                while ((n = in.read(buffer)) >= 0) {
                    if (session.cancelled || !allowed(host)) throw new IOException();
                    out.write(buffer, 0, n);
                }
            }
            if (!tmp.renameTo(file)) throw new IOException();
        }
        return dest;
    }
}
