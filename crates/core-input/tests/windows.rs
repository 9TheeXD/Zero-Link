//! One test, because there is only one cursor and one keyboard focus.
#![cfg(windows)]
use core_input::{Button, Injector, Input};
use std::{
    thread::sleep,
    time::{Duration, Instant},
};
use windows::{
    Win32::{
        Foundation::{HWND, POINT},
        Graphics::Gdi::{
            GetMonitorInfoW, MONITOR_DEFAULTTOPRIMARY, MONITORINFOEXW, MonitorFromPoint,
        },
        System::StationsAndDesktops::{
            CloseDesktop, DESKTOP_CONTROL_FLAGS, DESKTOP_READOBJECTS, OpenInputDesktop,
        },
        UI::{
            HiDpi::{DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, SetThreadDpiAwarenessContext},
            Input::KeyboardAndMouse::{GetAsyncKeyState, VK_CONTROL, VK_LEFT, VK_PAUSE, VK_SHIFT},
            WindowsAndMessaging::*,
        },
    },
    core::w,
};

#[test]
fn send_input() {
    match unsafe { OpenInputDesktop(DESKTOP_CONTROL_FLAGS(0), false, DESKTOP_READOBJECTS) } {
        Ok(desktop) => unsafe { CloseDesktop(desktop).unwrap() },
        Err(error) => return println!("skipped: no input desktop: {error}"),
    }
    unsafe { SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) };
    let mut injector = Injector::new().unwrap();
    pointer(&mut injector);
    typing(&mut injector);
}

fn pointer(injector: &mut Injector) {
    let mut info = MONITORINFOEXW::default();
    info.monitorInfo.cbSize = size_of::<MONITORINFOEXW>() as u32;
    unsafe {
        let monitor = MonitorFromPoint(POINT::default(), MONITOR_DEFAULTTOPRIMARY);
        assert!(GetMonitorInfoW(monitor, (&raw mut info).cast()).as_bool());
    }
    let end = info.szDevice.iter().position(|&c| c == 0).unwrap();
    let display = String::from_utf16(&info.szDevice[..end]).unwrap();
    let area = info.monitorInfo.rcMonitor;
    println!("{display} {area:?}");
    let mut to = |x, y| {
        let display = display.clone();
        injector.apply(Input::MoveTo { display, x, y }).unwrap();
        cursor()
    };
    assert_eq!(to(0, 0), (area.left, area.top));
    assert_eq!(to(65535, 65535), (area.right - 1, area.bottom - 1));
    // Every pixel is reachable and none is off by one.
    let width = area.right - area.left;
    for pixel in 0..width {
        let x = (f64::from(pixel) * 65535.0 / f64::from(width - 1)).round() as u16;
        assert_eq!(to(x, 32768).0, area.left + pixel);
    }

    let (x, y) = to(16384, 16384);
    let mut info = CURSORINFO {
        cbSize: size_of::<CURSORINFO>() as u32,
        ..Default::default()
    };
    unsafe { GetCursorInfo(&mut info).unwrap() };
    // 200 by 100 pixels in quarter steps: no acceleration, no lost distance.
    for _ in 0..800 {
        injector
            .apply(Input::Move {
                dx: 0.25,
                dy: 0.125,
            })
            .unwrap();
    }
    if info.flags.0 == 0 {
        println!(
            "not checked: the cursor is hidden, so moves are accelerated: {:?}",
            cursor()
        );
    } else {
        assert_eq!(cursor(), (x + 200, y + 100));
    }

    let display = r"\\.\DISPLAY99".into();
    let nowhere = Input::MoveTo {
        display,
        x: 0,
        y: 0,
    };
    assert!(injector.apply(nowhere).is_err());
}

fn typing(injector: &mut Injector) {
    let edit = unsafe {
        CreateWindowExW(
            WS_EX_TOPMOST,
            w!("EDIT"),
            w!(""),
            WS_POPUP | WS_VISIBLE | WINDOW_STYLE((ES_MULTILINE | ES_WANTRETURN) as u32),
            100,
            100,
            400,
            300,
            None,
            None,
            None,
            None,
        )
    }
    .unwrap();
    pump(Duration::from_millis(500));

    // A click brings it to the front, which Windows would refuse this process otherwise.
    unsafe { SetCursorPos(300, 250).unwrap() };
    let button = Button::Left;
    for down in [true, false] {
        injector.apply(Input::Button { button, down }).unwrap();
        pump(Duration::from_millis(100));
    }
    assert_eq!(
        unsafe { GetForegroundWindow() },
        edit,
        "the click did not land"
    );

    let typed = "สวัสดีครับ ก่ำ 👋🏽 é\tx\ny";
    injector.apply(Input::Text(typed.into())).unwrap();
    expect(edit, &typed.replace('\n', "\r\n"));

    let mut key = |usage, down| injector.apply(Input::Key { usage, down }).unwrap();
    let pressed = |key: u16| {
        pump(Duration::from_millis(50));
        unsafe { GetAsyncKeyState(key.into()) < 0 }
    };
    // Shift+Left selects the y, an extended key; Backspace deletes it.
    key(0xe5, true);
    key(0x50, true);
    assert!(pressed(VK_SHIFT.0) && pressed(VK_LEFT.0));
    key(0x50, false);
    key(0xe5, false);
    key(0x2a, true);
    key(0x2a, false);
    expect(edit, &typed.replace("\ny", "\r\n"));

    key(0x48, true);
    assert!(pressed(VK_PAUSE.0));
    key(0xe0, true);
    assert!(pressed(VK_CONTROL.0));
    injector.apply(Input::ReleaseAll).unwrap();
    assert!(!pressed(VK_PAUSE.0) && !pressed(VK_CONTROL.0));
    unsafe { DestroyWindow(edit).unwrap() };
}

fn cursor() -> (i32, i32) {
    let mut at = POINT::default();
    unsafe { GetCursorPos(&mut at).unwrap() };
    (at.x, at.y)
}

fn pump(time: Duration) {
    let end = Instant::now() + time;
    while Instant::now() < end {
        let mut message = MSG::default();
        while unsafe { PeekMessageW(&mut message, None, 0, 0, PM_REMOVE) }.as_bool() {
            unsafe {
                let _ = TranslateMessage(&message);
                DispatchMessageW(&message);
            }
        }
        sleep(Duration::from_millis(5));
    }
}

fn expect(edit: HWND, wanted: &str) {
    let mut text = String::new();
    for _ in 0..50 {
        pump(Duration::from_millis(100));
        let mut units = [0; 256];
        let len = unsafe { GetWindowTextW(edit, &mut units) } as usize;
        text = String::from_utf16_lossy(&units[..len]);
        if text == wanted {
            return;
        }
    }
    assert_eq!(text, wanted);
}
