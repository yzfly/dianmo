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

instance = "ClickSuite"
profile = Path(os.environ["APPDATA"], "Dianmo-" + instance)
exe = Path(os.environ["LOCALAPPDATA"], "Dianmo-" + instance, "dianmo.exe")
ini_path = profile / "settings.ini"
log_path = profile / "dianmo.log"
out = Path("settings-results").resolve()
mapfile = out / "controls.tsv"
page = os.environ["TEST_PAGE"]
report = []
def record(name, evidence):
    report.append([name, evidence])
    print("PASS", name, evidence, flush=True)
def wait(fn, description, seconds=7):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        v = fn()
        if v: return v
        time.sleep(.07)
    raise RuntimeError(f"timeout: {description}; settings={settings()} map={list(elements())}; log={log()[-1600:]}")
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
def action(name, act, occurrence=0, offset=0):
    before=len(log())
    click(name,occurrence,offset)
    wait(lambda: "settings: "+act in log()[before:],f"{name}->{act}")
    record(name,act)
def cfg(name,act,field,val):
    action(name,act)
    wait(lambda: settings().get(field)==val, f"{field}={val}")
    report[-1][1] += f" [{field}={val}]"
def switch(name,act,field,first=None):
    initial=settings().get(field)
    if first is None: first = initial != "true"
    for value in (first, not first):
        string=str(value).lower()
        cfg(name, f"{act}({string})", field, string)
def choices(name,act,field,opts):
    for label,value in opts:
        cfg(name+"/"+label,act+"(",field,value)
def nav(title):
    click(title)
    wait(lambda: elements().get("page")==title,"page "+title)
    record("页签 "+title, "page="+title)
def reset_confirm(opening,yes,actionname):
    click(opening)
    seek("取消")
    click("取消")
    wait(lambda:"取消" not in elements(),"cancel confirmation")
    record(opening+" 取消","returned to initial control")
    click(opening)
    action(yes,actionname)
def dialog(name):
    return wait(lambda:window("#32770",name),name+" opened",15)
def dismiss(h):
    key(h,0x1b)
    if is_visible(h): post(h,0x111,2,0)
    wait(lambda:not is_visible(h),"native file dialog closed")
def choose(h,path):
    fields=[]
    @CALL
    def child(k,_):
        a=c.create_unicode_buffer(80);get_class(k,a,80)
        if a.value=="Edit" and is_visible(k): fields.append(k)
        return True
    enum_children(h,child,0)
    assert fields,"filename edit missing"
    bring(h)
    kb(0x12,0,0,0);kb(0x4E,0,0,0);kb(0x4E,0,2,0);kb(0x12,0,2,0)
    time.sleep(.15)
    # The classic and modern dialogs both expose the filename edit under a combo.
    names = []
    for k in fields:
        parent=api("GetParent",w.HWND,w.HWND)(k)
        pc=c.create_unicode_buffer(80);get_class(parent,pc,80)
        names.append(pc.value)
    field=next((k for k,pc in zip(fields,names) if pc=="ComboBox"),fields[-1])
    data=c.create_unicode_buffer(str(path))
    send(field,0x000C,0,c.addressof(data))
    buff=c.create_unicode_buffer(1024)
    send(field,0x000D,1024,c.addressof(buff))
    print("file picker input", buff.value, names, flush=True)
    assert buff.value==str(path)
    btn=get_item(h,1)
    assert btn, "Open/Save button missing"
    send(btn,0x00F5,0,0)  # BM_CLICK
    wait(lambda:not is_visible(h),"native file dialog accepted",12)
def open_settings():
    subprocess.run([exe,"--settings","--instance",instance,"--no-elevate"],timeout=8,check=True)
    return wait(lambda:window("DianmoAppWindow","设置"),"settings window")
def start():
    return subprocess.Popen([exe,"--hidden","--instance",instance,"--no-elevate"], env=dict(os.environ,DIANMO_SETTINGSMAP=str(mapfile),DIANMO_KEYMAP=str(out/"keymap.txt"),DIANMO_FOCUS_LOG=str(out/"focus.log")))
