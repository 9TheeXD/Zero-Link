//! SendInput. Coordinates are physical pixels: each call that uses them makes its thread per-monitor
//! DPI aware (v2, Windows 10 1703), so the process needs no particular awareness.
pub mod pad;
mod touch;

use crate::{
    Button, Finger, Pen,
    inject::Press,
    keys::{self, Key, Stroke},
};
use anyhow::{Context, Result, ensure};
use windows::{
    Win32::{
        Foundation::{E_ACCESSDENIED, HWND, POINT},
        Graphics::Gdi::{DEVMODEW, ENUM_CURRENT_SETTINGS, EnumDisplaySettingsW},
        Security::{
            GetSidSubAuthority, GetSidSubAuthorityCount, GetTokenInformation,
            TOKEN_MANDATORY_LABEL, TOKEN_QUERY, TokenIntegrityLevel,
        },
        System::Threading::{
            GetCurrentProcessId, OpenProcess, OpenProcessToken, PROCESS_QUERY_LIMITED_INFORMATION,
        },
        UI::{
            HiDpi::{DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, SetThreadDpiAwarenessContext},
            Input::KeyboardAndMouse::*,
            WindowsAndMessaging::{
                CURSORINFO, GetCursorInfo, GetCursorPos, GetForegroundWindow, GetSystemMetrics,
                GetWindowThreadProcessId, SM_CXVIRTUALSCREEN, SM_CYVIRTUALSCREEN, SM_SWAPBUTTON,
                SM_XVIRTUALSCREEN, SM_YVIRTUALSCREEN, WindowFromPoint,
            },
        },
    },
    core::{HSTRING, Owned},
};

/// Find it with `error.is::<Blocked>()`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Blocked;

impl std::fmt::Display for Blocked {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        f.write_str(
            "Windows does not let this app control the lock screen, or a window that runs as administrator unless this app does too",
        )
    }
}

impl std::error::Error for Blocked {}

#[derive(Default)]
pub struct Os {
    shown: Option<String>,
    touch: touch::Touch,
    pen: touch::Stylus,
}

impl Os {
    pub fn new() -> Result<Self> {
        Ok(Self::default())
    }

    pub fn show(&mut self, display: &str) {
        if self.shown.as_deref() != Some(display) {
            self.shown = Some(display.into());
        }
    }

    /// Where the pointer may go. None when any place is fine.
    fn area(&self) -> Option<Area> {
        Area::of(self.shown.as_ref()?).ok()
    }

    pub fn enter(&mut self) -> Result<()> {
        physical_pixels();
        match (pointer(), self.area()) {
            (Some(at), Some(area)) if !area.contains(at) => {
                let (x, y) = area.at(32768, 32768);
                move_to_pixel(x, y)
            }
            _ => Ok(()),
        }
    }

    pub fn move_by(&mut self, dx: i32, dy: i32) -> Result<()> {
        // Windows bends relative moves by the user's pointer speed and acceleration, so go to an
        // absolute place. A hidden cursor means a game that reads the relative ones.
        physical_pixels();
        if let Some(at) = pointer() {
            let (x, y) = (at.x.saturating_add(dx), at.y.saturating_add(dy));
            let (x, y) = self.area().map_or((x, y), |area| area.nearest(x, y));
            return move_to_pixel(x, y);
        }
        send(&[mouse(MOUSEEVENTF_MOVE, dx, dy, 0)])
    }

    pub fn move_to(&mut self, display: &str, x: u16, y: u16) -> Result<()> {
        physical_pixels();
        let (x, y) = Area::of(display)?.at(x, y);
        move_to_pixel(x, y)
    }

    pub fn touch(&mut self, display: &str, fingers: &[Finger]) -> Result<()> {
        physical_pixels();
        let area = match fingers {
            [] => None,
            _ => Some(Area::of(display)?),
        };
        let at: Vec<_> = fingers
            .iter()
            .zip(area.iter().cycle())
            .map(|(finger, area)| (finger.id, area.at(finger.x, finger.y)))
            .collect();
        self.touch.set(&at)
    }

    pub fn pen(&mut self, display: &str, pen: Option<Pen>) -> Result<()> {
        physical_pixels();
        let at = match pen {
            Some(pen) => Some((pen, Area::of(display)?.at(pen.x, pen.y))),
            None => None,
        };
        self.pen.set(at)
    }

    pub fn scroll(&mut self, dx: i32, dy: i32) -> Result<()> {
        let mut events = Vec::with_capacity(2);
        if dy != 0 {
            events.push(mouse(MOUSEEVENTF_WHEEL, 0, 0, -dy));
        }
        if dx != 0 {
            events.push(mouse(MOUSEEVENTF_HWHEEL, 0, 0, dx));
        }
        send(&events)?;
        reaches(under_cursor())
    }

