//! Links from outside. 127.9.0.0/16 plays the internet, see `lan::is_local`.
#![cfg(not(target_os = "macos"))] // which has no such address
use super::*;
use crate::outside::{Callers, MAX_CALLERS, Outside, OutsideState, TRIES, usable};
use crate::router;
use crate::store::StoredPeer;
use std::sync::Mutex;
use tokio::io::{AsyncReadExt, AsyncWriteExt};

const FAR: IpAddr = IpAddr::V4(Ipv4Addr::new(127, 9, 0, 1));

/// Turns it on without a router: `Node::set_outside` would ask the real one.
fn open_outside(host: &Device, port: u16) {
    host.node.outside().send_replace(Outside {
        state: OutsideState::Open,
        addresses: vec![(FAR, port).into()],
    });
}

fn far(port: u16) -> [String; 1] {
    [format!("{FAR}:{port}")]
}

async fn dial_far(config: quinn::ClientConfig, port: u16) -> anyhow::Result<quinn::Connection> {
    let from = endpoint(bind(LOCALHOST, 0)?, None)?;
    Ok(from
        .connect_with(config, (FAR, port).into(), "zerolink")?
        .await?)
}

/// Waits until `phone` knows just these addresses of the other for elsewhere.
async fn learned(phone: &Device, id: &str, wanted: &[SocketAddr]) {
    for _ in 0..100 {
        if phone.node.state().store.peers()[id].elsewhere == wanted {
            return;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    panic!("not told");
}

/// As if the phone was in another network, where the address at home leads nowhere.
fn only_far(phone: &Device, host: &Device, port: u16) {
    let mut state = phone.node.state();
    let known = state.store.peers()[&host.fingerprint()].clone();
    let (addresses, elsewhere) = (Vec::new(), vec![(FAR, port).into()]);
    let moved = StoredPeer {
        addresses,
        elsewhere,
        ..known
    };
    state.store.insert(&host.fingerprint(), moved).unwrap();
}

#[tokio::test]
async fn paired_devices_come_in_from_outside_only_while_it_is_on() {
    let (mut host, phone) = paired().await;
    let port = host.node.port().unwrap();
    let id = host.fingerprint();
    open_outside(&host, port);
    // The phone learns the address over the link, and keeps it when it starts again.
    learned(&phone, &id, &[(FAR, port).into()]).await;
    phone.node.disconnect(&id);
    while !matches!(host.next_change().await, Event::Disconnected { .. }) {}
    let phone = Device::reopen("Phone", phone.dir);
    only_far(&phone, &host, port);

    let peer = phone.node.connect(&id, &[]).await.unwrap();
    assert_eq!(peer.way, Some(Way::Internet));
    let Event::Connected(seen) = host.next_change().await else {
        panic!("not connected");
    };
    assert_eq!(seen.way, Some(Way::Internet));
    // The address from outside has its own port, and is not one of its home.
    assert_eq!(phone.node.state().store.peers()[&id].addresses, []);

    host.node.set_outside(false).await;
    assert_eq!(host.next_change().await, disconnected(&phone));
    only_far(&phone, &host, port);
    let error = phone.node.connect(&id, &[]).await.unwrap_err();
    assert_eq!(first_line(error), messages::NO_ANSWER_OUTSIDE);
    // At home nothing changed.
    let near = [format!("127.0.0.1:{port}")];
    let peer = phone.node.connect(&id, &near).await.unwrap();
    assert_eq!(peer.way, Some(Way::Network));
}

#[tokio::test]
async fn turning_it_off_is_told_and_forgotten() {
    let (host, phone) = paired().await;
    let id = host.fingerprint();
    open_outside(&host, 4433);
    learned(&phone, &id, &[(FAR, 4433).into()]).await;
    host.node.set_outside(false).await;
    learned(&phone, &id, &[]).await;
}

#[tokio::test]
async fn strangers_from_outside_get_nothing_but_the_handshake() {
    let (mut host, port) = Device::host().await;
    open_outside(&host, port);
    let stranger = Device::open("stranger");
    let expected = Expected::Device(host.fingerprint());
    let config = tls::client_config(stranger.node.identity(), expected).unwrap();
    let connection = dial_far(config, port).await.unwrap();
    // Not even a refusal, though it says what it is asked for.
    assert!(say_hello(&connection, PROTOCOL_VERSION).await.is_err());

    // The right code, from the wrong place. It stays valid.
    let code = host.node.new_pairing_code(true).unwrap();
    let mut uri = PairingUri::parse(&code.uri).unwrap();
    uri.hosts = vec![FAR];
    let error = stranger.node.pair(&uri.build()).await.unwrap_err();
    assert_eq!(first_line(error), messages::CLOSED);
    let digits = code.digits.unwrap();
    let error = stranger.node.pair_with_digits(&far(port), &digits).await;
    assert_eq!(first_line(error.unwrap_err()), messages::CLOSED);
    assert_eq!(host.node.peers(), []);
    uri.hosts = vec![LOCALHOST];
    let friend = Device::open("friend");
    friend.node.pair(&uri.build()).await.unwrap();
    while !matches!(host.next_change().await, Event::Connected(_)) {}

    // A paired device does not pair from there either, so nobody can try digits through it.
    let digits = host.new_digits();
    let error = friend.node.pair_with_digits(&far(port), &digits).await;
    assert_eq!(first_line(error.unwrap_err()), messages::CODE_EXPIRED);
    assert!(host.node.state().code.is_some());
}

/// Whoever writes a false sender into its packets makes us send that one a few bytes, less than it
/// sent itself.
#[tokio::test]
async fn a_caller_has_to_prove_its_address_first() {
    let (host, port) = Device::host().await;
    open_outside(&host, port);
    let ask = async |to: IpAddr| {
        let relay = tokio::net::UdpSocket::bind((LOCALHOST, 0)).await.unwrap();
        let at = relay.local_addr().unwrap();
        let expected = Expected::Device(host.fingerprint());
        let config = tls::client_config(Device::open("x").node.identity(), expected).unwrap();
        let from = endpoint(bind(LOCALHOST, 0).unwrap(), None).unwrap();
        let _dialing = from.connect_with(config, at, "zerolink").unwrap();
        let mut packet = [0; 2048];
        let sent = relay.recv(&mut packet).await.unwrap();
        relay.send_to(&packet[..sent], (to, port)).await.unwrap();
        let mut got = Vec::new();
        while let Ok(answer) = timeout(Duration::from_millis(300), relay.recv(&mut packet)).await {
            got.push((packet[0] & 0x30, answer.unwrap()));
        }
        (sent, got)
    };
    let (sent, got) = ask(FAR).await;
    let [(kind, size)] = got[..] else {
        panic!("{got:?}");
    };
    assert_eq!(kind, 0x30, "not a Retry");
    assert!(size < 200 && sent >= 1200, "{size} for {sent}");
    let (_, got) = ask(LOCALHOST).await;
    assert_ne!(got[0].0, 0x30, "devices at home need no extra round trip");

    host.node.set_outside(false).await;
    assert_eq!(ask(FAR).await.1, [], "silent while it is off");
}

#[tokio::test]
async fn a_flood_from_outside_is_cut_off_and_does_not_reach_the_home() {
    let (host, phone) = paired().await;
    let port = host.node.port().unwrap();
    open_outside(&host, port);
    let expected = Expected::Device(host.fingerprint());
    let config = tls::client_config(Device::open("x").node.identity(), expected).unwrap();
    for _ in 0..TRIES {
        dial_far(config.clone(), port).await.unwrap();
    }
    let next = timeout(Duration::from_millis(500), dial_far(config, port)).await;
    assert!(next.is_err(), "{next:?}");
    phone.node.connect(&host.fingerprint(), &[]).await.unwrap();
}

#[test]
fn what_is_remembered_of_callers_is_bounded() {
    let mut callers = Callers::default();
    let one: IpAddr = "2001:db8::1".parse().unwrap();
    let neighbour: IpAddr = "2001:db8::ffff".parse().unwrap();
    for _ in 0..TRIES {
        assert!(callers.may_try(one));
    }
    assert!(!callers.may_try(neighbour), "the same network");
    callers.proven(one);
    assert!(callers.may_try(neighbour));
    for n in 1..MAX_CALLERS as u32 {
        assert!(callers.may_try(Ipv4Addr::from_bits(0x5000_0000 + n).into()));
    }
    assert!(!callers.may_try("9.9.9.9".parse().unwrap()), "no room");
    assert!(callers.may_try(neighbour), "known ones go on");
}

#[test]
fn addresses_of_a_peer_are_checked() {
    let claims = [
        "8.8.8.8:0",
        "127.0.0.1:5",
        "224.0.0.1:5",
        "x",
        "100.64.0.9:7",
        "8.8.8.8:7",
    ];
    let claims: Vec<String> = claims.map(String::from).into();
    let good = ["100.64.0.9:7", "8.8.8.8:7"].map(|a| a.parse().unwrap());
    assert_eq!(usable(&claims), good);
    assert_eq!(usable(&vec!["8.8.8.8:7".into(); 100]).len(), 8);
}

#[test]
fn the_home_ends_where_its_networks_end() {
    let ip = |text: &str| text.parse::<IpAddr>().unwrap();
    let here = Some(ip("192.168.1.2"));
    for near in [
        "192.168.7.7",
        "10.0.0.1",
        "169.254.1.1",
        "fd00::1",
        "fe80::1",
        "::1",
    ] {
        assert!(lan::is_local(ip(near), here), "{near}");
        assert!(!lan::is_public(ip(near)), "{near}");
    }
    for far in ["203.0.113.9", "100.64.3.4", "2a00:1450::1"] {
        assert!(!lan::is_local(ip(far), here), "{far}");
    }
    // Tailscale, whose addresses are also those of homes that share one: it has to come in there.
    assert!(lan::is_local(ip("100.64.3.4"), Some(ip("100.99.1.1"))));
    assert!(!lan::is_public(ip("100.127.255.255")) && lan::is_public(ip("100.128.0.1")));

    let network = |at: &str, prefix| Network::new(ip(at), prefix, 1, "eth0", false).unwrap();
    assert!(network("203.0.113.9", 29).holds(ip("203.0.113.15")));
    assert!(!network("203.0.113.9", 29).holds(ip("203.0.113.16")));
    assert!(network("2001:db8:1:2::3", 64).holds(ip("2001:db8:1:2:ffff::")));
    assert!(!network("2001:db8:1:2::3", 64).holds(ip("2001:db8:1:3::3")));
    assert!(network("10.0.0.1", 0).holds(ip("8.8.8.8")));
    assert_eq!(lan::way(LOCALHOST), Way::Network);
}

/// Answers like the UPnP of a home router. Refuses as `refusals` say, and notes what it is asked.
struct FakeRouter {
    ssdp: SocketAddr,
    asked: Arc<Mutex<Vec<String>>>,
}

impl FakeRouter {
    async fn start(location: Option<&str>, mut refusals: Vec<u32>) -> Self {
        let web = tokio::net::TcpListener::bind((LOCALHOST, 0)).await.unwrap();
        let at = web.local_addr().unwrap();
        let ssdp = tokio::net::UdpSocket::bind((LOCALHOST, 0)).await.unwrap();
        let asked = Arc::new(Mutex::new(Vec::new()));
        let router = Self {
            ssdp: ssdp.local_addr().unwrap(),
            asked: asked.clone(),
        };
        let location = location.map_or(format!("http://{at}/desc.xml"), str::to_owned);
        tokio::spawn(async move {
            let mut packet = [0; 2048];
            while let Ok((_, from)) = ssdp.recv_from(&mut packet).await {
                let answer = format!("HTTP/1.1 200 OK\r\nLocation: {location}\r\n\r\n");
                ssdp.send_to(answer.as_bytes(), from).await.unwrap();
            }
        });
        tokio::spawn(async move {
            while let Ok((mut stream, _)) = web.accept().await {
                let mut request = String::new();
                while !(request.starts_with("GET") && request.ends_with("\r\n\r\n")
                    || request.contains("</s:Envelope>"))
                {
                    let mut part = [0; 4096];
                    let size = stream.read(&mut part).await.unwrap();
                    request += str::from_utf8(&part[..size]).unwrap();
                }
                let (mut status, mut body) = (200, String::new());
                if request.starts_with("GET /desc.xml") {
                    for (kind, url) in [
                        ("WANPPPConnection:1", "/unused"),
                        ("WANIPConnection:1", "http://127.0.0.2:9/elsewhere"),
                        ("WANIPConnection:1", "ctl/ip"),
                        ("WANIPv6FirewallControl:1", "/ctl/6"),
                    ] {
                        body += &format!(
                            "<service><serviceType>urn:schemas-upnp-org:service:{kind}\
                             </serviceType><controlURL>{url}</controlURL></service>"
                        );
                    }
                } else if request.contains("#GetExternalIPAddress") {
                    assert!(request.starts_with("POST /ctl/ip "), "{request}");
                    body = "<u:R><NewExternalIPAddress a=\"b\">203.0.113.7\
                            </NewExternalIPAddress></u:R>"
                        .into();
                } else {
                    asked.lock().unwrap().push(request.clone());
                    body = "<UniqueID>42</UniqueID>".into();
                    if !refusals.is_empty() {
                        status = 500;
                        body = format!("<errorCode>{}</errorCode>", refusals.remove(0));
                    }
                }
                let answer = format!("HTTP/1.1 {status} X\r\n\r\n{body}");
                stream.write_all(answer.as_bytes()).await.unwrap();
            }
        });
        router
    }

    fn asked(&self) -> Vec<String> {
        std::mem::take(&mut self.asked.lock().unwrap())
    }
}

fn element<'a>(request: &'a str, name: &str) -> &'a str {
    let (_, rest) = request.split_once(&format!("<{name}>")).unwrap();
    rest.split_once('<').unwrap().0
}

