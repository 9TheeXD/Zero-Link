//! Lets paired devices reach this one over the internet, while its owner has that turned on: keeps
//! the port of the router open, says where that is, and keeps strangers cheap.
use crate::lan::{self, Network, Way};
use crate::node::{Event, Node, State};
use crate::router::{self, LEASE, NoAddress, Opening};
use std::collections::BTreeMap;
use std::net::{IpAddr, SocketAddr};
use std::time::{Duration, Instant};
use tokio::sync::watch;
use tokio::task::{JoinHandle, JoinSet};
use tokio::time::{sleep, timeout};

/// A laptop may be in another network, with another router.
const LOOK: Duration = Duration::from_secs(10);
/// Leaves the router one more try before it closes the port by itself.
const RENEW: Duration = Duration::from_secs(LEASE.as_secs() / 5 * 2);
/// A computer has a few IPv6 addresses, and makes a new one every day.
const MAX_IPV6: usize = 4;
pub(crate) const MAX_ELSEWHERE: usize = 8;

/// Where this device can be reached from other networks.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Outside {
    pub state: OutsideState,
    pub addresses: Vec<SocketAddr>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum OutsideState {
    #[default]
    Off,
    /// The router is being asked.
    Looking,
    /// The router lets it in from everywhere.
    Open,
    /// Only for devices that have IPv6 where they are, and if the router lets it in.
    OnlyIpv6,
    /// The router has no address of its own on the internet: its provider lets many homes share one,
    /// or there is a second router.
    Shared,
    /// The router does not open a port.
    Closed,
}

/// The work of `keep_open`. Dropping the first tells it to end.
pub(crate) type Opener = (watch::Sender<()>, JoinHandle<()>);

impl Node {
    /// Must run inside a tokio runtime. When it returns after `false`, no link from the internet is
    /// left, and the port of the router is closed if the router still answers.
    pub async fn set_outside(&self, on: bool) {
        let _changing = self.changing_outside().await;
        let ending = {
            let mut state = self.state();
            if on {
                if state.opener.is_none() {
                    let (stop, stopped) = watch::channel(());
                    let work = tokio::spawn(self.clone().keep_open(stopped));
                    state.opener = Some((stop, work));
                    self.tell_outside(&state, OutsideState::Looking, Vec::new());
                }
                return;
            }
            self.tell_outside(&state, OutsideState::Off, Vec::new());
            for peer in state.inbound(|route| route.way == Way::Internet) {
                state.end(&peer, "no longer reachable from outside", false);
            }
            state.opener.take()
        };
        if let Some((stop, work)) = ending {
            drop(stop);
            let _ = work.await;
        }
    }

    fn tell_outside(&self, node: &State, state: OutsideState, addresses: Vec<SocketAddr>) {
        let now = Outside { state, addresses };
        let news = self.outside().borrow().state != state;
        self.outside().send_if_modified(|before| {
            let new = *before != now;
            *before = now;
            new
        });
        if news {
            node.emit(Event::Outside(state));
        }
    }

    async fn keep_open(self, mut stopped: watch::Receiver<()>) {
        let mut open: Vec<(Network, Opening)> = Vec::new();
        let mut last = None;
        let mut looked = Instant::now();
        while stopped.has_changed().is_ok() {
            let now = (self.port(), home());
            if last.as_ref() != Some(&now) || looked.elapsed() >= RENEW {
                let mut outside = Outside {
                    state: OutsideState::Looking,
                    ..Outside::default()
                };
                let before = std::mem::take(&mut open);
                if let (Some(port), networks) = &now {
                    (outside, open) = reach(networks, *port, &before).await;
                }
                for (_, old) in &before {
                    if open.iter().all(|(_, new)| new.outside != old.outside) {
                        let _ = old.close().await;
                    }
                }
                let state = self.state();
                if state.opener.is_some() {
                    self.tell_outside(&state, outside.state, outside.addresses);
                }
                (last, looked) = (Some(now), Instant::now());
            }
            tokio::select! {
                _ = stopped.changed() => {}
                () = sleep(LOOK) => {}
            }
        }
        for (_, opening) in &open {
            let _ = opening.close().await;
        }
    }

    /// Every address of this device that may work from another network, for a paired device.
    pub(crate) fn elsewhere(&self) -> Vec<String> {
        let port = self.port();
        let vpns = lan::vpn_addresses().into_iter();
        let vpns = vpns.filter_map(|ip| Some(SocketAddr::from((ip, port?))));
        let all = self.outside().borrow().addresses.clone().into_iter();
        let all = all.chain(vpns).take(MAX_ELSEWHERE);
        all.map(|address| address.to_string()).collect()
    }
}

