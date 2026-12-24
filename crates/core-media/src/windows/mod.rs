//! Desktop duplication, the D3D11 video processor and Media Foundation.
mod cursor;
#[cfg_attr(not(windows), allow(dead_code))]
pub(crate) mod nal;
mod plan;
mod yuv;

#[cfg(windows)]
mod capture;
#[cfg(windows)]
pub(crate) mod decode;
#[cfg(windows)]
pub use decode::has_hevc_extension;
#[cfg(windows)]
pub mod desktop;
#[cfg(windows)]
pub mod driver;
#[cfg(windows)]
pub mod elsewhere;
#[cfg(windows)]
mod encode;
#[cfg(windows)]
mod gpu;
#[cfg(windows)]
mod mft;
#[cfg(windows)]
mod pipeline;
#[cfg(windows)]
pub mod sound;
#[cfg(all(windows, test))]
pub(crate) mod tests;
#[cfg(windows)]
pub mod webcam;

#[cfg(windows)]
pub use api::*;
#[cfg(windows)]
use api::{Control, clock, monitors, outputs, text};
#[cfg(windows)]
mod api;
