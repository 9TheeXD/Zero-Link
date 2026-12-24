use crate::lan::Way;
use crate::link::Link;
use crate::messages::{self, detailed};
use crate::outside::{Opener, Outside, OutsideState, usable};
use crate::session::{Door, How};
use crate::store::{Store, StoredPeer};
use crate::uri::PairingUri;
use crate::{clean_name, discovery::Mdns, file, identity::Identity, is_hex, lan};
use crate::{pairing, pairing::Code, pairing::PairingCode, tls};
use anyhow::{Context, Result, bail, ensure};
use core_proto::{DeviceKind, DeviceOs, Grants, Reach};
use quinn::{Connection, Endpoint, EndpointConfig, RecvStream, SendStream, TokioRuntime};
use socket2::{Domain, Socket, Type};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, UdpSocket};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Duration;
use std::{collections::BTreeMap, fs, io, path::Path, path::PathBuf};
use tokio::time::{Instant, sleep, timeout, timeout_at};
use tokio::{runtime::Handle, sync::watch, task::JoinHandle};

/// How long a connection that lost to a newer one stays open, so that both sides have switched
/// before it closes and neither sees a disconnect.
const RETIREMENT: Duration = Duration::from_secs(1);

const MAX_STREAMS: u32 = 64;

#[derive(Clone, Debug, PartialEq)]
pub struct Peer {
    pub fingerprint: String,
    pub name: String,
    /// What it said when it last linked.
    pub os: DeviceOs,
    pub kind: DeviceKind,
    pub connected: bool,
    /// We know an address where it hosts.
    pub dialable: bool,
    /// This device dialed the current link. False when it came in through our host, or without one.
    pub dialed_by_us: bool,
    /// What it may do on this device.
    pub granted: Grants,
    /// What it says we may do there, while linked. A hint: it decides again on every use.
    pub allowed: Grants,
    /// Its version of the app takes files and text. Only known while linked.
    pub shares: bool,
    /// Its `PROTOCOL_MINOR`, or 0 while not linked.
    pub minor: u32,
    /// `Node::wake` knows how.
    pub wakes: bool,
    /// How the current link goes, while there is one.
    pub way: Option<Way>,
}

pub struct HostInfo {
    pub fingerprint: String,
    pub port: u16,
    pub addresses: Vec<IpAddr>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    Connected(Peer),
    /// Anything else about a peer is different now: grants on either side, name, kind, direction.
    Changed(Peer),
    Disconnected {
        fingerprint: String,
        /// Out of reach, rather than ended by one of the two.
        lost: bool,
    },
    Rtt {
        fingerprint: String,
        micros: u32,
    },
    /// Seen over mDNS. A claim, not proof.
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
    CodeUsed,
    CodeLocked,
    /// How this device can be reached from outside.
    Outside(OutsideState),
}

pub(crate) type StreamHandler = Arc<dyn Fn(String, u8, RecvStream) + Send + Sync>;
pub(crate) type PacketHandler = Arc<dyn Fn(&str, u8, &[u8]) + Send + Sync>;
pub(crate) type BiStreamHandler = Arc<dyn Fn(String, u8, SendStream, RecvStream) + Send + Sync>;

/// This device on the link. Clones share the same state.
#[derive(Clone)]
pub struct Node(Arc<Inner>);

struct Inner {
    identity: Identity,
    /// Every link watches it, to tell the peer.
    name: watch::Sender<String>,
    kind: DeviceKind,
    /// Every link watches it, to tell the peer.
    outside: watch::Sender<Outside>,
    /// Held while `outside` is turned on or off.
    changing_outside: tokio::sync::Mutex<()>,
    instance: u64,
    /// Remembers the port, so that the addresses our peers stored stay good.
    port_file: PathBuf,
    /// Held while the host starts, which has to wait for the old port to come free.
    starting: tokio::sync::Mutex<()>,
    state: Mutex<State>,
}

