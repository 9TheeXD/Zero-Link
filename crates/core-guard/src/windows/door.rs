//! What the app does: carries messages between the device and the helper.
use super::pipe::Pipe;
use super::{Ask, PIPE, Tell, setup};
use anyhow::{Result, ensure};
use core_media::windows::elsewhere::{Elsewhere, News};
use std::sync::mpsc::{Receiver, Sender};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;
use windows::Win32::Foundation::GENERIC_READ;
use windows::Win32::Storage::FileSystem::*;
use windows::Win32::System::Pipes::GetNamedPipeServerProcessId;
use windows::core::Owned;

/// Fits a pointer of 512 x 512.
const MAX: usize = 2 << 20;

/// Connects to the service, which starts a helper. It gets what `asked` gives, which blocks, and ends
/// with it. `tell` hears everything but the news, on a thread of its own, and is dropped when the helper
/// is gone.
pub fn open(
    asked: impl Iterator<Item = Ask> + Send + 'static,
    news: Sender<News>,
    tell: impl Fn(Tell) + Send + 'static,
) -> Result<()> {
    // Not `GENERIC_WRITE`, which also asks to make such a pipe.
    let access = GENERIC_READ.0 | FILE_WRITE_DATA.0 | FILE_WRITE_ATTRIBUTES.0;
    let mut service = 0;
    let pipe = unsafe {
        let pipe = Owned::new(CreateFileW(
            PIPE,
            access,
            FILE_SHARE_NONE,
            None,
            OPEN_EXISTING,
            // The service learns nothing about this program that it could act as.
            FILE_FLAG_OVERLAPPED | SECURITY_SQOS_PRESENT | SECURITY_ANONYMOUS,
            None,
        )?);
        GetNamedPipeServerProcessId(*pipe, &mut service)?;
        Arc::new(Pipe(pipe))
    };
    ensure!(
        service == setup::process()?,
        "another program has the name of the service"
    );
    let to = pipe.clone();
    std::thread::Builder::new()
        .name("guard asks".into())
        .spawn(move || {
            for ask in asked {
                if to.send(&ask).is_err() {
                    return;
                }
            }
            let _ = to.send(&Ask::End);
        })?;
    std::thread::Builder::new()
        .name("guard news".into())
        .spawn(move || {
            while let Ok(told) = pipe.receive(MAX) {
                match told {
                    Tell::News(one) => {
                        if let Err(unused) = news.send(one) {
                            unused.0.discard();
                        }
                    }
                    told => tell(told),
                }
            }
        })?;
    Ok(())
}

/// The news of one view, for its capture.
pub struct Seen {
    /// Came right behind an image.
    waiting: Option<News>,
    news: Arc<Mutex<Receiver<News>>>,
    asks: Box<dyn Fn(Ask) + Send>,
}

impl Seen {
    /// `asks` reaches the helper that is there at that time, if there is one.
    pub fn new(news: Arc<Mutex<Receiver<News>>>, asks: impl Fn(Ask) + Send + 'static) -> Self {
        let mut this = Self {
            waiting: None,
            news,
            asks: Box::new(asks),
        };
        this.forget();
        this
    }

    /// What is left is about an earlier time.
    fn forget(&mut self) {
        self.waiting.take().into_iter().for_each(News::discard);
        let news = self.news.lock().unwrap_or_else(PoisonError::into_inner);
        news.try_iter().for_each(News::discard);
    }
}

impl Elsewhere for Seen {
    fn next(&mut self, display: &str, timeout: Duration) -> Option<News> {
        if let Some(waiting) = self.waiting.take() {
            return Some(waiting);
        }
        let news = self.news.lock().unwrap_or_else(PoisonError::into_inner);
        let mut next = match news.recv_timeout(timeout) {
            Ok(next) => next,
            Err(_) => {
                // Said again and again, as another helper may be there by now.
                (self.asks)(Ask::Show(Some(display.into())));
                return None;
            }
        };
        // Only the newest image counts.
        while matches!(next, News::Image(_)) {
            match news.try_recv() {
                Ok(newer @ News::Image(_)) => next = newer,
                other => {
                    self.waiting = other.ok();
                    break;
                }
            }
        }
        Some(next)
    }

    fn over(&mut self) {
        (self.asks)(Ask::Show(None));
        self.forget();
    }
}

impl Drop for Seen {
    fn drop(&mut self) {
        self.over();
    }
}
