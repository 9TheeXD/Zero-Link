//! The whole surface Dart sees. Logic lives in `core-net`; this file only forwards.
use crate::frb_generated::StreamSink;
use anyhow::Result;

pub struct PeerInfo {
    /// Lowercase hex SHA-256 of the peer's certificate. The peer's identity.
    pub fingerprint: String,
    pub name: String,
}

pub struct HostInfo {
    pub port: u16,
    pub addresses: Vec<String>,
}

pub enum LinkEvent {
    Connected { peer: PeerInfo },
    Disconnected { fingerprint: String },
    /// Application-level ping round trip, about once per second per connection.
    Rtt { fingerprint: String, micros: u32 },
}

/// Loads or creates this device's identity in `data_dir`. Call once, before anything else.
pub async fn start(data_dir: String, device_name: String) -> Result<()> {
    todo!()
}

/// Link events from now on. One listener at a time; a new one replaces the old.
pub fn events(sink: StreamSink<LinkEvent>) -> Result<()> {
    todo!()
}

/// Listens for peers and advertises over mDNS. Calling again returns the running host.
pub async fn start_host() -> Result<HostInfo> {
    todo!()
}

/// `zerolink://pair?...` for the QR code. Valid once, for 5 minutes; replaces the last one.
pub fn new_pairing_uri() -> Result<String> {
    todo!()
}

/// Pairs with the host in a scanned URI, remembers it, and stays connected.
pub async fn pair(uri: String) -> Result<PeerInfo> {
    todo!()
}

/// Connects to a paired host. `addresses` are "ip:port" from discovery; last known ones are tried too.
pub async fn connect(fingerprint: String, addresses: Vec<String>) -> Result<PeerInfo> {
    todo!()
}

pub fn disconnect(fingerprint: String) -> Result<()> {
    todo!()
}

/// Every paired device, connected or not.
pub fn peers() -> Result<Vec<PeerInfo>> {
    todo!()
}

/// Unpairs and disconnects.
pub fn forget(fingerprint: String) -> Result<()> {
    todo!()
}
