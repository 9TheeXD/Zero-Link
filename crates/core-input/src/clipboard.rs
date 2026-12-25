//! The text or picture in this computer's clipboard: tells what is copied, and puts it there.
use anyhow::Result;

#[cfg(any(windows, all(test, target_os = "linux")))]
mod dib;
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
/// Largest picture, as a PNG in bytes.
pub const MAX_PICTURE: usize = 32 << 20;
/// Unpacked, each takes four bytes. More than a screen of 8K has.
const MAX_PIXELS: u64 = 40 << 20;

#[derive(Clone, Debug, PartialEq)]
pub enum Copied {
    /// Lines end in `\n`.
    Text(String),
    /// A PNG.
    Picture(Vec<u8>),
}

/// Whether this is a PNG that is safe to unpack.
pub fn is_picture(png: &[u8]) -> bool {
    let small = |(width, height)| u64::from(width) * u64::from(height) <= MAX_PIXELS;
    png.len() <= MAX_PICTURE && picture_size(png).is_some_and(small)
}

/// Width and height of a PNG, from its first bytes. `None` for anything else.
pub fn picture_size(png: &[u8]) -> Option<(u32, u32)> {
    let rest = png.strip_prefix(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR")?;
    let (width, rest) = rest.split_first_chunk()?;
    let (width, height) = (*width, *rest.first_chunk()?);
    let (width, height) = (u32::from_be_bytes(width), u32::from_be_bytes(height));
    (width > 0 && height > 0).then_some((width, height))
}

pub struct Clipboard(Kind);

enum Kind {
    #[cfg(any(windows, target_os = "linux"))]
    Os(os::Clipboard),
    #[cfg(target_os = "linux")]
    Wayland,
}

type Wanted = Box<dyn Fn() -> bool + Send>;
type Changed = Box<dyn Fn(Option<Copied>) + Send>;

struct Watcher {
    wanted: Wanted,
    changed: Changed,
}

impl Clipboard {
    /// Calls `changed` with every text that is copied from now on, or picture without a text, until
    /// the program ends. `None` stands for all else: neither of them, one that is too large, one
    /// that a password manager marks as a secret, or anything while it is not `wanted`, which is
    /// then not read. What `write` puts there may come back too.
    pub fn open(
        wanted: impl Fn() -> bool + Send + 'static,
        changed: impl Fn(Option<Copied>) + Send + 'static,
    ) -> Result<Self> {
        let watcher = Watcher {
            wanted: Box::new(wanted),
            changed: Box::new(changed),
        };
        #[cfg(target_os = "linux")]
        if wayland::supported() {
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

    /// Blocks for a moment. This program has to keep running for it to stay on Linux. A picture
    /// must be one that `is_picture` agrees to.
    pub fn write(&self, copy: &Copied) -> Result<()> {
        match &self.0 {
            #[cfg(any(windows, target_os = "linux"))]
            Kind::Os(clipboard) => clipboard.write(copy),
            #[cfg(target_os = "linux")]
            Kind::Wayland => wayland::write(copy),
            #[cfg(not(any(windows, target_os = "linux")))]
            _ => {
                let _ = copy;
                Ok(())
            }
        }
    }
}

/// What is in the clipboard now. `None` for all that `Clipboard::open` does not tell either. Blocks
/// until the program that has it hands it over.
pub fn read() -> Option<Copied> {
    #[cfg(target_os = "linux")]
    if wayland::supported() {
        return wayland::now().ok()?;
    }
    #[cfg(any(windows, target_os = "linux"))]
    return os::now().ok()?;
    #[cfg(not(any(windows, target_os = "linux")))]
    None
}

/// A watcher for `read`, and what it was told.
#[cfg(target_os = "linux")]
fn once() -> (Watcher, std::sync::mpsc::Receiver<Option<Copied>>) {
    let (sender, told) = std::sync::mpsc::channel();
    let watcher = Watcher {
        wanted: Box::new(|| true),
        changed: Box::new(move |copy| drop(sender.send(copy))),
    };
    (watcher, told)
}

/// All programs share one clipboard, and so do all tests.
#[cfg(all(test, windows))]
static TESTING: std::sync::Mutex<()> = std::sync::Mutex::new(());

#[cfg(all(test, any(windows, target_os = "linux")))]
mod tests {
    use super::{Clipboard, Copied, MAX, MAX_PIXELS, is_picture, read};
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
            other.write(&text.into()).unwrap();
            assert!(next() == Some(text.into()), "{} bytes", text.len());
            assert!(read() == Some(text.into()), "{} bytes now", text.len());
        }
        other.write(&"x".repeat(MAX + 1).as_str().into()).unwrap();
        assert_eq!(next(), None);
        assert_eq!(read(), None);
        // The second one is longer than any text.
        for (width, height) in [(3, 2), (900, 800)] {
            let picture = Copied::Picture(noise(width, height));
            other.write(&picture).unwrap();
            assert!(next().as_ref() == Some(&picture), "{width}x{height}");
            assert!(read() == Some(picture), "{width}x{height} now");
        }
        wanted.store(false, Relaxed);
        other.write(&"private".into()).unwrap();
        assert_eq!(next(), None);
        wanted.store(true, Relaxed);
        other.write(&"after".into()).unwrap();
        assert_eq!(next(), Some("after".into()));

        // Its own may come back, but nothing else does.
        watching.write(&"own".into()).unwrap();
        assert_eq!(read(), Some("own".into()));
        while let Ok(text) = told.recv_timeout(Duration::from_millis(300)) {
            assert_eq!(text, Some("own".into()));
        }
    }

    impl From<&str> for Copied {
        fn from(text: &str) -> Self {
            Self::Text(text.into())
        }
    }

    /// A PNG that is not much smaller than its pixels.
    fn noise(width: u32, height: u32) -> Vec<u8> {
        let mut png = Vec::new();
        let mut encoder = png::Encoder::new(&mut png, width, height);
        encoder.set_color(png::ColorType::Rgba);
        let mut seed = 1u32;
        let pixels: Vec<u8> = (0..width * height * 4)
            .map(|_| {
                seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                (seed >> 24) as u8
            })
            .collect();
        let mut writer = encoder.write_header().unwrap();
        writer.write_image_data(&pixels).unwrap();
        writer.finish().unwrap();
        png
    }

    #[test]
    fn only_pictures_that_fit_in_memory_are_taken() {
        let png = noise(3, 2);
        assert!(is_picture(&png));
        assert!(!is_picture(&png[1..]));
        assert!(!is_picture(&png[..20]));
        let sized = |width: u64| {
            let mut png = png.clone();
            png[16..20].copy_from_slice(&(width as u32).to_be_bytes());
            png[20..24].copy_from_slice(&1024u32.to_be_bytes());
            png
        };
        assert!(is_picture(&sized(MAX_PIXELS / 1024)));
        assert!(!is_picture(&sized(MAX_PIXELS / 1024 + 1)));
        assert!(!is_picture(&sized(0)));
        assert!(!is_picture(&sized(u32::MAX.into())));
    }
}
