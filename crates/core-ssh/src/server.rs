use crate::lasting::Lasting;
use crate::process::{self, Control, Stream, Terminal};
use crate::relay::{STALL, relay};
use crate::sftp::Sftp;
use crate::{SHELL, SHELLS, keys};
use anyhow::Result;
use russh::server::{self, Auth, ChannelOpenHandle, Config, Handle, Msg, Session, start_stream};
use russh::{Channel, ChannelId, ChannelMsg, ChannelOpenFailure, MethodKind};
use std::collections::HashMap;
use std::net::{Ipv4Addr, Ipv6Addr, SocketAddr};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncWrite, copy_bidirectional, duplex};
use tokio::net::TcpStream;
use tokio::task::{JoinSet, spawn_blocking};
use tokio::time::timeout;

const MAX_KEPT: usize = 32;

/// What one paired device may do here. Nothing, unless its owner says so.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Permissions {
    pub terminal: bool,
    pub files: bool,
    /// Connections to ports of this device's loopback.
    pub forward: bool,
}

/// Serves linked devices, and holds the lasting terminals they come back to. Dropping it ends all
/// of them.
pub struct Server {
    kept: Arc<Mutex<Kept>>,
    keep: Duration,
}

/// By the name of the peer and the key the peer has chosen.
pub type Kept = HashMap<(String, String), Arc<Lasting>>;

impl Server {
    /// `keep` is how long a lasting terminal waits for its client to come back.
    pub fn new(keep: Duration) -> Self {
        Self {
            kept: Default::default(),
            keep,
        }
    }

    /// Serves one stream until it ends. The caller must have proved that `peer` is at the other
    /// end: there is no login here. Dropping the future ends everything started on the stream,
    /// except lasting terminals, which wait for the same peer.
    pub async fn serve<S>(&self, stream: S, peer: &str, permissions: Permissions) -> Result<()>
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        let config = Config {
            methods: [MethodKind::None].as_slice().into(),
            keys: vec![keys::generate()],
            inactivity_timeout: None,
            keepalive_interval: Some(Duration::from_secs(15)),
            preferred: crate::preferred(),
            ..Default::default()
        };
        let link = Link {
            permissions,
            peer: peer.into(),
            kept: self.kept.clone(),
            keep: self.keep,
            tasks: JoinSet::new(),
        };
        let (_, session) = start_stream(config.into(), stream, link).await?;
        Ok(session.await?)
    }

    /// Ends the lasting terminals of a peer that may no longer use them. The caller also ends the
    /// stream of that peer.
    pub fn revoke(&self, peer: &str) {
        self.kept
            .lock()
            .unwrap()
            .retain(|(owner, _), _| owner != peer);
    }
}

struct Link {
    permissions: Permissions,
    peer: String,
    kept: Arc<Mutex<Kept>>,
    keep: Duration,
    tasks: JoinSet<()>,
}

impl Link {
    fn allows(&self, subsystem: &str) -> bool {
        match subsystem {
            "sftp" => self.permissions.files,
            SHELLS => self.permissions.terminal,
            name => self.permissions.terminal && name.starts_with(SHELL),
        }
    }

    fn spawn(&mut self, task: impl Future<Output = ()> + Send + 'static) {
        while self.tasks.try_join_next().is_some() {}
        self.tasks.spawn(task);
    }
}

fn answer(session: &mut Session, id: ChannelId, allowed: bool) -> Result<(), russh::Error> {
    match allowed {
        true => session.channel_success(id),
        false => session.channel_failure(id),
    }
}

impl server::Handler for Link {
    type Error = russh::Error;

    async fn auth_none(&mut self, _user: &str) -> Result<Auth, russh::Error> {
        Ok(Auth::Accept)
    }

    async fn channel_open_session(
        &mut self,
        channel: Channel<Msg>,
        reply: ChannelOpenHandle,
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        reply.accept().await;
        let starter = Starter {
            permissions: self.permissions,
            peer: self.peer.clone(),
            kept: self.kept.clone(),
            keep: self.keep,
            handle: session.handle(),
        };
        self.spawn(starter.run(channel));
        Ok(())
    }

