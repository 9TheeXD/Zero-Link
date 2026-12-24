#[cfg(target_os = "android")]
mod android;
pub mod api;
mod checks;
mod frb_generated;
mod keystore;
mod notices;
mod screen;
mod share;
mod ssh;
mod system;
#[cfg(any(windows, target_os = "linux"))]
mod toast;
