use crate::files::Files;
use crate::keys::{self, DeviceKey, host_name, known_host, trust_host};
use crate::messages::*;
use crate::relay::relay;
use crate::{ACK, SHELL, SHELLS, Zeroizing};
use anyhow::{Error, Result, anyhow, ensure};
use russh::client::{
    self, AuthResult, ChannelOpenHandle, Handle, KeyboardInteractiveAuthResponse as Interactive,
    Msg,
};
use russh::keys::{Algorithm, HashAlg, PrivateKeyWithHashAlg, PublicKey, PublicKeyOrCertificate};
use russh::{Channel, ChannelMsg, ChannelReadHalf, ChannelWriteHalf, Disconnect, MethodKind};
use std::borrow::Cow;
use std::collections::HashMap;
use std::fmt::Display;
use std::io::ErrorKind;
use std::net::Ipv4Addr;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream, lookup_host};
use tokio::task::{AbortHandle, JoinSet};
use tokio::time::{sleep, timeout};
use tokio_util::sync::{CancellationToken, DropGuard};

const MAX_OUTPUT: usize = 16 << 20;

/// One way to log in. [`Client::connect`] tries them in order.
pub enum Auth {
    Password(Zeroizing<String>),
    /// The text of a private key file.
    Key {
        pem: Zeroizing<String>,
        passphrase: Option<Zeroizing<String>>,
    },
    Device(DeviceKey),
    /// Asks the user whatever the server asks. `None` gives up.
    Interactive(Box<dyn FnMut(Prompt) -> Answers + Send>),
}

pub type Answers = Pin<Box<dyn Future<Output = Option<Vec<Zeroizing<String>>>> + Send>>;

pub struct Prompt {
    pub title: String,
    pub instructions: String,
    /// Each question, and whether the answer may be shown while it is typed.
    pub questions: Vec<(String, bool)>,
}

pub struct ExecOutput {
    pub stdout: Vec<u8>,
    pub stderr: Vec<u8>,
    /// `None` if a signal ended the command.
    pub code: Option<u32>,
}

struct Host {
    data_dir: PathBuf,
    name: String,
    known: Option<PublicKey>,
    accept: Option<String>,
}

struct Events {
    /// `None` if the caller has proved who is at the other end of the stream.
    host: Option<Host>,
    forwards: Forwards,
    closed: CancellationToken,
    _close: DropGuard,
}

/// Ports the server listens on for us, and the local ports they lead to.
type Forwards = Arc<Mutex<HashMap<u32, u16>>>;

impl client::Handler for Events {
    type Error = Error;

    async fn check_server_key(&mut self, key: &PublicKeyOrCertificate) -> Result<bool> {
        let Some(host) = &self.host else {
            return Ok(true);
        };
        let PublicKeyOrCertificate::PublicKey { key, .. } = key else {
            return Ok(false);
        };
        let fingerprint = key.fingerprint(HashAlg::Sha256).to_string();
        match &host.known {
            Some(known) if known.key_data() == key.key_data() => {}
            Some(_) => return Err(detailed(HOST_CHANGED, fingerprint)),
            None if host.accept.as_ref() == Some(&fingerprint) => {
                trust_host(&host.data_dir, &host.name, key)?
            }
            None => return Err(detailed(UNKNOWN_HOST, fingerprint)),
        }
        Ok(true)
    }

    async fn server_channel_open_forwarded_tcpip(
        &mut self,
        channel: Channel<Msg>,
        _address: &str,
        port: u32,
        _from: &str,
        _from_port: u32,
        reply: ChannelOpenHandle,
        _session: &mut client::Session,
    ) -> Result<()> {
        let target = self.forwards.lock().unwrap().get(&port).copied();
        if let Some(target) = target {
            let closed = self.closed.clone();
            tokio::spawn(closed.run_until_cancelled_owned(async move {
                if let Ok(tcp) = TcpStream::connect((Ipv4Addr::LOCALHOST, target)).await {
                    reply.accept().await;
                    let _ = relay(tcp, channel.into_stream()).await;
                }
            }));
        }
        Ok(())
    }
}

