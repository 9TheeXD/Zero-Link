use crate::{clean_name, discovery, identity::Identity, is_hex, tls, uri, uri::PairingUri};
use crate::{store::Store, store::StoredPeer};
use anyhow::{Context, Result, ensure};
use quinn::{Connection, Endpoint, EndpointConfig, TokioRuntime};
use socket2::{Domain, Socket, Type};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, UdpSocket};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::{Duration, Instant};
use std::{collections::HashMap, fs, io, path::Path};
use subtle::ConstantTimeEq;

const DEFAULT_PORT: u16 = 47800;
const TOKEN_LIFETIME: Duration = Duration::from_secs(5 * 60);

#[derive(Clone, Debug, PartialEq)]
pub struct Peer {
    pub fingerprint: String,
    pub name: String,
}

pub struct HostInfo {
    pub port: u16,
    pub addresses: Vec<IpAddr>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    Connected(Peer),
    Disconnected { fingerprint: String },
    Rtt { fingerprint: String, micros: u32 },
}

/// This device on the link. Clones share the same state.
#[derive(Clone)]
pub struct Node(Arc<Inner>);

struct Inner {
    identity: Identity,
    name: String,
    state: Mutex<State>,
}

/// Authorization, live sessions and events change under one lock, so `forget` cannot race a
/// handshake and events come out in the order things happened.
pub(crate) struct State {
    pub(crate) store: Store,
    sessions: HashMap<String, Connection>,
    pub(crate) token: Option<Token>,
    host_port: Option<u16>,
    listener: Option<Box<dyn Fn(Event) + Send>>,
}

pub(crate) struct Token {
    pub(crate) secret: String,
    pub(crate) expires: Instant,
}

impl Node {
    pub fn open(data_dir: &Path, name: &str) -> Result<Self> {
        fs::create_dir_all(data_dir)
            .with_context(|| format!("Cannot create {}", data_dir.display()))?;
        Ok(Self(Arc::new(Inner {
            identity: Identity::load_or_create(data_dir)?,
            name: clean_name(name),
            state: Mutex::new(State {
                store: Store::load(data_dir)?,
                sessions: HashMap::new(),
                token: None,
                host_port: None,
                listener: None,
            }),
        })))
    }

    pub(crate) fn identity(&self) -> &Identity {
        &self.0.identity
    }

    pub(crate) fn name(&self) -> &str {
        &self.0.name
    }

    pub(crate) fn state(&self) -> MutexGuard<'_, State> {
        self.0.state.lock().unwrap()
    }

    /// Replaces the listener. It runs under the node's lock: it must not block or call the node.
    pub fn listen(&self, listener: impl Fn(Event) + Send + 'static) {
        self.state().listener = Some(Box::new(listener));
    }

    /// Must run inside a tokio runtime, which then serves the peers.
    pub async fn start_host(&self) -> Result<HostInfo> {
        let mut state = self.state();
        let port = match state.host_port {
            Some(port) => port,
            None => {
                let socket = match bind(DEFAULT_PORT) {
                    Err(e) if is_taken(&e) => bind(0),
                    socket => socket,
                };
                let config = tls::server_config(self.identity())?;
                let endpoint = endpoint(socket.context("Cannot open a UDP port")?, Some(config))?;
                let port = endpoint.local_addr()?.port();
                tokio::spawn(self.clone().accept_peers(endpoint));
                if let Err(e) =
                    discovery::advertise(&self.identity().fingerprint, self.name(), port)
                {
                    eprintln!("mDNS is off, pairing by QR code still works: {e:#}");
                }
                state.host_port = Some(port);
                port
            }
        };
        Ok(HostInfo {
            port,
            addresses: discovery::lan_addresses(),
        })
    }

    pub fn new_pairing_uri(&self) -> Result<String> {
        let mut state = self.state();
        let port = state.host_port.context("Start hosting before pairing")?;
        let hosts = discovery::lan_addresses();
        ensure!(!hosts.is_empty(), "This device is not on a network");
        let token = uri::new_token()?;
        state.token = Some(Token {
            secret: token.clone(),
            expires: Instant::now() + TOKEN_LIFETIME,
        });
        let uri = PairingUri {
            hosts,
            port,
            fingerprint: self.identity().fingerprint.clone(),
            token,
            name: self.name().into(),
        };
        Ok(uri.build())
    }

    pub async fn pair(&self, uri: &str) -> Result<Peer> {
        let uri = PairingUri::parse(uri)?;
        ensure!(
            uri.fingerprint != self.identity().fingerprint,
            "This code belongs to this device"
        );
        let addresses = uri.hosts.iter().map(|ip| (*ip, uri.port).into()).collect();
        self.dial(&uri.fingerprint, addresses, Some(uri.token))
            .await
    }

    /// `addresses` are hints, so malformed ones are skipped.
    pub async fn connect(&self, fingerprint: &str, addresses: &[String]) -> Result<Peer> {
        let known = self.state().store.peers().get(fingerprint).cloned();
        let known = known.context("This device is not paired")?;
        let mut all: Vec<SocketAddr> = addresses.iter().filter_map(|a| a.parse().ok()).collect();
        all.extend(known.addresses);
        self.dial(fingerprint, all, None).await
    }

    pub fn disconnect(&self, fingerprint: &str) {
        self.state()
            .end(fingerprint, "disconnected by the other device");
    }

    pub fn peers(&self) -> Vec<Peer> {
        let state = self.state();
        let peers = state.store.peers().iter();
        peers
            .map(|(fingerprint, peer)| Peer {
                fingerprint: fingerprint.clone(),
                name: peer.name.clone(),
            })
            .collect()
    }

    pub fn forget(&self, fingerprint: &str) -> Result<()> {
        ensure!(is_hex(fingerprint, 64), "Not a device fingerprint");
        let mut state = self.state();
        let saved = state.store.remove(fingerprint);
        state.end(fingerprint, "unpaired");
        saved
    }
}

