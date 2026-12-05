"""Drive Dianmo's six settings pages by their painted hit targets on a disposable Windows desktop."""
import ctypes as c
from ctypes import wintypes as w
import json
import os
from pathlib import Path
import subprocess
import time
import traceback
import zipfile

u = c.WinDLL("user32", use_last_error=True)
def api(n, result, *args):
    f = getattr(u, n)
    f.restype, f.argtypes = result, args
    return f
P = c.POINTER
CALL = c.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
enum = api("EnumWindows", w.BOOL, CALL, w.LPARAM)
pid_of = api("GetWindowThreadProcessId", w.DWORD, w.HWND, P(w.DWORD))
get_class = api("GetClassNameW", c.c_int, w.HWND, w.LPWSTR, c.c_int)
get_text = api("GetWindowTextW", c.c_int, w.HWND, w.LPWSTR, c.c_int)
is_visible = api("IsWindowVisible", w.BOOL, w.HWND)
client_to_screen = api("ClientToScreen", w.BOOL, w.HWND, P(w.POINT))
get_client = api("GetClientRect", w.BOOL, w.HWND, P(w.RECT))
at = api("WindowFromPoint", w.HWND, w.POINT)
root = api("GetAncestor", w.HWND, w.HWND, w.UINT)
post = api("PostMessageW", w.BOOL, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
pos = api("SetWindowPos", w.BOOL, w.HWND, w.HWND, c.c_int, c.c_int, c.c_int, c.c_int, w.UINT)
foreground = api("SetForegroundWindow", w.BOOL, w.HWND)
get_dpi = api("GetDpiForWindow", w.UINT, w.HWND)
set_dpi = api("SetProcessDpiAwarenessContext", w.BOOL, c.c_void_p)
cursor = api("SetCursorPos", w.BOOL, c.c_int, c.c_int)
mouse = api("mouse_event", None, w.DWORD, w.DWORD, w.DWORD, w.DWORD, c.c_size_t)
send_text = api("SetWindowTextW", w.BOOL, w.HWND, w.LPCWSTR)
get_item = api("GetDlgItem", w.HWND, w.HWND, c.c_int)
send = api("SendMessageW", w.LPARAM, w.HWND,w.UINT,w.WPARAM,w.LPARAM)
kb = api("keybd_event",None,c.c_ubyte,c.c_ubyte,w.DWORD,c.c_size_t)
show=api("ShowWindow",w.BOOL,w.HWND,c.c_int)
enum_children = api("EnumChildWindows", w.BOOL, w.HWND, CALL, w.LPARAM)

instance = "Audit"
profile = Path(os.environ["APPDATA"], "Dianmo-Audit")
exe = Path(os.environ["LOCALAPPDATA"], "Dianmo-Audit", "dianmo.exe")
ini_path = profile / "settings.ini"
log_path = profile / "dianmo.log"
mapfile = profile / "controls.tsv"
def wait(f, what, timeout=12):
    end = time.monotonic()+timeout
    while time.monotonic()<end:
        value=f()
        if value: return value
        time.sleep(.1)
    raise AssertionError(what)
def read(path):
    try: return path.read_text(encoding="utf-8-sig")
    except (OSError,UnicodeError): return ""
def log(): return read(log_path)
def settings():
    return dict(l.split("=",1) for l in read(ini_path).splitlines() if not l.startswith("#") and "=" in l)
def elements():
    d = {}
    for line in read(mapfile).splitlines():
        row = line.split("\t")
        if len(row) != 3: continue
        if row[0] == "page": d["page"] = row[1]
        else: d.setdefault(row[0], []).append(tuple(map(float,row[1:])))
    return d
def window(cls, text=""):
    found = []
    @CALL
    def check(h, _):
        p = w.DWORD(); pid_of(h, c.byref(p))
        if p.value == dm.pid and is_visible(h):
            a,b = c.create_unicode_buffer(100),c.create_unicode_buffer(220)
            get_class(h,a,100); get_text(h,b,220)
            if a.value == cls and text in b.value: found.append(h)
        return True
    enum(check, 0)
    return found[0] if found else None
def bring(h):
    foreground(h)
    pos(h, -1, 0,0,0,0, 0x13)
def size(h):
    r=w.RECT(); get_client(h,c.byref(r)); scale=get_dpi(h)/96
    return r.right/scale,r.bottom/scale
def tapxy(h,x,y):
    scale=get_dpi(h)/96
    p=w.POINT(round(x*scale),round(y*scale)); client_to_screen(h,c.byref(p))
    bring(h)
    time.sleep(.08)
    assert root(at(p),2)==h, f"test target covered at {x},{y} ({p.x},{p.y}); expected {h}, saw {at(p)}"
    cursor(p.x,p.y); mouse(2,0,0,0,0); time.sleep(.055); mouse(4,0,0,0,0); time.sleep(.13)
def key(h,vk):
    post(h,0x100,vk,0); post(h,0x101,vk,0); time.sleep(.16)
def seek(name, occurrence=0):
    def here():
        vals=elements().get(name,[])
        return vals[occurrence] if len(vals)>occurrence else None
    if here(): return here()
    key(sw,0x24)
    for _ in range(16):
        if here(): return here()
        before=read(mapfile)
        key(sw,0x28);key(sw,0x28);key(sw,0x28)
        if read(mapfile)==before: break
    raise AssertionError(f"missing {name!r}; visible {list(elements())}")
def click(name, occurrence=0, offset=0):
    x,y=seek(name,occurrence)
    tapxy(sw,x+offset,y)

import win32clipboard as cb
import struct

def write_marked(text, marker):
    cb.OpenClipboard()
    try:
        cb.EmptyClipboard()
        cb.SetClipboardText(text,13)
        if marker:
            cb.SetClipboardData(cb.RegisterClipboardFormat(marker),struct.pack('<I',0))
    finally:
        cb.CloseClipboard()

def keys():
    return {t[0]:tuple(map(float,t[1:])) for line in read(keymap).splitlines() if len(t:=line.split())==3}

set_dpi(-4)
keymap=profile/'keymap.txt'
ini_path.write_text('onboarded=true\nauto_show=false\nclip_history=true\nclip_skip_passwords=true\nauto_update=false\n')
env={**os.environ,'DIANMO_KEYMAP':str(keymap)}
dm=subprocess.Popen([str(exe),'--hidden','--no-elevate','--instance',instance],env=env)
try:
    hidden=wait(lambda:api('FindWindowW',w.HWND,w.LPCWSTR,w.LPCWSTR)('DianmoKeyboard',None),'keyboard')
    time.sleep(1)
    for marker in [None,'ExcludeClipboardContentFromMonitorProcessing','CanIncludeInClipboardHistory','CanUploadToCloudClipboard']:
        write_marked('Synthetic '+str(marker),marker)
        time.sleep(.6)
    post(hidden,0x8001,1,0)
    wait(lambda:is_visible(hidden),'visible keyboard')
    tapxy(hidden,*wait(lambda:keys().get('clipboard'),'clipboard key'))
    subprocess.run([str(exe),'--settings','--no-elevate','--instance',instance],timeout=10,check=True)
    wait(lambda:'clip0' in keys(),'clipboard history')
    cards=[k for k in keys() if k.startswith('clip') and k[4:].isdigit()]
    assert cards==['clip0'], f'Unexpected history {cards}'
    print('PASS: one ordinary entry retained after writing three independent password-manager exclusion formats',flush=True)
finally:
    dm.terminate()
    dm.wait(10)
