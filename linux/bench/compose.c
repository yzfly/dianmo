// Compare the historical standalone DEB's core with today's shared engine.
// Only use a trusted local baseline. Both engines read exactly the same index.
#define _POSIX_C_SOURCE 200809L
#include "keyboard.h"
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef int (*Key)(Keyboard *, const char *);

static uint32_t word(const uint8_t *p) {
    uint32_t result;
    memcpy(&result, p, 4);
    return result;
}

static void query(Keyboard *k, Key key, const char *code) {
    size_t n = strlen(code);
    assert(n && n < sizeof k->raw);
    dm_reset(k, code[0] < 'a' ? DM_T9 : DM_PINYIN);
    memcpy(k->raw, code, n - 1);
    k->raw[n - 1] = 0;
    key(k, code + n - 1);
}

static double clock_us(void) {
    struct timespec ts;
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts);
    return ts.tv_sec * 1e6 + ts.tv_nsec * 1e-3;
}

static double bench(Keyboard *k, Key key) {
    const char *keys[] = {"n","ni","nih","niha","nihao","shi","zhong","zhongguo",
                          "xiexie","shanghai","2","6","64","644","6442","64426"};
    double start = clock_us();
    for (int i = 0; i < 5000; ++i)
        for (size_t j = 0; j < sizeof keys / sizeof *keys; ++j)
            query(k, key, keys[j]);
    return (clock_us() - start) / (5000 * (sizeof keys / sizeof *keys));
}

int main(int argc, char **argv) {
    assert(argc == 3);
    void *old = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!old) { fprintf(stderr, "%s\n", dlerror()); return 1; }
    Key before = dlsym(old, "dm_key");
    assert(before);
    FILE *file = fopen(argv[2], "rb");
    assert(file && !fseek(file, 0, SEEK_END));
    long size = ftell(file);
    assert(size >= 4);
    rewind(file);
    uint8_t *data = malloc(size);
    assert(data && fread(data, 1, size, file) == (size_t)size);
    fclose(file);
    Keyboard a = {.dict = data, .size = size}, b = a;
    uint32_t n = word(data), checked = 0;
    assert(n && n <= (size-4)/4);
    const char *last = "";
    for (uint32_t i = 0; i < n; ++i) {
        size_t pos = 4 + (size_t)n * 4 + word(data + 4 + 4 * i);
        assert(pos < a.size && memchr(data + pos, 0, a.size - pos));
        const char *code = (const char *)data + pos;
        if (!strcmp(code, last)) continue;
        last = code;
        char probe[sizeof a.raw];
        for (int extra = 0; extra < 2; ++extra) {
            if (extra) {
                if (i % 31 || strlen(code) + 1 >= sizeof probe) break;
                snprintf(probe, sizeof probe, "%s%c", code, code[0] < 'a' ? '9' : 'z');
                code = probe;
            }
            query(&a, before, code);
            query(&b, dm_key, code);
            assert(a.count == b.count);
            for (int j = 0; j < a.count; ++j)
                assert(a.lengths[j] == b.lengths[j] && !strcmp(a.choices[j], b.choices[j]));
            ++checked;
        }
    }
    printf("%u records, %u equivalent queries\n", n, checked);
    for (int i = 0; i < 7; ++i) {
        double baseline, current;
        if (i%2) { current = bench(&b, dm_key); baseline = bench(&a, before); }
        else { baseline = bench(&a, before); current = bench(&b, dm_key); }
        printf("CPU us/query baseline %.3f native %.3f\n", baseline, current);
    }
    dlclose(old);
    free(data);
}
