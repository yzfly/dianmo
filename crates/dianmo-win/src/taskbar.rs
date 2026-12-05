//! Explorer can keep the expanded taskbar space reserved while showing only its tablet strip.

use windows::Win32::Foundation::{HWND, RECT};
use windows::Win32::Graphics::Gdi::{
    COMPLEXREGION, GetWindowRgnBox, HMONITOR, MONITOR_DEFAULTTONULL, MonitorFromWindow, NULLREGION, SIMPLEREGION,
};
use windows::Win32::UI::Accessibility::{HWINEVENTHOOK, SetWinEventHook, UnhookWinEvent, WINEVENTPROC};
use windows::Win32::UI::Shell::{ABE_BOTTOM, ABM_GETTASKBARPOS, APPBARDATA, SHAppBarMessage};
use windows::Win32::UI::WindowsAndMessaging::{
    EVENT_OBJECT_LOCATIONCHANGE, FindWindowExW, GetWindowRect, GetWindowThreadProcessId, IsWindowVisible,
    WINEVENT_OUTOFCONTEXT,
};
use windows::core::w;

pub(crate) fn on_monitor(monitor: HMONITOR) -> Option<HWND> {
    unsafe {
        for class in [w!("Shell_TrayWnd"), w!("Shell_SecondaryTrayWnd")] {
            let mut after = None;
            while let Ok(hwnd) = FindWindowExW(None, after, class, None) {
                if MonitorFromWindow(hwnd, MONITOR_DEFAULTTONULL) == monitor {
                    return Some(hwnd);
                }
                after = Some(hwnd);
            }
        }
    }
    None
}

/// A visible keyboard subscribes only to the thread that owns its monitor's taskbar.
pub(crate) struct Watch {
    pub(crate) hwnd: HWND,
    hook: HWINEVENTHOOK,
}

impl Watch {
    pub(crate) fn new(hwnd: HWND, callback: WINEVENTPROC) -> Option<Self> {
        unsafe {
            let thread = GetWindowThreadProcessId(hwnd, None);
            if thread == 0 {
                return None;
            }
            let event = EVENT_OBJECT_LOCATIONCHANGE;
            let hook = SetWinEventHook(event, event, None, callback, 0, thread, WINEVENT_OUTOFCONTEXT);
            (!hook.is_invalid()).then(|| Self { hwnd, hook })
        }
    }
}

impl Drop for Watch {
    fn drop(&mut self) {
        unsafe {
            let _ = UnhookWinEvent(self.hook);
        }
    }
}

#[derive(Clone, Copy)]
pub(crate) struct BottomTaskbar {
    visible_top: i32,
    expanded_top: i32,
    monitor: RECT,
}

impl BottomTaskbar {
    pub(crate) fn measure(hwnd: HWND, monitor: RECT) -> Option<Self> {
        let mut rect = RECT::default();
        unsafe {
            GetWindowRect(hwnd, &mut rect).ok()?;
            if !IsWindowVisible(hwnd).as_bool() || !on_bottom(rect, monitor) {
                return None;
            }
            let mut region = RECT::default();
            let top = match GetWindowRgnBox(hwnd, &mut region) {
                SIMPLEREGION | COMPLEXREGION => rect.top + region.top,
                NULLREGION => monitor.bottom,
                _ => rect.top, // No explicit window region.
            };
            Some(Self {
                visible_top: top.clamp(monitor.top, monitor.bottom),
                expanded_top: monitor.bottom - (rect.bottom - rect.top),
                monitor,
            })
        }
    }

    /// Keep other bottom AppBars in place. Only reclaim space below the negotiated edge
    /// when it is the taskbar's own expanded edge.
    pub(crate) fn dock_bottom(self, shell_bottom: i32) -> i32 {
        if shell_bottom >= self.visible_top || shell_bottom == self.expanded_top {
            return self.visible_top;
        }
        let mut data = APPBARDATA { cbSize: size_of::<APPBARDATA>() as u32, ..Default::default() };
        let found = unsafe { SHAppBarMessage(ABM_GETTASKBARPOS, &mut data) } != 0;
        if found && data.uEdge == ABE_BOTTOM && on_bottom(data.rc, self.monitor) && data.rc.top == shell_bottom {
            self.visible_top
        } else {
            shell_bottom
        }
    }
}

fn on_bottom(bar: RECT, monitor: RECT) -> bool {
    let middle_x = monitor.left + (monitor.right - monitor.left) / 2;
    bar.left <= middle_x && middle_x < bar.right && bar.top > monitor.top && bar.bottom >= monitor.bottom
        && bar.bottom > bar.top
}