/// A connection to an SSH server. It ends when this and everything opened from it are dropped.
pub struct Client {
    ssh: Arc<Handle<Events>>,
    closed: CancellationToken,
    forwards: Forwards,
    origin: String,
}

impl Client {
    /// Connects to an ordinary SSH server. A server that is not known yet is an [`UNKNOWN_HOST`]
    /// error with its fingerprint. Once the user has confirmed it, pass it as `accept`.
    pub async fn connect(
        data_dir: &Path,
        host: &str,
        port: u16,
        user: &str,
        auth: Vec<Auth>,
        accept: Option<&str>,
    ) -> Result<Self> {
        let tcp = dial(host, port).await?;
        let name = host_name(host, port);
        let known = known_host(data_dir, &name)?;
        let mut config = config();
        // A server may own several keys. Ask for the one we know, or it would seem changed.
        let known_first = |a: &Algorithm| match (a, known.as_ref().map(PublicKey::algorithm)) {
            (Algorithm::Rsa { .. }, Some(Algorithm::Rsa { .. })) => false,
            (a, Some(known)) => *a != known,
            _ => true,
        };
        let mut algorithms = config.preferred.key.to_vec();
        algorithms.retain(|a| *a != Algorithm::Rsa { hash: None }); // SHA-1
        algorithms.sort_by_key(known_first);
        config.preferred.key = Cow::Owned(algorithms);
        let trust = Host {
            data_dir: data_dir.into(),
            name: name.clone(),
            known,
            accept: accept.map(Into::into),
        };
        Self::open(config, tcp, Some(trust), name, user, auth).await
    }

