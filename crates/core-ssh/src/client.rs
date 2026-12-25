use crate::dial::{Address, Pipe, Stream, Via, reach};
use crate::files::Files;
use crate::forward::{Forward, listen};
use crate::keys::{self, host_name, known_host, trust_host};
use crate::messages::*;
use crate::relay::relay;
use crate::{ACK, SHELL, SHELLS, Zeroizing};
use anyhow::{Error, Result, anyhow, bail, ensure};
use russh::client::{
    self, AuthResult, ChannelOpenHandle, Handle, KeyboardInteractiveAuthResponse as Interactive,
    Msg,
};
use russh::keys::{Algorithm, HashAlg, PrivateKeyWithHashAlg, PublicKey, PublicKeyOrCertificate};
use russh::{
    Channel, ChannelMsg, ChannelOpenFailure, ChannelReadHalf, ChannelWriteHalf, Disconnect,
    MethodKind,
};
use std::borrow::Cow;
use std::collections::{HashMap, VecDeque};
use std::fmt::Display;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt};
use tokio::sync::watch;
use tokio::time::timeout;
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
    /// Asks the user whatever the server asks, again if an answer was wrong. `None` gives up.
    Interactive(Box<dyn FnMut(Prompt) -> Answers + Send>),
}

pub type Answers = Pin<Box<dyn Future<Output = Option<Vec<Zeroizing<String>>>> + Send>>;

#[derive(Default)]
pub struct Prompt {
    pub title: String,
    pub instructions: String,
    /// Each question, and whether the answer may be shown while it is typed.
    pub questions: Vec<(String, bool)>,
    /// The server has just refused the answers of before.
    pub wrong: bool,
}

pub struct ExecOutput {
    pub stdout: Vec<u8>,
    pub stderr: Vec<u8>,
    /// `None` if a signal ended the command.
    pub code: Option<u32>,
}

/// How a server proves who it is.
pub(crate) struct Trust {
    pub data_dir: PathBuf,
    /// What the key is remembered under.
    pub name: String,
    /// The fingerprint the user has just confirmed.
    pub accept: Option<String>,
    /// Whether the user has confirmed it in place of the known one.
    pub replace: bool,
}

struct Events {
    /// `None` if the caller has proved who is at the other end of the stream.
    trust: Option<(Trust, Option<PublicKey>)>,
    forwards: Forwards,
    closed: CancellationToken,
    _close: DropGuard,
}

/// Ports the server listens on for us, and where they lead from here.
type Forwards = Arc<Mutex<HashMap<u32, Address>>>;

impl client::Handler for Events {
    type Error = Error;

