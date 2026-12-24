//! Devices, pairing and links. Logic lives in `core-net`; this file only forwards.
use crate::frb_generated::StreamSink;
use anyhow::{Context, Result};
use core_net::{Event, Node, Peer};
use std::path::Path;
use std::sync::Mutex;

static NODE: Mutex<Option<Node>> = Mutex::new(None);

pub(crate) fn node() -> Result<Node> {
    let node = NODE.lock().unwrap().clone();
    node.context("The link is not started")
}

pub struct PeerInfo {
    /// Lowercase hex SHA-256 of the peer's certificate. The peer's identity.
    pub fingerprint: String,
    pub name: String,
    /// What it said when it last linked. Only for showing it.
    pub os: DeviceOs,
    pub kind: DeviceKind,
    pub connected: bool,
    /// This device has reached it before, so it may connect to it again by itself. False for a
    /// peer that only ever connected to us.
    pub dialable: bool,
    /// This device dialed the current link. False when it came in through our host, or without one.
    pub dialed_by_us: bool,
    /// What the peer may do on this device. Its owner decides, with `set_grants`.
    pub granted: Grants,
    /// What this device may do on the peer, while linked. Only for showing what will work: the
    /// peer checks every use itself.
    pub allowed: Grants,
    /// It can take files and text. False while linked means that it needs an update.
    pub shares: bool,
    /// Which features it knows, as `PROTOCOL_MINOR`. 0 while not linked.
    pub minor: u32,
    /// `wake` knows how to turn it on.
    pub wakes: bool,
    /// How the link goes, while there is one.
    pub way: Option<LinkWay>,
}

pub enum LinkWay {
    /// A phone that shares its connection over USB.
    Cable,
    /// The same Wi-Fi or wired network.
    Network,
    Vpn,
    Internet,
}

/// Whether paired devices can link to this one from another network.
pub enum OutsideState {
    Off,
    /// The router is being asked.
    Looking,
    Open,
    /// Only from where there is IPv6, and if the router lets it in.
    OnlyIpv6,
    /// The home has no address of its own on the internet.
    Shared,
    /// The router opens no port.
    Closed,
}

pub enum DeviceOs {
    Unknown,
    Windows,
    Linux,
    Android,
    Ios,
}

pub enum DeviceKind {
    Unknown,
    Computer,
    Phone,
    Tablet,
}

/// What one device lets another do. All off after pairing.
pub struct Grants {
    /// See the screen.
    pub view: bool,
    /// Use mouse and keyboard.
    pub control: bool,
    pub terminal: bool,
    pub files: bool,
    /// Reach network ports.
    pub forward: bool,
    /// Have the text that is copied here, and copy text to here. Both sides must have it on.
    pub clipboard: bool,
    /// See and control what plays, and the volume of each program.
    pub media: bool,
    /// See how busy the device is. Lock, sleep, restart and shut it down.
    pub system: bool,
    /// Read its notifications, and answer them.
    pub notices: bool,
    /// Be its camera and microphone.
    pub camera: bool,
}

pub struct PairingCode {
    /// The link in the QR code. Valid once, for 5 minutes.
    pub uri: String,
    /// Six digits to type on the other device, valid as long as `uri`. None after too many wrong
    /// tries, until the user asks for a new code.
    pub digits: Option<String>,
}

pub struct HostInfo {
    /// This device's own, which phones need to advertise themselves.
    pub fingerprint: String,
    pub port: u16,
    pub addresses: Vec<String>,
}

pub enum LinkEvent {
    Connected {
        peer: PeerInfo,
    },
    /// Something else about a peer is different now, linked or not: what either side allows, its
    /// name or kind, or who dialed.
    Changed {
        peer: PeerInfo,
    },
    Disconnected {
        fingerprint: String,
        /// Out of reach, rather than ended by one of the two.
        lost: bool,
    },
    /// Application-level ping round trip, about once per second per connection.
    Rtt {
        fingerprint: String,
        micros: u32,
    },
    /// Desktop only: a computer seen over mDNS. A hint, not proof. Repeats when addresses change.
    Nearby {
        fingerprint: String,
        name: String,
        os: DeviceOs,
        kind: DeviceKind,
        addresses: Vec<String>,
    },
    NearbyGone {
        fingerprint: String,
    },
    /// The current pairing code was used, so it needs a replacement.
    CodeUsed,
    /// Too many wrong digits. Only the QR code works until the user asks for a new code.
    CodeLocked,
    Outside {
        state: OutsideState,
    },
}

