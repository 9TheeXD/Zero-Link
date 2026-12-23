//! SSH: sessions, files, forwards, and what is saved for them. Logic lives in `core-ssh` and
//! `crate::ssh`. Secrets go in and never come back. Errors are the sentences of `core-ssh`.
use crate::frb_generated::StreamSink;
use crate::ssh::{self, Copy, Ssh, Step};
use anyhow::{Context, Result};
use core_net::Node;
use core_ssh::Zeroizing;
pub use core_ssh::{
    Address, Config, Entry, Found, Group, Host, Keep, Kept, Key, Kind, LeftOut, LeftOutLine, Proxy,
    ProxyKind, Ran, Return, Rule, Saved, SavedForward, Settings, Snippet, State,
};
use flutter_rust_bridge::frb;
use std::path::Path;
use std::sync::{Arc, Mutex};

static SSH: Mutex<Option<Arc<Ssh>>> = Mutex::new(None);

fn ssh() -> Result<Arc<Ssh>> {
    let ssh = SSH.lock().unwrap().clone();
    ssh.context("SSH is not started")
}

/// Call it once the link is started. Calling again closes every session, as the app that had
/// opened them is gone.
pub async fn start_ssh(data_dir: String) -> Result<()> {
    let ssh = Ssh::new(super::link::node()?, Path::new(&data_dir));
    let old = SSH.lock().unwrap().replace(ssh.into());
    if let Some(old) = old {
        old.close_all();
    }
    Ok(())
}

pub(super) fn serve(_node: &Node) {
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    ssh::serve(_node);
}

#[frb(mirror(Address))]
pub struct _Address {
    pub host: String,
    pub port: u16,
}

#[frb(mirror(ProxyKind))]
pub enum _ProxyKind {
    Socks5,
    Http,
}

#[frb(mirror(Proxy))]
pub struct _Proxy {
    pub kind: ProxyKind,
    pub address: Address,
}

#[frb(mirror(Keep))]
pub enum _Keep {
    Any,
    Tmux,
    Screen,
    Nothing,
}

#[frb(mirror(Settings))]
pub struct _Settings {
    pub user: Option<String>,
    pub key: Option<String>,
    pub has_password: bool,
    pub jumps: Option<Vec<String>>,
    pub proxy: Option<Proxy>,
    pub startup: Option<String>,
    pub keep: Option<Keep>,
    pub variables: Option<Vec<(String, String)>>,
}

#[frb(mirror(Group))]
pub struct _Group {
    pub id: String,
    pub name: String,
    pub parent: Option<String>,
    pub settings: Settings,
}

#[frb(mirror(Host))]
pub struct _Host {
    pub id: String,
    pub name: String,
    pub addresses: Vec<Address>,
    pub group: Option<String>,
    pub tags: Vec<String>,
    pub os: Option<String>,
    pub settings: Settings,
}

#[frb(mirror(Rule))]
pub enum _Rule {
    Local { port: u16, to: Address },
    Dynamic { port: u16 },
    Remote { port: u16, to: Address },
}

#[frb(mirror(SavedForward))]
pub struct _SavedForward {
    pub id: String,
    pub name: String,
    pub through: String,
    pub rule: Rule,
}

#[frb(mirror(Snippet))]
pub struct _Snippet {
    pub id: String,
    pub name: String,
    pub text: String,
    pub run: bool,
}

#[frb(mirror(Key))]
pub struct _Key {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub fingerprint: String,
    pub public_line: String,
}

#[frb(mirror(Ran))]
pub struct _Ran {
    pub text: String,
    pub place: String,
}

#[frb(mirror(Saved))]
pub struct _Saved {
    pub groups: Vec<Group>,
    pub hosts: Vec<Host>,
    pub forwards: Vec<SavedForward>,
    pub snippets: Vec<Snippet>,
    pub keys: Vec<Key>,
    pub device_key: Key,
    pub history: Vec<Ran>,
}

#[frb(mirror(Found))]
pub struct _Found {
    pub host: Host,
    pub key_files: Vec<String>,
}

#[frb(mirror(LeftOut))]
pub enum _LeftOut {
    Match,
    Include,
    Unsupported,
}

#[frb(mirror(LeftOutLine))]
pub struct _LeftOutLine {
    pub file: String,
    pub line: u32,
    pub text: String,
    pub why: LeftOut,
}

#[frb(mirror(Config))]
pub struct _Config {
    pub path: String,
    pub hosts: Vec<Found>,
    pub left_out: Vec<LeftOutLine>,
}

/// `key` is the key of the vault on Android. Elsewhere it stays in Rust.
pub async fn open_vault(key: Option<Vec<u8>>) -> Result<()> {
    ssh()?.open_vault(key).await
}

pub async fn saved() -> Result<Saved> {
    Ok(ssh()?.vault()?.saved())
}

/// `password` replaces the saved one, and an empty one removes it.
pub async fn save_host(host: Host, password: Option<String>) -> Result<Host> {
    ssh()?.vault()?.save_host(host, password.map(Into::into))
}

