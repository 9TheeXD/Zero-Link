use crate::file;
use crate::messages::*;
use anyhow::{Context, Result, anyhow};
use russh::keys::ssh_key::{LineEnding, private::Ed25519Keypair};
use russh::keys::{Error, HashAlg, PrivateKey, PublicKey, decode_secret_key, key::safe_rng};
use std::collections::BTreeMap;
use std::path::Path;
use std::sync::Mutex;
use zeroize::Zeroizing;

/// A new Ed25519 key: its text, and the line for `authorized_keys` on a server.
pub fn new_key() -> Result<(Zeroizing<String>, String)> {
    let mut key = generate();
    key.set_comment("zero-link");
    texts(&key)
}

/// The text of a private key without a passphrase, and its public line.
pub(crate) fn texts(key: &PrivateKey) -> Result<(Zeroizing<String>, String)> {
    Ok((
        key.to_openssh(LineEnding::LF)?,
        key.public_key().to_openssh()?,
    ))
}

pub(crate) fn generate() -> PrivateKey {
    Ed25519Keypair::random(&mut safe_rng()).into()
}

pub(crate) fn parse(pem: &str, passphrase: Option<&str>) -> Result<PrivateKey> {
    match decode_secret_key(pem, passphrase) {
        Ok(key) if key.is_encrypted() => Err(anyhow!(KEY_LOCKED)),
        Ok(key) => Ok(key),
        Err(Error::KeyIsEncrypted) => Err(anyhow!(KEY_LOCKED)),
        Err(e) if passphrase.is_some() => Err(detailed(BAD_PASSPHRASE, e)),
        Err(e) => Err(detailed(BAD_KEY, e)),
    }
}

/// `host:port` to the public key it showed when the user trusted it.
type Hosts = BTreeMap<String, String>;

static HOSTS: Mutex<()> = Mutex::new(());

fn read_hosts(data_dir: &Path) -> Result<Hosts> {
    let path = data_dir.join("ssh_known_hosts.json");
    match file::read(&path)? {
        Some(text) => serde_json::from_str(&text)
            .map_err(|e| detailed(DATA_ERROR, format!("{}: {e}", path.display()))),
        None => Ok(Hosts::new()),
    }
}

fn change_hosts(data_dir: &Path, change: impl FnOnce(&mut Hosts)) -> Result<()> {
    let _one_at_a_time = HOSTS.lock().unwrap();
    let mut hosts = read_hosts(data_dir)?;
    change(&mut hosts);
    let path = data_dir.join("ssh_known_hosts.json");
    file::write(&path, &serde_json::to_vec(&hosts)?)
}

pub(crate) fn host_name(host: &str, port: u16) -> String {
    format!("{}:{port}", host.to_lowercase())
}

pub(crate) fn known_host(data_dir: &Path, name: &str) -> Result<Option<PublicKey>> {
    let line = read_hosts(data_dir)?.remove(name);
    line.map(|line| PublicKey::from_openssh(&line).context(DATA_ERROR))
        .transpose()
}

pub(crate) fn trust_host(data_dir: &Path, name: &str, key: &PublicKey) -> Result<()> {
    let line = key.to_openssh()?;
    change_hosts(data_dir, |hosts| drop(hosts.insert(name.into(), line)))
}

/// The servers whose keys the user has trusted: host, port and SHA-256 fingerprint.
pub fn known_hosts(data_dir: &Path) -> Result<Vec<(String, u16, String)>> {
    let hosts = read_hosts(data_dir)?;
    let known = hosts.iter().filter_map(|(name, line)| {
        let (host, port) = name.rsplit_once(':')?;
        let key = PublicKey::from_openssh(line).ok()?;
        let fingerprint = key.fingerprint(HashAlg::Sha256).to_string();
        Some((host.to_owned(), port.parse().ok()?, fingerprint))
    });
    Ok(known.collect())
}

/// Forgets the key of a server, so that the next connection asks about its key again.
pub fn forget_host(data_dir: &Path, host: &str, port: u16) -> Result<()> {
    change_hosts(data_dir, |hosts| drop(hosts.remove(&host_name(host, port))))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_locked_key_says_what_it_needs() {
        let key = generate().encrypt(&mut safe_rng(), "secret").unwrap();
        let pem = key.to_openssh(LineEnding::LF).unwrap();
        let sentence = |passphrase| match parse(&pem, passphrase) {
            Ok(_) => String::new(),
            Err(e) => e.to_string().lines().next().unwrap().to_owned(),
        };
        assert_eq!(sentence(None), KEY_LOCKED);
        assert_eq!(sentence(Some("wrong")), BAD_PASSPHRASE);
        assert_eq!(sentence(Some("secret")), "");
        assert!(
            parse("junk", None)
                .unwrap_err()
                .to_string()
                .starts_with(BAD_KEY)
        );
    }
}
