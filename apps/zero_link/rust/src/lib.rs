#[cfg(target_os = "android")]
mod android;
pub mod api;
mod checks;
mod deck;
mod frb_generated;
mod hid;
mod guard;
mod keystore;
mod screen;
mod share;
mod ssh;
mod system;
