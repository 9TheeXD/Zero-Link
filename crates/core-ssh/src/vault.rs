//! Saved servers, keys and commands: one encrypted file, whose key the caller keeps in the keystore
//! of the system. Secrets go in, but do not come out, except into a [`Target`].
use crate::config::{Found, expand, read_text};
use crate::dial::{Address, Proxy};
use crate::file;
use crate::keys::{self, host_name};
use crate::messages::*;
use crate::session::{Hop, Keep, Route, Rule, Target, random_name};
use anyhow::{Result, anyhow, ensure};
use ring::aead::{AES_256_GCM, Aad, LessSafeKey, NONCE_LEN, Nonce, UnboundKey};
use ring::rand::{SecureRandom, SystemRandom};
use russh::keys::{HashAlg, PublicKey};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashMap, VecDeque};
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use zeroize::Zeroizing;

type Secret = Zeroizing<String>;

/// How many commands of one place are kept.
const HISTORY: usize = 500;
/// The format, which is also authenticated.
const MAGIC: &[u8] = b"Zero Link vault 1\n";
/// [`Key::id`] of the key of this device.
const DEVICE: &str = "";

/// What a host can take over from its group. `None` means it does.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    pub user: Option<String>,
    /// The id of a [`Key`].
    pub key: Option<String>,
    /// Only to be read. The password itself is set beside the settings and never comes back.
    #[serde(skip)]
    pub has_password: bool,
    /// Ids of the hosts to go through, in order.
    pub jumps: Option<Vec<String>>,
    pub proxy: Option<Proxy>,
    pub startup: Option<String>,
    pub keep: Option<Keep>,
    pub variables: Option<Vec<(String, String)>>,
}