    async fn channel_open_direct_tcpip(
        &mut self,
        channel: Channel<Msg>,
        host: &str,
        port: u32,
        _from: &str,
        _from_port: u32,
        reply: ChannelOpenHandle,
        _session: &mut Session,
    ) -> Result<(), russh::Error> {
        let loopback = matches!(host, "localhost" | "127.0.0.1" | "::1");
        let port = u16::try_from(port)
            .ok()
            .filter(|_| loopback && self.permissions.forward);
        // Dropping `reply` refuses.
        let Some(port) = port else { return Ok(()) };
        self.spawn(async move {
            let addresses: [SocketAddr; 2] = [
                (Ipv4Addr::LOCALHOST, port).into(),
                (Ipv6Addr::LOCALHOST, port).into(),
            ];
            match TcpStream::connect(&addresses[..]).await {
                Ok(tcp) => {
                    reply.accept().await;
                    let _ = relay(tcp, channel.into_stream()).await;
                }
                Err(_) => reply.reject(ChannelOpenFailure::ConnectFailed).await,
            }
        });
        Ok(())
    }

    // The answers have to be given here: russh knows only for the latest request if one is wanted.
    // `Starter` checks the same permissions again before it acts.

    async fn pty_request(
        &mut self,
        id: ChannelId,
        _: &str,
        _: u32,
        _: u32,
        _: u32,
        _: u32,
        _: &[(russh::Pty, u32)],
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        answer(session, id, self.permissions.terminal)
    }

    async fn env_request(
        &mut self,
        id: ChannelId,
        _: &str,
        _: &str,
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        answer(session, id, false)
    }

    async fn shell_request(
        &mut self,
        id: ChannelId,
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        answer(session, id, self.permissions.terminal)
    }

    async fn exec_request(
        &mut self,
        id: ChannelId,
        _: &[u8],
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        answer(session, id, self.permissions.terminal)
    }

    async fn subsystem_request(
        &mut self,
        id: ChannelId,
        name: &str,
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        answer(session, id, self.allows(name))
    }
}

/// Turns the requests on a new session channel into what they ask for.
struct Starter {
    permissions: Permissions,
    peer: String,
    kept: Arc<Mutex<Kept>>,
    keep: Duration,
    handle: Handle,
}

/// What follows [`SHELL`] in the name of the subsystem: the key, where the client's copy of the
/// output ends if it comes back for the rest, and the command.
struct Request<'a> {
    key: &'a str,
    from: Option<u64>,
    command: Option<String>,
}

impl<'a> Request<'a> {
    fn parse(name: &'a str) -> Option<Self> {
        let mut lines = name.strip_prefix(SHELL)?.splitn(3, '\n');
        let (key, from, command) = (lines.next()?, lines.next()?, lines.next()?);
        let from = if from.is_empty() {
            None
        } else {
            Some(from.parse().ok()?)
        };
        Some(Self {
            key,
            from,
            command: Some(command.into()).filter(|c: &String| !c.is_empty()),
        })
    }
}

impl Starter {
    async fn run(self, channel: Channel<Msg>) {
        let id = channel.id();
        self.start(channel).await;
        let _ = self.handle.eof(id).await;
        let _ = self.handle.close(id).await;
    }

    async fn start(&self, mut channel: Channel<Msg>) -> Option<()> {
        let allowed = self.permissions;
        let mut terminal = None;
        loop {
            match channel.wait().await? {
                ChannelMsg::RequestPty {
                    term,
                    col_width,
                    row_height,
                    ..
                } => {
                    let (cols, rows) = (narrow(col_width), narrow(row_height));
                    terminal = Some(Terminal { term, cols, rows });
                }
                ChannelMsg::RequestShell { .. } if allowed.terminal => {
                    return program(channel, None, terminal).await;
                }
                ChannelMsg::Exec { command, .. } if allowed.terminal => {
                    let command = String::from_utf8(command).ok()?;
                    return program(channel, Some(command), terminal).await;
                }
                ChannelMsg::RequestSubsystem { name, .. } => match &*name {
                    "sftp" if allowed.files => {
                        // Dropping this end is what ends the task of russh-sftp.
                        let (mut here, there) = duplex(256 << 10);
                        russh_sftp::server::run(there, Sftp::default()).await;
                        let mut peer = channel.into_stream();
                        return copy_bidirectional(&mut here, &mut peer)
                            .await
                            .ok()
                            .map(drop);
                    }
                    SHELLS if allowed.terminal => {
                        let shells = spawn_blocking(process::shells).await.ok()?;
                        let lines = shells.iter().map(|shell| shell.join(" ") + "\n");
                        return channel.data_bytes(lines.collect::<String>()).await.ok();
                    }
                    name if allowed.terminal => {
                        return self
                            .lasting(channel, Request::parse(name)?, terminal?)
                            .await;
                    }
                    _ => return None,
                },
                ChannelMsg::RequestShell { .. } | ChannelMsg::Exec { .. } => return None,
                _ => {}
            }
        }
    }

