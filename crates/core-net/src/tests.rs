use crate::lan::{Network, Way};
use crate::node::{bind, claim, endpoint, parse_address};
use crate::pairing::{self, CLIENT_PROOF};
use crate::uri::PairingUri;
use crate::{
    DeviceKind, DeviceOs, Event, Grants, Node, Peer, clean_name, frame, identity::Identity, named,
    tls, tls::Expected,
};
use crate::{lan, messages};
use core_proto::{Body, Hello, PROTOCOL_VERSION, RejectReason, Welcome};
use quinn::crypto::rustls::{QuicClientConfig, QuicServerConfig};
use rustls::{
    pki_types::CertificateDer, sign::CertifiedKey, sign::SingleCertAndKey, version::TLS13,
};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, UdpSocket};
use std::time::{Duration, Instant};
use std::{fs, sync::Arc};
use tempfile::TempDir;
use tokio::sync::mpsc::{UnboundedReceiver, unbounded_channel};
use tokio::time::timeout;

mod outside;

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
        // Names stand for kinds here, so that peers can be checked against them.
        let kind = match name {
            "Phone" => DeviceKind::Phone,
            "Tablet" => DeviceKind::Tablet,
            _ => DeviceKind::Computer,
        };
        let node = Node::open(dir.path(), name, kind).unwrap();
        let (sender, events) = unbounded_channel();
        node.listen(move |event| drop(sender.send(event)));
        Self { node, events, dir }
    }

    async fn host() -> (Self, u16) {
        let host = Self::open("PC");
        let port = host.node.start_host().await.unwrap().port;
        // Dozens of hosts answering each other over mDNS starve the machine.
        let mdns = host.node.state().host.as_mut().unwrap().mdns.take();
        mdns.into_iter().for_each(|mdns| mdns.stop());
        (host, port)
    }

    fn fingerprint(&self) -> String {
        self.node.identity().fingerprint.clone()
    }

    /// How others should see this device while they are linked, if they dialed it exactly when
    /// they could.
    fn peer(&self, dialable: bool) -> Peer {
        Peer {
            fingerprint: self.fingerprint(),
            name: self.node.name(),
            os: named(std::env::consts::OS),
            kind: self.node.kind(),
            connected: true,
            dialable,
            dialed_by_us: dialable,
            granted: Grants::default(),
            allowed: Grants::default(),
            shares: true,
            minor: core_proto::PROTOCOL_MINOR,
            wakes: false,
            way: Some(Way::Network),
        }
    }

    fn new_digits(&self) -> String {
        self.node.new_pairing_code(true).unwrap().digits.unwrap()
    }

    /// A fresh pairing code, pointed at loopback.
    fn code(&self) -> String {
        let mut uri = PairingUri::parse(&self.node.new_pairing_code(true).unwrap().uri).unwrap();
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
                // Other devices on the network and codes have their own tests.
                Event::Rtt { .. } | Event::Nearby { .. } | Event::NearbyGone { .. } => {}
                Event::CodeUsed | Event::Outside(_) => {}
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
    assert_eq!(peer, host.peer(true));
    assert_eq!(
        host.next_change().await,
        Event::Connected(phone.peer(false))
    );
    assert_eq!(phone.next_change().await, Event::Connected(host.peer(true)));
    (host, phone)
}

fn disconnected(device: &Device) -> Event {
    let fingerprint = device.fingerprint();
    let lost = false;
    Event::Disconnected { fingerprint, lost }
}

/// Connects with the real TLS setup but without the client logic above it.
async fn raw_connect(host: &Device, port: u16) -> anyhow::Result<quinn::Connection> {
    let dir = TempDir::new()?;
    let config = tls::client_config(
        &Identity::load_or_create(dir.path())?,
        Expected::Device(host.fingerprint()),
    )?;
    connect_with(config, port).await
}

async fn connect_with(config: quinn::ClientConfig, port: u16) -> anyhow::Result<quinn::Connection> {
    let address = SocketAddr::from((LOCALHOST, port));
    let connecting =
        endpoint(bind(LOCALHOST, 0)?, None)?.connect_with(config, address, "zerolink")?;
    Ok(connecting.await?)
}

async fn say_hello(connection: &quinn::Connection, version: u32) -> anyhow::Result<Body> {
    let (mut send, mut recv) = connection.open_bi().await?;
    let hello = Hello {
        version,
        name: "raw".into(),
        instance: 1,
        generation: 1,
        ..Hello::default()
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
    let offline = Peer {
        connected: false,
        dialed_by_us: false,
        shares: false,
        minor: 0,
        way: None,
        ..host.peer(true)
    };
    assert_eq!(phone.node.peers(), [offline]);
    // No addresses given: the one that worked last time is remembered.
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();
    assert_eq!(
        host.next_change().await,
        Event::Connected(phone.peer(false))
    );
    assert_eq!(host.node.peers(), [phone.peer(false)]);
}

#[tokio::test]
async fn token_works_once_until_replaced_or_expired() {
    let (host, _) = Device::host().await;
    let (first, second) = (Device::open("first"), Device::open("second"));
    let refused = async |code: &str| {
        let error = second.node.pair(code).await.unwrap_err().to_string();
        assert_eq!(error, messages::CODE_EXPIRED);
        assert_eq!(second.node.peers(), []);
    };

    let used = host.code();
    first.node.pair(&used).await.unwrap();
    refused(&used).await;

    let replaced = host.code();
    let expired = host.code();
    refused(&replaced).await;
    host.node.state().code.as_mut().unwrap().expires = Instant::now();
    refused(&expired).await;
    assert_eq!(host.node.peers(), [first.peer(false)]);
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
    assert_eq!(error.to_string(), messages::WRONG_DEVICE);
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
    let fake = endpoint(bind(LOCALHOST, 0).unwrap(), Some(config)).unwrap();
    let port = fake.local_addr().unwrap().port();
    tokio::spawn(async move { fake.accept().await.unwrap().await });

    let fingerprint = host.fingerprint();
    let config = tls::client_config(phone.node.identity(), Expected::Device(fingerprint)).unwrap();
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
        .with_custom_certificate_verifier(Arc::new(Expected::Device(host.fingerprint())))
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
        (1, RejectReason::VersionMismatch),
    ] {
        let connection = raw_connect(&host, port).await.unwrap();
        let answer = say_hello(&connection, version).await.unwrap();
        assert_eq!(answer, Body::Reject(reason.into()));
        let closed = timeout(Duration::from_secs(3), connection.closed()).await;
        assert!(closed.is_ok(), "the host must hang up");
    }
    assert_eq!(host.node.peers(), []);
    let quiet = timeout(Duration::from_millis(50), host.next_change()).await;
    assert!(quiet.is_err(), "{quiet:?}");
}

