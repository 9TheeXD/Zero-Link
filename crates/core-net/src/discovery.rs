//! mDNS on desktop: advertises this device and watches for others.
use crate::node::{Event, Node, State};
use crate::{clean_name, is_hex, named};
use anyhow::Result;
use core_proto::{DeviceKind, DeviceOs};
use mdns_sd::{DaemonStatus, ServiceDaemon, ServiceEvent, ServiceInfo};
use std::env::consts::OS;
use std::net::{IpAddr, SocketAddr};

const SERVICE: &str = "_zerolink._udp.local.";
const MAX_NEARBY: usize = 32;
const MAX_ADDRESSES: usize = 8;

pub struct Mdns(ServiceDaemon);

impl Mdns {
    /// Call with the node's state locked, inside a tokio runtime.
    pub fn start(node: &Node, port: u16) -> Result<Self> {
        let mdns = Self(ServiceDaemon::new()?);
        mdns.advertise(node, port)?;
        let events = mdns.0.browse(SERVICE)?;
        let status = mdns.0.status()?;
        let node = node.clone();
        tokio::spawn(async move {
            // It keeps running on one IP version if another program blocks port 5353 of the other.
            if let Ok(DaemonStatus::Running(state)) = status.recv_async().await
                && let Some(error) = state.ipv4_socket().bind_error()
            {
                eprintln!("mDNS works over IPv6 only: {error}");
            }
            while let Ok(event) = events.recv_async().await {
                node.watch(event);
            }
        });
        Ok(mdns)
    }

    /// Again after a new name, which replaces the old one.
    pub fn advertise(&self, node: &Node, port: u16) -> Result<()> {
        let fingerprint = node.identity().fingerprint.as_str();
        let id = &fingerprint[..16];
        let host = format!("zerolink-{id}.local.");
        let kind = serde_json::to_value(node.kind())?;
        let kind = kind.as_str().unwrap_or_default();
        let txt = [
            ("fp", fingerprint),
            ("name", &node.name()),
            ("os", OS),
            ("kind", kind),
        ];
        let service = ServiceInfo::new(SERVICE, id, &host, (), port, &txt[..])?.enable_addr_auto();
        Ok(self.0.register(service)?)
    }

    /// Says goodbye on the network, which also ends the browsing.
    pub fn stop(self) {
        let _ = self.0.shutdown();
    }
}

impl Node {
    fn watch(&self, event: ServiceEvent) {
        let mut state = self.state();
        match event {
            // Late news from a browser that was just stopped.
            _ if state.host.is_none() => {}
            ServiceEvent::ServiceResolved(service) => {
                let txt = |key| service.txt_properties.get_property_val_str(key);
                let fingerprint = txt("fp").unwrap_or_default();
                if fingerprint != self.identity().fingerprint {
                    let ips = service.addresses.iter().map(|ip| ip.to_ip_addr());
                    let name = txt("name").unwrap_or_default();
                    let os = named(txt("os").unwrap_or_default());
                    let kind = named(txt("kind").unwrap_or_default());
                    let addresses = dialable(ips.collect(), service.port);
                    state.nearby(&service.fullname, fingerprint, name, os, kind, addresses);
                }
            }
            ServiceEvent::ServiceRemoved(_, service) => state.nearby_gone(&service),
            _ => {}
        }
    }
}

impl State {
    /// Everything but `service` is whatever some device on the network claims.
    pub(crate) fn nearby(
        &mut self,
        service: &str,
        fingerprint: &str,
        name: &str,
        os: DeviceOs,
        kind: DeviceKind,
        addresses: Vec<String>,
    ) {
        let full = self.nearby.len() >= MAX_NEARBY && !self.nearby.contains_key(fingerprint);
        if full || addresses.is_empty() || !is_hex(fingerprint, 64) {
            return;
        }
        let event = Event::Nearby {
            fingerprint: fingerprint.into(),
            name: clean_name(name),
            os,
            kind,
            addresses,
        };
        let entry = (service.to_string(), event.clone());
        if self.nearby.insert(fingerprint.into(), entry.clone()) != Some(entry) {
            self.emit(event);
        }
    }

    pub(crate) fn nearby_gone(&mut self, service: &str) {
        let mut entries = self.nearby.iter();
        let gone = entries.find(|(_, (from, _))| from == service);
        if let Some(fingerprint) = gone.map(|(fingerprint, _)| fingerprint.clone()) {
            self.nearby.remove(&fingerprint);
            self.emit(Event::NearbyGone { fingerprint });
        }
    }
}

/// Usable addresses as "ip:port", IPv4 first.
pub fn dialable(mut ips: Vec<IpAddr>, port: u16) -> Vec<String> {
    ips.retain(|ip| match ip {
        IpAddr::V4(ip) => !ip.is_loopback() && !ip.is_unspecified() && !ip.is_multicast(),
        // Link-local IPv6 needs an interface number that means nothing outside this event.
        IpAddr::V6(ip) => (ip.segments()[0] & 0xe000) == 0x2000 || ip.is_unique_local(),
    });
    ips.sort_by_key(|ip| match ip {
        IpAddr::V4(v4) => (v4.is_link_local(), *ip),
        IpAddr::V6(_) => (false, *ip),
    });
    ips.sort_by_key(IpAddr::is_ipv6);
    ips.truncate(MAX_ADDRESSES);
    let addresses = ips.into_iter().map(|ip| SocketAddr::from((ip, port)));
    addresses.map(|a| a.to_string()).collect()
}
