// Run from a disposable directory. No microphone, model or desktop needed.
#define DM_RECORDER "/proc/self/exe"
#define DM_WORKER "/proc/self/exe"
#define DM_MODEL "."
#include "../native/voice.c"
#include <stdio.h>
#include <unistd.h>

static int committed;
void panel_refresh(App *a) { (void)a; }
gboolean editor_write(App *a, int action, const char *value) {
    g_assert_true(allowed(a));
    g_assert_cmpint(action, ==, DM_TEXT);
    g_assert_cmpstr(value, ==, "离线测试");
    committed++;
    return TRUE;
}

static volatile sig_atomic_t interrupted;
static void stop(int sig) { (void)sig; interrupted = 1; }

#define WAIT_FOR(condition) do { \
    gint64 deadline = g_get_monotonic_time() + 3000000; \
    while (!(condition)) { \
        g_assert_true(g_get_monotonic_time() < deadline); \
        g_main_context_iteration(NULL, FALSE); \
        g_usleep(1000); \
    } \
} while (0)

static void start(App *a) {
    unlink("started");
    voice_press(a);
    g_assert_true(a->voice.phase == RECORDING && a->voice.timer);
    WAIT_FOR(g_file_test("started", G_FILE_TEST_EXISTS));
}

int main(int argc, char **argv) {
    if (argc > 1) {
        if (!strcmp(argv[1], "--raw")) {
            signal(SIGINT, stop);
            g_assert_true(g_file_set_contents("started", "", 0, NULL));
            while (!interrupted) g_usleep(1000);
            return fwrite("pcm!", 1, 4, stdout) == 4 ? 0 : 1;
        }
        char pcm[5] = {0};
        g_assert_cmpuint(fread(pcm, 1, sizeof pcm, stdin), ==, 4);
        g_assert_cmpstr(pcm, ==, "pcm!");
        g_usleep(60000);
        fputs("离线测试", stdout);
        return g_file_test("fail", G_FILE_TEST_EXISTS);
    }

    App a = {0};
    a.editor.node = (AtspiAccessible *)&a;
    g_assert_false(voice_installed());
    g_assert_true(g_file_set_contents("decoder.int8.onnx", "", 0, NULL));
    g_assert_true(voice_installed());
    voice_press(&a);
    g_assert_null(a.voice.child);
    a.enabled = a.editor.sensitive = TRUE;
    voice_press(&a);
    g_assert_null(a.voice.child);
    a.editor.sensitive = FALSE;
    start(&a);
    voice_cancel(&a);
    g_assert_true(!a.voice.child && !a.voice.timer && a.voice.phase == READY);
    start(&a);
    voice_press(&a);
    WAIT_FOR(a.voice.phase == DECODING);
    a.editor.generation++;
    WAIT_FOR(!a.voice.child);
    g_assert_cmpint(committed, ==, 0);
    start(&a);
    voice_press(&a);
    WAIT_FOR(a.voice.phase == DECODING);
    a.enabled = FALSE;
    WAIT_FOR(!a.voice.child);
    g_assert_cmpint(committed, ==, 0);
    a.enabled = TRUE;
    g_assert_true(g_file_set_contents("fail", "", 0, NULL));
    start(&a);
    voice_press(&a);
    WAIT_FOR(!a.voice.child);
    g_assert_true(a.voice.phase == RETRY && committed == 0);
    unlink("fail");
    start(&a);
    voice_press(&a);
    WAIT_FOR(!a.voice.child);
    g_assert_true(a.voice.phase == READY && committed == 1);
    puts("Native voice opt-in, password, cancel, stale focus, disable, failure and retry OK");
}