#[tokio::test]
async fn unauthenticated_connections_are_capped() {
    let (host, port) = Device::host().await;
    let phone = Device::open("Phone");
    let expected = Expected::Device(host.fingerprint());
    let config = tls::client_config(phone.node.identity(), expected).unwrap();
    // All at once, or a slow machine lets the first time out before the last arrives.
    let dials = (0..40).map(|_| tokio::spawn(connect_with(config.clone(), port)));
    let dials: Vec<_> = dials.collect();
    let mut open = Vec::new();
    for dial in dials {
        open.extend(dial.await.unwrap());
    }
    assert_eq!(open.len(), 32);
}

#[tokio::test]
async fn forget_revokes_at_once() {
    let (mut host, mut phone) = paired().await;
    host.node.forget(&phone.fingerprint()).unwrap();
    assert_eq!(host.next_change().await, disconnected(&phone));
    assert_eq!(phone.next_change().await, disconnected(&host));
    let retry = phone.node.connect(&host.fingerprint(), &[]).await;
    let error = retry.unwrap_err().to_string();
    assert_eq!(error, messages::FORGOTTEN);
    assert_eq!(Device::reopen("PC", host.dir).node.peers(), []);
}

#[tokio::test]
async fn moving_to_a_newer_connection_is_silent_on_both_sides() {
    let (mut host, mut phone) = paired().await;
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();
    // Longer than the old connection is kept.
    let quiet = Duration::from_millis(1500);
    let (a, b) = tokio::join!(
        timeout(quiet, host.next_change()),
        timeout(quiet, phone.next_change()),
    );
    assert!(a.is_err() && b.is_err(), "{a:?} {b:?}");
    host.next_rtt().await;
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
        let error = Node::open(dir.path(), "PC", DeviceKind::Computer)
            .err()
            .unwrap()
            .to_string();
        assert!(error.contains("identity.json is corrupt"), "{error}");
        assert_eq!(fs::read_to_string(&identity).unwrap(), bad);
    }
    fs::write(&identity, good).unwrap();
    fs::write(dir.path().join("peers.json"), "{\"ab").unwrap();
    let error = Node::open(dir.path(), "PC", DeviceKind::Computer)
        .err()
        .unwrap()
        .to_string();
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
        port: 50123,
        fingerprint: "ab".repeat(32),
        token: "0f".repeat(16),
        name: "ห้อง & นอน=100%".into(),
    };
    let text = uri.build();
    let (page, code) = text.split_once('#').unwrap();
    assert!(page.starts_with("https://"));
    assert!(code.starts_with("h=192.168.1.5,fd00::1&p=50123&f=abab"));
    let opened = format!("zerolink://pair?{code}");
    assert_eq!(PairingUri::parse(&opened).unwrap(), uri);
    let old = format!("https://9theexd.github.io/Zero-Link/pair/?openExternalBrowser=1#{code}");
    assert_eq!(PairingUri::parse(&old).unwrap(), uri);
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

#[tokio::test]
async fn right_digits_pair_once() {
    let (mut host, port) = Device::host().await;
    let (mut phone, late) = (Device::open("Phone"), Device::open("Late"));
    let digits = host.new_digits();
    assert!(digits.len() == 6 && digits.bytes().all(|b| b.is_ascii_digit()));
    let at = [format!("127.0.0.1:{port}")];

    let peer = phone.node.pair_with_digits(&at, &digits).await.unwrap();
    assert_eq!(peer, host.peer(true));
    assert_eq!(phone.next_change().await, Event::Connected(host.peer(true)));
    assert_eq!(
        host.next_change().await,
        Event::Connected(phone.peer(false))
    );
    phone.node.disconnect(&host.fingerprint());
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();

    let error = late.node.pair_with_digits(&at, &digits).await.unwrap_err();
    assert_eq!(error.to_string(), messages::CODE_EXPIRED);
    assert_eq!(late.node.peers(), []);
}

#[tokio::test]
async fn either_code_spends_both_and_tells_the_user() {
    let (mut host, port) = Device::host().await;
    let (a, b) = (Device::open("a"), Device::open("b"));
    let at = [format!("127.0.0.1:{port}")];

    let code = host.node.new_pairing_code(true).unwrap();
    let mut uri = PairingUri::parse(&code.uri).unwrap();
    uri.hosts = vec![LOCALHOST];
    let (uri, digits) = (uri.build(), code.digits.unwrap());
    a.node.pair(&uri).await.unwrap();
    let error = b.node.pair_with_digits(&at, &digits).await.unwrap_err();
    assert_eq!(error.to_string(), messages::CODE_EXPIRED);
    while host.next().await != Event::CodeUsed {}

    let digits = host.new_digits();
    host.node.state().code.as_mut().unwrap().expires = Instant::now();
    let error = b.node.pair_with_digits(&at, &digits).await.unwrap_err();
    assert_eq!(error.to_string(), messages::CODE_EXPIRED);
}

fn wrong(digits: &str) -> String {
    let last = if digits.ends_with('0') { '1' } else { '0' };
    format!("{}{last}", &digits[..5])
}

#[tokio::test]
async fn three_wrong_tries_lock_the_digits_until_the_user_acts() {
    let (mut host, port) = Device::host().await;
    let phone = Device::open("Phone");
    let at = [format!("127.0.0.1:{port}")];
    let refused = async |digits: &str| {
        let error = phone.node.pair_with_digits(&at, digits).await;
        error.unwrap_err().to_string()
    };

    let digits = host.new_digits();
    assert_eq!(refused(&wrong(&digits)).await, messages::WRONG_DIGITS);
    // A code that the app renews by itself does not give more tries.
    let digits = host.node.new_pairing_code(false).unwrap().digits.unwrap();
    assert_eq!(refused(&wrong(&digits)).await, messages::WRONG_DIGITS);
    assert_eq!(refused(&wrong(&digits)).await, messages::DIGITS_LOCKED);
    assert_eq!(refused(&digits).await, messages::DIGITS_LOCKED);
    assert_eq!(host.next_change().await, Event::CodeLocked);
    let renewed = host.node.new_pairing_code(false).unwrap();
    assert_eq!(renewed.digits, None);
    assert_eq!(phone.node.peers(), []);

    // The QR code still works, and the user can unlock.
    let mut uri = PairingUri::parse(&renewed.uri).unwrap();
    uri.hosts = vec![LOCALHOST];
    Device::open("Tablet")
        .node
        .pair(&uri.build())
        .await
        .unwrap();
    let digits = host.new_digits();
    phone.node.pair_with_digits(&at, &digits).await.unwrap();
}

