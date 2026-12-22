//! Types text by pasting it: uinput only knows key positions, not letters.
use anyhow::{Context, Result, bail};
use std::{
    io::Read,
    sync::{
        Arc, Mutex, MutexGuard, PoisonError,
        atomic::{AtomicU64, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};
use wl_clipboard_rs::{
    copy::{self, MimeSource, MimeType, Source},
    paste::{self, Seat},
};

/// Offered beside our text, to tell it from what someone else copied since.
const MARK: &str = "application/x-zero-link-";
/// Longest wait for the present owner to hand over what it holds.
/// shortcut: what has not arrived by then is not restored, raise it if big images get lost.
const SAVE: Duration = Duration::from_millis(500);
/// Next key, click or text after a paste.
/// shortcut: nothing tells who read the clipboard, so an app slower than this gets the later text;
/// a data-control client of our own could count the reads.
const SETTLE: Duration = Duration::from_millis(80);
/// shortcut: same blind wait, an app slower than this pastes the old clipboard.
const RESTORE: Duration = Duration::from_secs(1);

/// Both, because Shift+Insert pastes the first in most apps and the second in most terminals.
/// shortcut: GTK drops its highlight when it loses the second, so there text goes beside selected
/// text and not over it.
const KINDS: [(copy::ClipboardType, paste::ClipboardType); 2] = [
    (copy::ClipboardType::Regular, paste::ClipboardType::Regular),
    (copy::ClipboardType::Primary, paste::ClipboardType::Primary),
];

#[derive(Default)]
pub struct Clipboard(Arc<Mutex<State>>);

#[derive(Default)]
struct State {
    /// Of the last paste that has not been undone.
    pasted: Option<Instant>,
    saved: [Vec<MimeSource>; 2],
}

impl Clipboard {
    /// `press` hits the paste keys.
    pub fn paste(&self, text: &str, press: impl FnOnce() -> Result<()>) -> Result<()> {
        self.settle();
        let mut state = lock(&self.0);
        let result = state.offer(text).and_then(|()| press());
        let now = Instant::now();
        state.pasted = Some(now);
        let shared = self.0.clone();
        thread::spawn(move || {
            thread::sleep(RESTORE);
            let mut state = lock(&shared);
            if state.pasted == Some(now) {
                state.restore();
            }
        });
        result
    }

    /// Waits until the last paste has most likely been read.
    pub fn settle(&self) {
        let pasted = lock(&self.0).pasted;
        if let Some(pasted) = pasted {
            thread::sleep(SETTLE.saturating_sub(pasted.elapsed()));
        }
    }
}

impl Drop for Clipboard {
    fn drop(&mut self) {
        self.settle();
        lock(&self.0).restore();
    }
}

impl State {
    fn offer(&mut self, text: &str) -> Result<()> {
        static COUNT: AtomicU64 = AtomicU64::new(0);
        let mark = format!("{MARK}{}", COUNT.fetch_add(1, Ordering::Relaxed));
        for (i, (to, from)) in KINDS.into_iter().enumerate() {
            let types = types(from)?;
            if !ours(&types) {
                self.saved[i] = save(from, types);
            }
            let mut options = copy::Options::new();
            // Asks clipboard managers not to keep it: it may be a password.
            options.clipboard(to).sensitive(true);
            options.copy_multi(vec![
                source(MimeType::Text, text.as_bytes()),
                source(MimeType::Specific(mark.clone()), b""),
            ])?;
        }
        // The copies travel on their own connections; the paste key must not overtake them.
        let deadline = Instant::now() + SAVE;
        for (_, from) in KINDS {
            while !types(from)?.contains(&mark) {
                if Instant::now() > deadline {
                    bail!("another app keeps taking the clipboard");
                }
                thread::sleep(Duration::from_millis(1));
            }
        }
        Ok(())
    }

    /// shortcut: this process serves what it restored, so that is gone when the app closes.
    fn restore(&mut self) {
        if self.pasted.take().is_none() {
            return;
        }
        for (i, (to, from)) in KINDS.into_iter().enumerate() {
            let saved = std::mem::take(&mut self.saved[i]);
            if !types(from).is_ok_and(|types| ours(&types)) {
                continue;
            }
            let _ = if saved.is_empty() {
                copy::clear(to, copy::Seat::All)
            } else {
                let mut options = copy::Options::new();
                options.clipboard(to).omit_additional_text_mime_types(true);
                options.copy_multi(saved)
            };
        }
    }
}

fn lock(state: &Mutex<State>) -> MutexGuard<'_, State> {
    state.lock().unwrap_or_else(PoisonError::into_inner)
}

fn ours(types: &[String]) -> bool {
    types.iter().any(|kind| kind.starts_with(MARK))
}

fn types(from: paste::ClipboardType) -> Result<Vec<String>> {
    match paste::get_mime_types_ordered(from, Seat::Unspecified) {
        Err(paste::Error::ClipboardEmpty) => Ok(Vec::new()),
        Err(error @ paste::Error::MissingProtocol { .. }) => Err(error).context(
            "this desktop keeps the clipboard from apps in the background (GNOME does), so text cannot be typed",
        ),
        result => result.context("clipboard"),
    }
}

/// Every type it is offered as, the owner's favourites first.
fn save(from: paste::ClipboardType, types: Vec<String>) -> Vec<MimeSource> {
    let (send, receive) = mpsc::channel();
    // A thread, because an owner that hangs would hang the read.
    thread::spawn(move || -> Result<()> {
        for kind in types {
            let wanted = paste::MimeType::Specific(&kind);
            let (mut pipe, _) = paste::get_contents(from, Seat::Unspecified, wanted)?;
            let mut bytes = Vec::new();
            pipe.read_to_end(&mut bytes)?;
            send.send(source(MimeType::Specific(kind), &bytes))?;
        }
        Ok(())
    });
    let deadline = Instant::now() + SAVE;
    let left = || deadline.saturating_duration_since(Instant::now());
    std::iter::from_fn(|| receive.recv_timeout(left()).ok()).collect()
}

fn source(mime_type: MimeType, bytes: &[u8]) -> MimeSource {
    MimeSource {
        source: Source::Bytes(bytes.into()),
        mime_type,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(from: paste::ClipboardType, kind: &str) -> Option<Vec<u8>> {
        let kind = paste::MimeType::Specific(kind);
        let (mut pipe, _) = paste::get_contents(from, Seat::Unspecified, kind).ok()?;
        let mut bytes = Vec::new();
        pipe.read_to_end(&mut bytes).unwrap();
        Some(bytes)
    }

    fn copy(kind: &str, bytes: &[u8]) {
        let options = copy::Options::new();
        let kind = MimeType::Specific(kind.into());
        options.copy(Source::Bytes(bytes.into()), kind).unwrap();
        thread::sleep(Duration::from_millis(100));
    }

    #[test]
    #[ignore = "needs a Wayland desktop with data-control"]
    fn paste_and_restore() {
        const REGULAR: paste::ClipboardType = paste::ClipboardType::Regular;
        const PRIMARY: paste::ClipboardType = paste::ClipboardType::Primary;
        const TEXT: &str = "text/plain;charset=utf-8";
        let image: Vec<u8> = (0..3_000_000u32).map(|i| i as u8).collect();
        copy("image/png", &image);
        copy::clear(copy::ClipboardType::Primary, copy::Seat::All).unwrap();

        let clipboard = Clipboard::default();
        // Quick ones after each other must not save our own text as the user's.
        for text in ["สวัสดี", "👋", "a\nb"] {
            clipboard
                .paste(text, || {
                    assert_eq!(read(REGULAR, TEXT).unwrap(), text.as_bytes());
                    assert_eq!(read(PRIMARY, TEXT).unwrap(), text.as_bytes());
                    Ok(())
                })
                .unwrap();
        }
        assert_eq!(read(REGULAR, TEXT).unwrap(), b"a\nb");
        thread::sleep(RESTORE + Duration::from_millis(300));
        assert_eq!(types(REGULAR).unwrap(), ["image/png"]);
        assert_eq!(read(REGULAR, "image/png").unwrap(), image);
        assert!(types(PRIMARY).unwrap().is_empty());

        // What the user copies in the meantime stays.
        clipboard.paste("x", || Ok(())).unwrap();
        copy("text/html", b"<b>new</b>");
        thread::sleep(RESTORE + Duration::from_millis(300));
        assert_eq!(read(REGULAR, "text/html").unwrap(), b"<b>new</b>");

        clipboard.paste("secret", || Ok(())).unwrap();
        drop(clipboard);
        thread::sleep(Duration::from_millis(100));
        assert_eq!(read(REGULAR, "text/html").unwrap(), b"<b>new</b>");
        assert!(types(PRIMARY).unwrap().is_empty());
    }
}