    async fn lasting(
        &self,
        channel: Channel<Msg>,
        request: Request<'_>,
        terminal: Terminal,
    ) -> Option<()> {
        let key = (self.peer.clone(), request.key.to_owned());
        let known = self.kept.lock().unwrap().get(&key).cloned();
        let (lasting, header) = match (known, request.from) {
            (Some(lasting), _) => {
                lasting.control.resize(terminal.cols, terminal.rows);
                (lasting, "old")
            }
            (None, Some(_)) => return channel.extended_data_bytes(1, "gone 0\n").await.ok(),
            (None, None) => {
                let command = request.command;
                let start =
                    spawn_blocking(move || process::start(command.as_deref(), Some(&terminal)));
                let (control, output) = match start.await.ok()? {
                    Ok(program) => program,
                    Err(e) => return failed(&channel, e).await,
                };
                let lasting = Lasting::new(control);
                {
                    let mut kept = self.kept.lock().unwrap();
                    if kept.len() >= MAX_KEPT {
                        let left = kept.iter().filter_map(|(key, l)| Some((l.left()?, key)));
                        if let Some(oldest) = left.min().map(|(_, key)| key.clone()) {
                            kept.remove(&oldest);
                        }
                    }
                    kept.insert(key.clone(), lasting.clone());
                }
                let kept = Arc::downgrade(&self.kept);
                tokio::spawn(lasting.record(output, kept, key.clone(), self.keep));
                (lasting, "new")
            }
        };
        let (read, write) = channel.split();
        // Only its user ends it. A lost connection, or a client that took over, does not.
        if lasting
            .show(header, request.from.unwrap_or(0), read, write)
            .await
        {
            self.kept.lock().unwrap().remove(&key);
        }
        Some(())
    }
}

async fn failed(channel: &Channel<Msg>, error: anyhow::Error) -> Option<()> {
    channel
        .extended_data_bytes(1, format!("{error:#}\r\n"))
        .await
        .ok()?;
    channel.exit_status(127).await.ok()
}

/// Runs a program that ends with its channel.
async fn program(
    channel: Channel<Msg>,
    command: Option<String>,
    terminal: Option<Terminal>,
) -> Option<()> {
    let pipes = terminal.is_none();
    let start = spawn_blocking(move || {
        // Without a terminal, a shell just reads commands from its input.
        let command = command.or_else(|| pipes.then(|| process::shells()[0].join(" ")));
        process::start(command.as_deref(), terminal.as_ref())
    });
    let (mut control, mut output) = match start.await.ok()? {
        Ok(program) => program,
        Err(e) => return failed(&channel, e).await,
    };
    let (mut read, write) = channel.split();
    let input = async {
        loop {
            match read.wait().await {
                Some(ChannelMsg::Data { data }) => {
                    // A terminal loses what its program does not read, as terminals do. Losing a
                    // part of a pipe would not be noticed, so there it ends the program.
                    if !feed(&control, data.into()).await && pipes {
                        return;
                    }
                }
                Some(ChannelMsg::Eof) if pipes => control.end_input(),
                Some(ChannelMsg::WindowChange {
                    col_width,
                    row_height,
                    ..
                }) => {
                    control.resize(narrow(col_width), narrow(row_height));
                }
                Some(ChannelMsg::Close) | None => return,
                _ => {}
            }
        }
    };
    let show = async {
        while let Some((stream, data)) = output.next().await {
            let _ = match stream {
                Stream::Out => write.data_bytes(data).await,
                Stream::Error => write.extended_data_bytes(1, data).await,
            };
        }
        let _ = write.exit_status(output.code().await).await;
    };
    tokio::select! { () = input => {}, () = show => {} }
    Some(())
}

/// Hands input to the program. `false` if the program took nothing for a while.
pub async fn feed(control: &Control, data: Vec<u8>) -> bool {
    match control.input() {
        Some(input) => timeout(STALL, input.send(data)).await.is_ok(),
        None => true,
    }
}

pub fn narrow(size: u32) -> u16 {
    size.try_into().unwrap_or(u16::MAX)
}
