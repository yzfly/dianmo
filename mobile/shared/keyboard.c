#include "keyboard.h"
#include <string.h>

static const char *rows[][4] = {
    {"q w e r t y u i o p", "a s d f g h j k l", "九键 z x c v b n m ⌫", "123 英 ， 空格 。 回车"},
    {"， 2ABC 3DEF ⌫", "4GHI 5JKL 6MNO 。", "7PQRS 8TUV 9WXYZ 重输", "123 全拼 英 空格 回车"},
    {"q w e r t y u i o p", "a s d f g h j k l", "⇧ z x c v b n m ⌫", "123 中 , 空格 . 回车"},
    {"Q W E R T Y U I O P", "A S D F G H J K L", "⇩ Z X C V B N M ⌫", "123 中 , 空格 . 回车"},
    {"1 2 3 + -", "4 5 6 * /", "7 8 9 . ⌫", "返回 符号 0 空格 回车"},
    {"！ ？ ： ； 、 （ ） ～", "@ # $ % & _ = +", "《 》 “ ” ' / - ⌫", "返回 123 空格 回车"},
};
const char *dm_row(const Keyboard *k, int row) {
    return row >= 0 && row < 4 ? rows[k->mode][row] : "";
}

void dm_reset(Keyboard *k, int mode) {
    k->previous = DM_PINYIN;
    k->mode = mode >= DM_PINYIN && mode <= DM_SYMBOLS ? mode : DM_PINYIN;
    k->raw[0] = k->output[0] = 0;
    k->count = 0;
}

// Lexicon is generated at build time, never imported from user documents.
// Each offset references two consecutive NUL-terminated strings (code, text).
static uint32_t word(const uint8_t *p) {
    uint32_t n;
    memcpy(&n, p, sizeof(n)); // all supported mobile ABIs are little endian
    return n;
}
static const char *record(const Keyboard *k, uint32_t n, uint32_t i) {
    size_t pos = 4u + 4u * (size_t)n + word(k->dict + 4u + 4u * i);
    if (pos >= k->size) return NULL;
    const char *p = (const char *)k->dict + pos;
    const char *end = memchr(p, 0, k->size - pos);
    if (!end || !memchr(end + 1, 0, k->size - pos - (end + 1 - p))) return NULL;
    return p;
}

static void refresh(Keyboard *k) {
    k->count = 0;
    if (!k->raw[0] || !k->dict || k->size < 4) return;
    uint32_t n = word(k->dict);
    if (n > (k->size - 4) / 4) return;
    char code[sizeof(k->raw)];
    strcpy(code, k->raw);
    // An allocation-free, per-query set. Slots hold choice indices plus one,
    // so hash collisions can be checked against the original UTF-8 strings.
    _Static_assert(DM_MAX_CHOICES < 128, "candidate hash table load factor");
    uint8_t seen[256] = {0};
    uint32_t limit = n;
    // Prefer exact phrases. Shorter choices consume just the matching syllables.
    for (int len = (int)strlen(code); len > 0 && k->count < DM_MAX_CHOICES; --len) {
        code[len] = 0;
        uint32_t lo = 0, hi = limit;
        while (lo < hi) {
            uint32_t mid = lo + (hi - lo) / 2;
            const char *p = record(k, n, mid);
            if (!p) return;
            if (strcmp(p, code) < 0) lo = mid + 1;
            else hi = mid;
        }
        // Every shorter prefix sorts strictly before the current key.
        uint32_t end = limit;
        limit = lo;
        for (; lo < end && k->count < DM_MAX_CHOICES; ++lo) {
            const char *p = record(k, n, lo);
            if (!p || strcmp(p, code)) break;
            const char *text = p + len + 1;
            uint8_t slot = 0;
            for (const unsigned char *s = (const unsigned char *)text; *s; ++s)
                slot = (uint8_t)(slot * 33u + *s);
            while (seen[slot] && strcmp(text, k->choices[seen[slot] - 1])) ++slot;
            if (seen[slot]) continue;
            seen[slot] = (uint8_t)(k->count + 1);
            k->choices[k->count] = text;
            k->lengths[k->count++] = len;
        }
    }
}

static void append(Keyboard *k, const char *text) {
    size_t used = strlen(k->output);
    if (strlen(text) < sizeof(k->output) - used) strcpy(k->output + used, text);
}

static void consume(Keyboard *k, int index) {
    append(k, k->choices[index]);
    int skip = k->lengths[index];
    memmove(k->raw, k->raw + skip, strlen(k->raw + skip) + 1);
    refresh(k);
}

int dm_pick(Keyboard *k, int index) {
    k->output[0] = 0;
    if (index < 0 || index >= k->count) return DM_NONE;
    consume(k, index);
    return DM_TEXT;
}

#define IS(s) (strcmp(key, s) == 0)
int dm_key(Keyboard *k, const char *key) {
    k->output[0] = 0;
    size_t len = strlen(k->raw);
    if (IS("重输")) {
        k->raw[0] = 0;
        k->count = 0;
        return DM_NONE;
    }
    if (IS("⌫")) {
        if (!len) return DM_DELETE;
        k->raw[len - 1] = 0;
        refresh(k);
        return DM_NONE;
    }
    if (IS("回车") || IS("空格")) {
        if (!len && IS("回车")) return DM_ENTER;
        if (IS("空格") && k->count) return dm_pick(k, 0);
        append(k, len ? k->raw : " ");
        k->raw[0] = 0;
        k->count = 0;
        return DM_TEXT;
    }
    if ((k->mode == DM_PINYIN && key[0] >= 'a' && key[0] <= 'z' && !key[1]) ||
        (k->mode == DM_T9 && key[0] >= '2' && key[0] <= '9')) {
        if (len < sizeof(k->raw) - 1) {
            k->raw[len] = key[0];
            k->raw[len + 1] = 0;
            refresh(k);
        }
        return DM_NONE;
    }
    if (IS("收起")) { dm_reset(k, k->mode); return DM_HIDE; }
    if (IS("换键盘")) { dm_reset(k, k->mode); return DM_NEXT; }
    if (IS("听写")) return len ? DM_NONE : DM_MIC;

    // Keep pending text on punctuation and layout changes, including unfinished codes.
    while (k->count) consume(k, 0);
    append(k, k->raw);
    k->raw[0] = 0;
    if (IS("123") || IS("符号")) {
        if (k->mode < DM_NUMBERS) k->previous = k->mode;
        k->mode = IS("123") ? DM_NUMBERS : DM_SYMBOLS;
    } else if (IS("返回")) k->mode = k->previous;
    else if (IS("全拼") || IS("中")) k->mode = DM_PINYIN;
    else if (IS("九键")) k->mode = DM_T9;
    else if (IS("英") || IS("⇩")) k->mode = DM_ENGLISH;
    else if (IS("⇧")) k->mode = DM_UPPER;
    else if (IS("←") || IS("→")) {
        if (!len) return IS("←") ? DM_LEFT : DM_RIGHT;
    } else {
        append(k, key);
        if (k->mode == DM_UPPER) k->mode = DM_ENGLISH;
    }
    return k->output[0] ? DM_TEXT : DM_NONE;
}
