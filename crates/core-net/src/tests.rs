use crate::node::{bind, endpoint};
use crate::{Event, Node, Peer, clean_name, frame, identity::Identity, tls, uri::PairingUri};
use core_proto::{Body, Hello, PROTOCOL_VERSION, RejectReason};
use quinn::crypto::rustls::{QuicClientConfig, QuicServerConfig};
use rustls::{
    pki_types::CertificateDer, sign::CertifiedKey, sign::SingleCertAndKey, version::TLS13,
};
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::time::{Duration, Instant};
use std::{fs, sync::Arc};
use tempfile::TempDir;
use tokio::sync::mpsc::{UnboundedReceiver, unbounded_channel};
use tokio::time::timeout;

const LOCALHOST: IpAddr = IpAddr::V4(Ipv4Addr::LOCALHOST);

struct Device {
    node: Node,
    events: UnboundedReceiver<Event>,
    dir: TempDir,
}

impl Device {
    fn open(name: &str) -> Self {
        Self::reopen(name, TempDir::new().unwrap())
    }

    fn reopen(name: &str, dir: TempDir) -> Self {
        let node = Node::open(dir.path(), name).unwrap();
        let (sender, events) = unbounded_channel();
        node.listen(move |event| drop(sender.send(event)));
        Self { node, events, dir }
    }

    async fn host() -> (Self, u16) {
        let host = Self::open("PC");
        let port = host.node.start_host().await.unwrap().port;
        (host, port)
    }

    fn fingerprint(&self) -> String {
        self.node.identity().fingerprint.clone()
    }

    fn peer(&self) -> Peer {
        Peer {
            fingerprint: self.fingerprint(),
            name: self.node.name().into(),
        }
    }

    /// A fresh pairing code, pointed at loopback.
    fn code(&self) -> String {
        let mut uri = PairingUri::parse(&self.node.new_pairing_uri().unwrap()).unwrap();
        uri.hosts = vec![LOCALHOST];
        uri.build()
    }

    async fn next(&mut self) -> Event {
        let event = timeout(Duration::from_secs(5), self.events.recv());
        event.await.expect("no event in time").unwrap()
    }

    async fn next_change(&mut self) -> Event {
        loop {
            match self.next().await {
                Event::Rtt { .. } => {}
                event => return event,
            }
        }
    }

    async fn next_rtt(&mut self) -> u32 {
        loop {
            if let Event::Rtt { micros, .. } = self.next().await {
                return micros;
            }
        }
    }
}

async fn paired() -> (Device, Device) {
    let ((mut host, _), mut phone) = (Device::host().await, Device::open("Phone"));
    let peer = phone.node.pair(&host.code()).await.unwrap();
    assert_eq!(peer, host.peer());
    assert_eq!(host.next_change().await, Event::Connected(phone.peer()));
    assert_eq!(phone.next_change().await, Event::Connected(host.peer()));
    (host, phone)
}

fn disconnected(device: &Device) -> Event {
    let fingerprint = device.fingerprint();
    Event::Disconnected { fingerprint }
}

/// Connects with the real TLS setup but without the client logic above it.
async fn raw_connect(host: &Device, port: u16) -> anyhow::Result<quinn::Connection> {
    let dir = TempDir::new()?;
    let config = tls::client_config(&Identity::load_or_create(dir.path())?, &host.fingerprint())?;
    connect_with(config, port).await
}

async fn connect_with(config: quinn::ClientConfig, port: u16) -> anyhow::Result<quinn::Connection> {
    let address = SocketAddr::from((LOCALHOST, port));
    let connecting = endpoint(bind(0)?, None)?.connect_with(config, address, "zerolink")?;
    Ok(connecting.await?)
}

async fn say_hello(connection: &quinn::Connection, version: u32) -> anyhow::Result<Body> {
    let (mut send, mut recv) = connection.open_bi().await?;
    let hello = Hello {
        version,
        name: "raw".into(),
        pairing_token: None,
    };
    frame::write(&mut send, Body::Hello(hello)).await?;
    frame::read(&mut recv).await
}