impl State {
    pub(crate) fn emit(&self, event: Event) {
        if let Some(listener) = &self.listener {
            listener(event);
        }
    }

    /// True once per token, and only before it expires.
    pub(crate) fn redeem(&mut self, secret: &str, now: Instant) -> bool {
        let valid = self.token.as_ref().is_some_and(|token| {
            now < token.expires && token.secret.as_bytes().ct_eq(secret.as_bytes()).into()
        });
        if valid {
            self.token = None;
        }
        valid
    }

    /// Remembers an authorized peer and makes `connection` its only one.
    pub(crate) fn admit(
        &mut self,
        connection: &Connection,
        peer: &Peer,
        addresses: Vec<SocketAddr>,
    ) -> Result<()> {
        if let Some(reason) = connection.close_reason() {
            return Err(reason.into());
        }
        let name = peer.name.clone();
        let stored = StoredPeer { name, addresses };
        self.store.insert(&peer.fingerprint, stored)?;
        let session = connection.clone();
        // shortcut: two devices dialing each other at the same instant can drop both links; pick
        // a winner by fingerprint once a device both hosts and dials.
        if let Some(old) = self.sessions.insert(peer.fingerprint.clone(), session) {
            old.close(0u32.into(), b"replaced by a newer connection");
        }
        self.emit(Event::Connected(peer.clone()));
        Ok(())
    }

    pub(crate) fn is_current(&self, fingerprint: &str, connection: &Connection) -> bool {
        let current = self.sessions.get(fingerprint);
        current.is_some_and(|c| c.stable_id() == connection.stable_id())
    }

    pub(crate) fn end(&mut self, fingerprint: &str, reason: &str) {
        if let Some(connection) = self.sessions.remove(fingerprint) {
            connection.close(0u32.into(), reason.as_bytes());
            let fingerprint = fingerprint.into();
            self.emit(Event::Disconnected { fingerprint });
        }
    }
}

pub(crate) fn endpoint(
    socket: UdpSocket,
    server: Option<quinn::ServerConfig>,
) -> io::Result<Endpoint> {
    let config = EndpointConfig::default();
    Endpoint::new(config, server, socket, Arc::new(TokioRuntime))
}

/// One socket for IPv4 and IPv6, or IPv4 only where the system has no IPv6.
pub(crate) fn bind(port: u16) -> io::Result<UdpSocket> {
    let dual_stack = || {
        let socket = Socket::new(Domain::IPV6, Type::DGRAM, None)?;
        socket.set_only_v6(false)?; // Windows defaults to true
        socket.bind(&SocketAddr::from((Ipv6Addr::UNSPECIFIED, port)).into())?;
        Ok(socket.into())
    };
    match dual_stack() {
        Err(e) if port == 0 || !is_taken(&e) => UdpSocket::bind((Ipv4Addr::UNSPECIFIED, port)),
        socket => socket,
    }
}

fn is_taken(error: &io::Error) -> bool {
    // Windows reports ports reserved by Hyper-V/WSL or held exclusively as "permission denied".
    matches!(
        error.kind(),
        io::ErrorKind::AddrInUse | io::ErrorKind::PermissionDenied
    )
}
