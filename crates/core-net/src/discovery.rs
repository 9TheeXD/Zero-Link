use anyhow::Result;
use mdns_sd::{ServiceDaemon, ServiceInfo};
use std::net::IpAddr;

pub const SERVICE: &str = "_zerolink._udp.local.";
const MAX_ADDRESSES: usize = 8;
/// Adapters of VMs, containers and VPNs, which a phone on the Wi-Fi cannot reach.
const VIRTUAL: [&str; 17] = [
    "docker",
    "br-",
    "veth", // also Windows' "vEthernet (WSL)"
    "virbr",
    "virtualbox",
    "vboxnet",
    "vmnet",
    "vmware",
    "lxc",
    "podman",
    "tun",
    "tap",
    "utun",
    "wg",
    "zt",
    "zerotier",
    "tailscale",
];

/// Advertises until the process ends: the daemon runs on its own thread.
pub fn advertise(fingerprint: &str, name: &str, port: u16) -> Result<()> {
    let id = &fingerprint[..16];
    let host = format!("zerolink-{id}.local.");
    let txt = [("fp", fingerprint), ("name", name)];
    let service = ServiceInfo::new(SERVICE, id, &host, (), port, &txt[..])?.enable_addr_auto();
    ServiceDaemon::new()?.register(service)?;
    Ok(())
}

/// Addresses other devices can likely reach, best first.
pub fn lan_addresses() -> Vec<IpAddr> {
    let mut interfaces = if_addrs::get_if_addrs().unwrap_or_default();
    interfaces.retain(|i| i.is_oper_up() && !i.is_loopback() && !i.is_link_local());
    interfaces.sort_by_key(|i| (is_virtual(&i.name), i.ip().is_ipv6()));
    interfaces.truncate(MAX_ADDRESSES);
    interfaces.iter().map(|i| i.ip()).collect()
}

fn is_virtual(interface: &str) -> bool {
    let name = interface.to_lowercase();
    VIRTUAL.iter().any(|prefix| name.starts_with(prefix))
}
