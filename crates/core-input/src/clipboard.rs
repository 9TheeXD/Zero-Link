//! The text in this computer's clipboard: tells what is copied, and puts text there.
use anyhow::Result;

#[cfg(windows)]
#[path = "clipboard/windows.rs"]
mod os;
#[cfg(target_os = "linux")]
#[path = "clipboard/x11.rs"]
mod os;
#[cfg(target_os = "linux")]
mod wayland;

/// Longest text, in bytes.
pub const MAX: usize = 1 << 20;

pub struct Clipboard(Kind);

enum Kind {
    #[cfg(any(windows, target_os = "linux"))]
    Os(os::Clipboard),
    #[cfg(target_os = "linux")]
    Wayland,
}

type Wanted = Box<dyn Fn() -> bool + Send>;
type Changed = Box<dyn Fn(Option<String>) + Send>;

struct Watcher {
    wanted: Wanted,
    changed: Changed,
}

impl Clipboard {
    /// Calls `changed` with every text that is copied from now on, until the program ends. `None`
    /// stands for all else: no text, one longer than `MAX`, one that a password manager marks as a
    /// secret, or anything while it is not `wanted`, which is then not read. Lines end in `\n`.
    /// What `write` puts there may come back too.
    pub fn open(
        wanted: impl Fn() -> bool + Send + 'static,
        changed: impl Fn(Option<String>) + Send + 'static,
    ) -> Result<Self> {
        let watcher = Watcher {
            wanted: Box::new(wanted),
            changed: Box::new(changed),
        };
        #[cfg(target_os = "linux")]
        if std::env::var_os("WAYLAND_DISPLAY").is_some() && wayland::supported() {
            wayland::watch(watcher)?;
            return Ok(Self(Kind::Wayland));
        }
        // GNOME has no such protocol, but tells X11 apps.
        #[cfg(any(windows, target_os = "linux"))]
        return Ok(Self(Kind::Os(os::Clipboard::open(watcher)?)));
        #[cfg(not(any(windows, target_os = "linux")))]
        {
            let _ = (watcher.wanted, watcher.changed);
            anyhow::bail!("not on this system")
        }
    }

    /// Blocks for a moment. This program has to keep running for the text to stay on Linux.
    pub fn write(&self, text: &str) -> Result<()> {
        match &self.0 {
            #[cfg(any(windows, target_os = "linux"))]
            Kind::Os(clipboard) => clipboard.write(text),
            #[cfg(target_os = "linux")]
            Kind::Wayland => wayland::write(text),
            #[cfg(not(any(windows, target_os = "linux")))]
            _ => {
                let _ = text;
                Ok(())
            }
        }
    }
}

/// All programs share one clipboard, and so do all tests.
#[cfg(all(test, windows))]
static TESTING: std::sync::Mutex<()> = std::sync::Mutex::new(());

#[cfg(all(test, any(windows, target_os = "linux")))]
mod tests {
    use super::Clipboard;
    use super::MAX;
    use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
    use std::sync::{Arc, mpsc};
    use std::time::Duration;

    /// Two of them, as two programs would.
    #[test]
    #[cfg_attr(not(windows), ignore = "needs a desktop")]
    fn copied_text_is_told_unless_nobody_wants_it() {
        #[cfg(windows)]
        let _alone = super::TESTING.lock();
        let wanted = Arc::new(AtomicBool::new(true));
        let (sender, told) = mpsc::channel();
        let asked = wanted.clone();
        let watching = Clipboard::open(
            move || asked.load(Relaxed),
            move |text| sender.send(text).unwrap(),
        )
        .unwrap();
        let other = Clipboard::open(|| false, |_| ()).unwrap();
        let next = || told.recv_timeout(Duration::from_secs(5)).unwrap();
        for text in ["สวัสดี", "a\nb", "👋", &"ก".repeat(MAX / 3)] {
            other.write(text).unwrap();
            let got = next();
            assert!(got.as_deref() == Some(text), "{:?}", got.map(|t| t.len()));
        }
        other.write(&"x".repeat(MAX + 1)).unwrap();
        assert_eq!(next(), None);
        wanted.store(false, Relaxed);
        other.write("private").unwrap();
        assert_eq!(next(), None);
        wanted.store(true, Relaxed);
        other.write("after").unwrap();
        assert_eq!(next().as_deref(), Some("after"));

        // Its own may come back, but nothing else does.
        watching.write("own").unwrap();
        while let Ok(text) = told.recv_timeout(Duration::from_millis(300)) {
            assert_eq!(text.as_deref(), Some("own"));
        }
    }
}
