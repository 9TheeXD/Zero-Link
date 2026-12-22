//! The whole surface Dart sees. Logic lives in `core-net`; this file only forwards.
use crate::frb_generated::StreamSink;
use anyhow::{Context, Result};
use core_net::{Event, Node, Peer};
use std::path::Path;
use std::sync::Mutex;

static NODE: Mutex<Option<Node>> = Mutex::new(None);

fn node() -> Result<Node> {
    let node = NODE.lock().unwrap().clone();
    node.context("The link is not started")
}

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
    Connected {
        peer: PeerInfo,
    },
    Disconnected {
        fingerprint: String,
    },
    /// Application-level ping round trip, about once per second per connection.
    Rtt {
        fingerprint: String,
        micros: u32,
    },
}

/// Loads or creates this device's identity in `data_dir`. Call once, before anything else.
pub async fn start(data_dir: String, device_name: String) -> Result<()> {
    let mut node = NODE.lock().unwrap();
    // Android can restart the UI while this library, and its live links, stay loaded.
    if node.is_none() {
        *node = Some(Node::open(Path::new(&data_dir), &device_name)?);
    }
    Ok(())
}

/// Link events from now on. One listener at a time; a new one replaces the old.
pub fn events(sink: StreamSink<LinkEvent>) -> Result<()> {
    node()?.listen(move |event| {
        // Fails only when Dart stopped listening.
        let _ = sink.add(event.into());
    });
    Ok(())
}

/// Listens for peers and advertises over mDNS. Calling again returns the running host.
pub async fn start_host() -> Result<HostInfo> {
    let host = node()?.start_host().await?;
    Ok(HostInfo {
        port: host.port,
        addresses: host.addresses.iter().map(|ip| ip.to_string()).collect(),
    })
}

/// `zerolink://pair?...` for the QR code. Valid once, for 5 minutes; replaces the last one.
pub fn new_pairing_uri() -> Result<String> {
    node()?.new_pairing_uri()
}

/// Pairs with the host in a scanned URI, remembers it, and stays connected.
pub async fn pair(uri: String) -> Result<PeerInfo> {
    Ok(node()?.pair(&uri).await?.into())
}

/// Connects to a paired host. `addresses` are "ip:port" from discovery; last known ones are tried too.
pub async fn connect(fingerprint: String, addresses: Vec<String>) -> Result<PeerInfo> {
    let peer = node()?.connect(&fingerprint, &addresses).await?;
    Ok(peer.into())
}

pub fn disconnect(fingerprint: String) -> Result<()> {
    node()?.disconnect(&fingerprint);
    Ok(())
}

/// Every paired device, connected or not.
pub fn peers() -> Result<Vec<PeerInfo>> {
    Ok(node()?.peers().into_iter().map(PeerInfo::from).collect())
}

/// Unpairs and disconnects.
pub fn forget(fingerprint: String) -> Result<()> {
    node()?.forget(&fingerprint)
}

impl From<Peer> for PeerInfo {
    fn from(peer: Peer) -> Self {
        Self {
            fingerprint: peer.fingerprint,
            name: peer.name,
        }
    }
}

impl From<Event> for LinkEvent {
    fn from(event: Event) -> Self {
        match event {
            Event::Connected(peer) => Self::Connected { peer: peer.into() },
            Event::Disconnected { fingerprint } => Self::Disconnected { fingerprint },
            Event::Rtt {
                fingerprint,
                micros,
            } => Self::Rtt {
                fingerprint,
                micros,
            },
        }
    }
}
