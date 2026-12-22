use crate::file;
use crate::messages::*;
use anyhow::{Context, Result, anyhow};
use russh::keys::ssh_key::{LineEnding, private::Ed25519Keypair};
use russh::keys::{Error, PrivateKey, PublicKey, decode_secret_key, key::safe_rng};
use std::collections::BTreeMap;
use std::path::Path;
use std::sync::{Arc, Mutex};

/// The SSH key of this device. Whoever installs its public line lets this device log in.
#[derive(Clone)]
pub struct DeviceKey(pub(crate) Arc<PrivateKey>);

impl DeviceKey {
    /// Creates the key on first use only: a new one would silently lose every login made with it.
    pub fn load_or_create(data_dir: &Path) -> Result<Self> {
        let path = data_dir.join("ssh_ed25519");
        let key = match file::read(&path)? {
            Some(pem) => PrivateKey::from_openssh(pem.as_str())
                .map_err(|e| detailed(DATA_ERROR, format!("{}: {e}", path.display())))?,
            None => {
                let mut key = generate();
                key.set_comment("zero-link");
                file::write(&path, &key.to_openssh(LineEnding::LF)?)?;
                key
            }
        };
        Ok(Self(Arc::new(key)))
    }

    /// The line for `authorized_keys` on the server.
    pub fn public_line(&self) -> Result<String> {
        Ok(self.0.public_key().to_openssh()?)
    }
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
    file::write(&path, &serde_json::to_string(&hosts)?)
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

/// Forgets the key of a server, so that the next connection asks about its key again.
pub fn forget_host(data_dir: &Path, host: &str, port: u16) -> Result<()> {
    change_hosts(data_dir, |hosts| drop(hosts.remove(&host_name(host, port))))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_device_key_is_created_once_and_private() {
        let dir = tempfile::tempdir().unwrap();
        let line = DeviceKey::load_or_create(dir.path())
            .unwrap()
            .public_line()
            .unwrap();
        assert!(line.starts_with("ssh-ed25519 ") && line.ends_with(" zero-link"));
        let again = DeviceKey::load_or_create(dir.path()).unwrap();
        assert_eq!(again.public_line().unwrap(), line);
        let path = dir.path().join("ssh_ed25519");
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            assert_eq!(path.metadata().unwrap().permissions().mode() & 0o777, 0o600);
        }
        std::fs::write(&path, "x").unwrap();
        assert!(DeviceKey::load_or_create(dir.path()).is_err());
        assert_eq!(std::fs::read(&path).unwrap(), b"x"); // never replaced
    }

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
