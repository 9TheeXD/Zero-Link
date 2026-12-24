//! Device identity, pairing and the QUIC link between paired devices.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod discovery;
mod file;
mod frame;
mod identity;
mod lan;
mod link;
mod messages;
mod node;
mod outside;
mod pairing;
mod reach;
mod router;
mod session;
mod store;
mod tls;
mod uri;
mod wake;

#[cfg(test)]
mod tests;

pub use core_proto::{
    self as proto, DeviceKind, DeviceOs, DisplayAnswer, DisplayAsk, DisplayMode, ExtraDisplay,
    FileAnswer, FileOffer, FileVerdict, Grants, Notice, NoticeAsk, NoticeChange, OfferedFile,
};
pub use frame::{read_message, write_message};
pub use lan::Way;
pub use link::Link;
pub use node::{Event, HostInfo, Node, Peer};
pub use outside::{OutsideState, close_outside};
pub use pairing::PairingCode;
pub use prost;
pub use quinn;

/// Dart does mDNS on phones, through the OS.
#[cfg(any(target_os = "android", target_os = "ios"))]
mod discovery {
    pub struct Mdns;

    impl Mdns {
        pub fn start(_: &crate::Node, _: u16) -> anyhow::Result<Self> {
            Ok(Self)
        }

        pub fn advertise(&self, _: &crate::Node, _: u16) -> anyhow::Result<()> {
            Ok(())
        }

        pub fn stop(self) {}
    }
}

/// The `DeviceOs` or `DeviceKind` with this name. One we do not know is `Unknown`.
fn named<T: serde::de::DeserializeOwned + Default>(name: &str) -> T {
    serde_json::from_value(name.into()).unwrap_or_default()
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

fn is_hex(text: &str, len: usize) -> bool {
    text.len() == len && text.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
}

/// Makes a device name safe to show and small enough for one mDNS TXT entry (255 bytes).
fn clean_name(name: &str) -> String {
    // Bidi overrides are not control characters, but let a name disguise the text around it.
    let hidden = |c: &char| matches!(c, '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}');
    let visible = name.chars().filter(|c| !c.is_control() && !hidden(c));
    let short: String = visible.take(60).collect();
    match short.trim() {
        "" => "Unknown device".into(),
        name => name.into(),
    }
}
