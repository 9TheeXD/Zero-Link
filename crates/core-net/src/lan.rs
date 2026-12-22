use std::net::{IpAddr, Ipv4Addr, UdpSocket};

const MAX_ADDRESSES: usize = 8;
/// Mobile data. The phone's network keeps other devices out.
const CELLULAR: [&str; 8] = [
    "rmnet", "ccmni", "pdp_ip", "seth_", "v4-", "clat", "wwan", "cellular",
];
/// Tunnels: often the default route, never the way to a device in the same room.
const VPN: [&str; 14] = [
    "tun",
    "tap",
    "utun",
    "ipsec",
    "ppp",
    "wg",
    "wireguard",
    "zt",
    "zerotier",
    "tailscale",
    "hamachi",
    "nordlynx",
    "proton",
    "warp",
];
/// Networks between this computer and its virtual machines or containers.
const VIRTUAL: [&str; 9] = [
    "docker",
    "br-",
    "veth", // also Windows' "vEthernet (WSL)"
    "virbr",
    "virtualbox",
    "vboxnet",
    "vmnet",
    "vmware",
    "lxc",
];

/// Addresses other devices can likely reach, best first.
pub fn addresses() -> Vec<IpAddr> {
    let mut interfaces = if_addrs::get_if_addrs().unwrap_or_default();
    interfaces.retain(|i| i.is_oper_up() && !i.is_loopback() && !i.is_link_local());
    let interfaces = interfaces.into_iter().map(|i| (i.ip(), i.name)).collect();
    best_first(interfaces, default_route())
}

/// The address the OS would use to reach the internet. Connecting a UDP socket sends nothing.
fn default_route() -> Option<IpAddr> {
    let socket = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).ok()?;
    socket.connect((Ipv4Addr::new(1, 1, 1, 1), 9)).ok()?;
    Some(socket.local_addr().ok()?.ip())
}

pub fn best_first(
    mut interfaces: Vec<(IpAddr, String)>,
    default_route: Option<IpAddr>,
) -> Vec<IpAddr> {
    for (_, name) in &mut interfaces {
        *name = name.to_lowercase();
    }
    let is = |name: &str, kind: &[&str]| kind.iter().any(|prefix| name.starts_with(prefix));
    interfaces.retain(|(_, name)| !is(name, &CELLULAR));
    interfaces.sort_by_key(|(ip, name)| {
        let rank = if is(name, &VPN) || name.contains("vpn") {
            3
        } else if Some(*ip) == default_route {
            0
        } else if is(name, &VIRTUAL) {
            2
        } else {
            1
        };
        (ip.is_ipv6(), rank)
    });
    // One IPv6 per interface: the others are temporary addresses of the same way in.
    let mut seen: Vec<String> = Vec::new();
    interfaces.retain(|(ip, name)| {
        let new = ip.is_ipv4() || !seen.contains(name);
        if ip.is_ipv6() {
            seen.push(name.clone());
        }
        new
    });
    interfaces.truncate(MAX_ADDRESSES);
    interfaces.into_iter().map(|(ip, _)| ip).collect()
}