#[tokio::test]
async fn pairs_then_reconnects_after_restart_without_a_token() {
    let (mut host, mut phone) = paired().await;
    assert!(host.next_rtt().await > 0);
    println!("loopback RTT: {} us", phone.next_rtt().await);

    phone.node.disconnect(&host.fingerprint());
    assert_eq!(phone.next_change().await, disconnected(&host));
    assert_eq!(host.next_change().await, disconnected(&phone));

    let before = phone.fingerprint();
    let phone = Device::reopen("Renamed", phone.dir);
    assert_eq!(phone.fingerprint(), before);
    assert_eq!(phone.node.peers(), [host.peer()]);
    // No addresses given: the one that worked last time is remembered.
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();
    assert_eq!(host.next_change().await, Event::Connected(phone.peer()));
    assert_eq!(host.node.peers(), [phone.peer()]);
}

#[tokio::test]
async fn token_works_once_until_replaced_or_expired() {
    let (host, _) = Device::host().await;
    let (first, second) = (Device::open("first"), Device::open("second"));
    let refused = async |code: &str| {
        let error = second.node.pair(code).await.unwrap_err().to_string();
        assert!(error.contains("already used or has expired"), "{error}");
        assert_eq!(second.node.peers(), []);
    };

    let used = host.code();
    first.node.pair(&used).await.unwrap();
    refused(&used).await;

    let replaced = host.code();
    let expired = host.code();
    refused(&replaced).await;
    host.node.state().token.as_mut().unwrap().expires = Instant::now();
    refused(&expired).await;
    assert_eq!(host.node.peers(), [first.peer()]);
}

#[tokio::test]
async fn wrong_fingerprint_is_rejected() {
    let ((host, _), other, phone) = (
        Device::host().await,
        Device::open("other"),
        Device::open("Phone"),
    );
    let mut uri = PairingUri::parse(&host.code()).unwrap();
    uri.fingerprint = other.fingerprint();
    let error = phone.node.pair(&uri.build()).await.unwrap_err();
    assert_eq!(error.to_string(), tls::WRONG_PEER);
}

/// Someone who copied a public certificate, but has another key.
fn thief(victim: &Device, own: &Device) -> Arc<SingleCertAndKey> {
    let cert: Vec<CertificateDer> = victim.node.identity().tls().0;
    let key = own.node.identity().tls().1;
    let key = tls::provider().key_provider.load_private_key(key).unwrap();
    Arc::new(CertifiedKey::new(cert, key).into())
}

#[tokio::test]
async fn stolen_host_certificate_is_useless_without_its_key() {
    let (host, phone) = paired().await;
    let mut config = rustls::ServerConfig::builder_with_provider(tls::provider().into())
        .with_protocol_versions(&[&TLS13])
        .unwrap()
        .with_client_cert_verifier(Arc::new(tls::AnyClient))
        .with_cert_resolver(thief(&host, &Device::open("thief")));
    config.alpn_protocols = vec![tls::ALPN.into()];
    let config = QuicServerConfig::try_from(config).unwrap();
    let config = quinn::ServerConfig::with_crypto(Arc::new(config));
    let fake = endpoint(bind(0).unwrap(), Some(config)).unwrap();
    let port = fake.local_addr().unwrap().port();
    tokio::spawn(async move { fake.accept().await.unwrap().await });

    let fingerprint = host.fingerprint();
    let config = tls::client_config(phone.node.identity(), &fingerprint).unwrap();
    let error = connect_with(config, port).await.unwrap_err().to_string();
    assert!(error.contains("BadSignature"), "{error}");
}

