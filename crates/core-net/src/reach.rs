//! Finds out which address of a device answers, or why none does.
use crate::lan::{self, Way};
use crate::messages::{self, detailed};
use crate::node::{Node, bind, endpoint};
use crate::tls::{self, Expected};
use anyhow::{Error, Result, bail};
use quinn::{Connection, ConnectionError};
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, UdpSocket};
use std::time::Duration;
use std::{collections::BTreeSet, io, io::ErrorKind};
use tokio::{task::JoinSet, time::Instant, time::sleep, time::timeout_at};

const TIMEOUT: Duration = Duration::from_secs(5);
const MAX_CANDIDATES: usize = 24;

impl Node {
    /// Tries all addresses, nearly at once; the first that proves to be `expected` wins.
    pub(crate) async fn reach(
        &self,
        expected: Expected,
        addresses: &[SocketAddr],
    ) -> Result<(Connection, SocketAddr)> {
        let mut seen = BTreeSet::new();
        let fresh = addresses.iter().copied().filter(|a| seen.insert(*a));
        let addresses: Vec<_> = fresh.take(MAX_CANDIDATES).collect();
        if addresses.is_empty() {
            bail!(messages::NO_ADDRESS);
        }
        let failed = |e: Error| detailed(messages::CANNOT_CONNECT, e);
        let config = tls::client_config(self.identity(), expected).map_err(failed)?;
        // Fresh sockets each time, because phones invalidate old ones when the network changes.
        let client = |any: IpAddr| endpoint(bind(any, 0)?, None);
        let v4 = client(Ipv4Addr::UNSPECIFIED.into());
        let v6 = client(Ipv6Addr::UNSPECIFIED.into());
        let mut attempts = JoinSet::new();
        let ways: Vec<_> = addresses.iter().map(|a| lan::way(a.ip())).collect();
        let nearest = ways.iter().min().copied().unwrap_or_default();
        for (address, way) in addresses.iter().copied().zip(ways) {
            let wait = head_start(way, nearest);
            let endpoint = if address.is_ipv4() { &v4 } else { &v6 };
            // Without one, the probe tells why.
            if let Ok(endpoint) = endpoint {
                let (endpoint, config) = (endpoint.clone(), config.clone());
                attempts.spawn(async move {
                    sleep(wait).await;
                    let connecting = endpoint.connect_with(config, address, "zerolink")?;
                    anyhow::Ok((connecting.await?, address))
                });
            }
        }
        let probes: Vec<_> = addresses.iter().map(|a| (*a, probe(*a))).collect();

        let deadline = Instant::now() + TIMEOUT;
        let mut wrong_device = false;
        let mut ourselves = 0;
        let mut failure = None;
        while let Ok(Some(attempt)) = timeout_at(deadline, attempts.join_next()).await {
            let error = match attempt? {
                Ok(winner) => return Ok(winner),
                Err(e) => e,
            };
            match error.downcast_ref() {
                Some(ConnectionError::TransportError(e)) => {
                    wrong_device |= e.reason.contains(messages::WRONG_DEVICE);
                    ourselves += usize::from(e.reason.contains(messages::OWN_DEVICE));
                    failure = Some(error);
                }
                Some(ConnectionError::TimedOut) | None => {}
                Some(_) => failure = Some(error),
            }
        }
        if wrong_device {
            bail!(messages::WRONG_DEVICE);
        }
        match failure {
            Some(_) if ourselves == addresses.len() => bail!(messages::OWN_DEVICE),
            Some(e) if ourselves == 0 => Err(failed(e)),
            _ => Err(diagnose(probes)),
        }
    }
}

/// How long an address waits for the `nearest` way to answer, so that the cable wins over the
/// Wi-Fi, and both over the internet.
fn head_start(way: Way, nearest: Way) -> Duration {
    Duration::from_millis(match way {
        _ if way == nearest => 0,
        Way::Internet => 300,
        _ if nearest == Way::Cable => 150,
        _ => 0,
    })
}

/// quinn hides what the OS says about unreachable addresses, so a plain socket asks as well. The
/// one byte is not QUIC, so a listening Zero Link ignores it.
fn probe(address: SocketAddr) -> io::Result<UdpSocket> {
    let any: IpAddr = match address {
        SocketAddr::V4(_) => Ipv4Addr::UNSPECIFIED.into(),
        SocketAddr::V6(_) => Ipv6Addr::UNSPECIFIED.into(),
    };
    let socket = UdpSocket::bind((any, 0))?;
    socket.set_nonblocking(true)?;
    socket.connect(address)?;
    socket.send(&[0])?;
    Ok(socket)
}

/// Blames the network or the other device only if every address agrees.
fn diagnose(probes: Vec<(SocketAddr, io::Result<UdpSocket>)>) -> Error {
    let (mut unreachable, mut refused) = (0, 0);
    let mut tried = Vec::new();
    for (address, probe) in &probes {
        let answer = match probe {
            Ok(socket) => socket.recv(&mut [0]).err().map(|e| e.kind()),
            Err(e) => Some(e.kind()),
        };
        let result = match answer {
            Some(ErrorKind::ConnectionRefused | ErrorKind::ConnectionReset) => {
                refused += 1;
                "refused"
            }
            Some(
                ErrorKind::NetworkUnreachable
                | ErrorKind::HostUnreachable
                | ErrorKind::AddrNotAvailable
                | ErrorKind::InvalidInput,
            ) => {
                unreachable += 1;
                "unreachable"
            }
            _ => "silent",
        };
        tried.push(format!("{address} {result}"));
    }
    let tried = tried.join(", ");
    if unreachable == probes.len() {
        let why = "Check that both devices are on the same network.";
        detailed(messages::UNREACHABLE, format!("Tried {tried}. {why}"))
    } else if unreachable + refused == probes.len() {
        let why = "If it is open there, a firewall on that device refuses it.";
        detailed(messages::NOT_OPEN, format!("Tried {tried}. {why}"))
    } else if is_away(&probes) {
        let why = "It may be off, or its address may have changed.";
        detailed(messages::NO_ANSWER_OUTSIDE, format!("Tried {tried}. {why}"))
    } else {
        let why = "The firewall of the other device may be blocking Zero Link, or the Wi-Fi may \
                   be keeping devices apart.";
        detailed(messages::NO_ANSWER, format!("Tried {tried}. {why}"))
    }
}

/// We are not in a network of the other device, but know its address on the internet.
fn is_away(probes: &[(SocketAddr, io::Result<UdpSocket>)]) -> bool {
    let mut addresses = probes.iter().map(|(address, _)| address.ip());
    let networks = lan::networks();
    let is_here = |ip| lan::is_local(ip, None) && networks.iter().any(|n| n.holds(ip));
    addresses.clone().any(|ip| lan::way(ip) == Way::Internet) && !addresses.any(is_here)
}