/// Plays a client by hand up to the point where only the proof is missing.
async fn half_way(
    host: &Device,
    port: u16,
    digits: &str,
) -> (
    quinn::Connection,
    quinn::SendStream,
    quinn::RecvStream,
    Vec<u8>,
) {
    let dir = TempDir::new().unwrap();
    let us = Identity::load_or_create(dir.path()).unwrap();
    let config = tls::client_config(&us, Expected::Device(host.fingerprint())).unwrap();
    let connection = connect_with(config, port).await.unwrap();
    let (mut send, mut recv) = connection.open_bi().await.unwrap();
    let (pake, message) = pairing::start_client(digits, &us.fingerprint, &host.fingerprint());
    let hello = Hello {
        version: PROTOCOL_VERSION,
        digits_message: Some(message),
        ..Hello::default()
    };
    frame::write(&mut send, Body::Hello(hello)).await.unwrap();
    let Body::Challenge(answer) = frame::read(&mut recv).await.unwrap() else {
        panic!("no challenge");
    };
    let key = pake.finish(&answer).unwrap();
    (connection, send, recv, key)
}

#[tokio::test]
async fn parallel_guesses_share_the_three_tries() {
    let (mut host, port) = Device::host().await;
    let digits = host.new_digits();
    // Five open attempts, the last of them with the right digits.
    let mut open = Vec::new();
    for i in 0..5 {
        let guess = if i == 4 {
            digits.clone()
        } else {
            wrong(&digits)
        };
        open.push(half_way(&host, port, &guess).await);
    }
    // Leaving without a proof is no guess.
    open.remove(0);
    let mut answers = Vec::new();
    for (_connection, send, recv, key) in &mut open {
        let proof = pairing::prove(key, CLIENT_PROOF);
        frame::write(send, Body::Confirm(proof)).await.unwrap();
        answers.push(frame::read(recv).await.unwrap());
    }
    let (wrong, locked) = (RejectReason::WrongDigits, RejectReason::DigitsLocked);
    let expected = [wrong, wrong].into_iter().chain([locked; 2]);
    let expected: Vec<_> = expected.map(|r| Body::Reject(r.into())).collect();
    assert_eq!(answers, expected);
    assert_eq!(host.next_change().await, Event::CodeLocked);
    assert_eq!(host.node.peers(), []);
}

/// Passes every message on unchanged, between a client that types the right digits at the wrong
/// address and the real host. TLS makes the relay use its own certificates.
#[tokio::test]
async fn a_relay_in_the_middle_cannot_pair() {
    let (host, port) = Device::host().await;
    let (phone, relay) = (Device::open("Phone"), Device::open("Relay"));
    let config = tls::server_config(relay.node.identity()).unwrap();
    let trap = endpoint(bind(LOCALHOST, 0).unwrap(), Some(config)).unwrap();
    let trap_at = [format!("127.0.0.1:{}", trap.local_addr().unwrap().port())];
    let expected = Expected::Device(host.fingerprint());
    let config = tls::client_config(relay.node.identity(), expected).unwrap();
    let relaying = async {
        let victim = trap.accept().await.unwrap().await.unwrap();
        let (mut to_victim, mut from_victim) = victim.accept_bi().await.unwrap();
        let upstream = connect_with(config, port).await.unwrap();
        let (mut to_host, mut from_host) = upstream.open_bi().await.unwrap();
        for _ in 0..2 {
            let message = frame::read(&mut from_victim).await.unwrap();
            frame::write(&mut to_host, message).await.unwrap();
            let answer = frame::read(&mut from_host).await.unwrap();
            frame::write(&mut to_victim, answer).await.unwrap();
        }
        victim.closed().await;
    };
    let digits = host.new_digits();
    let (result, ()) = tokio::join!(phone.node.pair_with_digits(&trap_at, &digits), relaying);
    assert_eq!(result.unwrap_err().to_string(), messages::WRONG_DIGITS);
    assert_eq!(phone.node.peers(), []);
    assert_eq!(host.node.peers(), []);
}

#[tokio::test]
async fn a_fake_host_that_skips_the_proof_is_not_stored() {
    let (phone, fake) = (Device::open("Phone"), Device::open("Fake"));
    let config = tls::server_config(fake.node.identity()).unwrap();
    let fake = endpoint(bind(LOCALHOST, 0).unwrap(), Some(config)).unwrap();
    let at = [format!("127.0.0.1:{}", fake.local_addr().unwrap().port())];
    let welcoming = async {
        let victim = fake.accept().await.unwrap().await.unwrap();
        let (mut send, mut recv) = victim.accept_bi().await.unwrap();
        frame::read(&mut recv).await.unwrap();
        let welcome = Body::Welcome(Welcome::default());
        frame::write(&mut send, welcome).await.unwrap();
        victim.closed().await;
    };
    let (result, ()) = tokio::join!(phone.node.pair_with_digits(&at, "123456"), welcoming);
    assert_eq!(result.unwrap_err().to_string(), messages::WRONG_DIGITS);
    assert_eq!(phone.node.peers(), []);
}

#[tokio::test]
async fn digits_need_valid_input_and_another_device() {
    let (host, port) = Device::host().await;
    let digits = host.new_digits();
    let try_pair = async |address: &str, digits: &str| {
        let result = host.node.pair_with_digits(&[address.into()], digits).await;
        first_line(result.unwrap_err())
    };
    let own = format!("127.0.0.1:{port}");
    assert_eq!(try_pair(&own, &digits).await, messages::OWN_DEVICE);
    assert_eq!(try_pair(&own, "12345").await, messages::BAD_DIGITS);
    assert_eq!(try_pair(&own, "12345\u{0e51}").await, messages::BAD_DIGITS);
    assert_eq!(try_pair("nonsense", &digits).await, messages::BAD_ADDRESS);
    let none = host.node.pair_with_digits(&[], &digits).await.unwrap_err();
    assert_eq!(none.to_string(), messages::NO_ADDRESS);
}

#[test]
fn addresses_are_checked() {
    for (text, expected) in [
        (" 192.168.1.5:99 ", "192.168.1.5:99"),
        ("[fd00::1]:99", "[fd00::1]:99"),
    ] {
        assert_eq!(parse_address(text).unwrap().to_string(), expected);
    }
    for bare in ["192.168.1.5", "fd00::1"] {
        let error = parse_address(bare).unwrap_err();
        assert_eq!(first_line(error), messages::NO_PORT);
    }
    for bad in [
        "",
        "pc.local",
        "1.2.3",
        "1.2.3.4:0",
        "0.0.0.0",
        "::",
        "224.0.0.251",
        "255.255.255.255",
        "1.2.3.4:99999",
    ] {
        assert!(parse_address(bad).is_err(), "{bad}");
    }
}

fn first_line(error: anyhow::Error) -> String {
    error.to_string().lines().next().unwrap().into()
}