def stop():
    subprocess.run([exe,"--quit","--instance",instance],timeout=12,check=True);dm.wait(12)
def setup():
    global dm,sw
    set_dpi(-4)
    profile.mkdir(exist_ok=True)
    ini_path.write_text("onboarded="+str(page!="onboarding").lower()+"\nauto_update=false\nappbar=false\nauto_show=true\n",encoding="utf8")
    (profile/"clips.txt").write_text("isolated pinned sample\n",encoding="utf8")
    dm=start()
    wait(lambda:log().find("running")>=0 or dm.poll() is None and (profile/"dianmo.log").exists(),"app start")
    time.sleep(1.5)
    if page!="onboarding":
        sw=open_settings(); wait(lambda:elements().get("page"),"settings hit map")
    begin = len(log())
    globals()[page]()
    assert (page=="upgrade" or dm.poll() is None) and "panick" not in log()[begin:].lower()
def general():
    nav("键盘");nav("常规")
    for label,value in [("语音球","voice"),("电脑键盘","pc"),("键盘","keyboard")]:
        cfg("mode/"+label,"SetInputMode(","input_mode",value)
    choices("layout","SetLayout","schema",[("全拼","pinyin"),("双拼","shuangpin"),("九宫格","t9")])
    cfg("layout/English","SetLayout(English)","chinese","false")
    cfg("layout/全拼","SetLayout(Pinyin)","chinese","true")
    switch("auto_show","SetAutoShow","auto_show",False)
    wait(lambda:"auto_show_click/双击" in elements(),"enable tap-count options",22)
    choices("auto_show_click","SetAutoShowClick","auto_show_click",[("双击","double"),("单击","single")])
    switch("autostart","SetAutostart","autostart")
    choices("theme","SetTheme","theme",[("深色","dark"),("浅色","light"),("跟随系统","system")])
    switch("reserve_space","SetReserveSpace","appbar",True)
    reset_confirm("恢复默认","恢复","ResetDefaults")
    assert settings().get("appbar")=="true"
    record("恢复默认","appbar=true persisted after reset")
def keyboard():
    nav("键盘")
    action("height","SetKeyboardHeight(",offset=36)
    wait(lambda:settings().get("height") not in ("1","1.0",None),"slider persisted")
    switch("edit_area","SetEditArea","edit_area")
    choices("t9_side","SetT9Side","t9_side",[("左侧","left"),("右侧","right")])
    switch("key_popup","SetKeyPopup","key_popup")
    if settings().get("key_sound")!="true": cfg("key_sound","SetKeySound(true)","key_sound","true")
    choices("key_sound_volume","SetKeySoundVolume","key_sound_volume",[("小","low"),("中","medium"),("大","high")])
    choices("key_sound_style","SetKeySoundStyle","key_sound_style",[("柔和","soft"),("清脆","crisp")])
    cfg("key_sound","SetKeySound(false)","key_sound","false")
    assert "key_sound_volume/大" not in elements()
    choices("long_press","SetLongPress","long_press",[("短","short"),("中","medium"),("长","long")])
    switch("ball","SetBall","show_ball",False)
    choices("ball_side","SetBallSide","ball_edge",[("靠右","right"),("靠左","left")])
def input():
    nav("输入")
    choices("candidate_size","SetCandidateSize","candidate_size",[("小","small"),("标准","standard"),("大","large"),("特大","xlarge")])
    switch("space_first","SetSpaceCommitsFirst","space_commits_first")
    switch("full_width","SetFullWidthPunct","full_width_punct")
    choices("shuangpin","SetShuangpin","shuangpin",[("小鹤","xiaohe"),("自然码","ziranma"),("微软","microsoft"),("搜狗","sogou")])
    saved=settings().get("shuangpin")
    stop()
    global dm,sw
    dm=start();time.sleep(1); sw=open_settings();nav("输入")
    assert settings().get("shuangpin")==saved
    record("重新启动","saved shuangpin="+saved)
