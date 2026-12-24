//! Asks the router of a home to let packets from outside through to this device: with UPnP, or with
//! NAT-PMP where there is none. Whatever answers is only a device in the same network, so all it says
//! is bounded and checked.
use crate::lan::Network;
use anyhow::{Context, Result, bail, ensure};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, SocketAddrV4, SocketAddrV6};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpStream, UdpSocket};
use tokio::time::{Instant, timeout, timeout_at};

/// How long the router keeps the port open by itself, should this app end without a word.
pub const LEASE: Duration = Duration::from_secs(20 * 60);
const SEARCH: Duration = Duration::from_millis(2500);
const REPLY: Duration = Duration::from_secs(3);
const MAX_REPLY: u64 = 256 << 10;

const SSDP: u16 = 1900;
const NAT_PMP: u16 = 5351;

/// The services that open ports: to the one address of a home, and into an IPv6 network.
const IPV4: [&str; 3] = [
    "urn:schemas-upnp-org:service:WANIPConnection:2",
    "urn:schemas-upnp-org:service:WANIPConnection:1",
    "urn:schemas-upnp-org:service:WANPPPConnection:1",
];
const IPV6: [&str; 1] = ["urn:schemas-upnp-org:service:WANIPv6FirewallControl:1"];

/// A router is there, but says that it has no address on the internet itself.
#[derive(Debug)]
pub struct NoAddress;

impl std::fmt::Display for NoAddress {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        write!(f, "the router has no address on the internet")
    }
}

impl std::error::Error for NoAddress {}

/// A port that is open now, and how to close it.
#[derive(Clone)]
pub struct Opening {
    /// Where the internet finds this device, as the router says.
    pub outside: SocketAddr,
    pub since: std::time::Instant,
    at: SocketAddr,
    closing: Closing,
}

#[derive(Clone)]
enum Closing {
    Service(Service),
    Pinhole(Service, String),
    NatPmp(u16),
}

#[derive(Clone)]
struct Service {
    name: &'static str,
    path: String,
}

/// Lets packets for `port` of our address in `network` through. `before` is what it got last time.
pub async fn open(network: &Network, port: u16, before: Option<&Opening>) -> Result<Opening> {
    let wanted = before.map_or(port, |before| before.outside.port());
    match network.ip {
        IpAddr::V4(ip) => {
            // shortcut: takes the first address of the network for the router, which phones do not
            // tell; read the routes when a router elsewhere has no UPnP.
            let router = Ipv4Addr::from_bits((ip.to_bits() & network.mask()) + 1);
            let ask = [
                (Ipv4Addr::new(239, 255, 255, 250), SSDP).into(),
                // iOS lets no app send to everybody.
                (router, SSDP).into(),
            ];
            let upnp = open_upnp(ip, port, wanted, &ask).await;
            match upnp {
                Ok(opening) => Ok(opening),
                Err(e) if e.is::<NoAddress>() => Err(e),
                Err(e) => open_nat_pmp((router, NAT_PMP).into(), port, wanted)
                    .await
                    .map_err(|other| if other.is::<NoAddress>() { other } else { e }),
            }
        }
        IpAddr::V6(ip) => {
            let everybody = Ipv6Addr::new(0xff02, 0, 0, 0, 0, 0, 0, 0xc);
            let everybody = SocketAddrV6::new(everybody, SSDP, 0, network.index);
            open_pinhole(ip, port, &[everybody.into()]).await
        }
    }
}

impl Opening {
    pub async fn close(&self) -> Result<()> {
        let port = self.outside.port();
        match &self.closing {
            Closing::Service(service) => {
                let what = format!(
                    "<NewRemoteHost></NewRemoteHost><NewExternalPort>{port}</NewExternalPort>\
                     <NewProtocol>UDP</NewProtocol>"
                );
                ask(self.at, service, "DeletePortMapping", &what).await?;
            }
            Closing::Pinhole(service, id) => {
                let what = format!("<UniqueID>{id}</UniqueID>");
                ask(self.at, service, "DeletePinhole", &what).await?;
            }
            Closing::NatPmp(inside) => {
                nat_pmp(self.at, &map(*inside, 0, 0)).await?;
            }
        }
        Ok(())
    }
}