/// Authorization, live links and events change under one lock, so `forget` cannot race a
/// handshake and events come out in the order things happened.
pub(crate) struct State {
    pub(crate) store: Store,
    links: BTreeMap<String, Route>,
    /// Connections that lost to a newer one and stay open a moment longer.
    retired: Vec<(String, Connection)>,
    /// Highest generation used with each peer, by either side.
    generations: BTreeMap<String, u64>,
    pub(crate) code: Option<Code>,
    /// Counts across codes, until the user asks for a new one.
    pub(crate) wrong_tries: u8,
    pub(crate) host: Option<Host>,
    /// Keeps this device reachable from outside.
    pub(crate) opener: Option<Opener>,
    /// The last host letting go of its sockets.
    closing: Option<JoinHandle<()>>,
    /// By fingerprint: the mDNS service it came from, and the event that told of it.
    pub(crate) nearby: BTreeMap<String, (String, Event)>,
    listener: Option<Box<dyn Fn(Event) + Send>>,
    pub(crate) on_stream: Option<StreamHandler>,
    pub(crate) on_bi_stream: Option<BiStreamHandler>,
    pub(crate) on_packet: Option<PacketHandler>,
    /// Never removed, so that watching goes on when a forgotten peer pairs again.
    watched_grants: BTreeMap<String, watch::Sender<Grants>>,
}

pub(crate) struct Host {
    /// One per IP version.
    endpoints: Vec<Endpoint>,
    port: u16,
    pub(crate) mdns: Option<Mdns>,
    runtime: Handle,
}

/// An authorized connection.
pub(crate) struct Route {
    pub(crate) connection: Connection,
    /// The peer's `Hello::instance` or `Welcome::instance`.
    pub(crate) instance: u64,
    /// Generation, then the fingerprint of the side that dialed: the same on both sides, so when
    /// two devices dial each other at once they agree on which link stays.
    pub(crate) rank: (u64, String),
    /// The last `Allowed` from the peer.
    pub(crate) allowed: Grants,
    /// The peer's `PROTOCOL_MINOR`.
    pub(crate) minor: u32,
    pub(crate) way: Way,
}

impl Route {
    fn dialed_by_us(&self, peer: &str) -> bool {
        self.rank.1 != peer
    }
}

impl Node {
    pub fn open(data_dir: &Path, name: &str, kind: DeviceKind) -> Result<Self> {
        Self::load(data_dir, name, kind).map_err(|e| detailed(messages::DATA_ERROR, e))
    }

    fn load(data_dir: &Path, name: &str, kind: DeviceKind) -> Result<Self> {
        fs::create_dir_all(data_dir)
            .with_context(|| format!("Cannot create {}", data_dir.display()))?;
        Ok(Self(Arc::new(Inner {
            identity: Identity::load_or_create(data_dir)?,
            name: watch::Sender::new(clean_name(name)),
            kind,
            outside: watch::Sender::default(),
            changing_outside: tokio::sync::Mutex::new(()),
            instance: u64::from_be_bytes(pairing::random()?),
            port_file: data_dir.join("port.json"),
            starting: tokio::sync::Mutex::new(()),
            state: Mutex::new(State {
                store: Store::load(data_dir)?,
                links: BTreeMap::new(),
                retired: Vec::new(),
                generations: BTreeMap::new(),
                code: None,
                wrong_tries: 0,
                host: None,
                opener: None,
                closing: None,
                nearby: BTreeMap::new(),
                listener: None,
                on_stream: None,
                on_bi_stream: None,
                on_packet: None,
                watched_grants: BTreeMap::new(),
            }),
        })))
    }

    pub(crate) fn identity(&self) -> &Identity {
        &self.0.identity
    }

    /// How paired devices know this one.
    pub fn fingerprint(&self) -> &str {
        &self.identity().fingerprint
    }

    /// The certificate of this device, and `message` signed with its key. Say in the message what it is
    /// for: links are proved with the same key.
    pub fn sign(&self, message: &[u8]) -> Result<(Vec<u8>, Vec<u8>)> {
        self.identity().sign(message)
    }

    pub(crate) fn name(&self) -> String {
        self.0.name.borrow().clone()
    }

    pub(crate) fn watch_name(&self) -> watch::Receiver<String> {
        self.0.name.subscribe()
    }

    /// Tells linked peers and the network. Others hear it on the next link.
    pub fn rename(&self, name: &str) -> Result<()> {
        self.0.name.send_replace(clean_name(name));
        let state = self.state();
        let host = state.host.as_ref();
        host.and_then(|host| Some((host.mdns.as_ref()?, host.port)))
            .map_or(Ok(()), |(mdns, port)| mdns.advertise(self, port))
    }

