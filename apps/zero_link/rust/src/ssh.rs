//! SSH for the app: sessions with servers and linked devices, and this device's own terminal and
//! files for those it lets in.
use crate::keystore;
use anyhow::{anyhow, Context, Result};
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use core_net::quinn::{RecvStream, SendStream};
use core_net::{Node, Peer};
use core_ssh::messages::{CLOSED, NO_ANSWER, REFUSED};
use core_ssh::{typed, Client, Event, Files, Keep, Pipe, Progress, Route, Rule, Sessions, Target};
use core_ssh::{Transfer, Vault};
use std::collections::HashMap;
use std::future::Future;
use std::io;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Arc, Mutex, OnceLock, Weak};
use std::task::{self, Poll};
use std::time::{Duration, Instant};
use tokio::io::{join, AsyncRead, ReadBuf};
use tokio::runtime::Handle;
use tokio::sync::{mpsc, Mutex as AsyncMutex};
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;

/// The first byte of a two-way link stream that carries SSH. With a terminal it goes before video,
/// so that typing stays quick, and without one after it, so that a copy does not stop the picture.
const TERMINAL: u8 = 1;
const BULK: u8 = 2;
pub const LAST: i32 = i32::MIN;

/// How long the terminal of a linked device waits for it to come back.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
const KEEP: Duration = Duration::from_secs(12 * 60 * 60);

pub enum Place {
    Host {
        id: String,
    },
    Device {
        fingerprint: String,
    },
    Typed {
        user: Option<String>,
        address: core_ssh::Address,
    },
}

/// What a session with a linked device is for.
#[derive(Clone, Copy)]
enum Needs {
    Terminal,
    Files,
    Forward,
}

impl Needs {
    fn allowed(self, node: &Node, peer: &str) -> bool {
        let peer = node.peers().into_iter().find(|p| p.fingerprint == peer);
        peer.is_some_and(|Peer { allowed, .. }| match self {
            Self::Terminal => allowed.terminal,
            Self::Files => allowed.files,
            Self::Forward => allowed.forward,
        })
    }
}

/// Ends when the peer takes the permission back. It lets a stream go on that has another one, and a
/// forward would look open although nothing gets through.
struct WhileAllowed<R> {
    recv: R,
    /// None once it is.
    taken_back: Option<Pin<Box<dyn Future<Output = ()> + Send>>>,
}

impl<R: AsyncRead + Unpin> AsyncRead for WhileAllowed<R> {
    fn poll_read(
        mut self: Pin<&mut Self>,
        cx: &mut task::Context,
        buffer: &mut ReadBuf,
    ) -> Poll<io::Result<()>> {
        let Some(taken_back) = &mut self.taken_back else {
            return Poll::Ready(Ok(()));
        };
        if taken_back.as_mut().poll(cx).is_ready() {
            self.taken_back = None;
            return Poll::Ready(Ok(()));
        }
        Pin::new(&mut self.recv).poll_read(cx, buffer)
    }
}

pub struct Ssh {
    node: Node,
    data_dir: PathBuf,
    runtime: Handle,
    sessions: Sessions,
    vault: OnceLock<Vault>,
    open: Mutex<HashMap<u64, Open>>,
}

struct Open {
    events: Arc<AsyncMutex<mpsc::Receiver<Event>>>,
    /// Of the current connection.
    files: Option<(Weak<Client>, Arc<Files>)>,
}

impl Ssh {
    /// Needs a tokio runtime.
    pub fn new(node: Node, data_dir: &Path) -> Self {
        Self {
            node,
            data_dir: data_dir.into(),
            runtime: Handle::current(),
            sessions: Sessions::new(data_dir),
            vault: OnceLock::new(),
            open: Mutex::default(),
        }
    }

    pub fn data_dir(&self) -> &Path {
        &self.data_dir
    }

    /// `key` comes from the keystore of Android, which only Java reaches.
    pub async fn open_vault(&self, key: Option<Vec<u8>>) -> Result<()> {
        let key = match key {
            Some(key) => key,
            None => keystore::key().await?,
        };
        let key = key[..].try_into().context("a key of another size")?;
        let vault = Vault::open(&self.data_dir, key)?;
        let _ = self.vault.set(vault);
        Ok(())
    }

    pub fn vault(&self) -> Result<&Vault> {
        self.vault.get().context("The saved servers are not open")
    }

