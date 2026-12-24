use crate::file;
use crate::messages::{self, detailed};
use anyhow::{Context, Result};
use core_proto::Grants;
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, net::SocketAddr, path::Path, path::PathBuf};

#[derive(Clone, PartialEq, Serialize, Deserialize)]
pub struct StoredPeer {
    pub name: String,
    /// `DeviceOs` and `DeviceKind` as sent, so that values from a newer version load too.
    #[serde(default)]
    pub os: i32,
    #[serde(default)]
    pub kind: i32,
    /// Where it last answered as a host, best first. Empty for a peer that only dials us.
    pub addresses: Vec<SocketAddr>,
    /// Where it said that it can be reached from other networks: over a VPN or the internet.
    #[serde(default)]
    pub elsewhere: Vec<SocketAddr>,
    /// What it may do on this device.
    #[serde(default)]
    pub grants: Grants,
    /// MAC addresses that wake it.
    #[serde(default)]
    pub cards: Vec<[u8; 6]>,
}

/// Paired devices by certificate fingerprint. Being in here is what "paired" means.
pub struct Store {
    path: PathBuf,
    peers: BTreeMap<String, StoredPeer>,
}

impl Store {
    pub fn load(dir: &Path) -> Result<Self> {
        let path = dir.join("peers.json");
        let peers = file::read(&path)?.unwrap_or_default();
        Ok(Self { path, peers })
    }

    pub fn peers(&self) -> &BTreeMap<String, StoredPeer> {
        &self.peers
    }

    pub fn insert(&mut self, fingerprint: &str, peer: StoredPeer) -> Result<()> {
        if self.peers.get(fingerprint) == Some(&peer) {
            return Ok(());
        }
        let mut peers = self.peers.clone();
        peers.insert(fingerprint.into(), peer);
        file::write(&self.path, &peers)?;
        self.peers = peers;
        Ok(())
    }

    /// Takes effect in memory even if saving fails, so access is always revoked.
    pub fn set_grants(&mut self, fingerprint: &str, grants: Grants) -> Result<()> {
        let peer = self.peers.get_mut(fingerprint);
        peer.context(messages::NOT_PAIRED)?.grants = grants;
        let saved = file::write(&self.path, &self.peers);
        saved.map_err(|e| detailed(messages::DATA_ERROR, e))
    }

    /// Takes effect in memory even if saving fails, like `set_grants`.
    pub fn remove(&mut self, fingerprint: &str) -> Result<()> {
        self.peers.remove(fingerprint);
        file::write(&self.path, &self.peers)
    }
}