    pub(crate) fn outside(&self) -> &watch::Sender<Outside> {
        &self.0.outside
    }

    pub(crate) async fn changing_outside(&self) -> tokio::sync::MutexGuard<'_, ()> {
        self.0.changing_outside.lock().await
    }

    /// Where it listens, while it does.
    pub(crate) fn port(&self) -> Option<u16> {
        self.state().host.as_ref().map(|host| host.port)
    }

    pub(crate) fn kind(&self) -> DeviceKind {
        self.0.kind
    }

    pub(crate) fn instance(&self) -> u64 {
        self.0.instance
    }

    pub(crate) fn state(&self) -> MutexGuard<'_, State> {
        self.0.state.lock().unwrap()
    }

    /// Replaces the listener, and tells it which devices are nearby and how outside stands. It runs under the
    /// node's lock: it must not block or call the node.
    pub fn listen(&self, listener: impl Fn(Event) + Send + 'static) {
        let mut state = self.state();
        state.listener = Some(Box::new(listener));
        for (_, event) in state.nearby.values() {
            state.emit(event.clone());
        }
        let outside = self.0.outside.borrow().state;
        if outside != OutsideState::Off {
            state.emit(Event::Outside(outside));
        }
    }

    /// Must run inside a tokio runtime, which then serves the peers.
    pub async fn start_host(&self) -> Result<HostInfo> {
        let _starting = self.0.starting.lock().await;
        if self.state().host.is_none() {
            let started = self.listen_for_peers().await;
            started.map_err(|e| detailed(messages::CANNOT_HOST, e))?;
        }
        Ok(HostInfo {
            fingerprint: self.identity().fingerprint.clone(),
            port: self.port().context(messages::CANNOT_HOST)?,
            addresses: lan::addresses(),
        })
    }

    async fn listen_for_peers(&self) -> Result<()> {
        // Only a preference, so a damaged file is no error. Port 0 lets the OS choose.
        let last = file::read(&self.0.port_file).ok().flatten().unwrap_or(0);
        let closing = self.state().closing.take();
        let mut sockets = claim(last);
        if let Some(closing) = closing {
            let _ = closing.await;
            // quinn lets go of the old sockets a moment after its endpoints are done.
            for _ in 0..25 {
                sockets = claim(last);
                if !sockets.as_ref().is_err_and(is_taken) {
                    break;
                }
                sleep(Duration::from_millis(20)).await;
            }
        }
        // A free IPv4 port may still be taken for IPv6, so one try is not enough.
        for _ in 0..16 {
            if sockets.as_ref().is_err_and(is_taken) {
                sockets = claim(0);
            }
        }
        let config = tls::server_config(self.identity())?;
        let start = |socket| endpoint(socket, Some(config.clone()));
        let endpoints: Vec<_> = sockets?.into_iter().map(start).collect::<Result<_, _>>()?;
        let port = endpoints[0].local_addr()?.port();
        if port != last {
            let _ = file::write(&self.0.port_file, &port);
        }
        let mut state = self.state();
        let door = Arc::new(Door::default());
        for endpoint in &endpoints {
            tokio::spawn(self.clone().accept_peers(endpoint.clone(), door.clone()));
        }
        let mdns = Mdns::start(self, port)
            .inspect_err(|e| eprintln!("mDNS is off, pairing by code still works: {e:#}"))
            .ok();
        state.host = Some(Host {
            endpoints,
            port,
            mdns,
            runtime: Handle::current(),
        });
        Ok(())
    }

    /// Links we dialed stay up. Needs no runtime.
    pub fn stop_host(&self) {
        let mut state = self.state();
        let Some(host) = state.host.take() else {
            return;
        };
        if let Some(mdns) = host.mdns {
            mdns.stop();
        }
        for fingerprint in std::mem::take(&mut state.nearby).into_keys() {
            state.emit(Event::NearbyGone { fingerprint });
        }
        for peer in state.inbound(|_| true) {
            state.end(&peer, "stopped listening", false);
        }
        for endpoint in &host.endpoints {
            endpoint.close(0u32.into(), b"stopped listening");
        }
        state.closing = Some(host.runtime.spawn(release_port(host.endpoints)));
    }

    /// Replaces the last code. `by_user` also unlocks the digits.
    pub fn new_pairing_code(&self, by_user: bool) -> Result<PairingCode> {
        let mut state = self.state();
        let port = state.host.as_ref().map(|host| host.port);
        let port = port.context(messages::NOT_HOSTING)?;
        let hosts = lan::addresses();
        ensure!(!hosts.is_empty(), messages::NO_NETWORK);
        let code = state.renew_code(by_user)?;
        let uri = PairingUri {
            hosts,
            port,
            fingerprint: self.identity().fingerprint.clone(),
            token: code.token.clone(),
            name: self.name(),
        };
        Ok(PairingCode {
            uri: uri.build(),
            digits: code.digits.clone(),
        })
    }

    pub async fn pair(&self, uri: &str) -> Result<Peer> {
        let uri = PairingUri::parse(uri)?;
        ensure!(
            uri.fingerprint != self.identity().fingerprint,
            messages::OWN_DEVICE
        );
        let addresses = uri.hosts.iter().map(|ip| (*ip, uri.port).into()).collect();
        let how = How::Token(uri.fingerprint, uri.token);
        self.dial(how, addresses).await
    }

    /// `addresses` are "ip:port" or "[ipv6]:port".
    pub async fn pair_with_digits(&self, addresses: &[String], digits: &str) -> Result<Peer> {
        let six = digits.len() == 6 && digits.bytes().all(|b| b.is_ascii_digit());
        ensure!(six, messages::BAD_DIGITS);
        let addresses = addresses.iter().map(|a| parse_address(a));
        let addresses = addresses.collect::<Result<Vec<_>>>()?;
        self.dial(How::Digits(digits.into()), addresses).await
    }

    /// `addresses` are hints, so malformed ones are skipped.
    pub async fn connect(&self, fingerprint: &str, addresses: &[String]) -> Result<Peer> {
        let known = self.state().store.peers().get(fingerprint).cloned();
        let known = known.context(messages::NOT_PAIRED)?;
        let mut all: Vec<SocketAddr> = addresses.iter().filter_map(|a| a.parse().ok()).collect();
        all.extend(known.addresses);
        all.extend(known.elsewhere);
        self.dial(How::Paired(fingerprint.into()), all).await
    }

    pub fn disconnect(&self, fingerprint: &str) {
        self.state()
            .end(fingerprint, "disconnected by the other device", false);
    }

    /// The current connection to a linked peer, for opening streams.
    pub fn link(&self, fingerprint: &str) -> Option<Link> {
        let state = self.state();
        let route = state.links.get(fingerprint)?;
        Some(Link {
            peer: fingerprint.into(),
            minor: route.minor,
            connection: route.connection.clone(),
        })
    }

    /// Replaces the handler for streams that peers open, called with the peer's fingerprint and
    /// the stream's kind. Dropping the stream refuses it, which is how to treat an unknown kind.
    pub fn on_stream(&self, handler: impl Fn(String, u8, RecvStream) + Send + Sync + 'static) {
        self.state().on_stream = Some(Arc::new(handler));
    }

    /// Like `on_stream`, for two-way streams. Dropping both halves refuses one: the opener's writes
    /// fail and its reads end. The half we send on starts at priority 0.
    pub fn on_bi_stream(
        &self,
        handler: impl Fn(String, u8, SendStream, RecvStream) + Send + Sync + 'static,
    ) {
        self.state().on_bi_stream = Some(Arc::new(handler));
    }

    /// Replaces the handler for `Link::send_packet`, called with the peer's fingerprint, the packet's
    /// kind and the rest. It must not block.
    pub fn on_packet(&self, handler: impl Fn(&str, u8, &[u8]) + Send + Sync + 'static) {
        self.state().on_packet = Some(Arc::new(handler));
    }

    /// What this peer may do on this device now. All off for a device that is not paired.
    pub fn grants(&self, fingerprint: &str) -> Grants {
        self.state().grants(fingerprint)
    }

    /// Replaces what a paired peer may do on this device, and tells it. A revoked grant is off in
    /// `grants` and `watch_grants` when this returns, even if saving failed. The link and its
    /// streams stay open, so whatever runs on a grant must watch it and stop.
    pub fn set_grants(&self, fingerprint: &str, grants: Grants) -> Result<()> {
        let mut state = self.state();
        let before = state.peer(fingerprint);
        let saved = state.store.set_grants(fingerprint, grants);
        state.publish_grants(fingerprint);
        state.tell_change(fingerprint, before);
        saved
    }

    /// `grants` as it changes, across links, `forget` and new pairings. For the whole time a
    /// feature serves a peer, it must also wait for
    /// `watch.wait_for(|grants| !grants.<feature>)` and stop when that completes. This looks at
    /// the current grants first, so a change just before the call is not missed.
    pub fn watch_grants(&self, fingerprint: &str) -> watch::Receiver<Grants> {
        let mut state = self.state();
        let now = state.grants(fingerprint);
        let watched = state.watched_grants.entry(fingerprint.into());
        watched
            .or_insert_with(|| watch::Sender::new(now))
            .subscribe()
    }

    pub fn peers(&self) -> Vec<Peer> {
        let state = self.state();
        let peers = state.store.peers().keys();
        peers.filter_map(|p| state.peer(p)).collect()
    }

    /// Remembers the network cards of a paired computer, for `wake`.
    pub fn set_cards(&self, fingerprint: &str, cards: Vec<[u8; 6]>) -> Result<()> {
        let mut state = self.state();
        let stored = state.store.peers().get(fingerprint).cloned();
        let stored = stored.context(messages::NOT_PAIRED)?;
        let before = state.peer(fingerprint);
        let saved = state
            .store
            .insert(fingerprint, StoredPeer { cards, ..stored });
        state.tell_change(fingerprint, before);
        saved
    }

    /// Sends the magic packet to every network this device is on. Nothing tells whether it arrived.
    pub fn wake(&self, fingerprint: &str) -> Result<()> {
        let cards = self.state().cards(fingerprint);
        crate::wake::wake(&cards)
    }

    pub fn forget(&self, fingerprint: &str) -> Result<()> {
        ensure!(is_hex(fingerprint, 64), messages::BAD_FINGERPRINT);
        let mut state = self.state();
        let saved = state.store.remove(fingerprint);
        state.publish_grants(fingerprint);
        state.end(fingerprint, "unpaired", false);
        saved.map_err(|e| detailed(messages::DATA_ERROR, e))
    }
}

