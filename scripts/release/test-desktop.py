"""Run the installer smoke test on a separate desktop in the unlocked hosted CI session."""
import contextlib, ctypes as c, ctypes.wintypes as w, msvcrt, os, subprocess, sys, uuid

if os.name != "nt" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
    raise RuntimeError("Use the disposable Windows runner for this interactive test")
if sys.maxsize <= 2**32:
    raise RuntimeError("Requires 64-bit Windows Python")
user = c.WinDLL("user32", use_last_error=True)
kernel = c.WinDLL("kernel32", use_last_error=True)
wts = c.WinDLL("wtsapi32", use_last_error=True)
P = c.POINTER
def api(dll, name, result, *args):
    f = getattr(dll, name)
    f.restype, f.argtypes = result, args
    return f
def checked(value):
    if not value:
        raise c.WinError(c.get_last_error())
    return value

class Security(c.Structure):
    _fields_ = [("size", w.DWORD), ("descriptor", c.c_void_p), ("inherit", w.BOOL)]
class Startup(c.Structure):
    _fields_ = [("size", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR),
                *[(n, w.DWORD) for n in ("x","y","width","height","cols","rows","fill","flags")],
                ("show", w.WORD), ("reservedLength", w.WORD), ("reservedBytes", c.c_void_p),
                ("stdin", w.HANDLE), ("stdout", w.HANDLE), ("stderr", w.HANDLE)]
class ProcessInfo(c.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]

new_desktop = api(user, "CreateDesktopW", w.HDESK, w.LPCWSTR, w.LPCWSTR, c.c_void_p, w.DWORD, w.DWORD, P(Security))
open_input = api(user, "OpenInputDesktop", w.HDESK, w.DWORD, w.BOOL, w.DWORD)
switch = api(user, "SwitchDesktop", w.BOOL, w.HDESK)
close_desktop = api(user, "CloseDesktop", w.BOOL, w.HDESK)
station = api(user, "GetProcessWindowStation", w.HANDLE)
object_info = api(user, "GetUserObjectInformationW", w.BOOL, w.HANDLE, c.c_int, c.c_void_p, w.DWORD, P(w.DWORD))
query_session = api(wts, "WTSQuerySessionInformationW", w.BOOL, w.HANDLE, w.DWORD, c.c_int, P(c.c_void_p), P(w.DWORD))
free_session = api(wts, "WTSFreeMemory", None, c.c_void_p)
pid_session = api(kernel, "ProcessIdToSessionId", w.BOOL, w.DWORD, P(w.DWORD))
spawn = api(kernel, "CreateProcessW", w.BOOL, w.LPCWSTR, w.LPWSTR, c.c_void_p, c.c_void_p, w.BOOL, w.DWORD, c.c_void_p, w.LPCWSTR, P(Startup), P(ProcessInfo))
wait = api(kernel, "WaitForSingleObject", w.DWORD, w.HANDLE, w.DWORD)
exit_code = api(kernel, "GetExitCodeProcess", w.BOOL, w.HANDLE, P(w.DWORD))
close = api(kernel, "CloseHandle", w.BOOL, w.HANDLE)

def name(h):
    buf, need = c.create_unicode_buffer(256), w.DWORD()
    checked(object_info(h, 2, buf, c.sizeof(buf), c.byref(need)))  # UOI_NAME
    return buf.value
def require_unlocked():
    session = w.DWORD()
    checked(pid_session(os.getpid(), c.byref(session)))
    buf, length = c.c_void_p(), w.DWORD()
    checked(query_session(None, session, 25, c.byref(buf), c.byref(length)))  # WTSSessionInfoEx
    try:
        # WTSINFOEXW begins with DWORD Level + padding; its union is aligned to 8 bytes.
        if length.value < 20: raise RuntimeError("Incomplete WTS session information")
        level, _, session_id, state, flags = (w.DWORD * 5).from_address(buf.value)
        if level != 1 or session_id != session.value or not session_id or state != 0 or flags != 1:
            raise RuntimeError("Requires WTSActive + WTS_SESSIONSTATE_UNLOCK in the current session")
    finally:
        free_session(buf)
@contextlib.contextmanager
def input_desktop():
    h = checked(open_input(0, False, 0x101))  # DESKTOP_READOBJECTS | DESKTOP_SWITCHDESKTOP
    try: yield h
    finally: close_desktop(h)
def require_input(expected):
    require_unlocked()
    with input_desktop() as active:
        if name(active).casefold() != expected.casefold():
            raise RuntimeError("Input desktop changed; leaving the active desktop alone")
def run():
    if name(checked(station())).casefold() != "winsta0":
        raise RuntimeError("Requires the interactive window station")
    title = "DianmoTest" + uuid.uuid4().hex
    with contextlib.ExitStack() as resources:
        require_input("Default")
        original = resources.enter_context(input_desktop())
        if name(original).casefold() != "default": raise RuntimeError("Expected Default")
        sa = Security(c.sizeof(Security), None, True)
        desktop = checked(new_desktop(title, None, None, 0, 0x1ff, c.byref(sa)))
        resources.callback(close_desktop, desktop)
        # stdout/stderr are inherited CI pipes. Do not pass Python's script-input pipe to pwsh.
        nul = resources.enter_context(open(os.devnull, "rb"))
        info = Startup()
        info.size = c.sizeof(info)
        info.desktop = "WinSta0\\" + title
        info.flags = 0x100  # STARTF_USESTDHANDLES
        for field, file in (("stdin", nul), ("stdout", sys.stdout), ("stderr", sys.stderr)):
            h = msvcrt.get_osfhandle(file.fileno())
            old = os.get_handle_inheritable(h)
            os.set_handle_inheritable(h, True)
            resources.callback(os.set_handle_inheritable, h, old)
            setattr(info, field, h)
        argv = [sys.argv[1], "-NoLogo", "-NoProfile", "-NonInteractive", "-File", *sys.argv[2:]]
        command = c.create_unicode_buffer(subprocess.list2cmdline(argv))
        child = ProcessInfo()
        require_input("Default")
        checked(switch(desktop))
        try:
            require_input(title)
            checked(spawn(argv[0], command, None, None, True, 0x08000000, None, None, c.byref(info), c.byref(child)))
            resources.callback(close, child.process)
            close(child.thread)
            if wait(child.process, 0xffffffff) != 0: raise c.WinError(c.get_last_error())
            status = w.DWORD()
            checked(exit_code(child.process, c.byref(status)))
            return status.value
        finally:
            # Never switch away from a lock screen, credential desktop, or other third desktop.
            require_input(title)
            checked(switch(original))
sys.exit(run())