    /// Talks to a `Server` on a linked device, over a stream on which the caller has already
    /// proved who the peer is: nothing here checks it again. `peer` names the device.
    pub async fn over<S>(stream: S, peer: &str) -> Result<Self>
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        Self::open(config(), stream, None, peer.into(), "", vec![]).await
    }

    async fn open<S>(
        config: client::Config,
        stream: S,
        host: Option<Host>,
        origin: String,
        user: &str,
        auth: Vec<Auth>,
    ) -> Result<Self>
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        let closed = CancellationToken::new();
        let forwards = Forwards::default();
        let events = Events {
            host,
            forwards: forwards.clone(),
            closed: closed.clone(),
            _close: closed.clone().drop_guard(),
        };
        let connecting = client::connect_stream(config.into(), stream, events);
        let mut ssh = match timeout(Duration::from_secs(20), connecting).await {
            Ok(Ok(ssh)) => ssh,
            Ok(Err(e)) if e.is::<russh::Error>() => return Err(detailed(CANNOT_CONNECT, e)),
            Ok(Err(e)) => return Err(e),
            Err(_) => return Err(anyhow!(NO_ANSWER)),
        };
        login(&mut ssh, user, auth).await?;
        Ok(Self {
            ssh: ssh.into(),
            closed,
            forwards,
            origin,
        })
    }

    /// The commands [`shell`](Self::shell) can start on a linked device, its default first. Empty
    /// for an ordinary server.
    pub async fn shells(&self) -> Result<Vec<String>> {
        let (mut read, write) = self.session().await?;
        write
            .request_subsystem(true, SHELLS)
            .await
            .map_err(closed)?;
        if granted(&mut read).await.is_err() {
            return Ok(vec![]);
        }
        let output = collect(read).await?;
        let list = String::from_utf8_lossy(&output.stdout);
        Ok(list.lines().map(Into::into).collect())
    }

    /// Opens a terminal with the default shell of the user, or with `command`.
    pub async fn shell(
        &self,
        cols: u16,
        rows: u16,
        term: &str,
        command: Option<&str>,
    ) -> Result<(ShellInput, ShellOutput)> {
        let (mut read, write) = self.session().await?;
        let pty = write.request_pty(true, term, cols.into(), rows.into(), 0, 0, &[]);
        pty.await.map_err(closed)?;
        granted(&mut read).await?;
        match command {
            Some(command) => write.exec(true, command).await,
            None => write.request_shell(true).await,
        }
        .map_err(closed)?;
        granted(&mut read).await?;
        Ok(self.terminal(read, write))
    }

    fn terminal(&self, read: ChannelReadHalf, write: Write) -> (ShellInput, ShellOutput) {
        let input = ShellInput {
            write,
            closed: self.closed.clone(),
        };
        let output = ShellOutput {
            read,
            code: None,
            ended: false,
            at: 0,
            acked: 0,
            acks: None,
            closed: self.closed.clone(),
        };
        (input, output)
    }

    /// Opens a terminal on a linked device that lasts when the connection is lost. `key` is a
    /// random name for it. To come back to it, give the same key and in `from` how many bytes of
    /// its output have arrived.
    pub async fn lasting_shell(
        &self,
        key: &str,
        from: Option<u64>,
        cols: u16,
        rows: u16,
        term: &str,
        command: Option<&str>,
    ) -> Result<(ShellInput, ShellOutput, Resumed)> {
        let (mut read, write) = self.session().await?;
        let pty = write.request_pty(true, term, cols.into(), rows.into(), 0, 0, &[]);
        pty.await.map_err(closed)?;
        granted(&mut read).await?;
        let from = from.map_or(String::new(), |from| from.to_string());
        let request = format!("{SHELL}{key}\n{from}\n{}", command.unwrap_or_default());
        write
            .request_subsystem(true, request)
            .await
            .map_err(closed)?;
        granted(&mut read).await?;
        let header = loop {
            match read.wait().await {
                Some(ChannelMsg::ExtendedData { data, .. }) => break data,
                None => return Err(anyhow!(CLOSED)),
                _ => {}
            }
        };
        let header = String::from_utf8_lossy(&header).into_owned();
        let (kind, start) = header.trim().split_once(' ').unwrap_or_default();
        let resumed = match (kind, start.parse()) {
            ("new", _) => Resumed::New,
            ("old", Ok(start)) => Resumed::Same { start },
            ("gone", _) => Resumed::Gone,
            _ => return Err(detailed(REFUSED, header.trim())), // the shell could not start
        };
        let acks = write.make_writer_ext(Some(ACK));
        let (input, mut output) = self.terminal(read, write);
        if let Resumed::Same { start } = resumed {
            (output.at, output.acked) = (start, start);
        }
        output.acks = Some(Box::pin(acks));
        Ok((input, output, resumed))
    }

    /// Runs a command to its end. Dropping the future closes it.
    pub async fn exec(&self, command: &str) -> Result<ExecOutput> {
        let (mut read, write) = self.session().await?;
        write.exec(true, command).await.map_err(closed)?;
        granted(&mut read).await?;
        write.eof().await.map_err(closed)?;
        collect(read).await
    }

    pub async fn files(&self) -> Result<Files> {
        let channel = self.ssh.channel_open_session().await.map_err(opening)?;
        channel
            .request_subsystem(false, "sftp")
            .await
            .map_err(closed)?;
        Files::open(channel.into_stream(), self.origin.clone()).await
    }

    /// Listens on 127.0.0.1 and leads every connection to `host:port` as seen from the server.
    /// `prefer` is the local port to use if it is free, 0 for any.
    pub async fn forward(&self, prefer: u16, host: &str, port: u16) -> Result<Forward> {
        let listener = match TcpListener::bind((Ipv4Addr::LOCALHOST, prefer)).await {
            Err(_) => TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).await,
            listener => listener,
        };
        let listener = listener.map_err(|e| detailed(CANNOT_LISTEN, e))?;
        let local = listener.local_addr()?.port();
        let (ssh, host) = (self.ssh.clone(), host.to_owned());
        let accept = async move {
            let mut links = JoinSet::new();
            loop {
                while links.try_join_next().is_some() {}
                let Ok((tcp, from)) = listener.accept().await else {
                    sleep(Duration::from_millis(100)).await; // out of file descriptors
                    continue;
                };
                let (ssh, host) = (ssh.clone(), host.clone());
                links.spawn(async move {
                    let (ip, from) = (from.ip().to_string(), from.port().into());
                    let channel = ssh.channel_open_direct_tcpip(host, port.into(), ip, from);
                    if let Ok(channel) = channel.await {
                        let _ = relay(tcp, channel.into_stream()).await;
                    }
                });
            }
        };
        let task = tokio::spawn(self.closed.clone().run_until_cancelled_owned(accept));
        Ok(Forward {
            port: local,
            task: task.abort_handle(),
        })
    }

    /// Makes an ordinary server listen on its own loopback, on `port` or on one it picks for 0,
    /// and leads every connection to `local` on this device. Returns the port on the server.
    pub async fn forward_back(&self, port: u16, local: u16) -> Result<u16> {
        let given = self.ssh.tcpip_forward("localhost", port.into()).await;
        let given = match given.map_err(opening)? {
            0 => port.into(),
            given => given,
        };
        self.forwards.lock().unwrap().insert(given, local);
        Ok(u16::try_from(given)?)
    }

    pub async fn stop_forward_back(&self, port: u16) -> Result<()> {
        self.forwards.lock().unwrap().remove(&port.into());
        let stop = self.ssh.cancel_tcpip_forward("localhost", port.into());
        stop.await.map_err(opening)
    }

    /// Ends the connection and everything opened from it.
    pub async fn close(&self) {
        let _ = self
            .ssh
            .disconnect(Disconnect::ByApplication, "", "en")
            .await;
        let _ = timeout(Duration::from_secs(2), self.closed.cancelled()).await;
    }

    /// Resolves when the connection has ended, for whatever reason.
    pub async fn closed(&self) {
        self.closed.cancelled().await;
    }

    async fn session(&self) -> Result<(ChannelReadHalf, Write)> {
        let channel = self.ssh.channel_open_session().await.map_err(opening)?;
        let (read, write) = channel.split();
        let runtime = tokio::runtime::Handle::current();
        Ok((read, Write(Some(write.into()), runtime)))
    }
}

