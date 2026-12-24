//! What a view on a PC draws to. The plugin `zl_video` adds its Flutter textures here under their
//! ids, a decoder puts pictures on them, and the plugin takes the newest one when Flutter draws.
#[cfg(target_os = "linux")]
use crate::linux_decode::Session;
#[cfg(target_os = "linux")]
pub use crate::linux_decode::Surface;
#[cfg(target_os = "linux")]
use crate::nal::{References, Sps, access_unit, hevc, split};
#[cfg(windows)]
use crate::windows::decode::Session;
#[cfg(windows)]
pub use crate::windows::decode::Surface;
#[cfg(windows)]
use crate::windows::nal::{References, Sps, access_unit, hevc, split};
use crate::{Decoded, DecoderEvents, Frame};
use anyhow::{Context, Result, anyhow};
use bytes::Bytes;
use std::collections::BTreeMap;
use std::ffi::c_void;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Instant;

#[cfg(test)]
mod tests;

/// Level 5.1, up to 4096 x 2304. Sizes come from the network, and a decoder reserves memory
/// for 16 pictures.
const MAX_PIXELS: u64 = 36_864 * 256;
/// Frames that a decoder may swallow, and times that one which has worked may fail, in a row before
/// it counts as broken.
const PATIENCE: u32 = 5;

/// On Windows `data` is the DXGI shared handle of a BGRA texture, on Linux RGBA pixels without gaps
/// between the rows.
#[repr(C)]
pub struct Picture {
    pub data: *const c_void,
    pub width: u32,
    pub height: u32,
}

/// Must not call back into this file.
type Redraw = extern "C" fn(user: *mut c_void);

struct Texture {
    redraw: Redraw,
    user: usize,
    adapter: i64,
    /// Who may draw on it, the last one that asked.
    decoder: u64,
    next: Option<Surface>,
    shown: Option<Surface>,
}

static TEXTURES: Mutex<BTreeMap<i64, Texture>> = Mutex::new(BTreeMap::new());

fn textures() -> MutexGuard<'static, BTreeMap<i64, Texture>> {
    TEXTURES.lock().unwrap_or_else(PoisonError::into_inner)
}

/// `redraw` gets `user` from any thread whenever there is a new picture. `adapter` is the LUID of
/// the GPU that Flutter draws with on Windows, 0 when unknown.
#[unsafe(no_mangle)]
pub extern "C" fn zl_video_add(texture: i64, adapter: i64, redraw: Redraw, user: *mut c_void) {
    let new = Texture {
        redraw,
        user: user as usize,
        adapter,
        decoder: 0,
        next: None,
        shown: None,
    };
    textures().insert(texture, new);
}

/// When it returns, `redraw` is not running and will not be called again.
#[unsafe(no_mangle)]
pub extern "C" fn zl_video_remove(texture: i64) {
    textures().remove(&texture);
}

/// The newest picture, which stays as it is until the next call. False when there is none.
///
/// # Safety
/// `picture` is valid for a write.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zl_video_picture(texture: i64, picture: *mut Picture) -> bool {
    let mut textures = textures();
    let Some(texture) = textures.get_mut(&texture) else {
        return false;
    };
    if let Some(next) = texture.next.take() {
        texture.shown = Some(next);
    }
    let Some(shown) = &texture.shown else {
        return false;
    };
    unsafe { picture.write(shown.picture()) };
    true
}

/// Gets every picture, too.
pub type Tap = Box<dyn FnMut(&Surface) + Send>;

/// Decodes on the thread that pushes.
pub struct Decoder {
    texture: i64,
    id: u64,
    adapter: i64,
    session: Option<Session>,
    hevc: bool,
    /// Which decoder of this PC, from the best to the last resort.
    choice: usize,
    /// How often it may still fail: never before it has shown something.
    chances: u32,
    swallowed: u32,
    references: References,
    broken: bool,
    events: DecoderEvents,
    tap: Option<Tap>,
}

impl Decoder {
    /// `texture` is the id of a `VideoTexture` in Dart. Takes it over from the decoder before.
    pub fn new(texture: i64, events: DecoderEvents) -> Result<Self> {
        static IDS: AtomicU64 = AtomicU64::new(1);
        let id = IDS.fetch_add(1, Relaxed);
        let adapter = {
            let mut textures = textures();
            let texture = textures.get_mut(&texture).context("no such texture")?;
            texture.decoder = id;
            texture.adapter
        };
        Ok(Self {
            texture,
            id,
            adapter,
            session: None,
            hevc: false,
            choice: 0,
            chances: 0,
            swallowed: 0,
            references: References::default(),
            // Nothing can be shown before a keyframe.
            broken: true,
            events,
            tap: None,
        })
    }