#[tokio::test]
async fn failures_name_the_likely_cause() {
    let phone = Device::open("Phone");
    let silent = bind(LOCALHOST, 0).unwrap();
    let silent_port = silent.local_addr().unwrap().port();
    let closed = bind(LOCALHOST, 0).unwrap();
    let closed_port = closed.local_addr().unwrap().port();
    drop(closed);
    let (silent_at, closed_at) = (
        [format!("127.0.0.1:{silent_port}")],
        [format!("127.0.0.1:{closed_port}")],
    );
    let (silence, refusal) = tokio::join!(
        phone.node.pair_with_digits(&silent_at, "123456"),
        phone.node.pair_with_digits(&closed_at, "123456"),
    );
    let (silence, refusal) = (silence.unwrap_err(), refusal.unwrap_err());
    assert!(silence.to_string().contains(&silent_at[0]), "{silence}");
    assert_eq!(first_line(silence), messages::NO_ANSWER);
    // Windows may keep quiet about closed ports.
    if !cfg!(windows) {
        assert_eq!(first_line(refusal), messages::NOT_OPEN);
    }
}

/// On Windows a socket for both IP versions got the port "too", and its IPv4 packets never came.
#[tokio::test]
async fn a_host_moves_when_its_port_is_taken_and_peers_follow() {
    let (mut host, mut phone) = paired().await;
    let old = host.node.start_host().await.unwrap().port;
    host.node.stop_host();
    assert_eq!(host.next_change().await, disconnected(&phone));
    assert_eq!(phone.next_change().await, disconnected(&host));

    // Another program gets the remembered port while the app is closed.
    let host = Device::reopen("PC", host.dir);
    let other = async {
        loop {
            match UdpSocket::bind((Ipv4Addr::UNSPECIFIED, old)) {
                Ok(socket) => return socket,
                Err(_) => tokio::time::sleep(Duration::from_millis(20)).await,
            }
        }
    };
    let other = timeout(Duration::from_secs(3), other).await.unwrap();
    let new = host.node.start_host().await.unwrap().port;
    assert_ne!(new, old);

    let hint = [format!("127.0.0.1:{new}")];
    let id = host.fingerprint();
    phone.node.connect(&id, &hint).await.unwrap();
    phone.node.disconnect(&id);
    phone.node.connect(&id, &[]).await.unwrap();
    let stored = phone.node.state().store.peers()[&id].addresses.clone();
    assert_eq!(stored, [hint[0].parse().unwrap()]);
    // Pairing over IPv4 works too, and the new port is the one remembered from now on.
    link(&Device::open("Tablet"), &host, new).await;
    drop(other);
    host.node.stop_host();
    assert_eq!(host.node.start_host().await.unwrap().port, new);
}

#[tokio::test]
async fn a_damaged_port_file_is_ignored() {
    let host = Device::open("PC");
    fs::write(host.dir.path().join("port.json"), "{99999").unwrap();
    assert_ne!(host.node.start_host().await.unwrap().port, 0);
}

#[test]
fn a_port_counts_as_free_only_for_both_ip_versions() {
    let other = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).unwrap();
    assert!(claim(other.local_addr().unwrap().port()).is_err());
    if let Ok(other) = bind(Ipv6Addr::UNSPECIFIED, 0) {
        assert!(claim(other.local_addr().unwrap().port()).is_err());
    }
}

#[tokio::test]
async fn nobody_can_take_our_port() {
    let (_host, port) = Device::host().await;
    for ip in [Ipv4Addr::UNSPECIFIED, Ipv4Addr::LOCALHOST] {
        let plain = UdpSocket::bind((ip, port));
        assert!(plain.is_err(), "{ip}");
        // On Windows this option takes over ports that are not held exclusively.
        let pushy =
            socket2::Socket::new(socket2::Domain::IPV4, socket2::Type::DGRAM, None).unwrap();
        pushy.set_reuse_address(true).unwrap();
        assert!(
            pushy.bind(&SocketAddr::from((ip, port)).into()).is_err(),
            "{ip}"
        );
    }
}

#[tokio::test]
async fn links_over_ipv6() {
    if bind(Ipv6Addr::LOCALHOST, 0).is_err() {
        return eprintln!("skipped: this machine has no IPv6");
    }
    let (host, port) = Device::host().await;
    let (phone, digits) = (Device::open("Phone"), host.new_digits());
    let at = [format!("[::1]:{port}")];
    phone.node.pair_with_digits(&at, &digits).await.unwrap();
}

#[tokio::test]
async fn links_through_the_real_network_address() {
    let (host, port) = Device::host().await;
    let Some(ip) = lan::addresses().first().copied() else {
        return eprintln!("skipped: this machine is not on a network");
    };
    let at = [SocketAddr::from((ip, port)).to_string()];
    let phone = Device::open("Phone");
    let digits = host.new_digits();
    phone.node.pair_with_digits(&at, &digits).await.unwrap();
}

async fn link(from: &Device, to: &Device, port: u16) {
    let digits = to.new_digits();
    let at = [format!("127.0.0.1:{port}")];
    from.node.pair_with_digits(&at, &digits).await.unwrap();
}

#[tokio::test]
async fn any_device_links_to_any_other() {
    let ((a, port_a), (b, port_b), (c, port_c)) = (
        Device::host().await,
        Device::host().await,
        Device::host().await,
    );
    link(&a, &b, port_b).await;
    link(&b, &c, port_c).await;
    link(&c, &a, port_a).await;
    for device in [&a, &b, &c] {
        let peers = device.node.peers();
        assert_eq!(peers.len(), 2);
        assert!(peers.iter().all(|p| p.connected), "{peers:?}");
    }
}

#[tokio::test]
async fn hosts_that_dial_each_other_at_once_keep_one_link() {
    let ((mut a, port_a), (mut b, port_b)) = (Device::host().await, Device::host().await);
    // Both ways, so that each knows an address of the other.
    link(&a, &b, port_b).await;
    link(&b, &a, port_a).await;
    a.next_rtt().await;
    let (fa, fb) = (a.fingerprint(), b.fingerprint());
    for _ in 0..10 {
        a.node.disconnect(&fb);
        while a.next_change().await != disconnected(&b) {}
        while b.next_change().await != disconnected(&a) {}
        let (to_b, to_a) = tokio::join!(a.node.connect(&fb, &[]), b.node.connect(&fa, &[]));
        assert!(to_b.unwrap().connected && to_a.unwrap().connected);
        for (device, other) in [(&mut a, &fb), (&mut b, &fa)] {
            let event = device.next_change().await;
            let connected = matches!(&event, Event::Connected(p) if p.fingerprint == *other);
            assert!(connected, "{event:?}");
        }
    }
    // Which side dialed the link that stays is settled in the first moments.
    let quiet = async |device: &mut Device| {
        while let Ok(event) = timeout(Duration::from_millis(1500), device.next_change()).await {
            assert!(matches!(event, Event::Changed(_)), "{event:?}");
        }
    };
    tokio::join!(quiet(&mut a), quiet(&mut b));
    assert_ne!(
        a.node.peers()[0].dialed_by_us,
        b.node.peers()[0].dialed_by_us
    );
    // The one link both kept works, and ends once on each side.
    a.next_rtt().await;
    b.next_rtt().await;
    b.node.disconnect(&fa);
    assert_eq!(a.next_change().await, disconnected(&b));
    assert_eq!(b.next_change().await, disconnected(&a));
}