#[tokio::test]
async fn a_router_opens_and_closes_the_port() {
    // Another device has the port, and only leases without an end are possible.
    let router = FakeRouter::start(None, vec![718, 725]).await;
    let ssdp = [router.ssdp];
    let opening = router::open_upnp(Ipv4Addr::LOCALHOST, 5000, 5000, &ssdp)
        .await
        .unwrap();
    let asked = router.asked();
    let ports: Vec<_> = asked
        .iter()
        .map(|r| element(r, "NewExternalPort"))
        .collect();
    assert!(ports[0] == "5000" && ports[1] != "5000" && ports[2] == ports[1]);
    assert_eq!(
        opening.outside.to_string(),
        format!("203.0.113.7:{}", ports[2])
    );
    let leases: Vec<_> = asked
        .iter()
        .map(|r| element(r, "NewLeaseDuration"))
        .collect();
    assert_eq!(leases, ["1200", "1200", "0"]);
    for request in &asked {
        assert_eq!(element(request, "NewInternalPort"), "5000");
        assert_eq!(element(request, "NewInternalClient"), "127.0.0.1");
        assert_eq!(element(request, "NewProtocol"), "UDP");
    }
    opening.close().await.unwrap();
    let asked = router.asked();
    assert!(asked.len() == 1 && asked[0].contains("#DeletePortMapping"));
    assert_eq!(element(&asked[0], "NewExternalPort"), ports[2]);
}

