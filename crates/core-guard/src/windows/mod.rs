//! `door` is the side of the app; `service`, `helper` and `setup` are the program with the rights.
use anyhow::{Context, Result};
use core_media::windows::elsewhere::News;
use serde::{Deserialize, Serialize};
use windows::Win32::Foundation::HMODULE;
use windows::Win32::System::LibraryLoader::GetModuleFileNameW;
use windows::core::PCWSTR;

pub use crate::Ask;

pub mod displays;
pub mod door;
pub mod helper;
pub mod pipe;
pub mod service;
pub mod setup;
#[cfg(test)]
mod tests;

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

/// What Windows runs from this program.
pub(crate) struct Service {
    pub name: PCWSTR,
    pub title: PCWSTR,
    pub about: &'static str,
    /// The first word of its command line.
    pub word: &'static str,
    /// All that it keeps. Windows takes all others from it, and so from what it starts.
    pub rights: &'static [&'static str],
    /// Works until the event is set.
    pub listen: fn(windows::Win32::Foundation::HANDLE) -> Result<()>,
}

pub(crate) const SERVICES: [Service; 2] = [service::GUARD, displays::DISPLAYS];

/// This program, as Windows names it.
fn own_path() -> Result<std::path::PathBuf> {
    let mut path = [0; 1024];
    let size = unsafe { GetModuleFileNameW(None::<HMODULE>, &mut path) } as usize;
    let path = path.get(..size).filter(|path| !path.is_empty());
    Ok(String::from_utf16(path.context("no path")?)?.into())
}
