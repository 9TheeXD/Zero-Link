//! Screen and sound capture, encode and decode. Each OS has one module with the same functions;
//! pixels stay on the GPU inside it. This file holds what they share.
pub mod mode;
pub mod sound;
pub mod stream;

#[cfg(target_os = "android")]
mod android;
#[cfg(target_os = "android")]
pub use android::Decoder;
// On a Mac only for its tests.
#[cfg(target_vendor = "apple")]
mod ios;
#[cfg(target_os = "ios")]
pub use ios::camera;
#[cfg(target_vendor = "apple")]
pub use ios::{Decoder, sound::Speaker};
// Its half in Rust runs wherever there are Unix sockets, so it is tested on Linux.
#[cfg(any(target_os = "ios", all(test, target_os = "linux")))]
#[path = "ios/broadcast.rs"]
pub mod broadcast;
#[cfg(target_os = "linux")]
pub mod linux;
#[cfg(target_os = "linux")]
#[path = "linux/decode.rs"]
mod linux_decode;
#[cfg(target_os = "linux")]
pub use linux::sound::Speaker;
#[cfg(any(target_os = "linux", target_os = "android", target_os = "ios"))]
#[allow(dead_code, clippy::duplicate_mod)]
#[path = "windows/nal.rs"]
mod nal;
#[cfg(target_os = "android")]
pub use nal::unit;
#[cfg(any(windows, target_os = "linux"))]
mod texture;
#[cfg(target_os = "linux")]
pub use linux::webcam;
#[cfg(any(windows, target_os = "linux"))]
pub use texture::{Decoder, Surface, Tap};
#[cfg(windows)]
pub use windows::webcam;
#[cfg(any(target_os = "android", test))]
#[path = "android/sps.rs"]
mod sps;

use bytes::Bytes;
use serde::{Deserialize, Deserializer, Serialize};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::time::Duration;

/// Set when the decoder for it failed, so that later views do not try it again.
static HEVC_FAILED: AtomicBool = AtomicBool::new(false);

/// Whether this device shows HEVC, and `by_hardware` or also by its processor.
pub fn shows_hevc(by_hardware: bool) -> bool {
    !HEVC_FAILED.load(Relaxed) && hevc_decoder(by_hardware)
}

#[cfg(target_os = "android")]
use android::hevc_decoder;
#[cfg(target_vendor = "apple")]
use ios::hevc_decoder;
#[cfg(target_os = "linux")]
use linux_decode::hevc_decoder;
#[cfg(windows)]
use windows::decode::hevc_decoder;

/// HEVC needs about a third less for the same picture, and the bitrate is what H.264 would get.
#[allow(dead_code)]
fn bits(bits_per_second: u32, hevc: bool) -> u32 {
    if hevc {
        bits_per_second / 3 * 2
    } else {
        bits_per_second
    }
}

/// One access unit, Annex B, no B-frames. The parameter sets come in front of every keyframe.
#[derive(Clone, Debug, PartialEq)]
pub struct Frame {
    pub keyframe: bool,
    /// Otherwise H.264. Its pictures may have more columns and lines than `width` and `height`,
    /// which are not shown.
    pub hevc: bool,
    /// Capture time, microseconds, on the sender's monotonic clock.
    pub time: u64,
    pub width: u16,
    pub height: u16,
    pub data: Bytes,
}

/// Travels apart from the video so the viewer can draw it without waiting for a frame.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Cursor {
    /// Hotspot position in captured pixels.
    pub x: i32,
    pub y: i32,
    pub visible: bool,
    /// Only when it changed.
    pub shape: Option<CursorShape>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct CursorShape {
    pub width: u16,
    pub height: u16,
    pub hotspot_x: u16,
    pub hotspot_y: u16,
    /// Straight alpha, `width * height * 4` bytes.
    pub rgba: Bytes,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Output {
    Frame(Frame),
    Cursor(Cursor),
    /// The owner chose these to share instead of the one asked for. Nothing comes after it.
    Displays(Vec<Display>),
    /// The display has another size now, which the places of the cursor are in. The frames can be as
    /// large as before.
    Resized,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Display {
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub primary: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Settings {
    /// The longer side is scaled down to this. Never scaled up.
    pub max_size: u32,
    pub fps: u32,
    pub bits_per_second: u32,
    /// The viewer shows HEVC too, and gets it when this device has hardware for it. Stays the last
    /// one: devices before 0.3 do not send it, and do not read it.
    #[serde(deserialize_with = "or_false")]
    pub hevc: bool,
}

fn or_false<'de, D: Deserializer<'de>>(deserializer: D) -> Result<bool, D::Error> {
    Ok(bool::deserialize(deserializer).unwrap_or(false))
}

/// What a decoder reports, from any thread.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Decoded {
    /// A frame went to the screen, this long after `push` took it.
    Shown(Duration),
    /// The frames that later ones reference are gone.
    NeedKeyframe,
}

/// Must not block or call back into the decoder.
pub type DecoderEvents = Arc<dyn Fn(Decoded) + Send + Sync>;

// Every capturing OS module provides:
//   pub fn displays() -> Result<Vec<Display>>
//   pub struct Capture; dropping it stops the capture
//   impl Capture {
//       /// `ready` is asked before each encode; false skips the frame, which is the only safe
//       /// place to drop one. Offer the newest skipped frame again until `ready` takes it, or
//       /// the last change before the screen goes still never shows. `output` runs on the
//       /// capture thread and must not block.
//       pub fn start(display: &str, settings: Settings,
//           ready: impl Fn() -> bool + Send + 'static,
//           output: impl FnMut(Result<Output>) + Send + 'static) -> Result<Self>
//       /// Also when the screen is still, because a new viewer has nothing to show yet.
//       pub fn request_keyframe(&self)
//       pub fn set_bitrate(&self, bits_per_second: u32)
//   }
// Every viewing OS module provides:
//   fn hevc_decoder(by_hardware: bool) -> bool
//   pub struct Decoder;
//   impl Decoder {
//       /// `target` is what that OS renders to.
//       pub fn new(target, events: DecoderEvents) -> Result<Self>
//       /// Shows the newest frame, without a queue. Blocks while the decoder is full, which is
//       /// what slows the sender down. Ignores frames until a keyframe when it has no state. An
//       /// error is final for that codec, and the other one may follow.
//       pub fn push(&mut self, frame: Frame) -> Result<()>
//   }

#[cfg(any(windows, test))]
pub mod windows;
#[cfg(windows)]
pub use windows::sound::Speaker;
