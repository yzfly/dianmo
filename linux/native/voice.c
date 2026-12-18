#include "app.h"
#include <signal.h>

#ifndef DM_RECORDER
#define DM_RECORDER "/usr/bin/parec"
#define DM_WORKER "/usr/libexec/dianmo/qwen/worker"
#define DM_MODEL "/usr/share/dianmo/model"
#endif

gboolean voice_installed(void) {
    return g_file_test(DM_WORKER, G_FILE_TEST_IS_EXECUTABLE) &&
           g_file_test(DM_MODEL "/decoder.int8.onnx", G_FILE_TEST_IS_REGULAR);
}

const char *voice_label(const App *a) {
    static const char *names[] = {"听写", "结束", "取消", "取消", "重试"};
    return names[a->voice.phase];
}

static void stop_timer(Voice *v) {
    if (v->timer) {
        g_source_remove(v->timer);
        v->timer = 0;
    }
}

void voice_cancel(App *a) {
    Voice *v = &a->voice;
    stop_timer(v);
    if (v->child) {
        g_subprocess_force_exit(v->child);
        g_clear_object(&v->child);
    }
    v->phase = READY;
}

static gboolean allowed(const App *a) {
    return a->enabled && a->editor.node && !a->editor.sensitive &&
           !a->settings && !a->panel.collapsed;
}

static void finished(GObject *source, GAsyncResult *result, gpointer data) {
    App *a = data;
    Voice *v = &a->voice;
    GSubprocess *child = G_SUBPROCESS(source);
    g_autoptr(GBytes) output = NULL;
    gboolean ok = g_subprocess_communicate_finish(child, result, &output, NULL, NULL);
    if (child != v->child) return;
    stop_timer(v);
    g_clear_object(&v->child);
    gsize size = output ? g_bytes_get_size(output) : 0;
    if (!allowed(a) || a->editor.generation != v->target) {
        v->phase = READY;
    } else if (ok && size && v->phase == STOPPING) {
        v->child = g_subprocess_new(G_SUBPROCESS_FLAGS_STDIN_PIPE | G_SUBPROCESS_FLAGS_STDOUT_PIPE |
                                    G_SUBPROCESS_FLAGS_STDERR_SILENCE, NULL, DM_WORKER, DM_MODEL, NULL);
        v->phase = v->child ? DECODING : RETRY;
        if (v->child) {
            g_autoptr(GBytes) pcm = g_bytes_new_from_bytes(output, 0, MIN(size, 960000u));
            g_subprocess_communicate_async(v->child, pcm, NULL, finished, a);
        }
    } else if (ok && size && v->phase == DECODING && g_subprocess_get_successful(child)) {
        g_autofree char *value = g_strndup(g_bytes_get_data(output, NULL), size);
        v->phase = g_utf8_validate(value, -1, NULL) && editor_write(a, DM_TEXT, value) ? READY : RETRY;
    } else v->phase = RETRY;
    panel_refresh(a);
}

static gboolean expire(gpointer data) {
    App *a = data;
    a->voice.timer = 0;
    voice_press(a);
    return G_SOURCE_REMOVE;
}

void voice_press(App *a) {
    Voice *v = &a->voice;
    if (!allowed(a) || a->kb.raw[0]) {
        voice_cancel(a);
    } else if (v->phase == RECORDING) {
        stop_timer(v);
        v->phase = STOPPING;
        g_subprocess_send_signal(v->child, SIGINT);
    } else if (v->child) {
        voice_cancel(a);
    } else if (voice_installed()) {
        v->target = a->editor.generation;
        v->child = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_SILENCE,
                                    NULL, DM_RECORDER, "--raw", "--format=s16le", "--rate=16000",
                                    "--channels=1", "--latency-msec=50", NULL);
        v->phase = v->child ? RECORDING : RETRY;
        if (v->child) {
            v->timer = g_timeout_add(30000, expire, a);
            g_subprocess_communicate_async(v->child, NULL, NULL, finished, a);
        }
    }
    panel_refresh(a);
}