def fuzzy():
    nav("输入")
    for pair in ["z-zh","c-ch","s-sh","n-l","an-ang","en-eng","in-ing"]:
        name="fuzzy/"+pair.replace("-"," = ")
        cfg(name,"SetFuzzy(","fuzzy",pair)
        cfg(name,"SetFuzzy(","fuzzy","")
    wait(lambda:"fuzzy: deploy finished" in log(),"fuzzy deployment",120)
def dictionary():
    nav("输入")
    for button,kind in [("导出","Export"),("导入","Import")]:
        action(button,kind+"UserDict")
        dismiss(dialog(button+"用户词库"))
        record(button+" 取消","native picker closed")
    fixture=out/"sample-dict.txt"
    fixture.write_text("点墨测试\tdian mo ce shi\t12\n",encoding="utf8")
    action("导入","ImportUserDict"); choose(dialog("导入用户词库"),fixture)
    wait(lambda:"user dictionary Import" in log(),"import picked")
    exported=out/"export-user-dictionary.txt"
    action("导出","ExportUserDict");choose(dialog("导出用户词库"),exported)
    wait(lambda:"已导出 1 个词" in log(),"one entry exported")
    exported=Path(next(l.split("user dictionary Export: ",1)[1] for l in log().splitlines() if "user dictionary Export: " in l))
    assert "点墨测试" in read(exported), read(exported)[:200]
    record("用户词库往返","fixture found in exported user dictionary")
    reset_confirm("清空","确定清空","ClearUserDict")
def voice():
    nav("语音")
    key(sw,0x24)
    for i,url in enumerate(["https://z.weixin.qq.com/","https://shurufa.doubao.com/pc"]):
        action("去下载",'OpenUrl("'+url,i)
    for engine in ["wetype","doubao_ime","doubao","system"]:
        cfg("engine_"+engine,"SetVoiceEngine(","voice_engine",engine)
    action("选择…","PickDoubaoExe"); dismiss(dialog("选择豆包"))
    record("选择… 取消","native picker closed")
    action("选择…","PickDoubaoExe")
    choose(dialog("选择豆包"),exe)
    wait(lambda:Path(settings().get("voice_doubao_exe",""))==exe,"picked exe saved")
    action("自动查找","ResetDoubaoExe")
    wait(lambda:"voice_doubao_exe" not in settings(),"custom location cleared")
def clipboard():
    nav("剪贴板")
    switch("clip_history","SetClipHistory","clip_history",False)
    choices("clip_limit","SetClipLimit","clip_limit",[(f"{n} 条",str(n)) for n in [20,50,100,200]])
    switch("clip_passwords","SetClipSkipPasswords","clip_skip_passwords")
    reset_confirm("清空","清空","ClearClipboardHistory")
    assert "sample" in read(profile/"clips.txt")
    action("取消固定","UnpinClip(")
    wait(lambda:"sample" not in read(profile/"clips.txt"),"unpin persisted")
def about():
    nav("关于")
    switch("auto_update","SetAutoUpdate","auto_update",True)
    action("检查更新","CheckUpdate")
    for name,act in [("homepage","OpenUrl("),("license","OpenUrl("),("releases","OpenUrl("),
                     ("feedback","ReportIssue"),("diagnostics","ExportDiagnostics"),("logs","OpenLogDir")]:
        action(name,act)
    for name in ["librime","雾凇拼音 rime-ice","OpenCC","windows-rs","Rust"]:
        action("credit_"+name,"OpenUrl(")
    action("onboarding","ShowOnboarding")
    h=wait(lambda:window("DianmoAppWindow","欢迎"),"onboarding reopened")
    width,height=size(h);tapxy(h,60,height-48)
    wait(lambda:not is_visible(h),"skip onboarding")
    record("跳过","welcome window closed")
    path=wait(lambda:next(iter(Path(os.environ["USERPROFILE"],"Desktop").glob("*.zip")),None),"diagnostics file")
    with zipfile.ZipFile(path) as z:
        names=z.namelist(); assert any("log" in n for n in names) and not any("clips.txt" in n for n in names)
    record("诊断包",names)