    pub fn press(&mut self, press: Press, down: bool) -> Result<()> {
        match press {
            Press::Button(button) => {
                send(&[click(button, down)])?;
                reaches(under_cursor())
            }
            Press::Key(key) => type_keys(&[key_event(key, down)]),
        }
    }

    pub fn text(&mut self, text: &str) -> Result<()> {
        let mut events = Vec::with_capacity(text.len() * 2);
        for (stroke, down) in keys::strokes(text) {
            events.push(match stroke {
                Stroke::Unit(unit) => keyboard(0, unit, KEYEVENTF_UNICODE, down),
                Stroke::Key(usage) => key_event(keys::find(usage)?, down),
            });
        }
        type_keys(&events)
    }
}

/// None while it is hidden.
fn pointer() -> Option<POINT> {
    let mut cursor = CURSORINFO {
        cbSize: size_of::<CURSORINFO>() as u32,
        ..Default::default()
    };
    let known = unsafe { GetCursorInfo(&mut cursor) }.is_ok();
    (known && cursor.flags.0 != 0).then_some(cursor.ptScreenPos)
}

/// A display on the desktop, in physical pixels.
struct Area {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
}

impl Area {
    fn of(display: &str) -> Result<Self> {
        let mut mode = DEVMODEW {
            dmSize: size_of::<DEVMODEW>() as u16,
            ..Default::default()
        };
        let name = HSTRING::from(display);
        let found = unsafe { EnumDisplaySettingsW(&name, ENUM_CURRENT_SETTINGS, &mut mode) };
        ensure!(
            found.as_bool() && mode.dmPelsWidth > 0,
            "no display {display:?}"
        );
        let corner = unsafe { mode.Anonymous1.Anonymous2.dmPosition };
        Ok(Self {
            x: corner.x,
            y: corner.y,
            width: mode.dmPelsWidth as i32,
            height: mode.dmPelsHeight.max(1) as i32,
        })
    }

    fn contains(&self, at: POINT) -> bool {
        self.nearest(at.x, at.y) == (at.x, at.y)
    }

    fn nearest(&self, x: i32, y: i32) -> (i32, i32) {
        (
            x.clamp(self.x, self.x + self.width - 1),
            y.clamp(self.y, self.y + self.height - 1),
        )
    }

    /// 0 to 65535 across and down.
    fn at(&self, x: u16, y: u16) -> (i32, i32) {
        let scale =
            |at: u16, size: i32| (f64::from(at) / 65535.0 * f64::from(size - 1)).round() as i32;
        (
            self.x + scale(x, self.width),
            self.y + scale(y, self.height),
        )
    }
}

fn physical_pixels() {
    unsafe { SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) };
}

fn move_to_pixel(x: i32, y: i32) -> Result<()> {
    let metric = |index| i64::from(unsafe { GetSystemMetrics(index) });
    // Windows maps back with `n * size / 65536`, rounding down, so round up here.
    let scale = |at: i32, start: i64, size: i64| {
        let size = size.max(1);
        let at = (i64::from(at) - start).clamp(0, size - 1);
        ((at * 65536 + size - 1) / size) as i32
    };
    send(&[mouse(
        MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK,
        scale(x, metric(SM_XVIRTUALSCREEN), metric(SM_CXVIRTUALSCREEN)),
        scale(y, metric(SM_YVIRTUALSCREEN), metric(SM_CYVIRTUALSCREEN)),
        0,
    )])
}

fn click(button: Button, down: bool) -> INPUT {
    // SendInput means the physical buttons, which a left-handed user has swapped.
    let swapped = unsafe { GetSystemMetrics(SM_SWAPBUTTON) } != 0;
    let button = match button {
        Button::Left if swapped => Button::Right,
        Button::Right if swapped => Button::Left,
        other => other,
    };
    let (press, release, which) = match button {
        Button::Left => (MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP, 0),
        Button::Right => (MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP, 0),
        Button::Middle => (MOUSEEVENTF_MIDDLEDOWN, MOUSEEVENTF_MIDDLEUP, 0),
        // XBUTTON1 and XBUTTON2
        Button::Back => (MOUSEEVENTF_XDOWN, MOUSEEVENTF_XUP, 1),
        Button::Forward => (MOUSEEVENTF_XDOWN, MOUSEEVENTF_XUP, 2),
    };
    mouse(if down { press } else { release }, 0, 0, which)
}