impl State {
    pub(crate) fn emit(&self, event: Event) {
        if let Some(listener) = &self.listener {
            listener(event);
        }
    }

    pub(crate) fn peer(&self, fingerprint: &str) -> Option<Peer> {
        let stored = self.store.peers().get(fingerprint)?;
        let link = self.links.get(fingerprint);
        Some(Peer {
            fingerprint: fingerprint.into(),
            name: stored.name.clone(),
            os: stored.os.try_into().unwrap_or_default(),
            kind: stored.kind.try_into().unwrap_or_default(),
            connected: link.is_some(),
            dialable: !stored.addresses.is_empty() || !stored.elsewhere.is_empty(),
            dialed_by_us: link.is_some_and(|l| l.dialed_by_us(fingerprint)),
            granted: stored.grants,
            allowed: link.map(|l| l.allowed).unwrap_or_default(),
            shares: link.is_some_and(|l| l.minor >= 1),
            minor: link.map_or(0, |l| l.minor),
            wakes: !stored.cards.is_empty(),
            way: link.map(|l| l.way),
        })
    }

    fn grants(&self, fingerprint: &str) -> Grants {
        let stored = self.store.peers().get(fingerprint);
        stored.map(|p| p.grants).unwrap_or_default()
    }

    /// The peers whose link came in through our host.
    pub(crate) fn inbound(&self, which: impl Fn(&Route) -> bool) -> Vec<String> {
        let links = self.links.iter();
        let inbound = links.filter(|(peer, link)| !link.dialed_by_us(peer) && which(link));
        inbound.map(|(peer, _)| peer.clone()).collect()
    }