def onboarding():
    h=wait(lambda:window("DianmoAppWindow","欢迎"),"first-run onboarding");width,height=size(h)
    left=(width-min(max(240,width-64),720))/2
    right=width-left
    def navigate(label,x):
        tapxy(h,x,height-48)
        time.sleep(.32)
        record("引导 "+label,"physical tap")
    navigate("下一步",right-66)
    for i,v in enumerate(["pinyin","shuangpin","t9"]):
        start_at=len(log()); tapxy(h,left+(i+.5)*(width-2*left)/3,200)
        wait(lambda:"settings: SetLayout(" in log()[start_at:] and settings().get("schema")==v, v)
        record("引导布局",v)
    navigate("上一步",right-195)
    for i in [1,0,2]:
        navigate(f"dot{i}",width/2+(i-1.5)*22)
    for i,v in enumerate(["wetype","doubao_ime","doubao","system"]):
        start_at=len(log()); tapxy(h,width/2,159+72*i)
        wait(lambda:"settings: SetVoiceEngine(" in log()[start_at:] and settings().get("voice_engine")==v, v)
        record("引导语音",v)
    navigate("dot3",width/2+33)
    navigate("开始使用",right-66)
    wait(lambda:settings().get("onboarded")=="true" and not is_visible(h),"finished onboarding")
    record("引导完成","onboarded=true and closed")
def privacy():
    nav("常规")
    cfg("auto_show","SetAutoShow(false)","auto_show","false")
    nav("剪贴板")
    assert settings()["clip_skip_passwords"]=="true" and settings()["clip_history"]=="true"
    key(sw,0x1b)
    wait(lambda:not is_visible(sw),"settings closed")
    file=out/"password-test-window"
    app=subprocess.Popen(["powershell","-NoProfile","-STA","-File","scripts/release/password-fixture.ps1",file])
    try:
        h=int(wait(lambda:read(file).strip(),"password fixture window",20))
        for label,y in [("normal",32),("password",92)]:
            tapxy(h,110,y);time.sleep(1.2)
            kb(0x11,0,0,0);kb(0x43,0,0,0);kb(0x43,0,2,0);kb(0x11,0,2,0)
            wait(lambda:label in read(Path(str(file)+".copy")),label+" copy in focused field")
            time.sleep(.45)
        show(h,0)
        hidden=api("FindWindowW",w.HWND,w.LPCWSTR,w.LPCWSTR)("DianmoKeyboard",None)
        post(hidden,0x8001,1,0)
        wait(lambda:is_visible(hidden),"keyboard shown")
        def keys():
            return {t[0]:tuple(map(float,t[1:])) for line in read(out/"keymap.txt").splitlines()
                    if len(t:=line.split())==3}
        co=wait(lambda:keys().get("clipboard"),"clipboard panel control")
        tapxy(hidden,*co)
        # Opening the panel changes only the view; the keymap is emitted on the next app event.
        open_settings()
        wait(lambda:"clearclips" in keys() or "clip0" in keys(),"clipboard cards")
        time.sleep(.3)
        cards=[s for s in keys() if s.startswith("clip") and s[4:].isdigit()]
        assert len(cards)==2, f"Password clipboard entry was recorded with auto-show OFF: {cards}"
        assert "Password" in read(out/"focus.log"), "Native password field not classified"
        record("密码框样本已排除（一个普通样本 + 一个固定项）",cards)
    finally:
        app.terminate();app.wait(10)
def admin():
    nav("常规")
    action("一键修复","FixAdminTask")
    wait(lambda:"fixing the admin task: Ok" in log(),"admin task registered",15)
    got=subprocess.check_output(["powershell","-NoProfile","-Command","(Get-ScheduledTask -TaskName DianmoClickSuite).Principal.RunLevel"]).strip()
    assert got==b"Highest", got
    record("管理员窗口支持","highest privilege scheduled task registered")
