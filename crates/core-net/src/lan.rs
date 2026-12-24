//! The networks this device is on, and which of its ways leads to another device.
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, UdpSocket};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

const MAX_ADDRESSES: usize = 8;
/// The network that a phone makes over its cable, as Android calls it. Linux says it by the driver
/// and Windows by the name of the device.
const CABLE: [&str; 3] = ["rndis", "usb", "ncm"];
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

/// What a network is made of.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Way {
    /// A phone that shares its connection over USB.
    Cable,
    /// The same Wi-Fi or wired network, or a hotspot.
    #[default]
    Network,
    /// Tailscale, WireGuard and the like.
    Vpn,
    /// From another network, through the router.
    Internet,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Network {
    pub ip: IpAddr,
    pub prefix: u8,
    /// Of the interface, as IPv6 needs it.
    pub index: u32,
    pub name: String,
    pub cable: bool,
}

impl Network {
    /// None for mobile data.
    pub fn new(ip: IpAddr, prefix: u8, index: u32, name: &str, cable: bool) -> Option<Self> {
        let name = name.to_lowercase();
        (!is(&name, &CELLULAR)).then_some(Self {
            ip,
            prefix,
            index,
            cable: cable || is(&name, &CABLE),
            name,
        })
    }

    pub fn holds(&self, other: IpAddr) -> bool {
        match (self.ip, other) {
            (IpAddr::V4(a), IpAddr::V4(b)) => (a.to_bits() ^ b.to_bits()) & self.mask() == 0,
            (IpAddr::V6(a), IpAddr::V6(b)) => {
                let mask = u128::MAX.checked_shl(128 - u32::from(self.prefix));
                (a.to_bits() ^ b.to_bits()) & mask.unwrap_or(0) == 0
            }
            _ => false,
        }
    }

    /// Of an IPv4 network.
    pub fn mask(&self) -> u32 {
        u32::MAX
            .checked_shl(32 - u32::from(self.prefix))
            .unwrap_or(0)
    }

    pub fn is_vpn(&self) -> bool {
        is(&self.name, &VPN) || self.name.contains("vpn")
    }

    pub fn is_virtual(&self) -> bool {
        is(&self.name, &VIRTUAL)
    }
}

fn is(name: &str, kind: &[&str]) -> bool {
    kind.iter().any(|prefix| name.starts_with(prefix))
}

/// All but mobile data. Every packet of a stranger needs them, so the system is asked at most once
/// a second.
pub fn networks() -> Arc<[Network]> {
    static LAST: Mutex<Option<(Instant, Arc<[Network]>)>> = Mutex::new(None);
    let mut last = LAST.lock().unwrap();
    if let Some((at, networks)) = &*last
        && at.elapsed() < Duration::from_secs(1)
    {
        return networks.clone();
    }
    let mut interfaces = if_addrs::get_if_addrs().unwrap_or_default();
    interfaces.retain(|i| i.is_oper_up() && !i.is_loopback() && !i.is_link_local());
    let cables = cables();
    let networks = interfaces.iter().filter_map(|i| {
        let prefix = match &i.addr {
            if_addrs::IfAddr::V4(a) => a.prefixlen,
            if_addrs::IfAddr::V6(a) => a.prefixlen,
        };
        let index = i.index.unwrap_or(0);
        Network::new(i.ip(), prefix, index, &i.name, cables.contains(&i.name))
    });
    let networks: Arc<[Network]> = networks.collect();
    *last = Some((Instant::now(), networks.clone()));
    networks
}

/// Interfaces of phones that share their connection over USB.
#[cfg(target_os = "linux")]
fn cables() -> Vec<String> {
    let interfaces = std::fs::read_dir("/sys/class/net").into_iter().flatten();
    let interfaces = interfaces.flatten().filter(|interface| {
        let driver = std::fs::read_link(interface.path().join("device/driver"));
        let driver = driver.unwrap_or_default();
        match driver.file_name().and_then(|name| name.to_str()) {
            Some("ipheth" | "rndis_host") => true,
            // Network adapters use these too, but only a phone makes its address up.
            Some("cdc_ncm" | "cdc_ether") => {
                let mac = std::fs::read_to_string(interface.path().join("address"));
                let first = mac
                    .ok()
                    .and_then(|m| u8::from_str_radix(m.get(..2)?, 16).ok());
                first.is_some_and(|first| first & 2 != 0)
            }
            _ => false,
        }
    });
    interfaces
        .filter_map(|interface| interface.file_name().into_string().ok())
        .collect()
}

#[cfg(windows)]
fn cables() -> Vec<String> {
    const PHONES: [&str; 3] = ["remote ndis", "usbncm", "apple mobile device"];
    let phones = adapters().into_iter().filter(|(_, device)| {
        let device = device.to_lowercase();
        PHONES.iter().any(|phone| device.contains(phone))
    });
    phones.map(|(name, _)| name).collect()
}

