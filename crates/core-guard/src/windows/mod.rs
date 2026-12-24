//! `door` is the side of the app; `service`, `helper` and `setup` are the program with the rights.
use anyhow::{Context, Result};
use core_media::windows::elsewhere::News;
use serde::{Deserialize, Serialize};
use windows::Win32::Foundation::HMODULE;
use windows::Win32::System::LibraryLoader::GetModuleFileNameW;
use windows::core::PCWSTR;

pub use crate::Ask;

pub mod door;
pub mod helper;
pub mod pipe;
pub mod service;
pub mod setup;
#[cfg(test)]
mod tests;

pub(crate) const SERVICE: PCWSTR = windows::core::w!("ZeroLinkGuard");
pub const PIPE: PCWSTR = windows::core::w!(r"\\.\pipe\ZeroLinkGuard");
/// The only program that may call, beside the one of the service.
pub const APP: &str = "zero_link.exe";
pub const PROGRAM: &str = "zero_link_guard.exe";

/// To the app.
#[derive(Debug, Serialize, Deserialize)]
pub enum Tell {
    Offer([u8; crate::seal::OFFER]),
    /// The number of the protected screen that is on, or 0 again.
    Protected(u32),
    Blocked,
    News(News),
}

/// This program, as Windows names it.
fn own_path() -> Result<std::path::PathBuf> {
    let mut path = [0; 1024];
    let size = unsafe { GetModuleFileNameW(None::<HMODULE>, &mut path) } as usize;
    let path = path.get(..size).filter(|path| !path.is_empty());
    Ok(String::from_utf16(path.context("no path")?)?.into())
}