    fn cards(&self, fingerprint: &str) -> Vec<[u8; 6]> {
        let stored = self.store.peers().get(fingerprint);
        stored.map(|p| p.cards.clone()).unwrap_or_default()
    }

    fn publish_grants(&self, fingerprint: &str) {
        if let Some(watched) = self.watched_grants.get(fingerprint) {
            watched.send_replace(self.grants(fingerprint));
        }
    }

    fn tell_change(&self, fingerprint: &str, before: Option<Peer>) {
        let now = self.peer(fingerprint);
        if now == before {
            return;
        }
        let was_connected = before.is_some_and(|p| p.connected);
        now.into_iter().for_each(|peer| {
            self.emit(if peer.connected && !was_connected {
                Event::Connected(peer)
            } else {
                Event::Changed(peer)
            });
        });
    }

    pub(crate) fn set_allowed(&mut self, fingerprint: &str, link: &Connection, allowed: Grants) {
        if !self.is_current(fingerprint, link) {
            return;
        }
        let before = self.peer(fingerprint);
        if let Some(route) = self.links.get_mut(fingerprint) {
            route.allowed = allowed;
        }
        self.tell_change(fingerprint, before);
    }

    pub(crate) fn set_name(&mut self, fingerprint: &str, link: &Connection, name: &str) {
        let stored = self.store.peers().get(fingerprint).cloned();
        let Some(stored) = stored.filter(|_| self.is_current(fingerprint, link)) else {
            return;
        };
        let before = self.peer(fingerprint);
        let name = clean_name(name);
        // Not saved is not lost: the next link brings it again.
        let _ = self
            .store
            .insert(fingerprint, StoredPeer { name, ..stored });
        self.tell_change(fingerprint, before);
    }

