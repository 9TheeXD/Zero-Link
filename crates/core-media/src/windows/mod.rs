//! Desktop duplication, the D3D11 video processor and Media Foundation.
mod cursor;
mod nal;
mod plan;

#[cfg(windows)]
mod capture;
#[cfg(windows)]
mod decode;
#[cfg(windows)]
mod encode;
#[cfg(windows)]
mod gpu;
#[cfg(windows)]
mod mft;
#[cfg(windows)]
mod pipeline;
#[cfg(all(windows, test))]
mod tests;

#[cfg(windows)]
pub use api::*;
#[cfg(windows)]
use api::{Control, clock, monitors, outputs, text};
#[cfg(windows)]
mod api;
