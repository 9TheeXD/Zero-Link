//! Tells the owner of a computer that something waits for them, while another window is in front.

/// Blinks in the taskbar. Windows wants an installed shortcut before it shows a notification.
#[cfg(windows)]
pub async fn call_owner(_title: &str, _text: &str) {
    use windows::core::w;
    use windows::Win32::UI::WindowsAndMessaging::*;
    let mut after = None;
    // SAFETY: only reads, and a window that is gone is an error.
    unsafe {
        while let Ok(window) = FindWindowExW(None, after, w!("FLUTTER_RUNNER_WIN32_WINDOW"), None) {
            let mut process = 0;
            GetWindowThreadProcessId(window, Some(&mut process));
            if process == std::process::id() {
                let blink = FLASHWINFO {
                    cbSize: size_of::<FLASHWINFO>() as u32,
                    hwnd: window,
                    dwFlags: FLASHW_ALL | FLASHW_TIMERNOFG,
                    uCount: 5,
                    dwTimeout: 0,
                };
                let _ = FlashWindowEx(&blink);
                return;
            }
            after = Some(window);
        }
    }
}

#[cfg(target_os = "linux")]
pub async fn call_owner(title: &str, text: &str) {
    let hints = std::collections::HashMap::<&str, zbus::Variant>::new();
    // A desktop reads the text as HTML.
    let text = text.replace('&', "&amp;").replace('<', "&lt;");
    let call = async {
        zbus::Connection::session()
            .await?
            .call_method(
                Some("org.freedesktop.Notifications"),
                "/org/freedesktop/Notifications",
                Some("org.freedesktop.Notifications"),
                "Notify",
                &(
                    "Zero Link",
                    0u32,
                    "zero-link",
                    title,
                    text,
                    [""; 0],
                    hints,
                    -1,
                ),
            )
            .await
    };
    // A desktop without notifications still has the question in the app.
    let _ = call.await;
}

#[cfg(not(any(windows, target_os = "linux")))]
pub async fn call_owner(_title: &str, _text: &str) {}