    pub fn tapped(texture: i64, events: DecoderEvents, tap: Tap) -> Result<Self> {
        let decoder = Self::new(texture, events)?;
        let tap = Some(tap);
        Ok(Self { tap, ..decoder })
    }

    /// Shows the frame, or reports that a keyframe is needed and ignores the rest until it comes.
    /// Only an error is final.
    pub fn push(&mut self, frame: Frame) -> Result<()> {
        let start = Instant::now();
        if frame.hevc != self.hevc {
            self.session = None;
            self.references = References::default();
            (self.choice, self.chances, self.swallowed) = (0, 0, 0);
            (self.hevc, self.broken) = (frame.hevc, true);
        }
        // Before the check below, since it has to see every frame. The numbers of the frames tell
        // of a missing one too, so HEVC does without.
        let complete = frame.hevc || self.references.follows(&frame.data);
        if self.broken && !frame.keyframe {
            return Ok(());
        }
        let Some(data) = prepare(&frame).filter(|_| complete) else {
            self.need_keyframe();
            return Ok(());
        };
        self.broken = false;
        let frame = Frame { data, ..frame };
        loop {
            let error = match self.decode(&frame) {
                Ok(Some(surface)) => {
                    self.chances = PATIENCE;
                    self.swallowed = 0;
                    if let Some(tap) = &mut self.tap {
                        tap(&surface);
                    }
                    if self.show(surface) {
                        (self.events)(Decoded::Shown(start.elapsed()));
                    }
                    return Ok(());
                }
                Ok(None) if self.swallowed < PATIENCE => {
                    self.swallowed += 1;
                    // One more frame gets it out, also when the screen there is still.
                    (self.events)(Decoded::NeedKeyframe);
                    return Ok(());
                }
                Ok(None) => anyhow!("the decoder shows nothing"),
                Err(error) => error,
            };
            // Corrupt data, which is not the decoder's fault, or a lost GPU.
            self.session = None;
            self.swallowed = 0;
            if self.chances > 0 {
                self.chances -= 1;
            } else {
                self.choice += 1;
                if self.choice >= Session::choices(self.hevc) {
                    return Err(error.context(Session::HELP));
                }
                if frame.keyframe {
                    continue;
                }
            }
            self.need_keyframe();
            return Ok(());
        }
    }

    fn decode(&mut self, frame: &Frame) -> Result<Option<Surface>> {
        let session = match &mut self.session {
            Some(session) => session,
            none => none.insert(Session::start(self.choice, self.adapter, self.hevc)?),
        };
        session.decode(frame)
    }

    /// False when the texture is gone or another decoder has it.
    fn show(&self, surface: Surface) -> bool {
        let mut textures = textures();
        let texture = textures.get_mut(&self.texture);
        let Some(texture) = texture.filter(|t| t.decoder == self.id) else {
            return false;
        };
        texture.next = Some(surface);
        (texture.redraw)(texture.user as *mut c_void);
        true
    }

    fn need_keyframe(&mut self) {
        self.broken = true;
        (self.events)(Decoded::NeedKeyframe);
    }
}

/// `None` for what no decoder should get: malformed or huge.
fn prepare(frame: &Frame) -> Option<Bytes> {
    if frame.hevc {
        if !frame.keyframe && !split(&frame.data).into_iter().any(hevc::is_set) {
            return Some(frame.data.clone());
        }
        let shown = (frame.width.into(), frame.height.into());
        let (data, (width, height)) = hevc::prepare(&frame.data, Some(shown))?;
        let fits = u64::from(width) * u64::from(height) <= MAX_PIXELS;
        return fits.then(|| data.into());
    }
    let mut sized = false;
    for nal in split(&frame.data).into_iter().filter(|n| n[0] & 31 == 7) {
        let (width, height) = Sps::parse(nal)?.coded;
        sized = u64::from(width) * u64::from(height) <= MAX_PIXELS;
        if !sized {
            return None;
        }
    }
    if !frame.keyframe {
        return Some(frame.data.clone());
    }
    let (data, keyframe) = access_unit(&frame.data, &mut Vec::new())?;
    (sized && keyframe).then(|| data.into())
}
