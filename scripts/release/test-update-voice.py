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
def devices():
    import soundcard as sc
    print("Render", [s.name for s in sc.all_speakers()], "Capture", [m.name for m in sc.all_microphones()], flush=True)
    speaker, mic = sc.default_speaker(), sc.default_microphone()
    assert "CABLE" in speaker.name.upper() and "CABLE" in mic.name.upper(),(speaker,mic)
    return speaker,mic

def startup(ini, cls="DianmoKeyboard"):
    global dm
    km = profile/"keys.txt"
    km.unlink(missing_ok=True)
    ini_path.write_text("onboarded=true\nauto_update=false\n"+ini,encoding="utf-8")
    args=[str(exe),"--no-elevate","--instance",instance]
    if cls=="DianmoBall": args.append("--hidden")
    dm = subprocess.Popen(args,env={**os.environ,"DIANMO_NO":"onboarding,focus","DIANMO_KEYMAP":str(km)})
    return wait(lambda:window(cls),cls),km

def location(km,code):
    return wait(lambda:next((tuple(map(float,r[1:])) for l in read(km).splitlines() if len(r:=l.split())==3 and r[0]==code),None),code)

def sound():
    import numpy as np
    from scipy.io import wavfile
    from scipy import signal
    from concurrent.futures import ThreadPoolExecutor
    import threading
    speaker, mic = devices()
    import sounddevice as sd
    import soundcard as sc
    import sys
    sys.coinit_flags=0
    from pycaw.pycaw import AudioUtilities
    endpoint=AudioUtilities.GetSpeakers().EndpointVolume
    print("Master mute",endpoint.GetMute(),"volume",endpoint.GetMasterVolumeLevelScalar(),flush=True)
    endpoint.SetMute(0,None)
    endpoint.SetMasterVolumeLevelScalar(1.0,None)
    print(sd.query_devices(),flush=True)
    host=next(i for i,h in enumerate(sd.query_hostapis()) if h["name"]=="Windows WASAPI")
    inp=next(i for i,d in enumerate(sd.query_devices()) if d["hostapi"]==host and "CABLE Output" in d["name"] and d["max_input_channels"]>=2)
    out=next(i for i,d in enumerate(sd.query_devices()) if d["hostapi"]==host and "Speakers (VB-Audio" in d["name"] and d["max_output_channels"]>=2)
    print("Exact virtual input / output",inp,out,flush=True)
    def capture(actions, tone=False):
        t=np.arange(144000)/48000
        stimulus=(np.sin(440*2*np.pi*t)*.2).astype(np.float32) if tone else np.zeros(len(t),np.float32)
        stimulus[24000:]=0
        captured=[]
        # Blocking PortAudio streams are independent; callbacks keep audio running while the GUI receives clicks.
        def input_cb(block,n,ts,status):
            captured.append(block.copy())
        position=0
        def output_cb(block,n,ts,status):
            nonlocal position
            block.fill(0)
            count=min(n,len(stimulus)-position)
            if count>0:
                block[:count]=stimulus[position:position+count,None]
                position+=count
        with sd.InputStream(samplerate=48000,device=inp,channels=2,extra_settings=sd.WasapiSettings(auto_convert=True),callback=input_cb),sd.OutputStream(samplerate=48000,device=out,channels=2,extra_settings=sd.WasapiSettings(auto_convert=True),callback=output_cb):
            time.sleep(.3)
            actions()
            time.sleep(1.2)
        assert captured,"No PortAudio capture callback"
        return np.concatenate(captured,axis=0)[:,0].astype(float)
    templates={}
    for style in ["crisp","soft"]:
        for kind in ["char","func"]:
            rate,data=wavfile.read(f"crates/dianmo/res/sounds/{style}_{kind}.wav")
            templates[style+"_"+kind]=signal.resample_poly(data.astype(float)/32768,48000,rate)
    reference=float(np.abs(capture(lambda:None,tone=True)).max())
    print("Reference tone via virtual microphone",reference,flush=True)
    assert reference>.02,"Virtual cable reference tone missing"
    peaks={}
    failures=[]
    measured=Path(os.environ["RUNNER_TEMP"],"sound-waves")
    measured.mkdir(exist_ok=True)
    for on,style,vol,kind in [(False,"crisp","high","char"),(True,"crisp","low","char"),(True,"crisp","medium","char"),(True,"crisp","high","char"),(True,"soft","high","char"),(True,"crisp","high","func"),(True,"soft","high","func")]:
        mark=len(log())
        win,km=startup(f"key_sound={str(on).lower()}\nkey_sound_volume={vol}\nkey_sound_style={style}\n")
        try:
            x,y=location(km,"a" if kind=="char" else "backspace")
            time.sleep(.6)
            def clicks():
                time.sleep(.35)
                for i in range(3): tapxy(win,x,y)
            raw=capture(clicks)[24000:]
            wavfile.write(str(measured/f"{on}-{style}-{vol}-{kind}.wav"),48000,(raw*32767).astype(np.int16))
            print("App trace",log()[mark:][-4200:],flush=True)
            peak=float(np.abs(raw).max()); scores={}
            for name,ref in templates.items():
                cross=signal.correlate(raw,ref,mode="valid",method="fft")
                at_peak=int(np.argmax(cross)); clip=raw[at_peak:at_peak+len(ref)]
                scores[name]=round(float(cross[at_peak]/max(1e-20,np.linalg.norm(clip)*np.linalg.norm(ref))),4)
            print(f"Measured enabled={on} style={style} volume={vol} key={kind} peak={peak:.6f} acoustic correlations={scores}",flush=True)
            if on:
                expected=style+"_"+kind
                if peak<=.0001 or scores[expected]<=.65 or max(scores,key=scores.get)!=expected: failures.append((expected,scores,peak))
                if kind=="char": peaks[style,vol]=peak
            elif peak>=.0001: failures.append(("disabled",peak))
        finally:
            subprocess.run([str(exe),"--quit","--instance",instance],timeout=15);dm.wait(timeout=15)
    assert not failures,failures
    low,mid,high=(peaks["crisp",v] for v in ("low","medium","high"))
    print("Relative output amplitudes",low/high,mid/high,1.0,flush=True)
    assert .26<low/high<.34 and .54<mid/high<.66
    print("PASS muted, low, medium, high and two independently matched output waveforms",flush=True)