pub async fn delete_host(id: String) -> Result<()> {
    ssh()?.vault()?.delete_host(&id)
}

pub async fn save_group(group: Group, password: Option<String>) -> Result<Group> {
    ssh()?.vault()?.save_group(group, password.map(Into::into))
}

pub async fn delete_group(id: String) -> Result<()> {
    ssh()?.vault()?.delete_group(&id)
}

pub async fn save_forward(forward: SavedForward) -> Result<SavedForward> {
    ssh()?.vault()?.save_forward(forward)
}

pub async fn delete_forward(id: String) -> Result<()> {
    ssh()?.vault()?.delete_forward(&id)
}

pub async fn save_snippet(snippet: Snippet) -> Result<Snippet> {
    ssh()?.vault()?.save_snippet(snippet)
}

pub async fn delete_snippet(id: String) -> Result<()> {
    ssh()?.vault()?.delete_snippet(&id)
}

pub async fn create_key(name: String) -> Result<Key> {
    ssh()?.vault()?.create_key(&name)
}

pub async fn import_key(name: String, pem: String, passphrase: Option<String>) -> Result<Key> {
    let (pem, passphrase) = (Zeroizing::new(pem), passphrase.map(Zeroizing::new));
    let passphrase = passphrase.as_ref().map(|p| p.as_str());
    ssh()?.vault()?.import_key(&name, &pem, passphrase)
}

pub async fn delete_key(id: String) -> Result<()> {
    ssh()?.vault()?.delete_key(&id)
}

pub async fn add_history(ran: Ran) -> Result<()> {
    ssh()?.vault()?.add_history(ran)
}

/// Everywhere it was run, or all of them.
pub async fn forget_history(text: Option<String>) -> Result<()> {
    ssh()?.vault()?.forget_history(text.as_deref())
}

/// Remembers what a server runs, for its icon.
pub async fn seen(host: String, os: String) -> Result<()> {
    ssh()?.vault()?.seen(&host, os)
}

/// Reads an ssh_config file, the user's own one without a `path`. Saves nothing.
pub async fn read_config(path: Option<String>) -> Result<Config> {
    core_ssh::read_config(path.as_deref().map(Path::new))
}

/// Returns the key files it could not copy, and why.
pub async fn import_hosts(found: Vec<Found>, with_keys: bool) -> Result<Vec<(String, String)>> {
    ssh()?.vault()?.import(found, with_keys)
}

/// The servers whose keys the user has trusted, with the SHA-256 fingerprints.
pub async fn known_hosts() -> Result<Vec<(Address, String)>> {
    let hosts = core_ssh::known_hosts(ssh()?.data_dir())?;
    let hosts = hosts.into_iter();
    Ok(hosts
        .map(|(host, port, key)| (Address { host, port }, key))
        .collect())
}

/// Its key is asked about again on the next connection.
pub async fn forget_host(address: Address) -> Result<()> {
    core_ssh::forget_host(ssh()?.data_dir(), &address.host, address.port)
}

pub enum SshPlace {
    /// The id of a saved one.
    Host {
        id: String,
    },
    Device {
        fingerprint: String,
    },
    Typed {
        user: Option<String>,
        address: Address,
    },
}

pub enum SshEvent {
    State {
        state: State,
    },
    Output {
        data: Vec<u8>,
    },
    Returned {
        found: Return,
    },
    /// The port that is open, or why it is not.
    Forward {
        port: Option<u16>,
        error: Option<String>,
    },
    /// The `ID` of the server's /etc/os-release, `macos` or `windows`.
    System {
        os: String,
    },
}

#[frb(mirror(Kept))]
pub enum _Kept {
    Exactly,
    Tmux,
    Screen,
    Nothing,
}

#[frb(mirror(Return))]
pub enum _Return {
    Exact,
    Partial(u64),
    Tmux,
    Screen,
    Nothing,
}

#[frb(mirror(State))]
pub enum _State {
    Connecting {
        address: Address,
        through: Vec<String>,
    },
    AskTrust {
        address: Address,
        fingerprint: String,
        known: Option<String>,
    },
    AskLogin {
        title: String,
        instructions: String,
        questions: Vec<(String, bool)>,
    },
    Connected {
        address: Address,
        kept: Kept,
        answers: bool,
    },
    Reconnecting {
        attempt: u32,
        next: Option<u64>,
    },
    Ended {
        code: Option<u32>,
        error: Option<String>,
    },
}

/// `size` is that of the terminal in columns and rows, or `None` without one. Then take the events
/// with `next_event`: the program waits while nobody does.
pub async fn open_session(
    place: SshPlace,
    size: Option<(u16, u16)>,
    forward: Option<Rule>,
) -> Result<i64> {
    let place = match place {
        SshPlace::Host { id } => ssh::Place::Host { id },
        SshPlace::Device { fingerprint } => ssh::Place::Device { fingerprint },
        SshPlace::Typed { user, address } => ssh::Place::Typed { user, address },
    };
    Ok(ssh()?.open(place, size, forward)? as i64)
}