/// Loads or creates this device's identity in `data_dir`. Call once, before anything else.
/// `kind` is this device's own, which only Dart can tell on phones and tablets.
pub async fn start(data_dir: String, device_name: String, kind: DeviceKind) -> Result<()> {
    let mut node = NODE.lock().unwrap();
    // Android can restart the UI while this library, and its live links, stay loaded.
    if node.is_none() {
        let opened = Node::open(Path::new(&data_dir), &device_name, kind.into())?;
        let screen = super::screen::start(&opened, Path::new(&data_dir));
        super::notices::start(&opened);
        super::share::start(&opened, screen);
        super::system::start();
        *node = Some(opened);
    }
    Ok(())
}

/// Gives this device another name, for linked devices at once.
pub fn rename(name: String) -> Result<()> {
    node()?.rename(&name)
}

/// Link events from now on. One listener at a time; a new one replaces the old.
pub fn events(sink: StreamSink<LinkEvent>) -> Result<()> {
    node()?.listen(move |event| {
        if matches!(event, Event::Connected(_)) {
            super::ssh::wake_sessions(); // one may be waiting for this device
        }
        super::system::learn(&event);
        // Fails only when Dart stopped listening.
        let _ = sink.add(event.into());
    });
    Ok(())
}

/// Listens for peers, advertises and browses over mDNS. Calling again returns the running host.
pub async fn start_host() -> Result<HostInfo> {
    let host = node()?.start_host().await?;
    Ok(HostInfo {
        fingerprint: host.fingerprint,
        port: host.port,
        addresses: host.addresses.iter().map(|ip| ip.to_string()).collect(),
    })
}

/// Stops listening and drops the links that came in through it. Phones need this to get a working
/// socket back after the OS suspended the app.
pub fn stop_host() -> Result<()> {
    node()?.stop_host();
    Ok(())
}

/// Lets paired devices link to this one over the internet, or no longer. Returns when the port of the
/// router is closed again, which may take a few seconds. How it goes comes as `Outside`.
pub async fn set_outside(wanted: bool) -> Result<()> {
    node()?.set_outside(wanted).await;
    Ok(())
}

/// The runner of a computer calls it as the last thing of the app: closes the port of the router.
#[flutter_rust_bridge::frb(ignore)]
#[no_mangle]
pub extern "C" fn zero_link_quit() {
    if let Ok(node) = node() {
        core_net::close_outside(&node);
    }
}

/// Replaces the last code. `by_user` also lifts the lock after too many wrong digits.
pub fn new_pairing_code(by_user: bool) -> Result<PairingCode> {
    let code = node()?.new_pairing_code(by_user)?;
    Ok(PairingCode {
        uri: code.uri,
        digits: code.digits,
    })
}

/// Pairs with the host in a scanned URI, remembers it, and stays connected.
pub async fn pair(uri: String) -> Result<PeerInfo> {
    Ok(node()?.pair(&uri).await?.into())
}