    /// What the peer says of this link and of itself.
    pub(crate) fn set_reach(&mut self, fingerprint: &str, link: &Connection, reach: &Reach) {
        let stored = self.store.peers().get(fingerprint).cloned();
        let Some(stored) = stored.filter(|_| self.is_current(fingerprint, link)) else {
            return;
        };
        let before = self.peer(fingerprint);
        let elsewhere = usable(&reach.addresses);
        // Not saved is not lost: the next link brings it again.
        let _ = self.store.insert(
            fingerprint,
            StoredPeer {
                elsewhere,
                ..stored
            },
        );
        if let Some(route) = self.links.get_mut(fingerprint)
            && reach.cable
        {
            route.way = Way::Cable;
        }
        self.tell_change(fingerprint, before);
    }

    pub(crate) fn next_generation(&mut self, peer: &str) -> u64 {
        let last = self.generations.entry(peer.into()).or_default();
        *last = last.saturating_add(1);
        *last
    }

    /// Remembers an authorized peer and makes `route` its only link. False if a better one exists.
    pub(crate) fn admit(
        &mut self,
        fingerprint: &str,
        mut route: Route,
        name: &str,
        os: i32,
        kind: i32,
        addresses: Vec<SocketAddr>,
    ) -> Result<bool> {
        if let Some(reason) = route.connection.close_reason() {
            return Err(reason.into());
        }
        let last = self.generations.entry(fingerprint.into()).or_default();
        *last = route.rank.0.max(*last);
        // A new instance means the peer restarted, so any link to the old one is dead.
        let better = self.links.get(fingerprint).is_some_and(|current| {
            current.connection.close_reason().is_none()
                && current.instance == route.instance
                && current.rank > route.rank
        });
        if better {
            return Ok(false);
        }
        let before = self.peer(fingerprint);
        let name = clean_name(name);
        let known = self.store.peers().get(fingerprint);
        let stored = StoredPeer {
            name,
            elsewhere: known.map(|k| k.elsewhere.clone()).unwrap_or_default(),
            os,
            kind,
            addresses,
            grants: self.grants(fingerprint),
            cards: self.cards(fingerprint),
        };
        self.store.insert(fingerprint, stored)?;
        // None were allowed until now, so no stranger ever gets a stream to a handler.
        let streams = MAX_STREAMS.into();
        route.connection.set_max_concurrent_uni_streams(streams);
        route.connection.set_max_concurrent_bi_streams(streams);
        if let Some(old) = self.links.remove(fingerprint) {
            // Good until the peer sends it again on the new link.
            route.allowed = old.allowed;
            self.retire(fingerprint, old.connection);
        }
        self.links.insert(fingerprint.into(), route);
        // Moving to a newer link is no news, unless its direction differs.
        self.tell_change(fingerprint, before);
        Ok(true)
    }

