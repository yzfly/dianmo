#pragma once
#include <stdint.h>
#include <stddef.h>

enum { DM_PINYIN, DM_T9, DM_ENGLISH, DM_UPPER, DM_NUMBERS, DM_SYMBOLS };
enum { DM_NONE, DM_TEXT, DM_DELETE, DM_ENTER, DM_LEFT, DM_RIGHT, DM_NEXT, DM_HIDE, DM_MIC };
#define DM_MAX_CHOICES 96

typedef struct {
    const uint8_t *dict; // immutable bundled lexicon, owned by the host
    size_t size;
    int mode, previous;
    char raw[33];
    const char *choices[DM_MAX_CHOICES];
    int lengths[DM_MAX_CHOICES], count;
    char output[256];
} Keyboard;

void dm_reset(Keyboard *k, int mode);
const char *dm_row(const Keyboard *k, int row);
int dm_key(Keyboard *k, const char *key);
int dm_pick(Keyboard *k, int index);