/// A local port that leads through the connection. Dropping it closes the port.
pub struct Forward {
    pub port: u16,
    task: AbortHandle,
}

impl Drop for Forward {
    fn drop(&mut self) {
        self.task.abort();
    }
}

/// Closes its channel when dropped, on whatever thread that happens.
struct Write(Option<Box<ChannelWriteHalf<Msg>>>, tokio::runtime::Handle);

impl std::ops::Deref for Write {
    type Target = ChannelWriteHalf<Msg>;
    fn deref(&self) -> &Self::Target {
        self.0.as_ref().expect("only drop takes it")
    }
}

impl Drop for Write {
    fn drop(&mut self) {
        if let Some(write) = self.0.take() {
            self.1.spawn(async move { write.close().await });
        }
    }
}

/// The keyboard side of a terminal. Dropping it closes the terminal.
pub struct ShellInput {
    write: Write,
    closed: CancellationToken,
}

impl ShellInput {
    pub async fn write(&self, data: Vec<u8>) -> Result<()> {
        // A send that waits for the window would never learn that the connection is gone.
        let sent = self.closed.run_until_cancelled(self.write.data_bytes(data));
        sent.await.ok_or_else(|| anyhow!(CLOSED))?.map_err(closed)
    }

    pub async fn resize(&self, cols: u16, rows: u16) -> Result<()> {
        let sent = self.write.window_change(cols.into(), rows.into(), 0, 0);
        sent.await.map_err(closed)
    }
}

/// What a lasting terminal was found to be.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Resumed {
    New,
    /// The output goes on at this byte. If that is not the one asked for, those between are lost.
    Same {
        start: u64,
    },
    /// It has ended in the meantime.
    Gone,
}