/// Pairs with the device at `addresses` ("ip:port" or "[ipv6]:port") by the six digits on its screen.
pub async fn pair_with_digits(addresses: Vec<String>, digits: String) -> Result<PeerInfo> {
    let peer = node()?.pair_with_digits(&addresses, &digits).await?;
    Ok(peer.into())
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

/// Replaces what a paired peer may do on this device. Works at once, also on what is running, and
/// also when this returns an error because saving failed.
pub fn set_grants(fingerprint: String, grants: Grants) -> Result<()> {
    node()?.set_grants(&fingerprint, grants.into())
}

/// Unpairs and disconnects.
pub fn forget(fingerprint: String) -> Result<()> {
    super::share::forget(&fingerprint);
    node()?.forget(&fingerprint)
}

impl From<Peer> for PeerInfo {
    fn from(peer: Peer) -> Self {
        Self {
            fingerprint: peer.fingerprint,
            name: peer.name,
            os: peer.os.into(),
            kind: peer.kind.into(),
            connected: peer.connected,
            dialable: peer.dialable,
            dialed_by_us: peer.dialed_by_us,
            granted: peer.granted.into(),
            allowed: peer.allowed.into(),
            shares: peer.shares,
            minor: peer.minor,
            wakes: peer.wakes,
            way: peer.way.map(|way| match way {
                core_net::Way::Cable => LinkWay::Cable,
                core_net::Way::Network => LinkWay::Network,
                core_net::Way::Vpn => LinkWay::Vpn,
                core_net::Way::Internet => LinkWay::Internet,
            }),
        }
    }
}

impl From<core_net::Grants> for Grants {
    fn from(grants: core_net::Grants) -> Self {
        Self {
            view: grants.view,
            control: grants.control,
            terminal: grants.terminal,
            files: grants.files,
            forward: grants.forward,
            clipboard: grants.clipboard,
            media: grants.media,
            system: grants.system,
            notices: grants.notices,
            camera: grants.camera,
        }
    }
}

impl From<Grants> for core_net::Grants {
    fn from(grants: Grants) -> Self {
        Self {
            view: grants.view,
            control: grants.control,
            terminal: grants.terminal,
            files: grants.files,
            forward: grants.forward,
            clipboard: grants.clipboard,
            media: grants.media,
            system: grants.system,
            notices: grants.notices,
            camera: grants.camera,
        }
    }
}

impl From<core_net::DeviceOs> for DeviceOs {
    fn from(value: core_net::DeviceOs) -> Self {
        match value {
            core_net::DeviceOs::Unknown => Self::Unknown,
            core_net::DeviceOs::Windows => Self::Windows,
            core_net::DeviceOs::Linux => Self::Linux,
            core_net::DeviceOs::Android => Self::Android,
            core_net::DeviceOs::Ios => Self::Ios,
        }
    }
}

impl From<core_net::DeviceKind> for DeviceKind {
    fn from(value: core_net::DeviceKind) -> Self {
        match value {
            core_net::DeviceKind::Unknown => Self::Unknown,
            core_net::DeviceKind::Computer => Self::Computer,
            core_net::DeviceKind::Phone => Self::Phone,
            core_net::DeviceKind::Tablet => Self::Tablet,
        }
    }
}

impl From<DeviceKind> for core_net::DeviceKind {
    fn from(value: DeviceKind) -> Self {
        match value {
            DeviceKind::Unknown => Self::Unknown,
            DeviceKind::Computer => Self::Computer,
            DeviceKind::Phone => Self::Phone,
            DeviceKind::Tablet => Self::Tablet,
        }
    }
}

impl From<Event> for LinkEvent {
    fn from(event: Event) -> Self {
        match event {
            Event::Connected(peer) => Self::Connected { peer: peer.into() },
            Event::Changed(peer) => Self::Changed { peer: peer.into() },
            Event::Disconnected { fingerprint, lost } => Self::Disconnected { fingerprint, lost },
            Event::Rtt {
                fingerprint,
                micros,
            } => Self::Rtt {
                fingerprint,
                micros,
            },
            Event::Nearby {
                fingerprint,
                name,
                os,
                kind,
                addresses,
            } => Self::Nearby {
                fingerprint,
                name,
                os: os.into(),
                kind: kind.into(),
                addresses,
            },
            Event::NearbyGone { fingerprint } => Self::NearbyGone { fingerprint },
            Event::CodeUsed => Self::CodeUsed,
            Event::CodeLocked => Self::CodeLocked,
            Event::Outside(state) => Self::Outside {
                state: match state {
                    core_net::OutsideState::Off => OutsideState::Off,
                    core_net::OutsideState::Looking => OutsideState::Looking,
                    core_net::OutsideState::Open => OutsideState::Open,
                    core_net::OutsideState::OnlyIpv6 => OutsideState::OnlyIpv6,
                    core_net::OutsideState::Shared => OutsideState::Shared,
                    core_net::OutsideState::Closed => OutsideState::Closed,
                },
            },
        }
    }
}