/// The name that its owner sees, as `if_addrs` gives it, and the device behind it.
#[cfg(windows)]
fn adapters() -> Vec<(String, String)> {
    use windows_sys::Win32::NetworkManagement::IpHelper::{
        GAA_FLAG_SKIP_ANYCAST, GAA_FLAG_SKIP_DNS_SERVER, GAA_FLAG_SKIP_MULTICAST,
        GetAdaptersAddresses, IP_ADAPTER_ADDRESSES_LH,
    };
    let skip = GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER;
    let mut list = Vec::new();
    // u64 for the alignment. Microsoft's advice is 15 KB, and the call says when it needs more.
    let mut space = vec![0u64; 2 << 10];
    for _ in 0..3 {
        let mut size = (space.len() * 8) as u32;
        let first = space.as_mut_ptr().cast::<IP_ADAPTER_ADDRESSES_LH>();
        // SAFETY: `first` has `size` bytes, aligned for the structure.
        let result = unsafe { GetAdaptersAddresses(0, skip, std::ptr::null(), first, &mut size) };
        if result == 0 && size > 0 {
            let mut next = first.cast_const();
            // SAFETY: the call filled a list inside of `space`, which ends with a null pointer.
            while let Some(adapter) = unsafe { next.as_ref() } {
                let text = |text| unsafe { wide(text) };
                list.push((text(adapter.FriendlyName), text(adapter.Description)));
                next = adapter.Next;
            }
            break;
        }
        space.resize((size as usize).div_ceil(8) + 128, 0);
    }
    list
}

/// # Safety
/// `text` is null, or ends with a zero.
#[cfg(windows)]
unsafe fn wide(text: *const u16) -> String {
    if text.is_null() {
        return String::new();
    }
    let length = (0..).take_while(|i| unsafe { *text.add(*i) } != 0).count();
    String::from_utf16_lossy(unsafe { std::slice::from_raw_parts(text, length) })
}

#[cfg(not(any(target_os = "linux", windows)))]
fn cables() -> Vec<String> {
    Vec::new()
}

/// Only reachable from the same network.
fn is_private(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(ip) => ip.is_private() || ip.is_loopback() || ip.is_link_local(),
        IpAddr::V6(ip) => ip.is_unique_local() || ip.is_loopback() || ip.is_unicast_link_local(),
    }
}

/// 100.64.0.0/10: Tailscale, but also what providers give to homes that share one address.
fn is_shared(ip: IpAddr) -> bool {
    matches!(ip, IpAddr::V4(ip) if ip.octets()[0] == 100 && ip.octets()[1] & 0xc0 == 64)
}

/// Whether the whole internet can reach it, if no firewall is in between.
pub fn is_public(ip: IpAddr) -> bool {
    if far(ip) {
        return true;
    }
    match ip {
        IpAddr::V4(v4) => {
            let nobody = v4.is_unspecified() || v4.is_multicast() || v4.is_broadcast();
            !nobody && !is_private(ip) && !is_shared(ip)
        }
        IpAddr::V6(ip) => ip.segments()[0] & 0xe000 == 0x2000,
    }
}

/// Whether a caller that came in at our address `here` is on one of our networks. A router passes
/// strangers on to our address in the home, so theirs is what tells.
pub fn is_local(caller: IpAddr, here: Option<IpAddr>) -> bool {
    if far(caller) || here.is_some_and(far) {
        return false;
    }
    is_private(caller)
        || is_shared(caller) && here.is_some_and(is_shared)
        || networks().iter().any(|network| network.holds(caller))
}

/// In tests a part of this machine plays the internet.
fn far(ip: IpAddr) -> bool {
    cfg!(test) && matches!(ip, IpAddr::V4(ip) if ip.octets()[..2] == [127, 9])
}

/// How packets get to `remote`.
pub fn way(remote: IpAddr) -> Way {
    if far(remote) {
        return Way::Internet;
    }
    let networks = networks();
    let from = source(remote);
    let network = networks.iter().find(|network| Some(network.ip) == from);
    match network {
        Some(network) if network.cable && network.holds(remote) => Way::Cable,
        Some(network) if network.is_vpn() && !is_public(remote) => Way::Vpn,
        _ if is_local(remote, from) => Way::Network,
        _ => Way::Internet,
    }
}

/// Our address in the networks that a paired device may be in as well, wherever it is.
pub fn vpn_addresses() -> Vec<IpAddr> {
    let networks = networks();
    let vpns = networks.iter().filter(|network| network.is_vpn());
    vpns.map(|network| network.ip)
        .filter(|ip| !is_public(*ip))
        .collect()
}

/// Addresses other devices can likely reach, best first.
pub fn addresses() -> Vec<IpAddr> {
    best_first(networks().to_vec(), default_route())
}

/// The address of this device that the OS would use to reach the internet.
pub fn default_route() -> Option<IpAddr> {
    source(Ipv4Addr::new(1, 1, 1, 1).into())
}

/// Our own address towards `remote`. Connecting a UDP socket sends nothing.
fn source(remote: IpAddr) -> Option<IpAddr> {
    let any: IpAddr = match remote {
        IpAddr::V4(_) => Ipv4Addr::UNSPECIFIED.into(),
        IpAddr::V6(_) => Ipv6Addr::UNSPECIFIED.into(),
    };
    let socket = UdpSocket::bind((any, 0)).ok()?;
    socket.connect((remote, 9)).ok()?;
    Some(socket.local_addr().ok()?.ip())
}

pub fn best_first(mut networks: Vec<Network>, default_route: Option<IpAddr>) -> Vec<IpAddr> {
    networks.sort_by_key(|network| {
        let rank = if network.cable {
            0
        } else if network.is_vpn() {
            4
        } else if Some(network.ip) == default_route {
            1
        } else if network.is_virtual() {
            3
        } else {
            2
        };
        (network.ip.is_ipv6(), rank)
    });
    // One IPv6 per interface: the others are temporary addresses of the same way in.
    let mut seen: Vec<String> = Vec::new();
    networks.retain(|Network { ip, name, .. }| {
        let new = ip.is_ipv4() || !seen.contains(name);
        if ip.is_ipv6() {
            seen.push(name.clone());
        }
        new
    });
    networks.truncate(MAX_ADDRESSES);
    networks.into_iter().map(|network| network.ip).collect()
}