#[tokio::test]
async fn a_restarted_device_reconnects_while_its_old_link_looks_alive() {
    let ((a, port_a), (b, port_b)) = (Device::host().await, Device::host().await);
    link(&a, &b, port_b).await;
    link(&b, &a, port_a).await;
    for _ in 0..3 {
        a.node.connect(&b.fingerprint(), &[]).await.unwrap();
    }
    // The first `b` never closes its connection, like a crashed app.
    let Device {
        node: _crashed,
        events: _events,
        dir,
    } = b;
    let mut b = Device::reopen("PC", dir);
    b.node.connect(&a.fingerprint(), &[]).await.unwrap();
    assert_eq!(b.next_change().await, Event::Connected(a.peer(true)));
    b.next_rtt().await;
    let dialed_us = Peer {
        dialed_by_us: false,
        ..b.peer(true)
    };
    assert_eq!(a.node.peers(), [dialed_us]);
}

#[tokio::test]
async fn stopping_the_host_frees_its_port_and_spares_dialed_links() {
    let ((mut a, port_a), (b, port_b)) = (Device::host().await, Device::host().await);
    let mut phone = Device::open("Phone");
    link(&a, &b, port_b).await;
    link(&phone, &a, port_a).await;
    // Someone who never finishes the handshake must not hold the port.
    let _idle = raw_connect(&a, port_a).await.unwrap();
    assert_eq!(a.next_change().await, Event::Connected(b.peer(true)));
    assert_eq!(a.next_change().await, Event::Connected(phone.peer(false)));
    let digits = a.new_digits();

    a.node.stop_host();
    assert_eq!(a.next_change().await, disconnected(&phone));
    assert_eq!(phone.next_change().await, Event::Connected(a.peer(true)));
    assert_eq!(phone.next_change().await, disconnected(&a));
    let error = a.node.new_pairing_code(true).err().unwrap();
    assert_eq!(error.to_string(), messages::NOT_HOSTING);

    assert_eq!(a.node.start_host().await.unwrap().port, port_a);
    // The code on the screen is still good, and so is the link we dialed.
    let tablet = Device::open("Tablet");
    let at = [format!("127.0.0.1:{port_a}")];
    tablet.node.pair_with_digits(&at, &digits).await.unwrap();
    phone.node.connect(&a.fingerprint(), &[]).await.unwrap();
    let peers = a.node.peers();
    assert!(
        peers.len() == 3 && peers.iter().all(|p| p.connected),
        "{peers:?}"
    );

    // Without a restart the port is free for others.
    a.node.stop_host();
    let freed = async {
        while claim(port_a).is_err() {
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
    };
    timeout(Duration::from_secs(3), freed).await.unwrap();
}

type Streams = UnboundedReceiver<(String, u8, quinn::RecvStream)>;

fn streams_of(device: &Device) -> Streams {
    let (sender, streams) = unbounded_channel();
    let handler = move |peer, kind, stream| drop(sender.send((peer, kind, stream)));
    device.node.on_stream(handler);
    streams
}

#[tokio::test]
async fn linked_devices_open_streams_both_ways_until_the_link_closes() {
    let (host, phone) = paired().await;
    let (mut at_host, mut at_phone) = (streams_of(&host), streams_of(&phone));
    let (id, own) = (host.fingerprint(), phone.fingerprint());
    let to_host = phone.node.link(&id).unwrap();
    let to_phone = host.node.link(&own).unwrap();
    assert_eq!(to_host.peer, id);
    assert!(phone.node.link(&own).is_none());

    let mut up = to_host.open(7, i32::MAX).await.unwrap();
    up.write_all(b"video").await.unwrap();
    let mut down = to_phone.open(9, 0).await.unwrap();
    let (peer, kind, mut upstream) = at_host.recv().await.unwrap();
    assert_eq!((peer, kind), (own, 7));
    let mut data = [0; 5];
    upstream.read_exact(&mut data).await.unwrap();
    assert_eq!(&data, b"video");
    let (peer, kind, refused) = at_phone.recv().await.unwrap();
    assert_eq!((peer, kind), (id.clone(), 9));
    drop(refused);
    assert_eq!(down.stopped().await.unwrap(), Some(0u32.into()));
    assert!(down.write_all(b"x").await.is_err());

    phone.node.disconnect(&id);
    let ended = async {
        assert!(upstream.read(&mut data).await.is_err());
        assert!(up.write_all(b"x").await.is_err());
        to_host.closed().await;
        to_phone.closed().await;
        assert!(to_host.open(7, 0).await.is_err());
    };
    timeout(Duration::from_secs(3), ended).await.unwrap();
    assert!(phone.node.link(&id).is_none());
}

#[tokio::test]
async fn packets_overtake_a_full_stream() {
    let (host, phone) = paired().await;
    let (mut streams, (sender, mut packets)) = (streams_of(&host), unbounded_channel());
    let handler =
        move |peer: &str, kind, data: &[u8]| drop(sender.send((peer.into(), kind, data.to_vec())));
    host.node.on_packet(handler);
    let link = phone.node.link(&host.fingerprint()).unwrap();
    let mut stream = link.open(1, 0).await.unwrap();
    tokio::spawn(async move { while stream.write_all(&[0; 65536]).await.is_ok() {} });
    let _full = streams.recv().await.unwrap();
    link.send_packet(5, &[]).unwrap();
    link.send_packet(6, &[1; 1024]).unwrap();
    for expected in [(5, vec![]), (6, vec![1; 1024])] {
        let packet = timeout(Duration::from_secs(1), packets.recv()).await;
        let (peer, kind, data): (String, _, _) = packet.unwrap().unwrap();
        assert_eq!((peer, (kind, data)), (phone.fingerprint(), expected));
    }
    assert!(link.send_packet(5, &[0; 5000]).is_err());
}

#[tokio::test]
async fn a_large_stream_does_not_delay_pings() {
    let (host, mut phone) = paired().await;
    let mut at_host = streams_of(&host);
    let link = phone.node.link(&host.fingerprint()).unwrap();
    let mut stream = link.open(1, 0).await.unwrap();
    tokio::spawn(async move { while stream.write_all(&[0; 65536]).await.is_ok() {} });
    // Nobody reads it, so the stream stays full.
    let _full = at_host.recv().await.unwrap();
    for _ in 0..2 {
        assert!(phone.next_rtt().await < 1_000_000);
    }
}

#[tokio::test]
async fn strangers_cannot_open_streams() {
    let (host, port) = Device::host().await;
    let (mut streams, mut bi_streams) = (streams_of(&host), bi_streams_of(&host));
    let silent = raw_connect(&host, port).await.unwrap();
    let _control = silent.open_bi().await.unwrap();
    let second = timeout(Duration::from_millis(300), silent.open_bi()).await;
    assert!(second.is_err(), "opened a stream beside the control stream");
    let stranger = raw_connect(&host, port).await.unwrap();
    let early = timeout(Duration::from_millis(300), stranger.open_uni()).await;
    assert!(early.is_err(), "opened a stream before Hello");
    let answer = say_hello(&stranger, PROTOCOL_VERSION).await.unwrap();
    assert_eq!(answer, Body::Reject(RejectReason::NotPaired.into()));
    let late = timeout(Duration::from_millis(300), stranger.open_uni()).await;
    assert!(
        !matches!(late, Ok(Ok(_))),
        "opened a stream after the refusal"
    );
    assert!(streams.try_recv().is_err() && bi_streams.try_recv().is_err());
}

type BiStreams = UnboundedReceiver<(String, u8, quinn::SendStream, quinn::RecvStream)>;

fn bi_streams_of(device: &Device) -> BiStreams {
    let (sender, streams) = unbounded_channel();
    let handler = move |peer, kind, send, recv| drop(sender.send((peer, kind, send, recv)));
    device.node.on_bi_stream(handler);
    streams
}

#[tokio::test]
async fn two_way_streams_work_from_both_sides_until_the_link_closes() {
    let (host, phone) = paired().await;
    let (mut at_host, mut at_phone) = (bi_streams_of(&host), bi_streams_of(&phone));
    let (id, own) = (host.fingerprint(), phone.fingerprint());
    let mut left = Vec::new();
    for (from, to, own, streams) in [
        (&phone, &id, &own, &mut at_host),
        (&host, &own, &id, &mut at_phone),
    ] {
        let link = from.node.link(to).unwrap();
        let (mut send, mut recv) = link.open_bi(5, 0).await.unwrap();
        send.write_all(b"ask").await.unwrap();
        let (peer, kind, mut answer, mut question) = streams.recv().await.unwrap();
        assert_eq!((&peer, kind), (own, 5));
        let mut data = [0; 3];
        question.read_exact(&mut data).await.unwrap();
        assert_eq!(&data, b"ask");
        answer.write_all(b"yes").await.unwrap();
        recv.read_exact(&mut data).await.unwrap();
        assert_eq!(&data, b"yes");
        left.push((send, recv, answer, question));

        let (send, mut recv) = link.open_bi(6, 0).await.unwrap();
        drop(streams.recv().await.unwrap());
        assert_eq!(send.stopped().await.unwrap(), Some(0u32.into()));
        assert_eq!(recv.read(&mut data).await.unwrap(), None);
    }
    phone.node.disconnect(&id);
    let ended = async {
        for (_send, mut recv, _answer, mut question) in left {
            assert!(recv.read(&mut [0]).await.is_err());
            assert!(question.read(&mut [0]).await.is_err());
        }
    };
    timeout(Duration::from_secs(3), ended).await.unwrap();
}

#[tokio::test]
async fn two_way_streams_are_refused_without_a_handler() {
    let (host, phone) = paired().await;
    let link = phone.node.link(&host.fingerprint()).unwrap();
    let (send, mut recv) = link.open_bi(5, 0).await.unwrap();
    assert_eq!(send.stopped().await.unwrap(), Some(0u32.into()));
    assert_eq!(recv.read(&mut [0]).await.unwrap(), None);
}

/// One from before `minor`, dialing with the certificate of a paired phone.
#[tokio::test]
async fn a_peer_without_a_minor_version_links_and_shares_nothing() {
    let (mut host, phone) = paired().await;
    let port = PairingUri::parse(&host.code()).unwrap().port;
    phone.node.disconnect(&host.fingerprint());
    host.next_change().await;
    let identity = Identity::load_or_create(phone.dir.path()).unwrap();
    let config = tls::client_config(&identity, Expected::Device(host.fingerprint())).unwrap();
    let connection = connect_with(config, port).await.unwrap();
    let answer = say_hello(&connection, PROTOCOL_VERSION).await.unwrap();
    assert!(matches!(answer, Body::Welcome(_)), "{answer:?}");
    let Event::Connected(peer) = host.next_change().await else {
        panic!("not connected");
    };
    assert!(peer.connected && !peer.shares);
}

const TERMINAL: Grants = Grants {
    view: false,
    control: false,
    terminal: true,
    files: false,
    forward: false,
    clipboard: false,
    media: false,
    system: false,
    notices: false,
    camera: false,
};

#[tokio::test]
async fn grants_start_off_reach_both_sides_and_survive_a_restart() {
    let (mut host, mut phone) = paired().await;
    let (id, own) = (host.fingerprint(), phone.fingerprint());
    assert_eq!(host.node.grants(&own), Grants::default());

    host.node.set_grants(&own, TERMINAL).unwrap();
    assert_eq!(host.node.grants(&own), TERMINAL);
    let granted = Peer {
        granted: TERMINAL,
        ..phone.peer(false)
    };
    let allowed = Peer {
        allowed: TERMINAL,
        ..host.peer(true)
    };
    assert_eq!(host.next_change().await, Event::Changed(granted.clone()));
    assert_eq!(phone.next_change().await, Event::Changed(allowed.clone()));
    // It works one way only.
    assert_eq!(phone.node.grants(&id), Grants::default());

    phone.node.disconnect(&id);
    assert_eq!(phone.next_change().await, disconnected(&host));
    assert_eq!(phone.node.peers()[0].allowed, Grants::default());
    host.node.stop_host();
    let mut host = Device::reopen("PC", host.dir);
    let port = host.node.start_host().await.unwrap().port;
    assert_eq!(host.node.grants(&own), TERMINAL);
    let at = [format!("127.0.0.1:{port}")];
    phone.node.connect(&id, &at).await.unwrap();
    assert_eq!(host.next_change().await, Event::Connected(granted));
    assert_eq!(phone.next_change().await, Event::Connected(host.peer(true)));
    assert_eq!(phone.next_change().await, Event::Changed(allowed));
}

#[tokio::test]
async fn a_new_name_reaches_linked_peers_and_stays() {
    let (mut host, mut phone) = paired().await;
    host.node
        .set_grants(&phone.fingerprint(), TERMINAL)
        .unwrap();
    host.next_change().await;
    phone.next_change().await;
    let phone_node = phone.node.clone();
    for (from, to) in [(host.node.clone(), &mut phone), (phone_node, &mut host)] {
        from.rename(" New\u{202e} name ").unwrap();
        let Event::Changed(peer) = to.next_change().await else {
            panic!("not told");
        };
        assert_eq!(peer.name, "New name");
    }
    let phone_then = host.node.peers().remove(0);
    assert_eq!(phone_then.granted, TERMINAL);
    let host = Device::reopen("PC", host.dir);
    assert_eq!(host.node.peers()[0].name, "New name");
}

#[tokio::test]
async fn forgetting_a_peer_drops_its_grants_for_good() {
    let (host, phone) = paired().await;
    let own = phone.fingerprint();
    host.node.set_grants(&own, TERMINAL).unwrap();
    let mut watch = host.node.watch_grants(&own);
    assert_eq!(*watch.borrow_and_update(), TERMINAL);

    host.node.forget(&own).unwrap();
    assert!(watch.has_changed().unwrap());
    assert_eq!(*watch.borrow_and_update(), Grants::default());
    let error = host.node.set_grants(&own, TERMINAL).unwrap_err();
    assert_eq!(error.to_string(), messages::NOT_PAIRED);

    phone.node.pair(&host.code()).await.unwrap();
    assert_eq!(host.node.grants(&own), Grants::default());
    host.node.set_grants(&own, TERMINAL).unwrap();
    assert_eq!(*watch.borrow_and_update(), TERMINAL);
    // Pairing with a peer we still know changes nothing.
    phone.node.pair(&host.code()).await.unwrap();
    assert_eq!(host.node.grants(&own), TERMINAL);
}

#[tokio::test]
async fn revoking_a_grant_stops_a_running_feature() {
    let (host, phone) = paired().await;
    let own = phone.fingerprint();
    let node = host.node.clone();
    // Written the way `watch_grants` asks features to be.
    host.node.on_bi_stream(move |peer, _, mut send, mut recv| {
        let mut watch = node.watch_grants(&peer);
        tokio::spawn(async move {
            tokio::select! {
                biased;
                _ = watch.wait_for(|grants| !grants.terminal) => {}
                _ = tokio::io::copy(&mut recv, &mut send) => {}
            }
        });
    });
    let link = phone.node.link(&host.fingerprint()).unwrap();
    let (refused, _) = link.open_bi(1, 0).await.unwrap();
    assert_eq!(refused.stopped().await.unwrap(), Some(0u32.into()));

    host.node.set_grants(&own, TERMINAL).unwrap();
    let (mut send, mut recv) = link.open_bi(1, 0).await.unwrap();
    send.write_all(b"echo").await.unwrap();
    let mut data = [0; 4];
    recv.read_exact(&mut data).await.unwrap();
    assert_eq!(&data, b"echo");

    host.node.set_grants(&own, Grants::default()).unwrap();
    let ended = timeout(Duration::from_secs(3), recv.read(&mut data)).await;
    assert_eq!(ended.unwrap().unwrap(), None);
    assert_eq!(send.stopped().await.unwrap(), Some(0u32.into()));
    let (refused, _) = link.open_bi(1, 0).await.unwrap();
    assert_eq!(refused.stopped().await.unwrap(), Some(0u32.into()));
}

#[test]
fn a_grant_is_revoked_even_when_saving_fails() {
    let device = Device::open("PC");
    let fingerprint = "ab".repeat(32);
    let peers =
        format!(r#"{{"{fingerprint}":{{"name":"x","addresses":[],"grants":{{"files":true}}}}}}"#);
    fs::write(device.dir.path().join("peers.json"), peers).unwrap();
    let device = Device::reopen("PC", device.dir);
    assert!(device.node.grants(&fingerprint).files);
    fs::remove_dir_all(device.dir.path()).unwrap();
    let saved = device.node.set_grants(&fingerprint, Grants::default());
    assert!(saved.is_err());
    assert_eq!(device.node.grants(&fingerprint), Grants::default());
}

#[test]
fn peers_stored_before_grants_existed_have_none() {
    let device = Device::open("PC");
    let fingerprint = "ab".repeat(32);
    let peers = format!(r#"{{"{fingerprint}":{{"name":"Old","addresses":["10.0.0.2:5000"]}}}}"#);
    fs::write(device.dir.path().join("peers.json"), peers).unwrap();
    let peer = Device::reopen("PC", device.dir).node.peers().remove(0);
    assert_eq!((&*peer.name, peer.granted), ("Old", Grants::default()));
    assert!(peer.dialable && !peer.connected);
    assert_eq!(
        (peer.os, peer.kind),
        (DeviceOs::Unknown, DeviceKind::Unknown)
    );
}

#[test]
fn unknown_devices_from_a_newer_version_are_unknown() {
    assert_eq!(named::<DeviceOs>("ios"), DeviceOs::Ios);
    assert_eq!(named::<DeviceOs>("amiga"), DeviceOs::Unknown);
    assert_eq!(named::<DeviceKind>(""), DeviceKind::Unknown);
    let hello = Hello {
        os: 99,
        kind: 2,
        ..Hello::default()
    };
    assert_eq!(
        (hello.os(), hello.kind()),
        (DeviceOs::Unknown, DeviceKind::Phone)
    );

    let device = Device::open("PC");
    let fingerprint = "ab".repeat(32);
    let peers = format!(r#"{{"{fingerprint}":{{"name":"x","addresses":[],"os":99,"kind":3}}}}"#);
    fs::write(device.dir.path().join("peers.json"), peers).unwrap();
    let peer = Device::reopen("PC", device.dir).node.peers().remove(0);
    assert_eq!(
        (peer.os, peer.kind),
        (DeviceOs::Unknown, DeviceKind::Tablet)
    );
}

#[tokio::test]
async fn grants_from_a_newer_version_are_understood() {
    // `Allowed` with field 1 (view) and an unknown field 15.
    let bytes = [0, 0, 0, 6, 0x42, 4, 0x08, 1, 0x78, 1];
    let view = Grants {
        view: true,
        ..Grants::default()
    };
    assert_eq!(
        frame::read(&mut &bytes[..]).await.unwrap(),
        Body::Allowed(view)
    );
}

#[tokio::test]
async fn both_sides_learn_who_dialed_when_a_link_changes_direction() {
    let ((mut a, port_a), (mut b, port_b)) = (Device::host().await, Device::host().await);
    link(&a, &b, port_b).await;
    assert_eq!(a.next_change().await, Event::Connected(b.peer(true)));
    assert_eq!(b.next_change().await, Event::Connected(a.peer(false)));
    link(&b, &a, port_a).await;
    let dialed_us = Peer {
        dialed_by_us: false,
        ..b.peer(true)
    };
    assert_eq!(a.next_change().await, Event::Changed(dialed_us));
    assert_eq!(b.next_change().await, Event::Changed(a.peer(true)));
}

#[test]
fn real_networks_come_before_virtual_ones() {
    let list = |entries: &[(&str, &str)]| -> Vec<Network> {
        let parse =
            |(name, ip): &(&str, &str)| Network::new(ip.parse().unwrap(), 24, 1, name, false);
        entries.iter().filter_map(parse).collect()
    };
    let windows = list(&[
        ("Radmin VPN", "26.1.2.3"),
        ("OpenVPN TAP", "10.8.0.2"),
        ("Tailscale", "100.64.0.1"),
        ("vEthernet (WSL)", "172.20.0.1"),
        ("VirtualBox Host-Only Network", "192.168.56.1"),
        ("Ethernet 3", "192.168.99.1"),
        ("Wi-Fi", "2001:db8::1"),
        ("Wi-Fi", "2001:db8::2"),
        ("Wi-Fi", "192.168.1.5"),
    ]);
    let text = |route: &str| -> Vec<String> {
        let best = lan::best_first(windows.clone(), route.parse().ok());
        best.iter().map(IpAddr::to_string).collect()
    };
    let best = text("192.168.1.5");
    assert_eq!(best[..2], ["192.168.1.5", "192.168.99.1"]);
    assert_eq!(best.len(), 8);
    assert_eq!(best[7], "2001:db8::1");
    // A VPN that takes all traffic is still not the LAN.
    assert_eq!(text("10.8.0.2")[..2], ["192.168.99.1", "192.168.1.5"]);
    // A Hyper-V switch may be the real network.
    assert_eq!(text("172.20.0.1")[0], "172.20.0.1");

    let phone = list(&[
        ("rmnet_data0", "10.1.1.1"),
        ("v4-rmnet_data0", "192.0.0.4"),
        ("ccmni1", "10.1.1.2"),
        ("pdp_ip0", "10.1.1.3"),
        ("ap0", "192.168.43.1"),
        ("rndis0", "192.168.42.129"),
        ("bridge100", "172.20.10.1"),
        ("swlan0", "192.168.44.1"),
    ]);
    let hotspot: Vec<_> = lan::best_first(phone, "10.1.1.1".parse().ok());
    assert_eq!(hotspot.len(), 4, "{hotspot:?}");
    assert_eq!(
        hotspot[0].to_string(),
        "192.168.42.129",
        "the cable is first"
    );
}

#[cfg(not(any(target_os = "android", target_os = "ios")))]
mod mdns {
    use super::*;
    use crate::discovery::dialable;

    #[test]
    fn nearby_claims_are_limited() {
        let mut device = Device::open("PC");
        let mut state = device.node.state();
        let at = || vec!["10.0.0.1:50123".to_string()];
        let fp = |n: u32| format!("{n:064x}");
        let (os, kind) = (DeviceOs::Android, DeviceKind::Tablet);
        state.nearby("bad", "AB", "x", os, kind, at());
        state.nearby("bad", &"A".repeat(64), "x", os, kind, at());
        state.nearby("bad", &fp(0), "x", os, kind, vec![]);
        for n in 0..40 {
            state.nearby(&format!("s{n}"), &fp(n), "A\nB", os, kind, at());
        }
        state.nearby("s1", &fp(1), "A\nB", os, kind, at());
        state.nearby_gone("s1");
        state.nearby_gone("s1");
        drop(state);
        let mut events = Vec::new();
        while let Ok(event) = device.events.try_recv() {
            events.push(event);
        }
        assert_eq!(events.len(), 33);
        let first = Event::Nearby {
            fingerprint: fp(0),
            name: "AB".into(),
            os,
            kind,
            addresses: at(),
        };
        assert_eq!(events[0], first);
        let gone = Event::NearbyGone { fingerprint: fp(1) };
        assert_eq!(events[32], gone);

        // Whoever listens later still hears of the 31 that are left.
        let (sender, mut late) = unbounded_channel();
        device.node.listen(move |event| drop(sender.send(event)));
        assert_eq!(late.try_recv().unwrap(), first);
        assert_eq!(late.len(), 30);
    }

    #[test]
    fn nearby_addresses_are_filtered_and_capped() {
        let ips = [
            "fe80::1",
            "fd00::1",
            "127.0.0.1",
            "169.254.1.1",
            "192.168.1.5",
            "0.0.0.0",
            "ff02::1",
        ];
        let ips = ips.map(|ip| ip.parse().unwrap()).to_vec();
        let expected = ["192.168.1.5:9", "169.254.1.1:9", "[fd00::1]:9"];
        assert_eq!(dialable(ips, 9), expected);
        let many = (0..50).map(|n| Ipv4Addr::new(10, 0, 0, n + 1).into());
        assert_eq!(dialable(many.collect(), 9).len(), 8);
    }

    /// Needs a network with multicast, so it only runs on request: `cargo test -- --ignored`.
    #[tokio::test]
    #[ignore]
    async fn hosts_see_each_other_come_and_go() {
        let (mut a, b) = (Device::open("PC"), Device::open("PC"));
        a.node.start_host().await.unwrap();
        let port_b = b.node.start_host().await.unwrap().port;
        let (id, own) = (b.fingerprint(), a.fingerprint());
        let found = async {
            loop {
                match a.next().await {
                    Event::Nearby { fingerprint, .. } if fingerprint == own => panic!("saw itself"),
                    Event::Nearby {
                        fingerprint,
                        name,
                        os,
                        kind,
                        addresses,
                    } if fingerprint == id => {
                        assert_eq!((os, kind), (b.peer(true).os, DeviceKind::Computer));
                        return (name, addresses);
                    }
                    _ => {}
                }
            }
        };
        let (name, addresses) = timeout(Duration::from_secs(5), found).await.unwrap();
        assert_eq!(name, "PC");
        assert!(
            addresses[0].ends_with(&format!(":{port_b}")),
            "{addresses:?}"
        );
        b.node.stop_host();
        let gone = Event::NearbyGone { fingerprint: id };
        let left = async { while a.next().await != gone {} };
        timeout(Duration::from_secs(5), left).await.unwrap();
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn remembers_what_wakes_a_computer_until_it_is_forgotten() {
    let (host, mut phone) = paired().await;
    let id = host.fingerprint();
    assert!(phone.node.wake(&id).is_err());
    let cards = vec![[2, 4, 6, 8, 10, 12]];
    phone.node.set_cards(&id, cards.clone()).unwrap();
    let known = Peer {
        wakes: true,
        ..host.peer(true)
    };
    assert_eq!(phone.next_change().await, Event::Changed(known));
    // The same again is no news, and pairing again keeps them.
    phone.node.set_cards(&id, cards).unwrap();
    assert!(phone.node.pair(&host.code()).await.unwrap().wakes);
    let phone = Device::reopen("Phone", phone.dir);
    assert!(phone.node.peers()[0].wakes);
    phone.node.forget(&id).unwrap();
    assert!(phone.node.set_cards(&id, vec![]).is_err());
}
