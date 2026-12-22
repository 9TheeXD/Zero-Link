use crate::file;
use anyhow::Result;
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, net::SocketAddr, path::Path, path::PathBuf};

#[derive(Clone, PartialEq, Serialize, Deserialize)]
pub struct StoredPeer {
    pub name: String,
    /// Where it last answered as a host, best first. Empty for a peer that only dials us.
    pub addresses: Vec<SocketAddr>,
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
    pub fn remove(&mut self, fingerprint: &str) -> Result<()> {
        self.peers.remove(fingerprint);
        file::write(&self.path, &self.peers)
    }
}