pub(crate) async fn open_upnp(
    ip: Ipv4Addr,
    inside: u16,
    wanted: u16,
    routers: &[SocketAddr],
) -> Result<Opening> {
    let (at, services) = find(ip.into(), routers, &IPV4).await?;
    let mut failure = None;
    for service in services {
        // A router lists ways to the internet that it does not use, too.
        let outside = ask(at, &service, "GetExternalIPAddress", "").await;
        let outside = outside.ok().and_then(|answer| {
            let ip: Ipv4Addr = within(&answer, "NewExternalIPAddress")?.parse().ok()?;
            (!ip.is_unspecified()).then_some(ip)
        });
        let Some(outside) = outside else { continue };
        match map_port(at, &service, ip, inside, wanted).await {
            Ok(port) => {
                return Ok(Opening {
                    outside: SocketAddrV4::new(outside, port).into(),
                    since: std::time::Instant::now(),
                    at,
                    closing: Closing::Service(service),
                });
            }
            Err(e) => failure = Some(e),
        }
    }
    Err(failure.unwrap_or(NoAddress.into()))
}

/// Another device may have the port, so it tries others.
async fn map_port(
    at: SocketAddr,
    service: &Service,
    ip: Ipv4Addr,
    inside: u16,
    wanted: u16,
) -> Result<u16> {
    let mut lease = LEASE.as_secs();
    let mut port = wanted;
    for _ in 0..4 {
        let what = format!(
            "<NewRemoteHost></NewRemoteHost><NewExternalPort>{port}</NewExternalPort>\
             <NewProtocol>UDP</NewProtocol><NewInternalPort>{inside}</NewInternalPort>\
             <NewInternalClient>{ip}</NewInternalClient><NewEnabled>1</NewEnabled>\
             <NewPortMappingDescription>Zero Link</NewPortMappingDescription>\
             <NewLeaseDuration>{lease}</NewLeaseDuration>"
        );
        match ask(at, service, "AddPortMapping", &what).await {
            Ok(_) => return Ok(port),
            Err(e) => match e.downcast_ref() {
                // OnlyPermanentLeasesSupported. Then it stays after a crash, until the next start.
                Some(Refused(725)) if lease > 0 => lease = 0,
                // ConflictInMappingEntry
                Some(Refused(718)) => {
                    port = 1024 + u16::from_be_bytes(crate::pairing::random()?) % 60000;
                }
                _ => return Err(e),
            },
        }
    }
    bail!("the router gives no port")
}

pub(crate) async fn open_pinhole(
    ip: Ipv6Addr,
    port: u16,
    routers: &[SocketAddr],
) -> Result<Opening> {
    let (at, services) = find(ip.into(), routers, &IPV6).await?;
    let service = services.into_iter().next().context("no such service")?;
    let what = format!(
        "<RemoteHost></RemoteHost><RemotePort>0</RemotePort><InternalClient>{ip}</InternalClient>\
         <InternalPort>{port}</InternalPort><Protocol>17</Protocol><LeaseTime>{}</LeaseTime>",
        LEASE.as_secs()
    );
    let answer = ask(at, &service, "AddPinhole", &what).await?;
    let id = within(&answer, "UniqueID").context("no UniqueID")?;
    ensure!(id.parse::<u32>().is_ok(), "bad UniqueID");
    Ok(Opening {
        outside: (ip, port).into(),
        since: std::time::Instant::now(),
        at,
        closing: Closing::Pinhole(service, id.into()),
    })
}

