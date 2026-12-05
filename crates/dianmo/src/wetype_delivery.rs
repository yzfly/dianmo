//! Detect whether WeType delivered this clipboard generation to the original foreground window.
//! The voice-session hook retains only a synthetic paste's sequence number, never keystroke text.
use std::cell::{Cell, RefCell};
use std::sync::{
    Arc,
    atomic::{AtomicU64, Ordering},
    mpsc,
};

use windows::Win32::Foundation::{HWND, LPARAM, LRESULT, WPARAM};
use windows::Win32::System::DataExchange::GetClipboardSequenceNumber;
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::System::Threading::GetCurrentThreadId;
use windows::Win32::UI::WindowsAndMessaging::{
    CallNextHookEx, GUITHREADINFO, GetForegroundWindow, GetGUIThreadInfo, GetMessageW, KBDLLHOOKSTRUCT, LLKHF_INJECTED,
    MSG, PM_NOREMOVE, PeekMessageW, PostThreadMessageW, SMTO_ABORTIFHUNG, SendMessageTimeoutW, SetWindowsHookExW,
    UnhookWindowsHookEx, WH_KEYBOARD_LL, WM_KEYDOWN, WM_KEYUP, WM_QUIT, WM_SYSKEYDOWN, WM_SYSKEYUP,
};

struct HookState {
    target: usize,
    ctrl: Cell<u8>,
    paste: Arc<AtomicU64>,
}
thread_local! { static HOOK: RefCell<Option<HookState>> = const { RefCell::new(None) }; }

unsafe extern "system" fn paste_hook(code: i32, msg: WPARAM, data: LPARAM) -> LRESULT {
    if code == 0 {
        let key = unsafe { &*(data.0 as *const KBDLLHOOKSTRUCT) };
        HOOK.with_borrow(|state| {
            let Some(state) = state else { return };
            let down = matches!(msg.0 as u32, WM_KEYDOWN | WM_SYSKEYDOWN);
            match key.vkCode {
                0x11 | 0xA2 | 0xA3 => {
                    let bit = if key.vkCode == 0xA3 { 2 } else { 1 };
                    if down {
                        state.ctrl.set(state.ctrl.get() | bit);
                    } else if matches!(msg.0 as u32, WM_KEYUP | WM_SYSKEYUP) {
                        state.ctrl.set(state.ctrl.get() & !bit);
                    }
                }
                0x56 if down
                    && state.ctrl.get() != 0
                    && key.flags.contains(LLKHF_INJECTED)
                    && unsafe { GetForegroundWindow() }.0 as usize == state.target =>
                {
                    state.paste.store(
                        u64::from(unsafe { GetClipboardSequenceNumber() }) + 1,
                        Ordering::Release,
                    );
                }
                _ => {}
            }
        });
    }
    unsafe { CallNextHookEx(None, code, msg, data) }
}

pub(super) struct WeTypeDelivery {
    thread: Option<u32>,
    target: usize,
    paste: Arc<AtomicU64>,
    field: HWND,
    selection: Option<(u32, u32)>,
}

impl WeTypeDelivery {
    pub fn start() -> Self {
        let target = unsafe { GetForegroundWindow() }.0 as usize;
        let field = focused_field();
        let selection = selection(field);
        let paste = Arc::new(AtomicU64::new(0));
        let observed = paste.clone();
        let (ready, rx) = mpsc::sync_channel(1);
        let _ = std::thread::Builder::new()
            .name("wetype-paste".into())
            .spawn(move || unsafe {
                let hook = SetWindowsHookExW(
                    WH_KEYBOARD_LL,
                    Some(paste_hook),
                    GetModuleHandleW(None).ok().map(Into::into),
                    0,
                );
                let Ok(hook) = hook else { return };
                HOOK.replace(Some(HookState {
                    target,
                    ctrl: Cell::new(0),
                    paste: observed,
                }));
                let mut msg = MSG::default();
                let _ = PeekMessageW(&mut msg, None, 0, 0, PM_NOREMOVE);
                if ready.send(GetCurrentThreadId()).is_ok() {
                    while GetMessageW(&mut msg, None, 0, 0).0 > 0 {}
                }
                let _ = UnhookWindowsHookEx(hook);
            });
        Self {
            thread: rx.recv().ok(),
            target,
            paste,
            field,
            selection,
        }
    }

    pub fn pasted(&self, seq: u32) -> bool {
        self.paste.load(Ordering::Acquire) == u64::from(seq) + 1
    }

    pub fn target_active(&self) -> bool {
        (unsafe { GetForegroundWindow() }.0 as usize == self.target) && self.field == focused_field()
    }

    pub fn delivered(&self, seq: u32, text: &str) -> bool {
        let after = selection(self.field);
        delivered(self.selection, after, text.encode_utf16().count(), self.pasted(seq))
    }
}

impl Drop for WeTypeDelivery {
    fn drop(&mut self) {
        if let Some(thread) = self.thread {
            let _ = unsafe { PostThreadMessageW(thread, WM_QUIT, WPARAM(0), LPARAM(0)) };
        }
    }
}

fn focused_field() -> HWND {
    let mut info = GUITHREADINFO {
        cbSize: size_of::<GUITHREADINFO>() as u32,
        ..Default::default()
    };
    unsafe { GetGUIThreadInfo(0, &mut info) }.map_or(HWND::default(), |_| info.hwndFocus)
}

// EM_GETSEL is a system-marshalled message. Unsupported controls leave the offsets untouched.
fn selection(hwnd: HWND) -> Option<(u32, u32)> {
    if hwnd.is_invalid() {
        return None;
    }
    let (mut start, mut end) = (u32::MAX, u32::MAX);
    let ok = unsafe {
        SendMessageTimeoutW(
            hwnd,
            0x00B0,
            WPARAM((&mut start as *mut u32) as usize),
            LPARAM((&mut end as *mut u32) as isize),
            SMTO_ABORTIFHUNG,
            100,
            None,
        )
    };
    (ok.0 != 0 && start <= end && end != u32::MAX).then_some((start, end))
}

fn delivered(before: Option<(u32, u32)>, after: Option<(u32, u32)>, units: usize, pasted: bool) -> bool {
    if let (Some((start, end)), Some((now, tail))) = (before, after) {
        if now == tail && u64::from(now) == u64::from(start) + units as u64 {
            return true;
        }
        if (start, end) == (now, tail) {
            return false;
        }
    }
    pasted
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn accept_or_ignore_the_engines_paste() {
        let before = Some((3, 7));
        assert!(delivered(before, Some((5, 5)), 2, true));
        assert!(!delivered(before, before, 2, true));
        assert!(!delivered(before, before, 2, false));
        assert!(delivered(None, None, 2, true));
        assert!(!delivered(None, None, 2, false));
    }
}
