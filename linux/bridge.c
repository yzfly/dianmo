// Keep the layout and ownership of the shared keyboard private to C.
#include "keyboard.h"

size_t keyboard_size(void) { return sizeof(Keyboard); }
void keyboard_init(Keyboard *k, const uint8_t *dictionary, size_t size) {
    k->dict = dictionary;
    k->size = size;
    dm_reset(k, DM_PINYIN);
}
int keyboard_mode(const Keyboard *k) { return k->mode; }
int keyboard_count(const Keyboard *k) { return k->count; }
const char *keyboard_code(const Keyboard *k) { return k->raw; }
const char *keyboard_output(const Keyboard *k) { return k->output; }
const char *keyboard_choice(const Keyboard *k, int index) {
    return index >= 0 && index < k->count ? k->choices[index] : "";
}