fn mouse(flags: MOUSE_EVENT_FLAGS, dx: i32, dy: i32, data: i32) -> INPUT {
    INPUT {
        r#type: INPUT_MOUSE,
        Anonymous: INPUT_0 {
            mi: MOUSEINPUT {
                dx,
                dy,
                mouseData: data as u32,
                dwFlags: flags,
                ..Default::default()
            },
        },
    }
}

fn key_event(key: Key, down: bool) -> INPUT {
    match key.scan {
        // Its E1 prefix cannot be sent as a scancode.
        0xe11d => keyboard(VK_PAUSE.0, 0x45, KEYBD_EVENT_FLAGS(0), down),
        scan @ 0xe000.. => keyboard(
            0,
            scan & 0xff,
            KEYEVENTF_SCANCODE | KEYEVENTF_EXTENDEDKEY,
            down,
        ),
        scan => keyboard(0, scan, KEYEVENTF_SCANCODE, down),
    }
}

fn keyboard(vk: u16, scan: u16, flags: KEYBD_EVENT_FLAGS, down: bool) -> INPUT {
    let up = if down {
        KEYBD_EVENT_FLAGS(0)
    } else {
        KEYEVENTF_KEYUP
    };
    INPUT {
        r#type: INPUT_KEYBOARD,
        Anonymous: INPUT_0 {
            ki: KEYBDINPUT {
                wVk: VIRTUAL_KEY(vk),
                wScan: scan,
                dwFlags: flags | up,
                ..Default::default()
            },
        },
    }
}

fn type_keys(events: &[INPUT]) -> Result<()> {
    let window = unsafe { GetForegroundWindow() };
    send(events)?;
    reaches(window)
}

fn send(events: &[INPUT]) -> Result<()> {
    let sent = unsafe { SendInput(events, size_of::<INPUT>() as i32) };
    ensure!(sent as usize == events.len(), Blocked);
    Ok(())
}

fn under_cursor() -> HWND {
    let mut at = POINT::default();
    unsafe {
        let _ = GetCursorPos(&mut at);
        WindowFromPoint(at)
    }
}

/// SendInput reports success even when UIPI swallows the event, so ask who should have got it.
fn reaches(window: HWND) -> Result<()> {
    let mut process = 0;
    unsafe { GetWindowThreadProcessId(window, Some(&mut process)) };
    let own = unsafe { GetCurrentProcessId() };
    if process == 0 || process == own {
        return Ok(());
    }
    let theirs = match integrity(process) {
        Ok(level) => level,
        // Only a process that may not be looked into denies its token.
        Err(error) if error.code() == E_ACCESSDENIED => u32::MAX,
        Err(_) => return Ok(()),
    };
    ensure!(
        theirs <= integrity(own).context("own integrity level")?,
        Blocked
    );
    Ok(())
}

fn integrity(process: u32) -> windows::core::Result<u32> {
    // Room for the label and the one-part SID behind it, aligned for its pointer.
    let mut label = [0u64; 8];
    let mut len = 0;
    unsafe {
        let process = Owned::new(OpenProcess(
            PROCESS_QUERY_LIMITED_INFORMATION,
            false,
            process,
        )?);
        let mut token = Default::default();
        OpenProcessToken(*process, TOKEN_QUERY, &mut token)?;
        let token = Owned::new(token);
        GetTokenInformation(
            *token,
            TokenIntegrityLevel,
            Some(label.as_mut_ptr().cast()),
            size_of_val(&label) as u32,
            &mut len,
        )?;
        let sid = (*label.as_ptr().cast::<TOKEN_MANDATORY_LABEL>()).Label.Sid;
        let last = u32::from(*GetSidSubAuthorityCount(sid)) - 1;
        Ok(*GetSidSubAuthority(sid, last))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_place_stays_on_its_display() {
        let area = Area {
            x: -1920,
            y: 100,
            width: 1920,
            height: 1080,
        };
        assert_eq!(area.at(0, 65535), (-1920, 1179));
        assert_eq!(area.nearest(50, 50), (-1, 100));
        assert!(area.contains(POINT { x: -1, y: 100 }));
        assert!(!area.contains(POINT { x: 0, y: 100 }));
    }

    #[test]
    fn integrity_levels() {
        // Low, medium, high or system.
        let own = integrity(unsafe { GetCurrentProcessId() }).unwrap();
        assert!((0x1000..=0x4000).contains(&own), "{own:#x}");
        assert!(reaches(HWND::default()).is_ok());
        let error = anyhow::Error::from(Blocked).context("typing");
        assert!(error.is::<Blocked>());
    }
}
