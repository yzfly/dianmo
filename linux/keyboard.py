from ctypes import CDLL, c_char_p, c_int, c_size_t, c_void_p, create_string_buffer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
LIB = CDLL(str(ROOT / 'core.so'))
DICTIONARY = (ROOT / 'dict.bin').read_bytes()
PINYIN, T9, ENGLISH, UPPER, NUMBERS, SYMBOLS = range(6)
NONE, TEXT, DELETE, ENTER, LEFT, RIGHT, NEXT, HIDE, MIC = range(9)


def bind(name, result, *args):
    fn = getattr(LIB, name)
    fn.restype = result
    fn.argtypes = args
    return fn


size = bind('keyboard_size', c_size_t)
init = bind('keyboard_init', None, c_void_p, c_char_p, c_size_t)
mode = bind('keyboard_mode', c_int, c_void_p)
count = bind('keyboard_count', c_int, c_void_p)
code = bind('keyboard_code', c_char_p, c_void_p)
output = bind('keyboard_output', c_char_p, c_void_p)
choice = bind('keyboard_choice', c_char_p, c_void_p, c_int)
row = bind('dm_row', c_char_p, c_void_p, c_int)
reset = bind('dm_reset', None, c_void_p, c_int)
key = bind('dm_key', c_int, c_void_p, c_char_p)
pick = bind('dm_pick', c_int, c_void_p, c_int)


def create():
    state = create_string_buffer(size())
    init(state, DICTIONARY, len(DICTIONARY))
    return state