    pub(crate) fn is_current(&self, fingerprint: &str, connection: &Connection) -> bool {
        let current = self.links.get(fingerprint);
        current.is_some_and(|l| l.connection.stable_id() == connection.stable_id())
    }

    pub(crate) fn retire(&mut self, fingerprint: &str, connection: Connection) {
        self.retired.retain(|(_, c)| c.close_reason().is_none());
        self.retired.push((fingerprint.into(), connection.clone()));
        tokio::spawn(async move {
            let _ = timeout(RETIREMENT, connection.closed()).await;
            connection.close(0u32.into(), b"replaced by a newer connection");
        });
    }

    pub(crate) fn end(&mut self, fingerprint: &str, reason: &str, lost: bool) {
        for (peer, connection) in &self.retired {
            if peer == fingerprint {
                connection.close(0u32.into(), reason.as_bytes());
            }
        }
        if let Some(link) = self.links.remove(fingerprint) {
            link.connection.close(0u32.into(), reason.as_bytes());
            let fingerprint = fingerprint.into();
            self.emit(Event::Disconnected { fingerprint, lost });
        }
    }
}

/// Tells the peers, then gives the sockets back even if some peers never confirm.
async fn release_port(endpoints: Vec<Endpoint>) {
    let deadline = Instant::now() + Duration::from_millis(300);
    for endpoint in endpoints {
        let told = timeout_at(deadline, endpoint.wait_idle()).await;
        let address = endpoint.local_addr();
        if let (Err(_), Ok(address)) = (told, address) {
            // quinn keeps the previous socket after a rebind, so only the second one frees ours.
            for _ in 0..2 {
                let _ = bind(address.ip(), 0).and_then(|socket| endpoint.rebind(socket));
            }
        }
    }
}

pub(crate) fn parse_address(text: &str) -> Result<SocketAddr> {
    let text = text.trim();
    if text.parse::<IpAddr>().is_ok() {
        bail!(detailed(messages::NO_PORT, text));
    }
    match text.parse() {
        Ok(SocketAddr::V4(a)) if a.ip().is_broadcast() => {}
        Ok(a) if a.port() != 0 && !a.ip().is_unspecified() && !a.ip().is_multicast() => {
            return Ok(a);
        }
        _ => {}
    }
    bail!(detailed(messages::BAD_ADDRESS, text))
}

pub(crate) fn endpoint(
    socket: UdpSocket,
    server: Option<quinn::ServerConfig>,
) -> io::Result<Endpoint> {
    let config = EndpointConfig::default();
    Endpoint::new(config, server, socket, Arc::new(TokioRuntime))
}

/// Sockets for IPv4 and, where the system has it, IPv6 on the same port, or an error if any part
/// of the port belongs to someone else. Two sockets, because Windows lets one that serves both
/// share a port with another program's IPv4 socket, and gives all IPv4 packets to that program.
pub(crate) fn claim(port: u16) -> io::Result<Vec<UdpSocket>> {
    let v4 = bind(Ipv4Addr::UNSPECIFIED, port)?;
    let v6 = bind(Ipv6Addr::UNSPECIFIED, v4.local_addr()?.port());
    match v6 {
        Ok(v6) => Ok(vec![v4, v6]),
        Err(e) if is_taken(&e) => Err(e),
        Err(_) => Ok(vec![v4]),
    }
}

/// A socket for one IP version that no other program can share.
pub(crate) fn bind(ip: impl Into<IpAddr>, port: u16) -> io::Result<UdpSocket> {
    let address = SocketAddr::new(ip.into(), port);
    let socket = Socket::new(Domain::for_address(address), Type::DGRAM, None)?;
    if address.is_ipv6() {
        socket.set_only_v6(true)?;
    }
    // Without this, Windows lets others take the port over with SO_REUSEADDR.
    #[cfg(windows)]
    socket.set_exclusive_address(true)?;
    socket.bind(&address.into())?;
    Ok(socket.into())
}

fn is_taken(error: &io::Error) -> bool {
    // Windows reports ports reserved by Hyper-V/WSL or held exclusively as "permission denied".
    matches!(
        error.kind(),
        io::ErrorKind::AddrInUse | io::ErrorKind::PermissionDenied
    )
}
