#[cfg(target_os = "android")]
mod android;
pub mod api;
mod camera;
mod checks;
mod deck;
mod frb_generated;
mod guard;
mod hid;
mod keystore;
mod notices;
mod screen;
mod share;
mod ssh;
mod system;
#[cfg(any(windows, target_os = "linux"))]
mod toast;
