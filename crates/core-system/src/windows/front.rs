//! Which program has the focus.
use super::volume::program;
use crate::Front;
use windows::Win32::Foundation::{HWND, LPARAM};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumChildWindows, GetForegroundWindow, GetWindowThreadProcessId,
};
use windows::core::BOOL;

/// Shows the windows of the apps from the Store in its own.
const FRAME: &str = "ApplicationFrameHost";

pub async fn front() -> Option<Front> {
    Some(Box::new(|| Some(now().unwrap_or_default())))
}

fn process(window: HWND) -> u32 {
    let mut process = 0;
    // SAFETY: only writes to `process`. A window that is gone leaves it 0.
    unsafe { GetWindowThreadProcessId(window, Some(&mut process)) };
    process
}

fn now() -> Option<String> {
    // SAFETY: takes nothing.
    let window = unsafe { GetForegroundWindow() };
    let owner = process(window);
    let name = program(owner)?;
    if name != FRAME {
        return Some(name);
    }
    let mut inside = (owner, 0);
    // SAFETY: `other` gets the pointer only while this runs.
    unsafe {
        let _ = EnumChildWindows(Some(window), Some(other), LPARAM(&raw mut inside as isize));
    }
    program(inside.1)
}

/// Looks for a window of another process than the frame's.
unsafe extern "system" fn other(window: HWND, inside: LPARAM) -> BOOL {
    // SAFETY: from `now`, which waits for this.
    let inside = unsafe { &mut *(inside.0 as *mut (u32, u32)) };
    let owner = process(window);
    if owner != 0 && owner != inside.0 {
        inside.1 = owner;
    }
    (inside.1 == 0).into()
}