/// The router that has one of the services `named`, the best of them first. Only a device that
/// answers from the address it names is asked further.
async fn find(
    here: IpAddr,
    routers: &[SocketAddr],
    named: &[&'static str],
) -> Result<(SocketAddr, Vec<Service>)> {
    let socket = UdpSocket::bind((here, 0)).await?;
    if let IpAddr::V4(here) = here {
        socket2::SockRef::from(&socket).set_multicast_if_v4(&here)?;
    }
    let mut sent = false;
    for _ in 0..2 {
        for router in routers {
            let to = if router.is_ipv6() {
                "[FF02::C]"
            } else {
                "239.255.255.250"
            };
            for version in [1, 2] {
                let search = format!(
                    "M-SEARCH * HTTP/1.1\r\nHOST: {to}:{SSDP}\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\n\
                     ST: urn:schemas-upnp-org:device:InternetGatewayDevice:{version}\r\n\r\n"
                );
                sent |= socket.send_to(search.as_bytes(), router).await.is_ok();
            }
        }
    }
    ensure!(sent, "no way to search for a router");
    let deadline = Instant::now() + SEARCH;
    let mut buffer = [0; 2048];
    let mut asked = Vec::new();
    while asked.len() < 4 {
        let received = timeout_at(deadline, socket.recv_from(&mut buffer));
        let Ok(received) = received.await else { break };
        // Windows reports here that an earlier packet was refused.
        let Ok((size, from)) = received else { continue };
        let text = String::from_utf8_lossy(&buffer[..size]);
        let location = text.lines().find_map(|line| {
            let (key, value) = line.split_once(':')?;
            key.trim()
                .eq_ignore_ascii_case("location")
                .then(|| value.trim())
        });
        let Some((at, path)) = location.and_then(|location| locate(location, from)) else {
            continue;
        };
        if asked.contains(&at) {
            continue;
        }
        asked.push(at);
        let request = format!("GET {path} HTTP/1.0\r\n\r\n");
        let Ok((200, page)) = http(at, &request).await else {
            continue;
        };
        let services = services(&page, at, named);
        if !services.is_empty() {
            return Ok((at, services));
        }
    }
    bail!("no router answers")
}

/// Address and path of `url`, if it is at the device `from`.
fn locate(url: &str, from: SocketAddr) -> Option<(SocketAddr, String)> {
    let rest = url.strip_prefix("http://")?;
    let (host, path) = rest.split_at(rest.find('/').unwrap_or(rest.len()));
    let at: SocketAddr = match host.parse() {
        Ok(at) => at,
        Err(_) => (host.trim_matches(['[', ']']).parse::<IpAddr>().ok()?, 80).into(),
    };
    if at.ip() != from.ip() || at.port() == 0 {
        return None;
    }
    // Keeps the interface of a link-local address.
    let mut same = from;
    same.set_port(at.port());
    Some((same, path_of(path)?))
}

/// It goes into the first line of a request.
fn path_of(path: &str) -> Option<String> {
    let safe = path.len() < 512 && path.bytes().all(|b| b.is_ascii_graphic());
    safe.then(|| format!("/{}", path.trim_start_matches('/')))
}

fn services(page: &str, at: SocketAddr, named: &[&'static str]) -> Vec<Service> {
    let mut found: Vec<Service> = page
        .split("<service>")
        .skip(1)
        .filter_map(|service| {
            let kind = within(service, "serviceType")?;
            let url = within(service, "controlURL")?;
            let name = *named.iter().find(|name| **name == kind)?;
            let path = match locate(url, at) {
                Some((same, path)) if same == at => path,
                _ if url.contains("://") => return None,
                _ => path_of(url)?,
            };
            Some(Service { name, path })
        })
        .take(4)
        .collect();
    found.sort_by_key(|service| named.iter().position(|name| *name == service.name));
    found
}

/// The text of the first element with this name, which may have attributes but no prefix.
fn within<'a>(xml: &'a str, name: &str) -> Option<&'a str> {
    let start = xml.find(&format!("<{name}"))?;
    let (open, rest) = xml[start..].split_once('>')?;
    let (text, _) = rest.split_once(&format!("</{name}>"))?;
    (!open.ends_with('/')).then(|| text.trim())
}

/// An error number of UPnP.
#[derive(Debug)]
struct Refused(u32);

impl std::fmt::Display for Refused {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        write!(f, "the router says no, with error {}", self.0)
    }
}

impl std::error::Error for Refused {}

