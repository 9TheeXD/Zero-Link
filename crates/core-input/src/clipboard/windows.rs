//! A window without a face that Windows tells of every change.
use super::{MAX, Watcher};
use anyhow::{Context, Result, anyhow, ensure};
use std::{sync::mpsc, thread, time::Duration};
use windows::{
    Win32::{
        Foundation::{GlobalFree, HANDLE, HGLOBAL, HWND, LPARAM, WPARAM},
        System::{
            DataExchange::{
                AddClipboardFormatListener, CloseClipboard, EmptyClipboard, GetClipboardData,
                GetClipboardOwner, IsClipboardFormatAvailable, OpenClipboard,
                RegisterClipboardFormatW, SetClipboardData,
            },
            Memory::{GMEM_MOVEABLE, GlobalAlloc, GlobalLock, GlobalSize, GlobalUnlock},
            Ole::CF_UNICODETEXT,
        },
        UI::WindowsAndMessaging::{
            CreateWindowExW, DispatchMessageW, GetMessageW, HWND_MESSAGE, MSG, PostMessageW,
            WM_APP, WM_CLIPBOARDUPDATE,
        },
    },
    core::{PCWSTR, w},
};

const TEXT: u32 = CF_UNICODETEXT.0 as u32;

/// What the window's thread writes, and where it says whether it did.
type Write = (String, mpsc::Sender<Result<()>>);

pub struct Clipboard {
    writes: mpsc::Sender<Write>,
    /// `HWND`, as a number that may go to other threads.
    window: isize,
}

impl Clipboard {
    pub fn open(watcher: Watcher) -> Result<Self> {
        let (writes, written) = mpsc::channel();
        let (sender, opened) = mpsc::channel();
        let thread = thread::Builder::new().name("clipboard".into());
        // Its messages go to the thread that made it.
        thread.spawn(move || match window() {
            Ok(window) => {
                let _ = sender.send(Ok(window.0 as isize));
                run(window, &watcher, &written);
            }
            Err(e) => drop(sender.send(Err(e))),
        })?;
        let window = opened.recv()??;
        Ok(Self { writes, window })
    }

    pub fn write(&self, text: &str) -> Result<()> {
        let (sender, answer) = mpsc::channel();
        self.writes.send((text.into(), sender))?;
        let window = HWND(self.window as _);
        // SAFETY: at worst the window is gone, which is an error.
        unsafe { PostMessageW(Some(window), WM_APP, WPARAM(0), LPARAM(0))? };
        answer.recv_timeout(Duration::from_secs(5))?
    }
}

fn window() -> Result<HWND> {
    let (style, look) = Default::default();
    let parent = Some(HWND_MESSAGE);
    // SAFETY: a class that Windows has itself, and no pointers.
    unsafe {
        let window = CreateWindowExW(
            style,
            w!("STATIC"),
            None,
            look,
            0,
            0,
            0,
            0,
            parent,
            None,
            None,
            None,
        )?;
        AddClipboardFormatListener(window)?;
        Ok(window)
    }
}

fn run(window: HWND, watcher: &Watcher, writes: &mpsc::Receiver<Write>) {
    let mut message = MSG::default();
    // SAFETY: `message` outlives the calls. 0 is the end, -1 an error.
    while unsafe { GetMessageW(&mut message, None, 0, 0) }.0 > 0 {
        match message.message {
            WM_CLIPBOARDUPDATE => {
                // SAFETY: always is.
                let owner = unsafe { GetClipboardOwner() };
                if owner.is_ok_and(|owner| owner == window) {
                    continue;
                }
                let wanted = (watcher.wanted)();
                (watcher.changed)(wanted.then(|| read(window).ok()).flatten());
            }
            WM_APP => {
                for (text, answer) in writes.try_iter() {
                    let _ = answer.send(write(window, &text));
                }
            }
            // SAFETY: a message as it came.
            _ => drop(unsafe { DispatchMessageW(&message) }),
        }
    }
}

/// Closes the clipboard again.
struct Open;

impl Open {
    fn new(window: HWND) -> Result<Self> {
        // Only one program has it at a time, and never for long.
        for _ in 0..20 {
            // SAFETY: `window` belongs to this thread.
            if unsafe { OpenClipboard(Some(window)) }.is_ok() {
                return Ok(Self);
            }
            thread::sleep(Duration::from_millis(10));
        }
        Err(anyhow!("another program keeps the clipboard"))
    }