/// How much output may be unconfirmed. Less than what makes the other side wait.
const ACK_EVERY: u64 = 256 << 10;

/// The screen side of a terminal.
pub struct ShellOutput {
    read: ChannelReadHalf,
    code: Option<u32>,
    ended: bool,
    at: u64,
    acked: u64,
    /// Only for a lasting terminal.
    acks: Option<Pin<Box<dyn AsyncWrite + Send>>>,
    closed: CancellationToken,
}

impl ShellOutput {
    /// The next bytes to show, or `None` once the terminal has ended. Keep calling it: not taking
    /// the output is what slows the program down, and after a while everything else on the same
    /// connection too. Dropping the future loses nothing.
    pub async fn read(&mut self) -> Option<Vec<u8>> {
        if let Some(acks) = &mut self.acks
            && self.at - self.acked >= ACK_EVERY
        {
            let at = self.at.to_be_bytes();
            let sent = self.closed.run_until_cancelled(acks.write_all(&at));
            let _ = sent.await;
            self.acked = self.at;
        }
        while !(self.ended && self.code.is_some()) {
            match self.read.wait().await? {
                ChannelMsg::Data { data } | ChannelMsg::ExtendedData { data, .. } => {
                    self.at += data.len() as u64;
                    return Some(data.into());
                }
                ChannelMsg::ExitStatus { exit_status } => self.code = Some(exit_status),
                ChannelMsg::Eof => self.ended = true,
                _ => {}
            }
        }
        None
    }

    /// How many bytes of a lasting terminal's output have been read since its start.
    pub fn position(&self) -> u64 {
        self.at
    }

    /// How the shell ended, once `read` has returned `None`. `None` if the connection was lost.
    pub fn exit_code(&self) -> Option<u32> {
        self.code
    }
}

async fn granted(read: &mut ChannelReadHalf) -> Result<()> {
    loop {
        match read.wait().await {
            Some(ChannelMsg::Success) => return Ok(()),
            Some(ChannelMsg::Failure) => return Err(anyhow!(REFUSED)),
            None => return Err(anyhow!(CLOSED)),
            _ => {}
        }
    }
}

async fn collect(mut read: ChannelReadHalf) -> Result<ExecOutput> {
    let mut output = ExecOutput {
        stdout: vec![],
        stderr: vec![],
        code: None,
    };
    let mut ended = false;
    while let Some(message) = read.wait().await {
        match message {
            ChannelMsg::Data { data } => output.stdout.extend_from_slice(&data),
            ChannelMsg::ExtendedData { data, .. } => output.stderr.extend_from_slice(&data),
            ChannelMsg::ExitStatus { exit_status } => output.code = Some(exit_status),
            ChannelMsg::Close => ended = true,
            _ => {}
        }
        // shortcut: the output is held in memory, stream it when a command needs more.
        let size = output.stdout.len() + output.stderr.len();
        ensure!(size <= MAX_OUTPUT, TOO_MUCH_OUTPUT);
    }
    ensure!(ended, CLOSED);
    Ok(output)
}

fn config() -> client::Config {
    client::Config {
        keepalive_interval: Some(Duration::from_secs(15)),
        preferred: crate::preferred(),
        ..Default::default()
    }
}

async fn dial(host: &str, port: u16) -> Result<TcpStream> {
    let addresses = lookup_host((host, port)).await;
    let mut error = anyhow!(NO_ADDRESS);
    for address in addresses.map_err(|e| detailed(NO_ADDRESS, e))? {
        match timeout(Duration::from_secs(5), TcpStream::connect(address)).await {
            Ok(Ok(tcp)) => {
                let _ = tcp.set_nodelay(true);
                return Ok(tcp);
            }
            Ok(Err(e)) if e.kind() == ErrorKind::ConnectionRefused => {
                error = detailed(NOT_LISTENING, address);
            }
            Ok(Err(e)) => error = detailed(CANNOT_CONNECT, format!("{address}: {e}")),
            Err(_) => error = detailed(NO_ANSWER, address),
        }
    }
    Err(error)
}

