//! Device identity, pairing and the QUIC link between paired devices.
mod discovery;
mod file;
mod frame;
mod identity;
mod node;
mod session;
mod store;
mod tls;
mod uri;

#[cfg(test)]
mod tests;

pub use node::{Event, HostInfo, Node, Peer};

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