def updates():
    nav("关于")
    action("检查更新","CheckUpdate")
    wait(lambda:"立即更新" in elements(),"available update (test version)",35)
    action("立即更新","InstallUpdate")
    wait(lambda:"重试" in elements(),"download refused in fake-version mode")
    action("重试","CheckUpdate")
    wait(lambda:"立即更新" in elements(),"manual retry resolves available update",35)
def upgrade():
    assert "start 0.2.6 " in log()
    nav("关于")
    action("检查更新","CheckUpdate")
    wait(lambda:"立即更新" in elements(),"real published update",35)
    action("立即更新","InstallUpdate")
    wait(lambda:dm.poll() is not None,"old instance gracefully closed",80)
    version=wait(lambda:next((l.split("start ",1)[1].split()[0] for l in log().splitlines() if "start 0.2." in l and "start 0.2.6 " not in l),None),"updated app restarted",60)
    assert version!="0.2.6"
    record("真实自动更新","0.2.6 -> "+version+"; original process closed and updated executable restarted")
    subprocess.run([exe,"--quit","--instance",instance],check=True,timeout=12)
def appearance():
    def color():
        dc=api("GetDC",w.HDC,w.HWND)(None)
        pt=w.POINT(12,13); client_to_screen(sw,c.byref(pt))
        assert root(at(pt),2)==sw
        gdi=c.WinDLL("gdi32")
        px=gdi.GetPixel;px.argtypes=[w.HDC,c.c_int,c.c_int];px.restype=w.DWORD
        sample=px(dc,pt.x,pt.y)
        api("ReleaseDC",c.c_int,w.HWND,w.HDC)(None,dc)
        return sample
    cfg("theme/浅色","SetTheme(Light)","theme","light")
    time.sleep(.25);light=color()
    cfg("theme/深色","SetTheme(Dark)","theme","dark")
    time.sleep(.25);dark=color(); assert dark!=light and dark!=0xffffffff and light!=0xffffffff,(light,dark)
    record("主题实际像素",f"{light:06x} -> {dark:06x}")
    nav("键盘")
    cfg("ball","SetBall(false)","show_ball","false")
    wait(lambda:not window("DianmoBall"),"ball hides")
    cfg("ball","SetBall(true)","show_ball","true")
    ball=wait(lambda:window("DianmoBall"),"ball created")
    locations=[]
    for label,side in [("靠左","left"),("靠右","right")]:
        cfg("ball_side/"+label,"SetBallSide(","ball_edge",side)
        r=w.RECT();api("GetWindowRect",w.BOOL,w.HWND,P(w.RECT))(ball,c.byref(r));locations.append(r.left)
    assert locations[1]>locations[0]+200, locations
    record("悬浮球实际位置",locations)
    hidden=api("FindWindowW",w.HWND,w.LPCWSTR,w.LPCWSTR)("DianmoKeyboard",None)
    def height():
        post(hidden,0x8001,1,0);wait(lambda:is_visible(hidden),"keyboard visible")
        res=size(hidden)[1];post(hidden,0x8001,2,0);wait(lambda:not is_visible(hidden),"keyboard hidden")
        return res
    action("height","SetKeyboardHeight(",offset=-60)
    one=height()
    action("height","SetKeyboardHeight(",offset=60)
    two=height();assert two>one,(one,two)
    record("键盘实际高度",f"{one:g} -> {two:g} DIP")
if __name__=="__main__":
    if os.environ.get("RUNNER_ENVIRONMENT")!="github-hosted": raise RuntimeError("Disposable runner required")
    try:
        setup()
    except Exception:
        print("visible targets",elements(),flush=True); traceback.print_exc(); raise
    finally:
        if "dm" in globals() and dm.poll() is None: stop()
        (out/"clicks.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf8")