    fn target(&self, place: Place, needs: Needs) -> Result<Target> {
        match (place, self.vault.get()) {
            (Place::Host { id }, _) => self.vault()?.target(&id),
            (Place::Typed { user, address }, Some(vault)) => vault.typed(user, address),
            (Place::Typed { user, address }, None) => typed(user, address, None),
            (Place::Device { fingerprint }, _) => Ok(Target {
                route: self.route(fingerprint, needs),
                keep: Keep::Any,
                startup: None,
                variables: vec![],
                forwards: vec![],
            }),
        }
    }

    fn route(&self, peer: String, needs: Needs) -> Route {
        let (node, to) = (self.node.clone(), peer.clone());
        let (kind, priority) = if matches!(needs, Needs::Terminal) {
            (TERMINAL, 0)
        } else {
            (BULK, LAST)
        };
        let open = move || -> Pin<Box<dyn Future<Output = _> + Send>> {
            let (node, to) = (node.clone(), to.clone());
            Box::pin(async move {
                let allowed = || needs.allowed(&node, &to);
                let link = || node.link(&to).ok_or_else(|| anyhow!(NO_ANSWER));
                link()?;
                // A new link says only a moment later what is allowed.
                let told = async {
                    while !allowed() {
                        sleep(Duration::from_millis(50)).await;
                    }
                };
                let told = timeout(Duration::from_secs(2), told).await;
                let link = link()?;
                // Only to say why. The other side checks for itself.
                anyhow::ensure!(told.is_ok(), REFUSED);
                let (send, recv) = link.open_bi(kind, priority).await?;
                let taken_back = async move {
                    while needs.allowed(&node, &to) {
                        sleep(Duration::from_millis(200)).await;
                    }
                };
                let recv = WhileAllowed {
                    recv,
                    taken_back: Some(Box::pin(taken_back)),
                };
                Ok(Box::new(join(recv, send)) as Pipe)
            })
        };
        Route::Linked {
            peer,
            open: Arc::new(open),
            shell: None,
        }
    }

    /// `size` is that of the terminal, or `None` without one.
    pub fn open(&self, place: Place, size: Option<(u16, u16)>, rule: Option<Rule>) -> Result<u64> {
        let needs = match (size, &rule) {
            (Some(_), _) => Needs::Terminal,
            (None, Some(_)) => Needs::Forward,
            (None, None) => Needs::Files,
        };
        let mut target = self.target(place, needs)?;
        target.forwards = Vec::from_iter(rule);
        let (id, events) = self.sessions.open(target, size);
        let events = Arc::new(AsyncMutex::new(events));
        lock(&self.open).insert(
            id,
            Open {
                events,
                files: None,
            },
        );
        Ok(id)
    }

    /// `None` once it is closed.
    pub async fn next_event(&self, session: u64) -> Option<Event> {
        let events = lock(&self.open).get(&session)?.events.clone();
        let event = events.lock().await.recv().await;
        event
    }

    pub fn close(&self, session: u64) {
        lock(&self.open).remove(&session);
        self.sessions.close(session);
    }

    /// Whoever waits for an event keeps this alive, so dropping it is not enough.
    pub fn close_all(&self) {
        let all = std::mem::take(&mut *lock(&self.open));
        all.keys().for_each(|id| self.sessions.close(*id));
    }

    pub fn sessions(&self) -> &Sessions {
        &self.sessions
    }

    pub async fn files(&self, session: u64) -> Result<Arc<Files>> {
        let client = self.sessions.client(session).context(CLOSED)?;
        let known = lock(&self.open)
            .get(&session)
            .and_then(|open| open.files.clone());
        if let Some((of, files)) = known {
            if of.as_ptr() == Arc::as_ptr(&client) {
                return Ok(files);
            }
        }
        let files = Arc::new(client.files().await?);
        if let Some(open) = lock(&self.open).get_mut(&session) {
            open.files = Some((Arc::downgrade(&client), files.clone()));
        }
        Ok(files)
    }
}

/// One copy, which remembers how far it has come.
pub struct Copy {
    ssh: Arc<Ssh>,
    session: u64,
    from: Vec<u8>,
    into: Vec<u8>,
    upload: bool,
    transfer: Transfer,
    /// Held while it runs.
    running: AsyncMutex<()>,
    stop: Mutex<CancellationToken>,
}

/// What a copy tells: how far it is, then what it left out.
pub enum Step {
    Progress(Progress),
    Done(Vec<String>),
    Failed(anyhow::Error),
}