#[tokio::test]
async fn a_router_that_refuses_or_points_elsewhere_opens_nothing() {
    let router = FakeRouter::start(None, vec![606]).await;
    let ssdp = [router.ssdp];
    let refused = router::open_upnp(Ipv4Addr::LOCALHOST, 5000, 5000, &ssdp).await;
    assert!(refused.err().unwrap().to_string().contains("606"));
    // A device in the network must not make us call another one.
    for location in ["http://127.0.0.2:80/desc.xml", "https://127.0.0.1/", "x"] {
        let router = FakeRouter::start(Some(location), vec![]).await;
        let ssdp = [router.ssdp];
        let nobody = router::open_upnp(Ipv4Addr::LOCALHOST, 5000, 5000, &ssdp).await;
        assert!(nobody.is_err(), "{location}");
        assert_eq!(router.asked().len(), 0);
    }
}

#[tokio::test]
async fn nat_pmp_opens_and_closes_the_port() {
    let router = tokio::net::UdpSocket::bind((LOCALHOST, 0)).await.unwrap();
    let at = router.local_addr().unwrap();
    let asked = tokio::spawn(async move {
        let mut asked = Vec::new();
        for _ in 0..3 {
            let mut packet = [0; 64];
            let (size, from) = router.recv_from(&mut packet).await.unwrap();
            let packet = &packet[..size];
            asked.push(packet.to_vec());
            let mut answer = vec![0, 128 + packet[1], 0, 0, 0, 0, 0, 1];
            if packet[1] == 0 {
                answer.extend([203, 0, 113, 7]);
            } else {
                answer.extend(&packet[4..6]);
                answer.extend(6001u16.to_be_bytes()); // not the one asked for
                answer.extend(&packet[8..12]);
            }
            router.send_to(&answer, from).await.unwrap();
        }
        asked
    });
    let opening = router::open_nat_pmp(at, 5000, 6000).await.unwrap();
    assert_eq!(opening.outside.to_string(), "203.0.113.7:6001");
    opening.close().await.unwrap();
    let asked = asked.await.unwrap();
    assert_eq!(
        asked[1],
        [&[0, 1, 0, 0, 19, 136, 23, 112][..], &1200u32.to_be_bytes()].concat()
    );
    assert_eq!(asked[2], [0, 1, 0, 0, 19, 136, 0, 0, 0, 0, 0, 0]);
}