/// `None` once the session is closed.
pub async fn next_event(session: i64) -> Result<Option<SshEvent>> {
    let event = ssh()?.next_event(session as u64).await;
    Ok(event.map(|event| match event {
        core_ssh::Event::State(state) => SshEvent::State { state },
        core_ssh::Event::Output(data) => SshEvent::Output { data },
        core_ssh::Event::Returned(found) => SshEvent::Returned { found },
        core_ssh::Event::Forward { port, .. } => SshEvent::Forward {
            error: port.as_ref().err().cloned(),
            port: port.ok(),
        },
        core_ssh::Event::System(os) => SshEvent::System { os },
    }))
}

/// `false` when it was dropped, because there is no connection now.
pub async fn write_session(session: i64, data: Vec<u8>) -> Result<bool> {
    Ok(ssh()?.sessions().write(session as u64, data).await)
}

#[frb(sync)]
pub fn resize_session(session: i64, columns: u16, rows: u16) -> Result<()> {
    ssh()?.sessions().resize(session as u64, columns, rows);
    Ok(())
}

#[frb(sync)]
pub fn trust_server(session: i64, yes: bool) -> Result<()> {
    ssh()?.sessions().trust(session as u64, yes);
    Ok(())
}

/// One answer for each question, or `None` to give up.
#[frb(sync)]
pub fn answer_server(session: i64, answers: Option<Vec<String>>) -> Result<()> {
    let answers = answers.map(|all| all.into_iter().map(Into::into).collect());
    ssh()?.sessions().answer(session as u64, answers);
    Ok(())
}

#[frb(sync)]
pub fn retry_session(session: i64) -> Result<()> {
    ssh()?.sessions().retry(session as u64);
    Ok(())
}

#[frb(sync)]
pub fn close_session(session: i64) -> Result<()> {
    ssh()?.close(session as u64);
    Ok(())
}

/// Every session checks its connection now.
#[frb(sync)]
pub fn wake_sessions() {
    if let Ok(ssh) = ssh() {
        ssh.sessions().wake();
    }
}

#[frb(mirror(Kind))]
pub enum _Kind {
    File,
    Folder,
    Link,
    Other,
}

#[frb(mirror(Entry))]
pub struct _Entry {
    pub path: Vec<u8>,
    pub name: String,
    pub kind: Kind,
    pub size: u64,
    pub modified: u32,
    pub permissions: u32,
}

/// The folder a login starts in. Paths of the server are bytes, which need not be UTF-8.
pub async fn home_folder(session: i64) -> Result<Vec<u8>> {
    ssh()?.files(session as u64).await?.home().await
}

pub async fn list_folder(session: i64, folder: Vec<u8>) -> Result<Vec<Entry>> {
    ssh()?.files(session as u64).await?.list(&folder).await
}

pub async fn create_folder(session: i64, path: Vec<u8>) -> Result<()> {
    let files = ssh()?.files(session as u64).await?;
    files.create_folder(&path).await
}

/// Never replaces what is already at `to`.
pub async fn rename_file(session: i64, from: Vec<u8>, to: Vec<u8>) -> Result<()> {
    ssh()?.files(session as u64).await?.rename(&from, &to).await
}

/// A folder goes with everything in it, but not with what its links lead to.
pub async fn remove_file(session: i64, path: Vec<u8>) -> Result<()> {
    ssh()?
        .files(session as u64)
        .await?
        .remove(&path, true)
        .await
}

pub struct SshProgress {
    /// Bytes so far, of all files together.
    pub done: i64,
    pub total: i64,
    /// Only in the last one: links, devices, and names this device cannot hold.
    pub skipped: Vec<String>,
}

/// One copy, which remembers how far it has come.
#[frb(opaque)]
pub struct SshCopy(Arc<Copy>);

impl SshCopy {
    /// Copies the file or folder `from` into the folder `into`.
    #[frb(sync)]
    pub fn new(session: i64, upload: bool, from: Vec<u8>, into: Vec<u8>) -> Result<Self> {
        let copy = Copy::new(ssh()?, session as u64, upload, from, into);
        Ok(Self(copy.into()))
    }

    /// Starts, or goes on where it stopped. The stream ends with the copy.
    #[frb(sync)]
    pub fn run(&self, overwrite: bool, sink: StreamSink<SshProgress>) {
        let last = Mutex::new((0, 0));
        self.0.run(overwrite, move |step| {
            let mut last = last.lock().unwrap();
            let skipped = match step {
                Step::Progress(now) => {
                    *last = (now.done as i64, now.total as i64);
                    vec![]
                }
                Step::Done(skipped) => skipped,
                Step::Failed(e) => return drop(sink.add_error(e)),
            };
            let (done, total) = *last;
            let _ = sink.add(SshProgress {
                done,
                total,
                skipped,
            });
        });
    }

    /// Completes once nothing is written any more.
    pub async fn pause(&self) {
        self.0.pause().await;
    }

    /// Removes the unfinished parts of a paused copy.
    pub async fn discard(&self) -> Result<()> {
        self.0.discard().await
    }
}