async fn login(ssh: &mut Handle<Events>, user: &str, auth: Vec<Auth>) -> Result<()> {
    let mut result = ssh.authenticate_none(user).await;
    let mut auth = auth.into_iter();
    loop {
        let answer = result.map_err(|e| match e {
            russh::Error::NoAuthMethod => anyhow!(LOGIN_REFUSED),
            e => closed(e),
        });
        let left = match answer? {
            AuthResult::Success => return Ok(()),
            AuthResult::Failure {
                remaining_methods, ..
            } => remaining_methods,
        };
        ensure!(!ssh.is_closed(), CLOSED);
        let next = auth.find(|auth| {
            left.contains(&match auth {
                Auth::Password(_) => MethodKind::Password,
                Auth::Key { .. } | Auth::Device(_) => MethodKind::PublicKey,
                Auth::Interactive(_) => MethodKind::KeyboardInteractive,
            })
        });
        result = match next {
            Some(Auth::Password(password)) => {
                ssh.authenticate_password(user, password.as_str()).await
            }
            Some(Auth::Key { pem, passphrase }) => {
                let key = keys::parse(&pem, passphrase.as_ref().map(|p| p.as_str()))?;
                with_key(ssh, user, key.into()).await
            }
            Some(Auth::Device(key)) => with_key(ssh, user, key.0).await,
            Some(Auth::Interactive(ask)) => interactive(ssh, user, ask).await,
            None => {
                let methods: Vec<&str> = left.iter().map(Into::into).collect();
                return Err(detailed(LOGIN_REFUSED, methods.join(", ")));
            }
        };
    }
}

async fn with_key(
    ssh: &mut Handle<Events>,
    user: &str,
    key: Arc<russh::keys::PrivateKey>,
) -> Result<AuthResult, russh::Error> {
    let hash = match key.algorithm() {
        Algorithm::Rsa { .. } => ssh.best_supported_rsa_hash().await?.flatten(),
        _ => None,
    };
    let hash = hash.or(Some(HashAlg::Sha512)); // never SHA-1
    let key = PrivateKeyWithHashAlg::new(key, hash);
    ssh.authenticate_publickey(user, key).await
}

async fn interactive(
    ssh: &mut Handle<Events>,
    user: &str,
    mut ask: Box<dyn FnMut(Prompt) -> Answers + Send>,
) -> Result<AuthResult, russh::Error> {
    let start = ssh.authenticate_keyboard_interactive_start(user, None);
    let mut step = start.await?;
    loop {
        let (title, instructions, prompts) = match step {
            Interactive::Success => return Ok(AuthResult::Success),
            Interactive::Failure {
                remaining_methods,
                partial_success,
            } => {
                return Ok(AuthResult::Failure {
                    remaining_methods,
                    partial_success,
                });
            }
            Interactive::InfoRequest {
                name,
                instructions,
                prompts,
            } => (name, instructions, prompts),
        };
        let questions: Vec<_> = prompts.into_iter().map(|p| (p.prompt, p.echo)).collect();
        // A round without questions only shows text, or nothing at all.
        let answers = if questions.is_empty() && instructions.is_empty() {
            Some(vec![])
        } else {
            ask(Prompt {
                title,
                instructions,
                questions,
            })
            .await
        };
        let answers = answers.ok_or(russh::Error::NoAuthMethod)?;
        let answers = answers.iter().map(|a| a.to_string()).collect();
        step = ssh
            .authenticate_keyboard_interactive_respond(answers)
            .await?;
    }
}

fn closed(error: impl Display) -> Error {
    detailed(CLOSED, error)
}

fn opening(error: russh::Error) -> Error {
    match error {
        russh::Error::ChannelOpenFailure(_) | russh::Error::RequestDenied => anyhow!(REFUSED),
        e => closed(e),
    }
}
