//! See the library. Without a window or a console of its own.
#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(windows)]
fn main() -> std::process::ExitCode {
    use core_guard::{helper, service, setup};
    use windows::Win32::System::LibraryLoader::*;

    // Nothing from the folders in PATH, which others may write into.
    if unsafe { SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS) }.is_err() {
        return std::process::ExitCode::FAILURE;
    }
    let mut words = std::env::args().skip(1);
    let done = match words.next().as_deref() {
        Some(word @ ("service" | "displays")) => service::main(word),
        Some("helper") => helper::main(words),
        Some("allow") => setup::ask_and_allow(words),
        Some("remove") => setup::remove(),
        Some("update") => setup::update(),
        _ => Ok(()),
    };
    if done.is_ok() {
        std::process::ExitCode::SUCCESS
    } else {
        std::process::ExitCode::FAILURE
    }
}

#[cfg(not(windows))]
fn main() {}