/// `id` is empty before anything is first saved, here and below.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Group {
    pub id: String,
    pub name: String,
    pub parent: Option<String>,
    pub settings: Settings,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Host {
    pub id: String,
    pub name: String,
    /// In the order they are tried.
    pub addresses: Vec<Address>,
    pub group: Option<String>,
    pub tags: Vec<String>,
    /// As in [`Event::System`](crate::Event::System).
    pub os: Option<String>,
    pub settings: Settings,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct SavedForward {
    pub id: String,
    pub name: String,
    /// A host, or the fingerprint of a linked device.
    pub through: String,
    pub rule: Rule,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Snippet {
    pub id: String,
    pub name: String,
    pub text: String,
    /// Enter follows it.
    pub run: bool,
}

/// What may be seen of a private key.
#[derive(Clone, Debug, PartialEq)]
pub struct Key {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub fingerprint: String,
    /// The line for `authorized_keys` on a server.
    pub public_line: String,
}

/// A command that was run, and where.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ran {
    pub text: String,
    pub place: String,
}

/// Everything saved that may be seen.
#[derive(Clone, Debug)]
pub struct Saved {
    pub groups: Vec<Group>,
    pub hosts: Vec<Host>,
    pub forwards: Vec<SavedForward>,
    pub snippets: Vec<Snippet>,
    pub keys: Vec<Key>,
    /// Used where no other key is chosen.
    pub device_key: Key,
    /// The latest first.
    pub history: Vec<Ran>,
}

#[derive(Clone, Serialize, Deserialize)]
struct SavedKey {
    id: String,
    name: String,
    pem: Secret,
    public_line: String,
}

impl SavedKey {
    fn public(&self) -> Key {
        let key = PublicKey::from_openssh(&self.public_line);
        let shown =
            |read: &dyn Fn(&PublicKey) -> String| key.as_ref().map(read).unwrap_or_default();
        Key {
            id: self.id.clone(),
            name: self.name.clone(),
            kind: shown(&|key| key.algorithm().to_string()),
            fingerprint: shown(&|key| key.fingerprint(HashAlg::Sha256).to_string()),
            public_line: self.public_line.clone(),
        }
    }
}

#[derive(Clone, Default, Serialize, Deserialize)]
#[serde(default)]
struct Data {
    groups: Vec<Group>,
    hosts: Vec<Host>,
    forwards: Vec<SavedForward>,
    snippets: Vec<Snippet>,
    keys: Vec<SavedKey>,
    /// By the id of a host or group.
    passwords: BTreeMap<String, Secret>,
    history: Vec<Ran>,
}

pub struct Vault {
    path: PathBuf,
    key: LessSafeKey,
    data: Mutex<Data>,
}

impl Vault {
    pub fn path(data_dir: &Path) -> PathBuf {
        data_dir.join("ssh_vault")
    }

    /// Opens the file, or makes it with a new key for this device. One that cannot be read with
    /// `key` is an error, and stays as it is.
    pub fn open(data_dir: &Path, key: &[u8; 32]) -> Result<Self> {
        let key = UnboundKey::new(&AES_256_GCM, key).map_err(|_| anyhow!(DATA_ERROR))?;
        let path = Self::path(data_dir);
        let mut vault = Self {
            key: LessSafeKey::new(key),
            data: Data::default().into(),
            path,
        };
        match fs::read(&vault.path) {
            Ok(sealed) => vault.data = vault.unseal(sealed)?.into(),
            Err(e) if e.kind() == ErrorKind::NotFound => vault.change(|data| {
                let (pem, public_line) = keys::new_key()?;
                let (id, name) = (DEVICE.into(), String::new());
                data.keys.push(SavedKey {
                    id,
                    name,
                    pem,
                    public_line,
                });
                Ok(())
            })?,
            Err(e) => {
                return Err(detailed(
                    DATA_ERROR,
                    format!("{}: {e}", vault.path.display()),
                ));
            }
        }
        Ok(vault)
    }

    fn unseal(&self, mut sealed: Vec<u8>) -> Result<Data> {
        let wrong = || detailed(VAULT_LOCKED, self.path.display());
        let body = sealed.strip_prefix(MAGIC).ok_or_else(wrong)?;
        ensure!(body.len() > NONCE_LEN, wrong());
        let nonce = Nonce::try_assume_unique_for_key(&body[..NONCE_LEN]).map_err(|_| wrong())?;
        let body = &mut sealed[MAGIC.len() + NONCE_LEN..];
        let text = self.key.open_in_place(nonce, Aad::from(MAGIC), body);
        let text = Zeroizing::new(text.map_err(|_| wrong())?.to_vec());
        serde_json::from_slice(&text).map_err(|e| {
            // Not its own words, which can quote a secret.
            detailed(
                DATA_ERROR,
                format!("{:?} error at {}", e.classify(), e.column()),
            )
        })
    }

    /// Changes what is saved, unless `change` or saving it fails.
    // shortcut: every change writes the whole file, append to a log once it has many megabytes.
    fn change<T>(&self, change: impl FnOnce(&mut Data) -> Result<T>) -> Result<T> {
        let mut data = self.data.lock().unwrap();
        let mut next = data.clone();
        let result = change(&mut next)?;
        let failed = |_| anyhow!(DATA_ERROR);
        let mut nonce = [0; NONCE_LEN];
        SystemRandom::new().fill(&mut nonce).map_err(failed)?;
        let mut text = Zeroizing::new(serde_json::to_vec(&next)?);
        let nonce_once = Nonce::assume_unique_for_key(nonce);
        let tag = self
            .key
            .seal_in_place_separate_tag(nonce_once, Aad::from(MAGIC), &mut text)
            .map_err(failed)?;
        file::write(&self.path, &[MAGIC, &nonce, &text, tag.as_ref()].concat())?;
        *data = next;
        Ok(result)
    }

    pub fn saved(&self) -> Saved {
        let data = self.data.lock().unwrap().clone();
        let has = |id: &str| data.passwords.contains_key(id);
        let (mut groups, mut hosts) = (data.groups, data.hosts);
        for group in &mut groups {
            group.settings.has_password = has(&group.id);
        }
        for host in &mut hosts {
            host.settings.has_password = has(&host.id);
        }
        let mut keys: Vec<_> = data.keys.iter().map(SavedKey::public).collect();
        // Made together with the file.
        let device_key = keys.remove(0);
        Saved {
            groups,
            hosts,
            forwards: data.forwards,
            snippets: data.snippets,
            keys,
            device_key,
            history: data.history,
        }
    }

    /// `password` replaces the saved one, and an empty one removes it.
    pub fn save_host(&self, mut host: Host, password: Option<Secret>) -> Result<Host> {
        ensure!(!host.addresses.is_empty(), WRONG_SETTINGS);
        self.change(|data| {
            put(&mut data.hosts, &mut host, |h| &mut h.id)?;
            host.settings.has_password = data.keep_password(&host.id, password);
            Ok(host)
        })
    }

    pub fn delete_host(&self, id: &str) -> Result<()> {
        self.change(|data| {
            data.hosts.retain(|h| h.id != id);
            data.passwords.remove(id);
            data.history.retain(|ran| ran.place != id);
            Ok(())
        })
    }

    pub fn save_group(&self, mut group: Group, password: Option<Secret>) -> Result<Group> {
        self.change(|data| {
            put(&mut data.groups, &mut group, |g| &mut g.id)?;
            group.settings.has_password = data.keep_password(&group.id, password);
            Ok(group)
        })
    }

    /// What is inside moves to its parent.
    pub fn delete_group(&self, id: &str) -> Result<()> {
        self.change(|data| {
            let Some(at) = data.groups.iter().position(|g| g.id == id) else {
                return Ok(());
            };
            let parent = data.groups.remove(at).parent;
            data.passwords.remove(id);
            let groups = data.groups.iter_mut().map(|g| &mut g.parent);
            for inside in groups.chain(data.hosts.iter_mut().map(|h| &mut h.group)) {
                if inside.as_deref() == Some(id) {
                    inside.clone_from(&parent);
                }
            }
            Ok(())
        })
    }

    pub fn save_forward(&self, mut forward: SavedForward) -> Result<SavedForward> {
        self.change(|data| {
            put(&mut data.forwards, &mut forward, |f| &mut f.id)?;
            Ok(forward)
        })
    }

    pub fn delete_forward(&self, id: &str) -> Result<()> {
        self.change(|data| {
            data.forwards.retain(|f| f.id != id);
            Ok(())
        })
    }

    pub fn save_snippet(&self, mut snippet: Snippet) -> Result<Snippet> {
        self.change(|data| {
            put(&mut data.snippets, &mut snippet, |s| &mut s.id)?;
            Ok(snippet)
        })
    }

    pub fn delete_snippet(&self, id: &str) -> Result<()> {
        self.change(|data| {
            data.snippets.retain(|s| s.id != id);
            Ok(())
        })
    }

    pub fn create_key(&self, name: &str) -> Result<Key> {
        let (pem, public_line) = keys::new_key()?;
        self.change(|data| data.add_key(name, pem, public_line))
    }

    /// `passphrase` opens `pem` and is not kept.
    pub fn import_key(&self, name: &str, pem: &str, passphrase: Option<&str>) -> Result<Key> {
        let (pem, public_line) = keys::texts(&keys::parse(pem, passphrase)?)?;
        self.change(|data| data.add_key(name, pem, public_line))
    }

    /// Hosts and groups that chose it are left without a choice.
    pub fn delete_key(&self, id: &str) -> Result<()> {
        ensure!(id != DEVICE, WRONG_SETTINGS);
        self.change(|data| {
            data.keys.retain(|k| k.id != id);
            let hosts = data.hosts.iter_mut().map(|h| &mut h.settings);
            for settings in hosts.chain(data.groups.iter_mut().map(|g| &mut g.settings)) {
                settings.key.take_if(|key| key == id);
            }
            Ok(())
        })
    }

    /// Puts it first, once per place.
    pub fn add_history(&self, ran: Ran) -> Result<()> {
        self.change(|data| {
            data.history.retain(|old| *old != ran);
            let place = ran.place.clone();
            data.history.insert(0, ran);
            let mut here = 0;
            data.history.retain(|old| {
                here += usize::from(old.place == place);
                old.place != place || here <= HISTORY
            });
            Ok(())
        })
    }

    /// Everywhere it was run, or all of them.
    pub fn forget_history(&self, text: Option<&str>) -> Result<()> {
        self.change(|data| {
            let forgotten = |ran: &Ran| text.is_none_or(|text| ran.text == text);
            data.history.retain(|ran| !forgotten(ran));
            Ok(())
        })
    }

    /// Remembers what a server runs, for its icon.
    pub fn seen(&self, host: &str, os: String) -> Result<()> {
        self.change(|data| {
            let host = data.hosts.iter_mut().find(|h| h.id == host);
            host.into_iter().for_each(|host| host.os = Some(os.clone()));
            Ok(())
        })
    }

    /// Saves what an ssh_config file had. A jump that is not in `found` is the saved host of that
    /// name. Copies the private keys only `with_keys`, and returns the files it could not copy.
    pub fn import(&self, found: Vec<Found>, with_keys: bool) -> Result<Vec<(String, String)>> {
        self.change(|data| {
            let mut ids: HashMap<String, String> = data
                .hosts
                .iter()
                .map(|h| (h.name.clone(), h.id.clone()))
                .collect();
            for found in &found {
                ids.insert(found.host.id.clone(), random_name()?);
            }
            let mut copied = HashMap::new();
            let mut left = vec![];
            for Found {
                mut host,
                key_files,
            } in found
            {
                host.id = ids[&host.id].clone();
                for jump in host.settings.jumps.iter_mut().flatten() {
                    let known = ids.get(jump);
                    *jump = known
                        .ok_or_else(|| detailed(WRONG_SETTINGS, &jump))?
                        .clone();
                }
                for file in key_files.into_iter().filter(|_| with_keys) {
                    if !copied.contains_key(&file) {
                        let id = data.copy_key(&file);
                        let id = id
                            .map_err(|e| left.push((file.clone(), e.to_string())))
                            .ok();
                        copied.insert(file.clone(), id);
                    }
                    host.settings.key = host.settings.key.or(copied[&file].clone());
                }
                data.hosts.push(host);
            }
            Ok(left)
        })
    }

    /// Everything a session with a saved host needs, but for the forwards.
    pub fn target(&self, host: &str) -> Result<Target> {
        let data = self.data.lock().unwrap();
        let end = data.host(host)?;
        // As ssh does it: the first jump host may be behind others, by its own settings.
        let mut chain = VecDeque::from([end]);
        while let Some(jumps) = data.setting(chain[0], |s| s.jumps.as_ref()) {
            let hosts: Result<Vec<_>> = jumps.iter().map(|id| data.host(id)).collect();
            let hosts = hosts?;
            let again = hosts.iter().find(|h| chain.iter().any(|c| c.id == h.id));
            if let Some(again) = again {
                // A jump host may be in the group whose members go through it.
                ensure!(
                    chain[0].settings.jumps.is_none(),
                    detailed(WRONG_SETTINGS, &again.name)
                );
                break;
            }
            if hosts.is_empty() {
                break;
            }
            hosts
                .into_iter()
                .rev()
                .for_each(|host| chain.push_front(host));
        }
        let proxy = data.setting(chain[0], |s| s.proxy.as_ref());
        let proxy = proxy.or_else(|| data.setting(end, |s| s.proxy.as_ref()));
        let hops: Result<_> = chain.iter().map(|host| data.hop(host)).collect();
        Ok(Target {
            route: Route::Server {
                hops: hops?,
                proxy: proxy.cloned(),
            },
            keep: data.setting(end, |s| s.keep).unwrap_or(Keep::Any),
            startup: data.setting(end, |s| s.startup.clone()),
            variables: data
                .setting(end, |s| s.variables.clone())
                .unwrap_or_default(),
            forwards: vec![],
        })
    }

    /// The same for a server that is not saved.
    pub fn typed(&self, user: Option<String>, address: Address) -> Result<Target> {
        let key = self.data.lock().unwrap().key(None);
        typed(user, address, key)
    }
}

/// A session with a server that is not saved. Without a `key`, only what the user answers helps.
pub fn typed(user: Option<String>, address: Address, key: Option<Secret>) -> Result<Target> {
    let hop = Hop {
        name: address.host.clone(),
        trust: host_name(&address.host, address.port),
        user: user_or_own(user, &address.host)?,
        addresses: vec![address],
        key,
        password: None,
    };
    Ok(Target {
        route: Route::Server {
            hops: vec![hop],
            proxy: None,
        },
        keep: Keep::Any,
        startup: None,
        variables: vec![],
        forwards: vec![],
    })
}

/// Without a name, that of the user of this computer, as ssh does it. Phones have none.
fn user_or_own(user: Option<String>, host: &str) -> Result<String> {
    let own = || std::env::var(if cfg!(windows) { "USERNAME" } else { "USER" }).ok();
    let user = user.or_else(own).filter(|user| !user.is_empty());
    user.ok_or_else(|| detailed(NO_USER, host))
}

/// Replaces the item with the same id, or adds this one with a new id.
fn put<T: Clone>(list: &mut Vec<T>, item: &mut T, id: fn(&mut T) -> &mut String) -> Result<()> {
    if id(item).is_empty() {
        *id(item) = random_name()?;
    }
    match list.iter_mut().position(|old| id(old) == id(item)) {
        Some(at) => list[at] = item.clone(),
        None => list.push(item.clone()),
    }
    Ok(())
}

impl Data {
    /// Returns whether there is one now.
    fn keep_password(&mut self, id: &str, password: Option<Secret>) -> bool {
        match password {
            Some(password) if password.is_empty() => drop(self.passwords.remove(id)),
            Some(password) => drop(self.passwords.insert(id.into(), password)),
            None => {}
        }
        self.passwords.contains_key(id)
    }

    fn add_key(&mut self, name: &str, pem: Secret, public_line: String) -> Result<Key> {
        let (id, name) = (random_name()?, name.into());
        let key = SavedKey {
            id,
            name,
            pem,
            public_line,
        };
        let public = key.public();
        self.keys.push(key);
        Ok(public)
    }

    fn copy_key(&mut self, file: &str) -> Result<String> {
        let path = expand(file);
        let pem = Zeroizing::new(read_text(&path)?);
        let (pem, public_line) = keys::texts(&keys::parse(&pem, None)?)?;
        let same =
            |key: &&SavedKey| key.public_line.split(' ').nth(1) == public_line.split(' ').nth(1);
        if let Some(key) = self.keys.iter().find(same) {
            return Ok(key.id.clone());
        }
        let name = path.file_name().unwrap_or_default().to_string_lossy();
        Ok(self.add_key(&name, pem, public_line)?.id)
    }

    fn host(&self, id: &str) -> Result<&Host> {
        let host = self.hosts.iter().find(|h| h.id == id);
        host.ok_or_else(|| detailed(WRONG_SETTINGS, "a server on the way was deleted"))
    }

    /// The groups of a host, the nearest first.
    fn groups(&self, host: &Host) -> Vec<&Group> {
        let mut groups: Vec<&Group> = vec![];
        let mut next = host.group.as_ref();
        while let Some(group) = next.and_then(|id| self.groups.iter().find(|g| g.id == *id)) {
            if groups.iter().any(|g| g.id == group.id) {
                break;
            }
            groups.push(group);
            next = group.parent.as_ref();
        }
        groups
    }

    /// What applies to a host: its own setting, or that of the nearest group that has one.
    fn setting<'a, T>(
        &'a self,
        host: &'a Host,
        read: impl Fn(&'a Settings) -> Option<T>,
    ) -> Option<T> {
        let groups = self.groups(host).into_iter().map(|g| &g.settings);
        std::iter::once(&host.settings).chain(groups).find_map(read)
    }

    /// A key, or that of this device.
    fn key(&self, id: Option<&str>) -> Option<Secret> {
        let find = |id: &str| self.keys.iter().find(|key| key.id == id);
        let key = id.and_then(find).or_else(|| find(DEVICE));
        key.map(|key| key.pem.clone())
    }

    fn hop(&self, host: &Host) -> Result<Hop> {
        let first = host
            .addresses
            .first()
            .ok_or_else(|| anyhow!(WRONG_SETTINGS))?;
        let groups = self.groups(host).into_iter().map(|g| &g.id);
        let mut ids = std::iter::once(&host.id).chain(groups);
        Ok(Hop {
            name: host.name.clone(),
            // shortcut: two hosts with the same private address behind different jump hosts share
            // one known key, add the jump host to this name when someone has that.
            trust: host_name(&first.host, first.port),
            addresses: host.addresses.clone(),
            user: user_or_own(self.setting(host, |s| s.user.clone()), &host.name)?,
            key: self.key(self.setting(host, |s| s.key.as_deref())),
            password: ids.find_map(|id| self.passwords.get(id).cloned()),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const KEY: [u8; 32] = [7; 32];

    fn group(id: &str, parent: Option<&str>, settings: Settings) -> Group {
        let (id, parent) = (id.to_owned(), parent.map(Into::into));
        let name = id.clone();
        Group {
            id,
            name,
            parent,
            settings,
        }
    }

    fn host(id: &str, group: Option<&str>, settings: Settings) -> Host {
        let address = Address {
            host: format!("{id}.LAN"),
            port: 22,
        };
        Host {
            id: id.into(),
            name: id.into(),
            addresses: vec![address],
            group: group.map(Into::into),
            tags: vec![],
            os: None,
            settings,
        }
    }

    fn jumps(ids: &[&str]) -> Settings {
        let ids = ids.iter().map(|id| id.to_string()).collect();
        Settings {
            jumps: Some(ids),
            ..Settings::default()
        }
    }

    fn sentence<T>(result: Result<T>) -> String {
        let error = result.err().unwrap().to_string();
        error.lines().next().unwrap().into()
    }

    fn hops(vault: &Vault, id: &str) -> Vec<Hop> {
        let Route::Server { hops, .. } = vault.target(id).unwrap().route else {
            panic!("not a server")
        };
        hops
    }

    #[test]
    fn the_file_keeps_everything_and_shows_nothing() {
        let dir = tempfile::tempdir().unwrap();
        let vault = Vault::open(dir.path(), &KEY).unwrap();
        let device = vault.saved().device_key;
        assert!(device.public_line.starts_with("ssh-ed25519 ") && device.kind == "ssh-ed25519");
        assert!(device.fingerprint.starts_with("SHA256:"));
        let new = host(
            "",
            None,
            Settings {
                user: Some("me".into()),
                ..Settings::default()
            },
        );
        let secret = |text: &str| Some(Secret::new(text.into()));
        let saved = vault.save_host(new, secret("hunter2")).unwrap();
        assert!(!saved.id.is_empty() && saved.settings.has_password);
        let key = vault.create_key("mine").unwrap();
        let ran = |text: &str, place: &str| Ran {
            text: text.into(),
            place: place.into(),
        };
        vault
            .add_history(ran("export TOKEN=abc", &saved.id))
            .unwrap();

        let sealed = fs::read(Vault::path(dir.path())).unwrap();
        let shows = |text: &str| sealed.windows(text.len()).any(|w| w == text.as_bytes());
        for text in ["hunter2", "TOKEN", ".LAN", "mine", "PRIVATE"] {
            assert!(!shows(text), "{text}");
        }
        let again = Vault::open(dir.path(), &KEY).unwrap();
        assert_eq!(again.saved().hosts, std::slice::from_ref(&saved));
        assert_eq!(
            (again.saved().keys, again.saved().device_key),
            (vec![key.clone()], device)
        );
        assert_eq!(hops(&again, &saved.id)[0].password, secret("hunter2"));
        // What is not named stays, and an empty password removes it.
        assert!(
            again
                .save_host(saved.clone(), None)
                .unwrap()
                .settings
                .has_password
        );
        assert!(
            !again
                .save_host(saved.clone(), secret(""))
                .unwrap()
                .settings
                .has_password
        );
        assert_eq!(hops(&again, &saved.id)[0].password, None);

        // History: the latest first, once per place, and not without end.
        for i in 0..HISTORY + 10 {
            again.add_history(ran(&i.to_string(), "a")).unwrap();
        }
        again.add_history(ran("500", "a")).unwrap();
        again.add_history(ran("500", "b")).unwrap();
        let history = again.saved().history;
        assert_eq!(history[..2], [ran("500", "b"), ran("500", "a")]);
        assert_eq!(
            history.iter().filter(|ran| ran.place == "a").count(),
            HISTORY
        );
        assert!(history.contains(&ran("export TOKEN=abc", &saved.id)));
        again.forget_history(Some("500")).unwrap();
        assert!(!again.saved().history.iter().any(|ran| ran.text == "500"));
        again.delete_host(&saved.id).unwrap();
        assert!(
            !again
                .saved()
                .history
                .iter()
                .any(|ran| ran.place == saved.id)
        );
        again.forget_history(None).unwrap();
        assert!(again.saved().history.is_empty());
        assert!(again.delete_key(DEVICE).is_err());
    }

    #[test]
    fn a_damaged_file_stays_as_it_is() {
        let dir = tempfile::tempdir().unwrap();
        drop(Vault::open(dir.path(), &KEY).unwrap());
        let path = Vault::path(dir.path());
        let good = fs::read(&path).unwrap();
        assert_eq!(sentence(Vault::open(dir.path(), &[8; 32])), VAULT_LOCKED);
        for at in [0, MAGIC.len(), MAGIC.len() + NONCE_LEN + 3, good.len() - 1] {
            let mut bad = good.clone();
            bad[at] ^= 1;
            fs::write(&path, &bad).unwrap();
            assert_eq!(sentence(Vault::open(dir.path(), &KEY)), VAULT_LOCKED);
            assert_eq!(fs::read(&path).unwrap(), bad);
        }
        for length in [0, 5, MAGIC.len(), good.len() / 2] {
            fs::write(&path, &good[..length]).unwrap();
            assert_eq!(sentence(Vault::open(dir.path(), &KEY)), VAULT_LOCKED);
        }
        fs::write(&path, &good).unwrap();
        // What could not be saved is not there either.
        let vault = Vault::open(dir.path(), &KEY).unwrap();
        fs::remove_dir_all(dir.path()).unwrap();
        assert!(vault.create_key("x").is_err() && vault.saved().keys.is_empty());
    }

    #[test]
    fn groups_and_jumps() {
        let dir = tempfile::tempdir().unwrap();
        let vault = Vault::open(dir.path(), &KEY).unwrap();
        let key = vault.create_key("k").unwrap();
        let user = |name: &str| Settings {
            user: Some(name.into()),
            ..Settings::default()
        };
        // `gate` is in the group whose members go through it.
        let mut all = jumps(&["gate"]);
        (all.user, all.key, all.keep) =
            (Some("all".into()), Some(key.id.clone()), Some(Keep::Tmux));
        let password = Some(Secret::new("pw".into()));
        vault
            .save_group(group("all", Some("inner"), all), password.clone())
            .unwrap(); // a circle
        vault
            .save_group(group("inner", Some("all"), user("inner")), None)
            .unwrap();
        vault
            .save_group(group("us", None, user("us")), None)
            .unwrap();
        for host in [
            host("gate", Some("all"), Settings::default()),
            host("db", Some("inner"), Settings::default()),
            host("behind", Some("us"), jumps(&["far", "db"])),
            host("far", None, user("far")),
            host("loop", Some("us"), jumps(&["back"])),
            host("back", Some("us"), jumps(&["loop"])),
        ] {
            vault.save_host(host, None).unwrap();
        }
        let target = vault.target("db").unwrap();
        assert_eq!(target.keep, Keep::Tmux);
        let db = hops(&vault, "db");
        let shown = |hops: &[Hop]| -> Vec<_> {
            hops.iter()
                .map(|h| format!("{}@{}", h.user, h.name))
                .collect()
        };
        assert_eq!(shown(&db), ["all@gate", "inner@db"]);
        assert_eq!((&db[1].password, &*db[1].trust), (&password, "db.lan:22"));
        let device = hops(&vault, "far")[0].key.clone();
        assert!(db[1].key.is_some() && db[1].key != device);
        // Only the first jump host brings its own way.
        assert_eq!(hops(&vault, "behind").len(), 3);
        assert_eq!(sentence(vault.target("loop")), WRONG_SETTINGS);

        vault.delete_key(&key.id).unwrap();
        assert_eq!(hops(&vault, "db")[1].key, device);
        vault.delete_group("inner").unwrap();
        assert_eq!(shown(&hops(&vault, "db")), ["all@gate", "all@db"]);
        vault.delete_host("gate").unwrap();
        assert_eq!(sentence(vault.target("db")), WRONG_SETTINGS);
    }

    #[test]
    fn imported_hosts_bring_their_keys_and_ways() {
        let dir = tempfile::tempdir().unwrap();
        let vault = Vault::open(dir.path(), &KEY).unwrap();
        let old = vault
            .save_host(host("old", None, Settings::default()), None)
            .unwrap();
        let file = |name: &str| dir.path().join(name).display().to_string();
        fs::write(file("good"), keys::new_key().unwrap().0.as_bytes()).unwrap();
        fs::write(file("bad"), "junk").unwrap();
        let found = |id, settings, files: &[&str]| Found {
            host: host(id, None, settings),
            key_files: files.iter().map(|name| file(name)).collect(),
        };
        let all = vec![
            found("a", jumps(&["b", "old"]), &["none", "bad", "good"]),
            found("b", Settings::default(), &["good"]),
        ];
        let left = vault.import(all.clone(), true).unwrap();
        let left: Vec<_> = left
            .iter()
            .map(|(file, error)| (&file[..], error.lines().next().unwrap()))
            .collect();
        assert_eq!(
            left,
            [(&*file("none"), NOT_FOUND), (&*file("bad"), BAD_KEY)]
        );
        let saved = vault.saved();
        let [_, a, b] = &saved.hosts[..] else {
            panic!()
        };
        let [key] = &saved.keys[..] else {
            panic!("copied twice")
        };
        assert_eq!(a.settings.jumps, Some(vec![b.id.clone(), old.id]));
        assert_eq!(
            (&a.settings.key, &b.settings.key),
            (&Some(key.id.clone()), &a.settings.key)
        );
        vault.import(all[1..].to_vec(), false).unwrap();
        assert_eq!(vault.saved().hosts[3].settings.key, None);
        // Nothing is saved when one of them leads nowhere.
        let lost = vec![all[1].clone(), found("c", jumps(&["nobody"]), &[])];
        assert_eq!(sentence(vault.import(lost, true)), WRONG_SETTINGS);
        assert_eq!(vault.saved().hosts.len(), 4);
    }
}
