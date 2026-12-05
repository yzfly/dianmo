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
def update():
    global dm,sw
    ini_path.write_text("onboarded=true\nauto_update=false\nfuzzy=z-zh\n")
    dm=subprocess.Popen([str(exe),"--settings","--no-elevate","--instance",instance],env={**os.environ,"DIANMO_NO":"onboarding,focus","DIANMO_SETTINGSMAP":str(mapfile)})
    sw=wait(lambda: window("DianmoAppWindow","设置"),"settings window")
    click("关于")
    wait(lambda: elements().get("page")=="关于","about page")
    click("检查更新")
    wait(lambda: "立即更新" in elements(), "available release, map="+read(mapfile),40)
    click("立即更新")
    wait(lambda:dm.poll() is not None,"old instance exited after install",100)
    import winreg
    def version():
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER,r"Software\Microsoft\Windows\CurrentVersion\Uninstall\DianmoAudit") as key:
            return winreg.QueryValueEx(key,"DisplayVersion")[0]
    wait(lambda:version()=="0.2.7","installed new release",60)
    assert "fuzzy=z-zh" in read(ini_path)
    print("PASS clicked Check for updates and Update now, old process quit, installed v0.2.7 and retained personal settings",flush=True)

def voice():
    global dm
    km=profile/"keys.txt"
    for engine in ["wetype","doubao","doubao_ime","system"]:
        if km.exists(): km.unlink()
        ini_path.write_text(f"onboarded=true\nauto_update=false\nvoice_engine={engine}\n")
        start=len(read(log_path))
        dm=subprocess.Popen([str(exe),"--no-elevate","--instance",instance],env={**os.environ,"DIANMO_NO":"onboarding,focus","DIANMO_KEYMAP":str(km)})
        try:
            kb=wait(lambda:window("DianmoKeyboard"),"visible keyboard")
            def voice_center():
                for line in read(km).splitlines():
                    row=line.split()
                    if len(row)==3 and row[0]=="voice": return tuple(map(float,row[1:]))
            x,y=wait(voice_center,"mic key")
            tapxy(kb,x,y)
            wait(lambda:"voice toggle (" in read(log_path)[start:],"mic click in engine "+engine)
            results=[l for l in read(log_path)[start:].splitlines() if "voice toggle (" in l or "voice: " in l]
            print(engine,results,flush=True)
            assert any(("voice toggle ("+engine+")") in l for l in results), (engine,results)
            if engine!="system": assert any("failed" in l.lower() or "不可用" in l or "没有" in l or "未" in l for l in results),results
        finally:
            subprocess.run([str(exe),"--quit","--instance",instance],timeout=15)
            dm.wait(timeout=15)
def sound():
    import soundcard as sc
    import numpy as np
    import threading
    global dm
    speakers=sc.all_speakers()
    print("Render endpoints", [s.name for s in speakers], flush=True)
    if not speakers:
        print("BLOCKED: no Windows render endpoint for loopback verification",flush=True)
        return
    mic=sc.get_microphone(sc.default_speaker().id,include_loopback=True)
    assert mic.isloopback, "use output loopback only"
    km=profile/"keys.txt"
    for on in (False, True):
        km.unlink(missing_ok=True)
        ini_path.write_text(f"onboarded=true\nauto_update=false\nkey_sound={str(on).lower()}\nkey_sound_volume=high\n")
        dm=subprocess.Popen([str(exe),"--no-elevate","--instance",instance],env={**os.environ,"DIANMO_NO":"onboarding,focus","DIANMO_KEYMAP":str(km)})
        try:
            win=wait(lambda:window("DianmoKeyboard"),"keyboard")
            def point():
                return next((tuple(map(float,r[1:])) for l in read(km).splitlines() if len(r:=l.split())==3 and r[0]=="a"),None)
            x,y=wait(point,"letter a")
            peak=[]
            def capture():
                with mic.recorder(samplerate=48000) as rec:
                    raw=rec.record(numframes=144000)
                    peak.append(float(np.abs(raw).max()))
            worker=threading.Thread(target=capture); worker.start(); time.sleep(.35)
            for i in range(5): tapxy(win,x,y)
            worker.join(10)
            assert peak and (peak[0]>0.0001)==on,(on,peak)
            print("PASS keyboard click sound enabled=",on,"loopback peak=",peak[0],flush=True)
        finally:
            subprocess.run([str(exe),"--quit","--instance",instance],timeout=15);dm.wait(timeout=15)
if __name__=="__main__":
    profile.mkdir(exist_ok=True)
    {"update":update,"voice":voice,"sound":sound}[os.environ["FEATURE"]]()