/// What a paired device says of its addresses, as far as it can be true.
pub(crate) fn usable(addresses: &[String]) -> Vec<SocketAddr> {
    let addresses = addresses.iter().take(MAX_ELSEWHERE);
    let parsed = addresses.filter_map(|text| crate::node::parse_address(text).ok());
    parsed
        .filter(|a| !a.ip().is_loopback() || lan::is_public(a.ip()))
        .collect()
}

/// The networks whose router may lead to the internet: the one in use, and all with IPv6.
fn home() -> Vec<Network> {
    let route = lan::default_route();
    let networks = lan::networks();
    let real = networks.iter().filter(|n| !n.is_vpn() && !n.is_virtual());
    let (v4, v6): (Vec<_>, Vec<_>) = real.cloned().partition(|n| n.ip.is_ipv4());
    // A VPN can be the default, but the router is still the one of the real network.
    let best = v4
        .iter()
        .find(|n| Some(n.ip) == route)
        .or(v4.first())
        .cloned();
    let v6 = v6
        .into_iter()
        .filter(|n| lan::is_public(n.ip))
        .take(MAX_IPV6);
    best.into_iter().chain(v6).collect()
}

async fn reach(
    networks: &[Network],
    port: u16,
    before: &[(Network, Opening)],
) -> (Outside, Vec<(Network, Opening)>) {
    let mut outside = Outside {
        state: OutsideState::Closed,
        addresses: Vec::new(),
    };
    let mut open = Vec::new();
    let mut asking = JoinSet::new();
    for network in networks.iter().cloned() {
        let old = before.iter().find(|(of, _)| of.ip == network.ip);
        let old = old.map(|(_, opening)| opening.clone());
        asking.spawn(async move {
            let opening = router::open(&network, port, old.as_ref()).await;
            // The router may just be busy. It keeps the port open for a while.
            let old = old.filter(|old| old.since.elapsed() < LEASE);
            let opening = opening.or_else(|e| old.ok_or(e));
            (network, opening)
        });
    }
    let mut answers = asking.join_all().await;
    answers.sort_by_key(|(network, _)| network.ip);
    for (network, opening) in answers {
        if lan::is_public(network.ip) {
            // Its own address on the internet. Many routers let IPv6 in without being asked, and
            // none tells.
            if network.ip.is_ipv4() {
                outside.state = OutsideState::Open;
            }
            outside.addresses.push((network.ip, port).into());
            open.extend(opening.ok().map(|opening| (network, opening)));
            continue;
        }
        let opening = match opening {
            Ok(opening) => opening,
            Err(e) => {
                if e.is::<NoAddress>() {
                    outside.state = OutsideState::Shared;
                }
                continue;
            }
        };
        if lan::is_public(opening.outside.ip()) {
            outside.state = OutsideState::Open;
            outside.addresses.push(opening.outside);
            open.push((network, opening));
        } else {
            // Open to nobody but the neighbours.
            outside.state = OutsideState::Shared;
            let _ = opening.close().await;
        }
    }
    if outside.state != OutsideState::Open && !outside.addresses.is_empty() {
        outside.state = OutsideState::OnlyIpv6;
    }
    (outside, open)
}

/// Runs its own runtime, for a program that is ending.
pub fn close_outside(node: &Node) {
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build();
    if let Ok(runtime) = runtime {
        let _ = runtime.block_on(async {
            timeout(Duration::from_millis(1500), node.set_outside(false)).await
        });
    }
}

/// Callers from the internet that have proven their address but not who they are.
#[derive(Default)]
pub(crate) struct Callers(BTreeMap<IpAddr, (Instant, u32)>);

const MINUTE: Duration = Duration::from_secs(60);
pub(crate) const TRIES: u32 = 10;
pub(crate) const MAX_CALLERS: usize = 1024;

impl Callers {
    /// Who has one IPv6 address has all of its network.
    fn key(caller: IpAddr) -> IpAddr {
        match caller {
            IpAddr::V6(ip) => IpAddr::V6((ip.to_bits() >> 64 << 64).into()),
            v4 => v4,
        }
    }

    /// Counts a try, and says whether it may go on.
    pub fn may_try(&mut self, caller: IpAddr) -> bool {
        let caller = Self::key(caller);
        if self.0.len() >= MAX_CALLERS {
            self.0.retain(|_, (since, _)| since.elapsed() < MINUTE);
        }
        if self.0.len() >= MAX_CALLERS && !self.0.contains_key(&caller) {
            return false;
        }
        let (since, tries) = self.0.entry(caller).or_insert((Instant::now(), 0));
        if since.elapsed() >= MINUTE {
            (*since, *tries) = (Instant::now(), 0);
        }
        *tries += 1;
        *tries <= TRIES
    }

    pub fn proven(&mut self, caller: IpAddr) {
        self.0.remove(&Self::key(caller));
    }
}