async fn ask(at: SocketAddr, service: &Service, action: &str, what: &str) -> Result<String> {
    let Service { name, path } = service;
    let body = format!(
        "<?xml version=\"1.0\"?>\r\n\
         <s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" \
         s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body>\
         <u:{action} xmlns:u=\"{name}\">{what}</u:{action}></s:Body></s:Envelope>\r\n"
    );
    let request = format!(
        "POST {path} HTTP/1.0\r\nContent-Type: text/xml; charset=\"utf-8\"\r\n\
         SOAPAction: \"{name}#{action}\"\r\nContent-Length: {}\r\n\r\n{body}",
        body.len()
    );
    let (status, answer) = http(at, &request).await?;
    if status == 200 {
        return Ok(answer);
    }
    let code = within(&answer, "errorCode").and_then(|code| code.parse().ok());
    Err(Refused(code.unwrap_or(status.into())).into())
}

async fn http(at: SocketAddr, request: &str) -> Result<(u16, String)> {
    // Without the interface, which only means something here.
    let host = SocketAddr::new(at.ip(), at.port());
    let host = format!("\r\nHost: {host}\r\nConnection: close\r\n");
    let request = request.replacen("\r\n", &host, 1);
    let mut answer = Vec::new();
    let talk = async {
        let mut stream = TcpStream::connect(at).await?;
        stream.write_all(request.as_bytes()).await?;
        let mut stream = stream.take(MAX_REPLY);
        while stream.read_buf(&mut answer).await? > 0 {
            if is_whole(&answer) {
                break;
            }
        }
        anyhow::Ok(())
    };
    // Some keep the connection open, so what came until then counts.
    let _ = timeout(REPLY, talk).await;
    let answer = String::from_utf8_lossy(&answer);
    let (head, body) = answer.split_once("\r\n\r\n").context("no answer")?;
    let status = head
        .split(' ')
        .nth(1)
        .and_then(|status| status.parse().ok());
    Ok((status.context("no status")?, body.into()))
}

fn is_whole(answer: &[u8]) -> bool {
    let answer = String::from_utf8_lossy(answer);
    let Some((head, body)) = answer.split_once("\r\n\r\n") else {
        return false;
    };
    let size = head.lines().find_map(|line| {
        let (key, value) = line.split_once(':')?;
        key.eq_ignore_ascii_case("content-length")
            .then(|| value.trim().parse::<usize>().ok())?
    });
    size.is_some_and(|size| body.len() >= size)
}

/// RFC 6886: how to ask for `outside`, and with 0 seconds how to give it back.
fn map(inside: u16, outside: u16, seconds: u32) -> [u8; 12] {
    let mut request = [0; 12];
    request[1] = 1; // UDP
    request[4..6].copy_from_slice(&inside.to_be_bytes());
    request[6..8].copy_from_slice(&outside.to_be_bytes());
    request[8..].copy_from_slice(&seconds.to_be_bytes());
    request
}

pub(crate) async fn open_nat_pmp(at: SocketAddr, inside: u16, wanted: u16) -> Result<Opening> {
    let address = nat_pmp(at, &[0, 0]).await?;
    let ip: [u8; 4] = address.get(8..12).context("too short")?.try_into()?;
    let seconds = LEASE.as_secs().try_into()?;
    let port = nat_pmp(at, &map(inside, wanted, seconds)).await?;
    let port: [u8; 2] = port.get(10..12).context("too short")?.try_into()?;
    let port = u16::from_be_bytes(port);
    ensure!(port != 0, "no port");
    Ok(Opening {
        outside: (Ipv4Addr::from(ip), port).into(),
        since: std::time::Instant::now(),
        at,
        closing: Closing::NatPmp(inside),
    })
}

/// Asks again as long as nothing comes, up to 1.75 seconds.
async fn nat_pmp(at: SocketAddr, request: &[u8]) -> Result<Vec<u8>> {
    let socket = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).await?;
    socket.connect(at).await?;
    let mut answer = [0; 64];
    for wait in [250, 500, 1000] {
        socket.send(request).await?;
        let received = timeout(Duration::from_millis(wait), socket.recv(&mut answer));
        let Ok(size) = received.await else { continue };
        let answer = &answer[..size?];
        ensure!(
            answer.get(..2) == Some(&[0, 128 + request[1]]),
            "not an answer"
        );
        ensure!(answer.get(2..4) != Some(&[0, 3]), NoAddress);
        ensure!(answer.get(2..4) == Some(&[0, 0]), "the router says no");
        return Ok(answer.to_vec());
    }
    bail!("no answer")
}