#[tokio::test]
async fn stolen_client_certificate_is_useless_without_its_key() {
    let (host, phone) = paired().await;
    let port = host.node.start_host().await.unwrap().port;
    let mut config = rustls::ClientConfig::builder_with_provider(tls::provider().into())
        .with_protocol_versions(&[&TLS13])
        .unwrap()
        .dangerous()
        .with_custom_certificate_verifier(Arc::new(tls::PinnedServer(host.fingerprint())))
        .with_client_cert_resolver(thief(&phone, &Device::open("thief")));
    config.alpn_protocols = vec![tls::ALPN.into()];
    let config = QuicClientConfig::try_from(config).unwrap();
    let config = quinn::ClientConfig::new(Arc::new(config));
    // A TLS 1.3 client finishes before the server has checked it, so the refusal comes later.
    let answer = match connect_with(config, port).await {
        Ok(connection) => say_hello(&connection, PROTOCOL_VERSION).await,
        Err(e) => Err(e),
    };
    let error = format!("{:#}", answer.unwrap_err());
    assert!(error.contains("BadSignature"), "{error}");
}

#[tokio::test]
async fn unpaired_and_incompatible_peers_are_rejected() {
    let (mut host, port) = Device::host().await;
    for (version, reason) in [
        (PROTOCOL_VERSION, RejectReason::NotPaired),
        (PROTOCOL_VERSION + 1, RejectReason::VersionMismatch),
    ] {
        let connection = raw_connect(&host, port).await.unwrap();
        let answer = say_hello(&connection, version).await.unwrap();
        assert_eq!(answer, Body::Reject(reason.into()));
        let closed = timeout(Duration::from_secs(3), connection.closed()).await;
        assert!(closed.is_ok(), "the host must hang up");
    }
    assert_eq!(host.node.peers(), []);
    assert!(host.events.try_recv().is_err());
}

#[tokio::test]
async fn unauthenticated_connections_are_capped() {
    let (host, port) = Device::host().await;
    let mut idle = Vec::new();
    for _ in 0..32 {
        idle.push(raw_connect(&host, port).await.unwrap());
    }
    assert!(raw_connect(&host, port).await.is_err());
}

#[tokio::test]
async fn forget_revokes_at_once() {
    let (mut host, mut phone) = paired().await;
    host.node.forget(&phone.fingerprint()).unwrap();
    assert_eq!(host.next_change().await, disconnected(&phone));
    assert_eq!(phone.next_change().await, disconnected(&host));
    let retry = phone.node.connect(&host.fingerprint(), &[]).await;
    let error = retry.unwrap_err().to_string();
    assert!(error.contains("no longer knows"), "{error}");
    assert_eq!(Device::reopen("PC", host.dir).node.peers(), []);
}

#[tokio::test]
async fn a_replaced_connection_never_reports_a_late_disconnect() {
    let (mut host, phone) = paired().await;
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();
    assert_eq!(host.next_change().await, Event::Connected(phone.peer()));
    let stale = timeout(Duration::from_millis(500), host.next_change()).await;
    assert!(stale.is_err(), "{stale:?}");
    phone.node.disconnect(&host.fingerprint());
    assert_eq!(host.next_change().await, disconnected(&phone));
}

#[tokio::test]
async fn hosts_share_a_machine_and_list_only_lan_addresses() {
    let ((a, port_a), (_b, port_b)) = (Device::host().await, Device::host().await);
    assert_ne!(port_a, port_b);
    let again = a.node.start_host().await.unwrap();
    assert_eq!(again.port, port_a);
    assert!(again.addresses.iter().all(|ip| !ip.is_loopback()));
}

#[test]
fn damaged_files_are_errors_and_stay_untouched() {
    let dir = Device::open("PC").dir;
    let identity = dir.path().join("identity.json");
    let good = fs::read_to_string(&identity).unwrap();
    let other = fs::read_to_string(Device::open("other").dir.path().join("identity.json"));
    let other_key = other.unwrap().split_once("\"key\"").unwrap().1.to_string();
    let swapped = format!(
        "{}\"key\"{other_key}",
        good.split_once("\"key\"").unwrap().0
    );
    let flipped = good.replacen("\"cert\":[48", "\"cert\":[49", 1);
    for bad in ["", &good[..good.len() / 2], &flipped, &swapped] {
        assert_ne!(bad, good);
        fs::write(&identity, bad).unwrap();
        let error = Node::open(dir.path(), "PC").err().unwrap().to_string();
        assert!(error.contains("identity.json is corrupt"), "{error}");
        assert_eq!(fs::read_to_string(&identity).unwrap(), bad);
    }
    fs::write(&identity, good).unwrap();
    fs::write(dir.path().join("peers.json"), "{\"ab").unwrap();
    let error = Node::open(dir.path(), "PC").err().unwrap().to_string();
    assert!(error.contains("peers.json is corrupt"), "{error}");
}

