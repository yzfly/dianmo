#include "keyboard.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static void type(Keyboard *k, const char *s) {
    for (; *s; ++s) {
        char key[] = {*s, 0};
        assert(dm_key(k, key) == DM_NONE);
    }
}
int main(int argc, char **argv) {
    assert(argc == 2);
    FILE *f = fopen(argv[1], "rb");
    assert(f);
    fseek(f, 0, SEEK_END);
    size_t size = ftell(f);
    rewind(f);
    void *buf = malloc(size);
    assert(buf && fread(buf, 1, size, f) == size);
    fclose(f);
    Keyboard k = {.dict = buf, .size = size};
    type(&k, "nihao");
    assert(dm_key(&k, "空格") == DM_TEXT && !strcmp(k.output, "你好"));
    type(&k, "zhongguo");
    assert(dm_pick(&k, 0) == DM_TEXT && !strcmp(k.output, "中国"));
    type(&k, "nihaoq");
    assert(dm_pick(&k, -1) == DM_NONE);
    assert(dm_pick(&k, 0) == DM_TEXT && !strcmp(k.output, "你好") && !strcmp(k.raw, "q"));
    assert(dm_key(&k, "⌫") == DM_NONE && dm_key(&k, "⌫") == DM_DELETE);
    dm_key(&k, "九键");
    type(&k, "64426");
    assert(dm_pick(&k, 0) == DM_TEXT && !strcmp(k.output, "你好"));
    dm_key(&k, "123");
    assert(dm_key(&k, "2") == DM_TEXT && !strcmp(k.output, "2"));
    dm_key(&k, "返回");
    assert(k.mode == DM_T9);
    dm_key(&k, "全拼");
    type(&k, "nihao");
    assert(dm_key(&k, "。") == DM_TEXT && !strcmp(k.output, "你好。"));
    type(&k, "abc");
    assert(dm_key(&k, "回车") == DM_TEXT && !strcmp(k.output, "abc"));
    type(&k, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
    assert(strlen(k.raw) == 32);
    dm_reset(&k, DM_ENGLISH);
    assert(!k.raw[0] && !k.count && !k.output[0]);
    dm_key(&k, "⇧");
    assert(dm_key(&k, "B") == DM_TEXT && k.mode == DM_ENGLISH && !strcmp(k.output, "B"));
    assert(dm_key(&k, "←") == DM_LEFT);
    free(buf);
    puts("Mobile keyboard OK");
}