impl Copy {
    /// The local one of `from` and `into` is a path of this device in UTF-8.
    pub fn new(ssh: Arc<Ssh>, session: u64, upload: bool, from: Vec<u8>, into: Vec<u8>) -> Self {
        Self {
            ssh,
            session,
            from,
            into,
            upload,
            transfer: Transfer::default(),
            running: AsyncMutex::default(),
            stop: Mutex::default(),
        }
    }

    /// Starts, or goes on where it stopped. `tell` hears nothing more once it is paused.
    pub fn run(self: &Arc<Self>, overwrite: bool, tell: impl Fn(Step) + Send + Sync + 'static) {
        let stop = CancellationToken::new();
        std::mem::replace(&mut *lock(&self.stop), stop.clone()).cancel();
        let copy = self.clone();
        self.ssh
            .runtime
            .spawn(stop.run_until_cancelled_owned(async move {
                let _one = copy.running.lock().await;
                let last = Mutex::new((None::<Instant>, Progress { done: 0, total: 0 }));
                let progress = |now: Progress| {
                    let mut last = lock(&last);
                    last.1 = now;
                    // A fast copy would drown the screen in numbers.
                    let due = last
                        .0
                        .is_none_or(|at| at.elapsed() > Duration::from_millis(100));
                    // One that goes on says 0 first, but it did not begin again.
                    if due && now.done > 0 {
                        last.0 = Some(Instant::now());
                        tell(Step::Progress(now));
                    }
                };
                let result = copy.once(overwrite, progress).await;
                tell(Step::Progress(lock(&last).1));
                tell(result.map_or_else(Step::Failed, Step::Done));
            }));
    }

    async fn once(
        &self,
        overwrite: bool,
        progress: impl Fn(Progress) + Send + Sync,
    ) -> Result<Vec<String>> {
        let (sessions, transfer) = (&self.ssh.sessions, &self.transfer);
        Ok(if self.upload {
            let from = Path::new(std::str::from_utf8(&self.from)?);
            let copy = sessions.upload(
                self.session,
                from,
                &self.into,
                overwrite,
                transfer,
                progress,
            );
            copy.await?.skipped
        } else {
            let into = Path::new(std::str::from_utf8(&self.into)?);
            let copy = sessions.download(
                self.session,
                &self.from,
                into,
                overwrite,
                transfer,
                progress,
            );
            copy.await?.skipped
        })
    }

    /// Completes once nothing is written any more.
    pub async fn pause(&self) {
        lock(&self.stop).cancel();
        drop(self.running.lock().await);
    }

    /// Removes the unfinished parts of a paused copy.
    pub async fn discard(&self) -> Result<()> {
        let files = match self.upload {
            true => Some(self.ssh.files(self.session).await?),
            false => None,
        };
        self.transfer.discard(files.as_deref()).await
    }
}

/// `None` when nothing of SSH is allowed.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
fn permissions(grants: core_net::Grants) -> Option<(bool, bool, bool)> {
    let core_net::Grants {
        terminal,
        files,
        forward,
        ..
    } = grants;
    (terminal || files || forward).then_some((terminal, files, forward))
}

/// For `Node::on_bi_stream`: lets linked devices in, as far as their grants go.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn server(node: &Node) -> impl Fn(String, u8, SendStream, RecvStream) + Send + Sync + 'static {
    let server = Arc::new(core_ssh::Server::new(KEEP));
    let (all, runtime) = (node.clone(), Handle::current());
    move |peer, kind, send, recv| {
        let Some(allowed) = permissions(all.grants(&peer)) else {
            return; // which refuses it
        };
        let mut grants = all.watch_grants(&peer);
        let (server, priority) = (server.clone(), if kind == BULK { LAST } else { 0 });
        if ![TERMINAL, BULK].contains(&kind) {
            return;
        }
        let _ = send.set_priority(priority);
        runtime.spawn(async move {
            let (terminal, files, forward) = allowed;
            let can = core_ssh::Permissions {
                terminal,
                files,
                forward,
            };
            let changed = grants.wait_for(|now| permissions(*now) != Some(allowed));
            // Whatever has changed, the device comes back under the new rules.
            tokio::select! {
                _ = server.serve(join(recv, send), &peer, can) => {}
                _ = changed => {}
            }
            let revoked = grants.wait_for(|now| !now.terminal);
            if terminal && timeout(KEEP, revoked).await.is_ok() {
                server.revoke(&peer);
            }
        });
    }
}

#[cfg(all(test, target_os = "linux"))]
mod tests;

fn lock<T>(mutex: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    mutex
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}
