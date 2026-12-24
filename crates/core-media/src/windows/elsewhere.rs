//! While Windows keeps a display from this process, one with the rights of the system can show it: that
//! one copies the picture into a texture which both have, and this one encodes it as always.
use super::capture::{Acquired, Boost, Duplication, Update};
use super::gpu::{Gpu, describe};
use crate::Cursor;
use anyhow::Result;
use serde::{Deserialize, Serialize};
use std::time::Duration;
use windows::Win32::Foundation::{CloseHandle, HANDLE, S_OK};
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::*;
use windows::core::{Interface, PCWSTR};

/// What the other process tells. Drop one that was not used with `discard`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum News {
    /// A handle of this process to the texture that the images are in from now on.
    Texture {
        handle: u64,
        quarter_turns: i32,
    },
    /// By its time, as in `Frame`.
    Image(u64),
    Cursor(Cursor),
}

impl News {
    pub fn discard(self) {
        if let Self::Texture { handle, .. } = self {
            let _ = unsafe { CloseHandle(HANDLE(handle as _)) };
        }
    }
}

/// Reaches the other process. Dropping it ends the showing there.
pub trait Elsewhere: Send {
    /// The next news of `display`, waiting at most so long.
    fn next(&mut self, display: &str, timeout: Duration) -> Option<News>;
    /// This process sees the display again.
    fn over(&mut self);
}

/// Neither side may wait long for the other, which can be ended at any time.
const PATIENCE: u32 = 100;
/// The only key of the texture: whoever holds it reads or writes.
const KEY: u64 = 0;

struct Shared {
    texture: ID3D11Texture2D,
    lock: IDXGIKeyedMutex,
}

impl Shared {
    fn of(texture: ID3D11Texture2D) -> Result<Self> {
        let lock = texture.cast()?;
        Ok(Self { texture, lock })
    }

    /// False when the other side does not let go of it.
    fn hold(&self, copy: impl FnOnce(&ID3D11Texture2D)) -> bool {
        // Not `AcquireSync` itself: it takes "not free in time" for a success.
        let acquire = Interface::vtable(&self.lock).AcquireSync;
        if unsafe { acquire(self.lock.as_raw(), KEY, PATIENCE) } != S_OK {
            return false;
        }
        copy(&self.texture);
        unsafe { self.lock.ReleaseSync(KEY) }.is_ok()
    }
}

/// The side of the app.
pub(super) struct Away {
    source: Box<dyn Elsewhere>,
    shared: Option<Shared>,
    quarter_turns: i32,
}

impl Away {
    pub fn new(source: Box<dyn Elsewhere>) -> Self {
        Self {
            source,
            shared: None,
            quarter_turns: 0,
        }
    }

    pub fn over(&mut self) {
        self.shared = None;
        self.source.over();
    }

    /// As `Duplication::acquire`.
    pub fn acquire(
        &mut self,
        gpu: &Gpu,
        display: &str,
        timeout: Duration,
        take: &mut dyn FnMut(Update) -> Result<()>,
    ) -> Result<Acquired> {
        match self.source.next(display, timeout) {
            None => return Ok(Acquired::Nothing),
            Some(News::Cursor(cursor)) => take(Update {
                image: None,
                cursor: Some(cursor),
                quarter_turns: self.quarter_turns,
            })?,
            Some(News::Texture {
                handle,
                quarter_turns,
            }) => {
                let device = gpu.device.cast::<ID3D11Device1>()?;
                let opened = unsafe { device.OpenSharedResource1(HANDLE(handle as _)) };
                News::Texture {
                    handle,
                    quarter_turns,
                }
                .discard();
                // Without it the last picture stays, which is no reason to end the view.
                self.shared = opened.ok().and_then(|texture| Shared::of(texture).ok());
                self.quarter_turns = quarter_turns;
            }
            Some(News::Image(time)) => {
                let Some(shared) = &self.shared else {
                    return Ok(Acquired::Nothing);
                };
                let mut taken = Ok(());
                let quarter_turns = self.quarter_turns;
                shared.hold(|texture| {
                    taken = take(Update {
                        image: Some((texture.clone(), time)),
                        cursor: None,
                        quarter_turns,
                    });
                });
                taken?;
            }
        }
        Ok(Acquired::Something)
    }
}

/// The side with the rights: shows `display` until `go_on` says no or Windows ends it. The thread has to
/// belong to the desktop that is on the screen. `give` duplicates a handle into the app.
pub fn show(
    display: &str,
    give: impl Fn(HANDLE) -> Result<u64>,
    mut tell: impl FnMut(News) -> Result<()>,
    go_on: impl Fn() -> bool,
) -> Result<()> {
    let _boost = Boost::new();
    let duplication = Duplication::open(display, false, false)?;
    let mut cursor = Cursor {
        x: 0,
        y: 0,
        visible: false,
        shape: None,
    };
    let mut shared: Option<Shared> = None;
    // The app may come late, and then a still screen would never show.
    let mut stale = true;
    while go_on() {
        let acquired = duplication.acquire(
            Duration::from_millis(50),
            stale,
            &mut cursor,
            &mut |update| {
                if let Some(cursor) = update.cursor {
                    tell(News::Cursor(cursor))?;
                }
                let Some((image, time)) = update.image else {
                    return Ok(());
                };
                let want = describe(&image);
                let layout = |d: &D3D11_TEXTURE2D_DESC| (d.Width, d.Height, d.Format);
                if shared
                    .as_ref()
                    .is_none_or(|s| layout(&describe(&s.texture)) != layout(&want))
                {
                    let (new, handle) = share(&duplication, &want)?;
                    let given = give(handle);
                    let _ = unsafe { CloseHandle(handle) };
                    tell(News::Texture {
                        handle: given?,
                        quarter_turns: update.quarter_turns,
                    })?;
                    shared = Some(new);
                }
                let context = &duplication.gpu.context;
                let held = shared.as_ref().is_some_and(|shared| {
                    shared.hold(|texture| unsafe {
                        context.CopyResource(texture, &image);
                        context.Flush();
                    })
                });
                stale = !held;
                if held {
                    tell(News::Image(time))?;
                }
                Ok(())
            },
        )?;
        if matches!(acquired, Acquired::Lost) {
            break;
        }
    }
    Ok(())
}

fn share(from: &Duplication, like: &D3D11_TEXTURE2D_DESC) -> Result<(Shared, HANDLE)> {
    let misc = D3D11_RESOURCE_MISC_SHARED_KEYEDMUTEX.0 | D3D11_RESOURCE_MISC_SHARED_NTHANDLE.0;
    let texture = from.gpu.texture(
        (like.Width, like.Height),
        like.Format,
        D3D11_RESOURCE_MISC_FLAG(misc),
    )?;
    let access = DXGI_SHARED_RESOURCE_READ.0 | DXGI_SHARED_RESOURCE_WRITE.0;
    let handle = unsafe {
        texture
            .cast::<IDXGIResource1>()?
            .CreateSharedHandle(None, access, PCWSTR::null())
    }?;
    Ok((Shared::of(texture)?, handle))
}