/// One device at home and one outside, with a real router in between. `tools/outside-check.sh` runs
/// the two halves in their networks.
mod through_a_router {
    use super::*;
    use std::path::PathBuf;

    fn shared(name: &str) -> PathBuf {
        PathBuf::from(std::env::var_os("ZL_OUTSIDE").expect("run by the script")).join(name)
    }

    async fn wait_for(name: &str) {
        while !shared(name).exists() {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    }

    fn open(name: &str) -> Node {
        Node::open(&shared(name), name, DeviceKind::Computer).unwrap()
    }

    #[tokio::test]
    #[ignore = "needs tools/outside-check.sh"]
    async fn home() {
        let (host, phone) = (open("PC"), open("Phone"));
        host.start_host().await.unwrap();
        phone
            .pair(&host.new_pairing_code(true).unwrap().uri)
            .await
            .unwrap();
        host.set_outside(true).await;
        let state = async || {
            loop {
                let outside = host.outside().borrow().clone();
                if outside.state != OutsideState::Looking {
                    return outside;
                }
                tokio::time::sleep(Duration::from_millis(100)).await;
            }
        };
        let outside = state().await;
        println!("{outside:?}");
        let wanted = std::env::var("ZL_STATE").unwrap();
        assert_eq!(format!("{:?}", outside.state), wanted);
        if outside.state == OutsideState::Open {
            let id = &host.identity().fingerprint;
            while phone.state().store.peers()[id].elsewhere != outside.addresses {
                tokio::time::sleep(Duration::from_millis(100)).await;
            }
            phone.disconnect(id);
            fs::write(shared("open"), "").unwrap();
            wait_for("linked").await;
        }
        // As the app does when it ends.
        let ending = host.clone();
        let closing = tokio::task::spawn_blocking(move || crate::close_outside(&ending));
        closing.await.unwrap();
        fs::write(shared("closed"), "").unwrap();
    }

    #[tokio::test]
    #[ignore = "needs tools/outside-check.sh"]
    async fn away() {
        wait_for("open").await;
        let phone = open("Phone");
        let id = phone.peers()[0].fingerprint.clone();
        let start = Instant::now();
        let peer = phone.connect(&id, &[]).await.unwrap();
        println!("linked after {:?}", start.elapsed());
        assert_eq!(peer.way, Some(Way::Internet));
        let link = phone.link(&id).unwrap();
        println!("round trip {:?}", link.stats().path.rtt);
        fs::write(shared("linked"), "").unwrap();
        timeout(Duration::from_secs(5), link.closed())
            .await
            .unwrap();
        wait_for("closed").await;
        let error = phone.connect(&id, &[]).await.unwrap_err();
        assert_eq!(first_line(error), messages::NO_ANSWER_OUTSIDE);
    }
}