    /// The numbers or characters it is offered as. `None` without that kind.
    fn get<T: Copy>(&self, kind: u32) -> Option<Vec<T>> {
        // SAFETY: the memory stays while the clipboard is open, and is as long as Windows says. `T`
        // is a number, which any bytes are.
        unsafe {
            let memory = HGLOBAL(GetClipboardData(kind).ok()?.0);
            let start = GlobalLock(memory) as *const T;
            if start.is_null() {
                return None;
            }
            let size = GlobalSize(memory) / size_of::<T>();
            let copy = std::slice::from_raw_parts(start, size).to_vec();
            let _ = GlobalUnlock(memory);
            Some(copy)
        }
    }

    fn set<T: Copy>(&self, kind: u32, values: &[T]) -> Result<()> {
        // SAFETY: as much is written as was asked for. Windows owns the memory if it takes it.
        unsafe {
            let memory = GlobalAlloc(GMEM_MOVEABLE, size_of_val(values))?;
            let start = GlobalLock(memory) as *mut T;
            if !start.is_null() {
                start.copy_from_nonoverlapping(values.as_ptr(), values.len());
                let _ = GlobalUnlock(memory);
                if SetClipboardData(kind, Some(HANDLE(memory.0))).is_ok() {
                    return Ok(());
                }
            }
            let _ = GlobalFree(Some(memory));
        }
        Err(anyhow!("Windows did not take the text"))
    }
}

impl Drop for Open {
    fn drop(&mut self) {
        // SAFETY: it is open.
        let _ = unsafe { CloseClipboard() };
    }
}

fn format(name: PCWSTR) -> u32 {
    // SAFETY: `name` is a constant.
    unsafe { RegisterClipboardFormatW(name) }
}

fn is_secret(clipboard: &Open) -> bool {
    // What password managers set, so that nothing keeps their text or takes it to other devices.
    let exclude = format(w!("ExcludeClipboardContentFromMonitorProcessing"));
    // SAFETY: only a number goes in.
    let excluded = unsafe { IsClipboardFormatAvailable(exclude) }.is_ok();
    let forbids = |name| {
        let said = clipboard.get::<u32>(format(name));
        said.is_some_and(|said| said.first() == Some(&0))
    };
    excluded
        || forbids(w!("CanIncludeInClipboardHistory"))
        || forbids(w!("CanUploadToCloudClipboard"))
}

fn read(window: HWND) -> Result<String> {
    let clipboard = Open::new(window)?;
    ensure!(!is_secret(&clipboard), "a secret");
    let text = clipboard.get::<u16>(TEXT).context("no text")?;
    let end = text.iter().position(|unit| *unit == 0);
    let text = String::from_utf16_lossy(&text[..end.unwrap_or(text.len())]);
    let text = text.replace("\r\n", "\n");
    ensure!(text.len() <= MAX, "too long");
    Ok(text)
}

fn write(window: HWND, text: &str) -> Result<()> {
    let text = text.replace("\r\n", "\n").replace('\n', "\r\n");
    let text: Vec<u16> = text.encode_utf16().chain([0]).collect();
    let clipboard = Open::new(window)?;
    // SAFETY: it is open.
    unsafe { EmptyClipboard()? };
    clipboard.set(TEXT, &text)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn secrets_are_not_read() {
        let _alone = crate::clipboard::TESTING.lock();
        let window = window().unwrap();
        let marks: [(PCWSTR, u32); 4] = [
            (w!("ExcludeClipboardContentFromMonitorProcessing"), 1),
            (w!("CanIncludeInClipboardHistory"), 0),
            (w!("CanUploadToCloudClipboard"), 0),
            (w!("CanIncludeInClipboardHistory"), 1),
        ];
        let read = marks.map(|(name, value)| {
            write(window, "password").unwrap();
            let clipboard = Open::new(window).unwrap();
            clipboard.set(format(name), &[value]).unwrap();
            drop(clipboard);
            read(window).is_ok()
        });
        assert_eq!(read, [false, false, false, true]);
    }
}
