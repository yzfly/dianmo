//! Physical-pixel bounds for a compact keyboard on its monitor's work area.

pub(crate) fn compact_width(work_width: i32, scale: f32) -> i32 {
    ((420.0 * scale).min(0.85 * work_width as f32).round() as i32).max(1)
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct FloatBounds {
    pub left: i32,
    pub top: i32,
    pub right: i32,
    pub bottom: i32,
}

impl FloatBounds {
    /// Limits for the window's upper-left corner; the whole keyboard (including the grip)
    /// remains inside the work area after a drag, screen rotation or taskbar change.
    pub fn position(self, width: i32, height: i32, desired: Option<(i32, i32)>) -> (i32, i32) {
        let last_x = (self.right - width).max(self.left);
        let last_y = (self.bottom - height).max(self.top);
        let (x, y) = desired.unwrap_or(((self.left + last_x) / 2, (self.top + last_y) / 2));
        (x.clamp(self.left, last_x), y.clamp(self.top, last_y))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn floating_keyboard_uses_phone_width_at_monitor_dpi() {
        assert_eq!(compact_width(2880, 2.0), 840);
        assert_eq!(compact_width(400, 2.0), 340);
    }

    #[test]
    fn centers_then_clamps_the_whole_keyboard_on_an_offset_monitor() {
        let area = FloatBounds { left: -1920, top: 120, right: 0, bottom: 1200 };
        assert_eq!(area.position(420, 300, None), (-1170, 510));
        assert_eq!(area.position(420, 300, Some((-2200, 1300))), (-1920, 900));
        assert_eq!(area.position(420, 300, Some((30, 90))), (-420, 120));
        assert_eq!(area.position(420, 300, Some((-700, 610))), (-700, 610));
    }
}