def wetype():
    import numpy as np
    import soundcard as sc
    from scipy.io import wavfile
    find=api("FindWindowW",w.HWND,w.LPCWSTR,w.LPCWSTR)
    child=api("FindWindowExW",w.HWND,w.HWND,w.HWND,w.LPCWSTR,w.LPCWSTR)
    sp,mic=devices()
    from PIL import ImageGrab
    def snap(name):
        targetdir=Path(os.environ["RUNNER_TEMP"],"speech-ui")
        targetdir.mkdir(exist_ok=True)
        ImageGrab.grab().save(targetdir/(name+".png"))
        titles=[]
        @CALL
        def row(h,_):
            if is_visible(h):
                a,b=c.create_unicode_buffer(200),c.create_unicode_buffer(200)
                get_class(h,a,200);get_text(h,b,200)
                if b.value: titles.append((a.value,b.value))
            return True
        enum(row,0)
        print(name,titles,flush=True)
    targetdir=Path(os.environ["RUNNER_TEMP"],"speech-ui")
    targetdir.mkdir(exist_ok=True)
    eventfile=targetdir/"target-events.txt"
    original=os.environ["FEATURE"]=="wetype-notepad"
    interrupt=os.environ["FEATURE"]=="wetype-interrupt"
    other=subprocess.Popen(["notepad.exe"]) if interrupt else None
    if other:
        aux=wait(lambda:find("Notepad",None),"second editor")
        aux_edit=wait(lambda:child(aux,0,"Edit",None),"second editor input")
        show(aux,6)
    target=subprocess.Popen(["notepad.exe"] if original else [str(targetdir.parent/"SpeechTarget.exe")],env={**os.environ,"SPEECH_EVENTS":str(eventfile),"SPEECH_DISABLE_IME":"1" if interrupt else "0","SPEECH_ACCEPT_PASTE":"0" if os.environ["FEATURE"]=="wetype-copyonly" else "1"})
    top=wait(lambda:find("Notepad",None) if original else find(None,"Dianmo disposable speech"),"target parent")
    def edit_child():
        matches=[]
        @CALL
        def row(h,_):
            name=c.create_unicode_buffer(150);get_class(h,name,150)
            if "EDIT" in name.value.upper(): matches.append(h)
            return True
        enum_children(top,row,0)
        return next(iter(matches),0)
    edit=wait(edit_child,"fixture edit")
    def contents():
        buf=c.create_unicode_buffer(4096); send(edit,0x0D,4096,c.addressof(buf));return buf.value
    rate,data=wavfile.read("scripts/release/spoken.wav")
    data=np.repeat((data.astype(np.float32)/32768)[:,None],2,axis=1)
    mark=len(log())
    import pyperclip
    ball=os.environ["FEATURE"] in ("wetype-ball","wetype-old","wetype-copyonly","wetype-notepad","wetype-interrupt")
    native=os.environ["FEATURE"]=="wetype-native"
    sentinel="Dianmo synthetic previous clipboard entry 2513"
    pyperclip.copy(sentinel)
    seq=api("GetClipboardSequenceNumber",w.DWORD)
    initial_seq=seq()
    win,km=startup("voice_engine=wetype\n"+("input_mode=voice\nball_enabled=true\n" if ball else ""),"DianmoBall" if ball else "DianmoKeyboard")
    try:
        x,y=(tuple(v/2 for v in size(win)) if ball else location(km,"voice"))
        show(top,9); foreground(top)
        p=w.POINT(90,100);client_to_screen(edit,c.byref(p));cursor(p.x,p.y);mouse(2,0,0,0,0);mouse(4,0,0,0,0);time.sleep(.4)
        assert not contents(),repr(contents())
        layout=api("GetKeyboardLayout",w.HANDLE,w.DWORD)(pid_of(edit,None))
        print("Target keyboard language id",hex(layout & 65535),flush=True)
        def click_mic():
            if native:
                for code in (0xA2,0x5B,0xA0): kb(code,0,0,0)
                for code in (0xA0,0x5B,0xA2): kb(code,0,2,0)
                return
            p=w.POINT(round(x*get_dpi(win)/96),round(y*get_dpi(win)/96));client_to_screen(win,c.byref(p))
            assert root(at(p),2)==win,(p.x,p.y,at(p))
            cursor(p.x,p.y);mouse(2,0,0,0,0);time.sleep(.06);mouse(4,0,0,0,0)
        snap("before")
        click_mic()
        time.sleep(2)
        snap("active")
        print("After microphone click:",log()[mark:][-4000:],flush=True)
        sp.play(data,samplerate=rate)
        time.sleep(.6)
        click_mic()
        if interrupt:
            wait(lambda:seq()!=initial_seq and "天气" in pyperclip.paste(),"engine clipboard copy before user intervention",8)
            changed=seq()
            show(aux,9);pos(aux,-1,0,0,0,0,0x13);foreground(aux)
            pt=w.POINT(30,30);client_to_screen(aux_edit,c.byref(pt))
            cursor(pt.x,pt.y);mouse(2,0,0,0,0);mouse(4,0,0,0,0)
            assert api("GetForegroundWindow",w.HWND)()==aux,"Second editor failed to take focus"
            new_clipboard="Second independent synthetic clipboard value 7381"
            pyperclip.copy(new_clipboard)
            print("User moved focus and copied after recognized clipboard",changed,seq(),flush=True)
        time.sleep(8)
        snap("after")
        text=contents()
        print("Typed target text:",repr(text),"Voice trace:",log()[mark:][-5000:],flush=True)
        print("Clipboard after speech",repr(pyperclip.paste()),"sequence before/after",initial_seq,seq(),flush=True)
        if not original: print("Native edit events",eventfile.read_text(encoding="utf-8-sig"),flush=True)
        if interrupt:
            buf=c.create_unicode_buffer(4096);send(aux_edit,0x0D,4096,c.addressof(buf))
            print("Second editor actual text",repr(buf.value),flush=True)
            assert buf.value=="" and pyperclip.paste()==new_clipboard,"New field or new clipboard was changed"
            return
        if not native: assert pyperclip.paste()==sentinel,"Previous clipboard entry lost"
        if os.environ["FEATURE"]=="wetype-copyonly":
            assert "VK_PACKET_DOWN" in eventfile.read_text(encoding="utf-8-sig"),"Fallback never reached this input"
        normalized="".join(ch for ch in text if ch not in "，。,.！! 　")
        assert normalized=="你好今天天气很好",repr(text)

    finally:
        if other: other.terminate()
        target.terminate()
        subprocess.run([str(exe),"--quit","--instance",instance],timeout=15);dm.wait(timeout=15)
if __name__=="__main__":
    profile.mkdir(exist_ok=True)
    {"update":update,"voice":voice,"sound":sound,"wetype":wetype,"wetype-ball":wetype,"wetype-old":wetype,"wetype-native":wetype,"wetype-copyonly":wetype,"wetype-notepad":wetype,"wetype-interrupt":wetype}[os.environ["FEATURE"]]()
