//! SSH for every device: terminals, commands, files and port forwarding, against an ordinary SSH
//! server or a linked device. Desktops also serve it, over a stream the caller has authorized.
mod client;
mod config;
mod dial;
mod file;
mod files;
mod forward;
mod keeper;
mod keys;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod lasting;
pub mod messages;
mod names;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod process;
mod relay;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod server;
mod session;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod sftp;
mod vault;

pub use client::{Answers, Auth, Client, ExecOutput, Prompt, Resumed, ShellInput, ShellOutput};
pub use config::{Config, Found, LeftOut, LeftOutLine, read_config};
pub use dial::{Address, Pipe, Proxy, ProxyKind, Stream};
pub use files::{Copied, Entry, Files, Kind, Progress, Transfer};
pub use forward::Forward;
pub use keys::{forget_host, known_hosts, new_key};
pub use names::check as check_name;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub use server::{Permissions, Server};
pub use session::{Event, Hop, Keep, Kept, Opener, Return, Route, Rule, Sessions, State, Target};
pub use vault::{Group, Host, Key, Ran, Saved, SavedForward, Settings, Snippet, Vault, typed};
pub use zeroize::Zeroizing;

/// Subsystem that lists the shells of a linked device, one command per line.
const SHELLS: &str = "shells@zero-link";
/// Subsystem that opens a lasting terminal, or comes back to one. The request follows it.
const SHELL: &str = "shell@zero-link\n";
/// Extended data in which a client tells how much output of a lasting terminal it has.
const ACK: u32 = 0x5a4c;

/// AES first: every device of the last ten years has it in hardware.
fn preferred() -> russh::Preferred {
    use russh::{Preferred, cipher::*};
    const ORDER: &[Name] = &[
        AES_256_GCM,
        CHACHA20_POLY1305,
        AES_256_CTR,
        AES_192_CTR,
        AES_128_CTR,
    ];
    Preferred {
        cipher: ORDER.into(),
        ..Preferred::DEFAULT
    }
}