#[cfg(unix)]
#[test]
fn the_key_is_private_to_the_user() {
    use std::os::unix::fs::PermissionsExt;
    let device = Device::open("PC");
    let metadata = fs::metadata(device.dir.path().join("identity.json")).unwrap();
    assert_eq!(metadata.permissions().mode() & 0o777, 0o600);
}

#[tokio::test]
async fn oversized_frame_is_refused_before_it_is_read() {
    let header = (64 * 1024 + 1u32).to_be_bytes();
    let error = frame::read(&mut &header[..]).await.unwrap_err();
    assert!(error.to_string().contains("too large"), "{error}");
}

#[test]
fn pairing_uri_survives_a_round_trip() {
    let uri = PairingUri {
        hosts: vec!["192.168.1.5".parse().unwrap(), "fd00::1".parse().unwrap()],
        port: 47800,
        fingerprint: "ab".repeat(32),
        token: "0f".repeat(16),
        name: "ห้อง & นอน=100%".into(),
    };
    let text = uri.build();
    assert!(text.starts_with("zerolink://pair?h=192.168.1.5,fd00::1&p=47800&f=abab"));
    assert!(text.is_ascii());
    assert_eq!(PairingUri::parse(&text).unwrap(), uri);
}

#[test]
fn malformed_pairing_uris_are_errors() {
    let (f, t) = ("ab".repeat(32), "0f".repeat(16));
    let good = format!("zerolink://pair?h=10.0.0.1&p=1&f={f}&t={t}&n=PC");
    PairingUri::parse(&good).unwrap();
    for bad in [
        String::new(),
        good.replace("zerolink", "https"),
        good.replace("pair", "open"),
        good.replace("h=10.0.0.1", "h="),
        good.replace("10.0.0.1", "example.com"),
        good.replace("p=1", "p=0"),
        good.replace("p=1", "p=65536"),
        good.replace(&f, &f[1..]),
        good.replace(&f, &f.to_uppercase()),
        good.replace(&t, ""),
        good.replace("&n=PC", ""),
        good.replace("n=PC", "n=%FF"),
        format!("{good}&p=2"),
        format!("{good}&x=2"),
        format!("{good}&"),
        format!("{good}{}", "a".repeat(2048)),
    ] {
        assert!(PairingUri::parse(&bad).is_err(), "{bad}");
    }
}

#[test]
fn names_are_made_safe_to_show() {
    assert_eq!(clean_name(" My\n\u{202e}PC\0 "), "MyPC");
    assert_eq!(clean_name("\t"), "Unknown device");
    assert!(clean_name(&"😀".repeat(1000)).len() + "name=".len() <= 255);
}

/// Needs a network with multicast, so it only runs on request: `cargo test -- --ignored`.
#[tokio::test]
#[ignore]
async fn host_is_found_over_mdns() {
    let (host, port) = Device::host().await;
    let browser = mdns_sd::ServiceDaemon::new().unwrap();
    let found = browser.browse(crate::discovery::SERVICE).unwrap();
    let search = async {
        loop {
            if let mdns_sd::ServiceEvent::ServiceResolved(s) = found.recv_async().await.unwrap()
                && s.txt_properties.get_property_val_str("fp") == Some(&host.fingerprint())
            {
                return s;
            }
        }
    };
    let service = timeout(Duration::from_secs(5), search).await.unwrap();
    assert_eq!(service.port, port);
    let name = service.txt_properties.get_property_val_str("name");
    assert_eq!(name, Some("PC"));
}