    async fn check_server_key(&mut self, key: &PublicKeyOrCertificate) -> Result<bool> {
        let Some((trust, known)) = &self.trust else {
            return Ok(true);
        };
        let PublicKeyOrCertificate::PublicKey { key, .. } = key else {
            return Ok(false);
        };
        let fingerprint = key.fingerprint(HashAlg::Sha256).to_string();
        let confirmed = trust.accept.as_ref() == Some(&fingerprint);
        match known {
            Some(known) if known.key_data() == key.key_data() => {}
            Some(_) if !(confirmed && trust.replace) => {
                return Err(detailed(HOST_CHANGED, fingerprint));
            }
            None if !confirmed => return Err(detailed(UNKNOWN_HOST, fingerprint)),
            _ => trust_host(&trust.data_dir, &trust.name, key)?,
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
        let target = self.forwards.lock().unwrap().get(&port).cloned();
        if let Some(target) = target {
            let closed = self.closed.clone();
            tokio::spawn(closed.run_until_cancelled_owned(async move {
                if let Ok(tcp) = reach(Via::Direct, &target).await {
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
    /// The server this one was reached through.
    _through: Option<Arc<Client>>,
}

/// A server that has proved who it is, and does not know yet who we are.
pub(crate) struct Opening(Client);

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
        let address = Address {
            host: host.into(),
            port,
        };
        let trust = Trust {
            data_dir: data_dir.into(),
            name: host_name(host, port),
            accept: accept.map(Into::into),
            replace: false,
        };
        let pipe = reach(Via::Direct, &address).await?;
        Opening::new(pipe, trust, None)
            .await?
            .login(user, auth)
            .await
    }

    /// Talks to a `Server` on a linked device, over a stream on which the caller has already
    /// proved who the peer is: nothing here checks it again. `peer` names the device.
    pub async fn over<S>(stream: S, peer: &str) -> Result<Self>
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        let opening = Opening::open(config(), Box::new(stream), None, peer.into(), None).await?;
        opening.login("", vec![]).await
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
        self.shell_with(cols, rows, term, &[], command).await
    }

    /// Few servers accept variables. The others ignore them.
    pub(crate) async fn shell_with(
        &self,
        cols: u16,
        rows: u16,
        term: &str,
        variables: &[(String, String)],
        command: Option<&str>,
    ) -> Result<(ShellInput, ShellOutput)> {
        let (mut read, write) = self.session().await?;
        let pty = write.request_pty(true, term, cols.into(), rows.into(), 0, 0, &[]);
        pty.await.map_err(closed)?;
        granted(&mut read).await?;
        for (name, value) in variables {
            write.set_env(false, name, value).await.map_err(closed)?;
        }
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
    pub async fn forward(self: &Arc<Self>, prefer: u16, host: &str, port: u16) -> Result<Forward> {
        let (_, client) = watch::channel(Some(self.clone()));
        listen(
            prefer,
            Some(Address {
                host: host.into(),
                port,
            }),
            client,
        )
        .await
    }

    /// Connects to an address as seen from the server.
    pub(crate) async fn reach(&self, host: &str, port: u16) -> Result<impl Stream + use<>> {
        let open = self
            .ssh
            .channel_open_direct_tcpip(host, port.into(), "127.0.0.1", 0);
        let open = self.closed.run_until_cancelled(open).await;
        let channel = open.ok_or_else(|| anyhow!(CLOSED))?.map_err(|e| match e {
            russh::Error::ChannelOpenFailure(ChannelOpenFailure::ConnectFailed) => {
                detailed(CANNOT_CONNECT, format!("{host}:{port}"))
            }
            e => opening(e),
        })?;
        Ok(channel.into_stream())
    }

    /// Makes an ordinary server listen on its own loopback, on `port` or on one it picks for 0,
    /// and leads every connection to `to` as seen from here. Returns the port on the server.
    pub async fn forward_back(&self, port: u16, to: Address) -> Result<u16> {
        let given = self.ssh.tcpip_forward("localhost", port.into()).await;
        let given = match given.map_err(opening)? {
            0 => port.into(),
            given => given,
        };
        self.forwards.lock().unwrap().insert(given, to);
        Ok(u16::try_from(given)?)
    }

    pub(crate) fn is_closed(&self) -> bool {
        self.closed.is_cancelled()
    }

    /// Resolves when the server has answered.
    pub(crate) async fn ping(&self) {
        let _ = self.ssh.send_ping().await;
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
        let write = Write {
            half: Some(write.into()),
            ssh: self.ssh.clone(),
            runtime: tokio::runtime::Handle::current(),
        };
        Ok((read, write))
    }
}

impl Opening {
    pub async fn new(pipe: Pipe, trust: Trust, through: Option<Arc<Client>>) -> Result<Self> {
        let known = known_host(&trust.data_dir, &trust.name)?;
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
        let name = trust.name.clone();
        Self::open(config, pipe, Some((trust, known)), name, through).await
    }

    async fn open(
        config: client::Config,
        pipe: Pipe,
        trust: Option<(Trust, Option<PublicKey>)>,
        origin: String,
        through: Option<Arc<Client>>,
    ) -> Result<Self> {
        let closed = CancellationToken::new();
        let forwards = Forwards::default();
        let events = Events {
            trust,
            forwards: forwards.clone(),
            closed: closed.clone(),
            _close: closed.clone().drop_guard(),
        };
        let connecting = client::connect_stream(config.into(), pipe, events);
        let ssh = match timeout(Duration::from_secs(20), connecting).await {
            Ok(Ok(ssh)) => ssh.into(),
            Ok(Err(e)) if e.is::<russh::Error>() => return Err(detailed(CANNOT_CONNECT, e)),
            Ok(Err(e)) => return Err(e),
            Err(_) => return Err(anyhow!(NO_ANSWER)),
        };
        Ok(Self(Client {
            ssh,
            closed,
            forwards,
            origin,
            _through: through,
        }))
    }

    pub async fn login(mut self, user: &str, auth: Vec<Auth>) -> Result<Client> {
        let closed = self.0.closed.clone();
        let ssh = Arc::get_mut(&mut self.0.ssh).expect("nobody else has it yet");
        // A server that hangs up while the user types ends the question.
        let login = closed.run_until_cancelled(login(ssh, user, auth)).await;
        login.unwrap_or_else(|| Err(anyhow!(CLOSED)))?;
        Ok(self.0)
    }
}

/// Closes its channel when dropped, on whatever thread that happens.
struct Write {
    half: Option<Box<ChannelWriteHalf<Msg>>>,
    ssh: Arc<Handle<Events>>,
    runtime: tokio::runtime::Handle,
}

impl std::ops::Deref for Write {
    type Target = ChannelWriteHalf<Msg>;
    fn deref(&self) -> &Self::Target {
        self.half.as_ref().expect("only drop takes it")
    }
}

impl Drop for Write {
    fn drop(&mut self) {
        if let Some(write) = self.half.take() {
            let ssh = self.ssh.clone();
            self.runtime.spawn(async move {
                let _ = write.close().await;
                // The connection stays until the server knows, or a lasting shell would live on.
                let _ = timeout(Duration::from_secs(5), ssh.send_ping()).await;
            });
        }
    }
}

/// The keyboard side of a terminal. Dropping it closes the terminal.
pub struct ShellInput {
    write: Write,
    closed: CancellationToken,
}

impl ShellInput {
    /// Lets go without closing the terminal, for a connection that is given up.
    pub(crate) fn detach(mut self) {
        self.write.half.take();
    }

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

/// How often the user can answer before the login fails.
const TRIES: usize = 3;

async fn login(ssh: &mut Handle<Events>, user: &str, auth: Vec<Auth>) -> Result<()> {
    let mut result = ssh.authenticate_none(user).await;
    let mut auth: VecDeque<_> = auth.into();
    let mut asked = 0;
    let mut wrong = false;
    loop {
        let left = match result {
            // The user gave up.
            Err(russh::Error::NoAuthMethod) => bail!(LOGIN_REFUSED),
            // Many servers hang up after wrong answers.
            Err(e) if wrong => return Err(detailed(LOGIN_REFUSED, e)),
            Err(e) => return Err(closed(e)),
            Ok(result) => result,
        };
        let left = match left {
            AuthResult::Success => return Ok(()),
            AuthResult::Failure {
                remaining_methods,
                partial_success,
            } => {
                // Right, but the server wants more than that.
                wrong = asked > 0 && !partial_success;
                remaining_methods
            }
        };
        ensure!(!ssh.is_closed(), if wrong { LOGIN_REFUSED } else { CLOSED });
        let fits = |auth: &Auth| match auth {
            Auth::Password(_) => left.contains(&MethodKind::Password),
            Auth::Key { .. } => left.contains(&MethodKind::PublicKey),
            Auth::Interactive(_) => {
                let kinds = [MethodKind::KeyboardInteractive, MethodKind::Password];
                asked < TRIES && kinds.iter().any(|kind| left.contains(kind))
            }
        };
        while auth.front().is_some_and(|auth| !fits(auth)) {
            auth.pop_front();
        }
        result = match auth.pop_front() {
            Some(Auth::Password(password)) => {
                ssh.authenticate_password(user, password.as_str()).await
            }
            Some(Auth::Key { pem, passphrase }) => {
                let key = keys::parse(&pem, passphrase.as_ref().map(|p| p.as_str()))?;
                with_key(ssh, user, key.into()).await
            }
            Some(Auth::Interactive(mut ask)) => {
                asked += 1;
                let result = if left.contains(&MethodKind::KeyboardInteractive) {
                    interactive(ssh, user, &mut ask, wrong).await
                } else {
                    let questions = vec![("Password: ".into(), false)];
                    let prompt = Prompt {
                        questions,
                        wrong,
                        ..Default::default()
                    };
                    let answer = ask(prompt)
                        .await
                        .and_then(|answers| answers.into_iter().next());
                    let answer = answer.ok_or_else(|| anyhow!(LOGIN_REFUSED))?;
                    ssh.authenticate_password(user, answer.as_str()).await
                };
                auth.push_front(Auth::Interactive(ask));
                result
            }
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
    ask: &mut (dyn FnMut(Prompt) -> Answers + Send),
    mut wrong: bool,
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
            let prompt = Prompt {
                title,
                instructions,
                wrong,
                questions,
            };
            wrong &= prompt.questions.is_empty();
            ask(prompt).await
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
