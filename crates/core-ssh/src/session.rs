//! Sessions that survive: they find a way to the server, notice when it is lost, and come back to
//! what was running, as far as something there has kept it.
use crate::client::{
    Answers, Auth, Client, Opening, Prompt, Resumed, ShellInput, ShellOutput, Trust,
};
use crate::dial::{Address, Pipe, Proxy, Via, race, reach};
use crate::files::{Copied, Files, Progress, Transfer};
use crate::forward::{Current, Forward, listen};
use crate::keeper::{self, Folder, Found, Tool};
use crate::keys;
use crate::messages::*;
use anyhow::{Error, Result, anyhow, ensure};
use ring::rand::{SecureRandom, SystemRandom};
use russh::keys::HashAlg;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::{Mutex as AsyncMutex, mpsc, watch};
use tokio::time::{Instant, interval, sleep, timeout};
use tokio_util::sync::{CancellationToken, DropGuard};
use zeroize::Zeroizing;

/// Leaves what a program that was cut off had switched on: the other screen, the mouse and so on.
const RESET: &[u8] =
    b"\x1b[?1049l\x1b[?1;1000;1002;1003;1004;1006;2004l\x1b[?25h\x1b[!p\x1b[0m\r\n";
const TERM: &str = "xterm-256color";
/// A silent connection is asked for a sign of life this often.
const IDLE: Duration = Duration::from_secs(4);
/// How long the answer may take when coming back loses nothing.
const PATIENCE: Duration = Duration::from_secs(9);
/// The same just after a hint that the network is another one now.
const HURRY: Duration = Duration::from_secs(3);
/// And when coming back would end what runs. The connection may recover by itself.
const LAST_HOPE: Duration = Duration::from_secs(45);
const LONGEST_WAIT: Duration = Duration::from_secs(30);

type Secret = Zeroizing<String>;

/// One SSH server on the way, or the one at its end.
#[derive(Clone)]
pub struct Hop {
    /// For the user to read.
    pub name: String,
    /// What its key is remembered under. The same for all its addresses, and for nothing else.
    pub trust: String,
    /// In order of preference. The one that worked last goes first.
    pub addresses: Vec<Address>,
    pub user: String,
    /// The text of a private key without a passphrase.
    pub key: Option<Secret>,
    pub password: Option<Secret>,
}

/// Connects to a linked device.
pub type Opener = Arc<dyn Fn() -> Pin<Box<dyn Future<Output = Result<Pipe>> + Send>> + Send + Sync>;

#[derive(Clone)]
pub enum Route {
    /// Jump hosts first, the server itself last. The proxy leads to the first of them.
    Server {
        hops: Vec<Hop>,
        proxy: Option<Proxy>,
    },
    /// A linked device, over streams on which the caller has proved who it is. `shell` is one of
    /// its [`shells`](Client::shells).
    Linked {
        peer: String,
        open: Opener,
        shell: Option<String>,
    },
}

/// Whether to look for tmux or screen on the server, so that programs outlive the connection.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Keep {
    Any,
    Tmux,
    Screen,
    Nothing,
}

/// A port that leads through the session. Port 0 lets the system choose.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Rule {
    /// From this device to `to` as seen from the server.
    Local { port: u16, to: Address },
    /// From this device to wherever a program asks the port to go, as a SOCKS5 proxy.
    Dynamic { port: u16 },
    /// From the server to `to` as seen from this device.
    Remote { port: u16, to: Address },
}

/// Everything a session needs, with nothing left to look up.
#[derive(Clone)]
pub struct Target {
    pub route: Route,
    pub keep: Keep,
    /// Typed into every new shell, but not into one that was only found again.
    pub startup: Option<String>,
    pub variables: Vec<(String, String)>,
    pub forwards: Vec<Rule>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kept {
    /// By our own server, to the last byte.
    Exactly,
    Tmux,
    Screen,
    /// Programs end with the connection.
    Nothing,
}

/// What a reconnect has found of the programs that were running.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Return {
    /// All there, and the output goes on where it stopped.
    Exact,
    /// All there, but this many bytes of output are lost.
    Partial(u64),
    /// All there, and the screen is drawn anew.
    Tmux,
    Screen,
    /// This is a new shell. What was running has ended.
    Nothing,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum State {
    /// `through` names the hosts passed so far.
    Connecting {
        address: Address,
        through: Vec<String>,
    },
    /// Waits for [`Sessions::trust`]. `known` is the fingerprint of before, if it is another now.
    AskTrust {
        address: Address,
        fingerprint: String,
        known: Option<String>,
    },
    /// Waits for [`Sessions::answer`], unless there are no questions. `wrong` if the server has just
    /// refused the answers of before, or the saved password.
    AskLogin {
        title: String,
        instructions: String,
        questions: Vec<(String, bool)>,
        wrong: bool,
    },
    /// `answers` is `false` while nothing comes back from the server, but there is still hope.
    Connected {
        address: Address,
        kept: Kept,
        answers: bool,
    },
    /// `next` is when it tries again, in milliseconds since 1970, or `None` while it does.
    Reconnecting { attempt: u32, next: Option<u64> },
    /// Without an error the shell has ended by itself. [`Sessions::retry`] begins again.
    Ended {
        code: Option<u32>,
        error: Option<String>,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Event {
    State(State),
    Output(Vec<u8>),
    Returned(Return),
    /// The port a rule listens on, or why it does not. `rule` counts from 0.
    Forward {
        rule: usize,
        port: Result<u16, String>,
    },
    /// The `ID` of the server's /etc/os-release, `macos` or `windows`.
    System(String),
}

enum Control {
    Trust(bool),
    Answer(Option<Vec<Secret>>),
    Retry,
    Wake,
}

/// All open sessions, by number. Dropping it closes them.
pub struct Sessions {
    data_dir: PathBuf,
    open: Mutex<(u64, HashMap<u64, Handle>)>,
    /// The address that worked last, by [`Hop::trust`].
    good: Good,
}

type Good = Arc<Mutex<HashMap<String, Address>>>;

struct Handle {
    input: Input,
    size: Option<watch::Sender<(u16, u16)>>,
    control: mpsc::UnboundedSender<Control>,
    client: Current,
    _close: DropGuard,
}

/// Empty while there is no connection.
type Input = Arc<Mutex<Option<mpsc::Sender<Vec<u8>>>>>;

impl Sessions {
    pub fn new(data_dir: &Path) -> Self {
        Self {
            data_dir: data_dir.into(),
            open: Default::default(),
            good: Default::default(),
        }
    }

    /// Starts a session. `size` is that of its terminal in columns and rows, or `None` for one
    /// that only copies files or forwards ports. Keep taking the events: not taking them slows the
    /// program down. Dropping their receiver closes the session. Needs a tokio runtime.
    pub fn open(&self, target: Target, size: Option<(u16, u16)>) -> (u64, mpsc::Receiver<Event>) {
        let (events, receiver) = mpsc::channel(16);
        let (control, controls) = mpsc::unbounded_channel();
        let (client_tx, client) = watch::channel(None);
        let size = size.map(watch::channel);
        let input = Input::default();
        let close = CancellationToken::new();
        let hops = match &target.route {
            Route::Server { hops, .. } => &hops[..],
            Route::Linked { .. } => &[],
        };
        let session = Session {
            data_dir: self.data_dir.clone(),
            passwords: hops
                .iter()
                .map(|h| Arc::new(Mutex::new(h.password.clone())))
                .collect(),
            target,
            good: self.good.clone(),
            events,
            control: Arc::new(AsyncMutex::new(controls)),
            input: input.clone(),
            size: size.as_ref().map(|(_, size)| size.clone()),
            client: client_tx,
            address: Address {
                host: String::new(),
                port: 0,
            },
            system: false,
            shell: None,
            fragile: false,
            position: 0,
            folder: Folder::default(),
        };
        tokio::spawn(session.run(close.clone()));
        let mut open = self.open.lock().unwrap();
        open.0 += 1;
        let handle = Handle {
            input,
            size: size.map(|(size, _)| size),
            control,
            client,
            _close: close.drop_guard(),
        };
        let id = open.0;
        open.1.insert(id, handle);
        (id, receiver)
    }

    /// Types into the terminal. Without a connection this does nothing and says `false`: what was
    /// typed for one shell must not run in another.
    pub async fn write(&self, id: u64, data: Vec<u8>) -> bool {
        let input = self
            .with(id, |handle| handle.input.lock().unwrap().clone())
            .flatten();
        match input {
            Some(input) => input.send(data).await.is_ok(),
            None => false,
        }
    }

    pub fn resize(&self, id: u64, cols: u16, rows: u16) {
        self.with(id, |handle| {
            if let Some(size) = &handle.size {
                size.send_replace((cols, rows));
            }
        });
    }

    /// Answers [`State::AskTrust`]. `true` also replaces a key that was known before.
    pub fn trust(&self, id: u64, yes: bool) {
        self.tell(id, Control::Trust(yes));
    }

    /// Answers [`State::AskLogin`], one for each question. `None` gives up.
    pub fn answer(&self, id: u64, answers: Option<Vec<Secret>>) {
        self.tell(id, Control::Answer(answers));
    }

    /// Reconnects at once, also after the session has ended.
    pub fn retry(&self, id: u64) {
        self.tell(id, Control::Retry);
    }

    /// Call it when the network has changed or the app has come back to the front: every session
    /// checks its connection now, or stops waiting for the next try.
    pub fn wake(&self) {
        for handle in self.open.lock().unwrap().1.values() {
            let _ = handle.control.send(Control::Wake);
        }
    }

    /// Ends the session and what runs in it.
    // shortcut: without a connection, what the server keeps runs on: up to the keep time on a
    // linked device, until someone ends it in tmux. Remember those names once that matters.
    pub fn close(&self, id: u64) {
        self.open.lock().unwrap().1.remove(&id);
    }

    /// The connection of the session, for commands and files. `None` while there is none.
    pub fn client(&self, id: u64) -> Option<Arc<Client>> {
        self.with(id, |handle| handle.client.borrow().clone())
            .flatten()
    }

    /// Like [`Files::download`], but goes on by itself after every reconnect.
    pub async fn download(
        &self,
        id: u64,
        path: &[u8],
        into: &Path,
        overwrite: bool,
        transfer: &Transfer,
        progress: impl Fn(Progress) + Send + Sync,
    ) -> Result<Copied<PathBuf>> {
        let progress = &progress;
        self.copy(id, move |files: Files| {
            Box::pin(async move {
                files
                    .download(path, into, overwrite, transfer, progress)
                    .await
            })
        })
        .await
    }

    /// Like [`Files::upload`], but goes on by itself after every reconnect.
    pub async fn upload(
        &self,
        id: u64,
        path: &Path,
        into: &[u8],
        overwrite: bool,
        transfer: &Transfer,
        progress: impl Fn(Progress) + Send + Sync,
    ) -> Result<Copied<Vec<u8>>> {
        let progress = &progress;
        self.copy(id, move |files: Files| {
            Box::pin(async move {
                files
                    .upload(path, into, overwrite, transfer, progress)
                    .await
            })
        })
        .await
    }

    async fn copy<'c, T>(
        &self,
        id: u64,
        copy: impl Fn(Files) -> Pin<Box<dyn Future<Output = Result<T>> + Send + 'c>>,
    ) -> Result<T> {
        let mut current = self
            .with(id, |handle| handle.client.clone())
            .ok_or_else(|| anyhow!(CLOSED))?;
        let mut last: Option<Arc<Client>> = None;
        loop {
            let another = |client: &Option<Arc<Client>>| match (client, &last) {
                (Some(client), Some(last)) => !Arc::ptr_eq(client, last),
                (client, _) => client.is_some(),
            };
            let client = current
                .wait_for(another)
                .await
                .map_err(|_| anyhow!(CLOSED))?
                .clone();
            let Some(client) = client else { continue };
            let result = tokio::select! {
                result = async { copy(client.files().await?).await } => result,
                _ = current.changed() => continue,
            };
            // An error may only be the first sign of a lost connection.
            let lost = async {
                timeout(Duration::from_secs(1), client.closed())
                    .await
                    .is_ok()
            };
            match result {
                Err(_) if lost.await => last = Some(client),
                result => return result,
            }
        }
    }

    fn with<T>(&self, id: u64, action: impl FnOnce(&Handle) -> T) -> Option<T> {
        self.open.lock().unwrap().1.get(&id).map(action)
    }

    fn tell(&self, id: u64, control: Control) {
        self.with(id, |handle| handle.control.send(control).is_ok());
    }
}

struct Session {
    data_dir: PathBuf,
    target: Target,
    /// The password of each hop, saved or typed.
    passwords: Vec<Arc<Mutex<Option<Secret>>>>,
    good: Good,
    events: mpsc::Sender<Event>,
    control: Controls,
    input: Input,
    size: Option<watch::Receiver<(u16, u16)>>,
    client: watch::Sender<Option<Arc<Client>>>,
    address: Address,
    /// Whether the system of the server was reported.
    system: bool,
    /// What keeps the current shell, and its name there. `None` before the first.
    shell: Option<(Kept, String)>,
    /// Whether tmux or screen failed on this server.
    fragile: bool,
    /// How much of the output of our own server has been handed on.
    position: u64,
    folder: Folder,
}

type Controls = Arc<AsyncMutex<mpsc::UnboundedReceiver<Control>>>;

/// How a connection ended.
enum End {
    Shell(u32),
    Lost,
}

/// Forgets what was said before a question, or a second click would answer the next one.
async fn forget(controls: &Controls) {
    let mut controls = controls.lock().await;
    while controls.try_recv().is_ok() {}
}

/// Waits for what the user says to a question that has just been asked.
async fn wait<T>(controls: &Controls, pick: impl Fn(Control) -> Option<T>) -> T {
    let mut controls = controls.lock().await;
    loop {
        match controls.recv().await {
            Some(control) => {
                if let Some(picked) = pick(control) {
                    return picked;
                }
            }
            None => std::future::pending().await, // closing
        }
    }
}

/// What a retry cannot fix.
fn is_final(error: &Error) -> bool {
    const FINAL: [&str; 10] = [
        LOGIN_REFUSED,
        UNKNOWN_HOST,
        HOST_CHANGED,
        REFUSED,
        BAD_KEY,
        KEY_LOCKED,
        BAD_PASSPHRASE,
        DATA_ERROR,
        WRONG_SETTINGS,
        TOO_MUCH_OUTPUT,
    ];
    FINAL.iter().any(|sentence| is(error, sentence))
}

/// Half of the full wait at least, and the rest by chance, so that not all clients of a server
/// that comes back arrive at once.
fn backoff(attempt: u32) -> Duration {
    let full = Duration::from_secs(1 << attempt.min(5)).min(LONGEST_WAIT);
    let mut random = [0];
    let _ = SystemRandom::new().fill(&mut random);
    full / 2 + full.mul_f64(f64::from(random[0]) / 512.0)
}

/// The second line of [`UNKNOWN_HOST`] and [`HOST_CHANGED`].
fn fingerprint(error: &Error) -> String {
    let error = error.to_string();
    error.lines().nth(1).unwrap_or_default().into()
}

pub(crate) fn random_name() -> Result<String> {
    let mut random = [0; 16];
    SystemRandom::new()
        .fill(&mut random)
        .map_err(|_| detailed(DATA_ERROR, "no random numbers"))?;
    Ok(random.iter().map(|byte| format!("{byte:02x}")).collect())
}

impl Session {
    async fn run(mut self, close: CancellationToken) {
        let events = self.events.clone();
        tokio::select! {
            () = self.work() => {}
            () = close.cancelled() => {}
            () = events.closed() => {}
        }
        let client = self.client.send_replace(None);
        if let (Some(client), Some((kept, name))) = (client, &self.shell)
            && let Some(tool) = kept.tool()
        {
            let _ = timeout(
                Duration::from_secs(5),
                client.exec(&keeper::end(tool, name)),
            )
            .await;
        }
    }

    async fn emit(&self, event: Event) {
        let _ = self.events.send(event).await;
    }

    async fn start_over(&self) {
        self.emit(Event::Output(RESET.to_vec())).await;
        self.emit(Event::Returned(Return::Nothing)).await;
    }

    async fn state(&self, state: State) {
        self.emit(Event::State(state)).await;
    }

    async fn work(&mut self) {
        loop {
            let (code, error) = match self.keep_connected().await {
                Ok(code) => {
                    // tmux and screen do not pass the code of the shell on.
                    let code = self
                        .shell
                        .take()
                        .and_then(|(kept, _)| kept.tool().is_none().then_some(code));
                    self.folder = Folder::default();
                    (code, None)
                }
                Err(e) => (None, Some(e.to_string())),
            };
            self.state(State::Ended { code, error }).await;
            wait(&self.control, |c| matches!(c, Control::Retry).then_some(())).await;
        }
    }

    /// Returns the code of the shell when that ends, or an error that only the user can fix.
    async fn keep_connected(&mut self) -> Result<u32> {
        self.check()?;
        let mut forwards = vec![];
        let mut attempt = 0;
        loop {
            let error = match self.connect(attempt > 0).await {
                Ok(client) => {
                    if forwards.is_empty() {
                        forwards = self.listen().await;
                    }
                    let start = Instant::now();
                    match self.live(client).await {
                        Ok(End::Shell(code)) => return Ok(code),
                        Ok(End::Lost) => {
                            // Not for one that is dropped right after every login.
                            if start.elapsed() > Duration::from_secs(2) {
                                attempt = 0;
                            }
                            None
                        }
                        Err(e) => Some(e),
                    }
                }
                // A first connection that fails is most often a mistake in the settings.
                Err(e) if attempt == 0 => return Err(e),
                Err(e) => Some(e),
            };
            if let Some(e) = error.filter(is_final) {
                return Err(e);
            }
            attempt += 1;
            if attempt > 1 {
                let pause = backoff(attempt - 2);
                let next = SystemTime::now() + pause;
                let next = next
                    .duration_since(UNIX_EPOCH)
                    .unwrap_or_default()
                    .as_millis() as u64;
                self.state(State::Reconnecting {
                    attempt,
                    next: Some(next),
                })
                .await;
                let hint = |c| matches!(c, Control::Retry | Control::Wake).then_some(());
                let _ = timeout(pause, wait(&self.control, hint)).await;
            }
            self.state(State::Reconnecting {
                attempt,
                next: None,
            })
            .await;
        }
    }

    fn check(&self) -> Result<()> {
        if let Route::Server { hops, .. } = &self.target.route {
            ensure!(!hops.is_empty(), WRONG_SETTINGS);
        }
        // These end up in a command line on the server.
        let good = |name: &str| {
            let fits = |c: char| c.is_ascii_alphanumeric() || c == '_';
            !name.is_empty()
                && name.chars().all(fits)
                && !name.starts_with(|c: char| c.is_ascii_digit())
        };
        let wrong = self
            .target
            .variables
            .iter()
            .find(|(name, value)| !good(name) || value.contains('\0'));
        match wrong {
            Some((name, _)) => Err(detailed(WRONG_SETTINGS, name)),
            None => Ok(()),
        }
    }

    async fn connect(&mut self, again: bool) -> Result<Arc<Client>> {
        let Route::Server { hops, proxy } = &self.target.route else {
            let Route::Linked { peer, open, .. } = &self.target.route else {
                unreachable!()
            };
            self.address = Address {
                host: peer.clone(),
                port: 0,
            };
            if !again {
                self.state(State::Connecting {
                    address: self.address.clone(),
                    through: vec![],
                })
                .await;
            }
            let open = timeout(Duration::from_secs(20), open()).await;
            let pipe = open.map_err(|_| anyhow!(NO_ANSWER))??;
            return Ok(Client::over(pipe, peer).await?.into());
        };
        let mut through: Vec<String> = vec![];
        let mut client: Option<Arc<Client>> = None;
        for (i, hop) in hops.iter().enumerate() {
            let via = match (&client, proxy) {
                (Some(client), _) => Via::Jump(client),
                (None, Some(proxy)) => Via::Proxy(proxy),
                (None, None) => Via::Direct,
            };
            let (address, opening) = self.open(hop, via, client.clone(), &through, again).await?;
            let key = hop.key.clone().map(|pem| Auth::Key {
                pem,
                passphrase: None,
            });
            let mut auth = Vec::from_iter(key);
            auth.push(self.ask(self.passwords[i].clone()));
            let login = opening.login(&hop.user, auth).await;
            if login.as_ref().is_err_and(|e| is(e, LOGIN_REFUSED)) {
                self.passwords[i].lock().unwrap().take(); // not to be tried again
            }
            client = Some(login?.into());
            self.address = address;
            through.push(hop.name.clone());
        }
        client.ok_or_else(|| anyhow!(WRONG_SETTINGS))
    }

    /// Races the addresses up to the point where the server has proved who it is: at another
    /// place, an address can belong to another machine.
    async fn open(
        &self,
        hop: &Hop,
        via: Via<'_>,
        jump: Option<Arc<Client>>,
        through: &[String],
        again: bool,
    ) -> Result<(Address, Opening)> {
        let mut addresses = hop.addresses.clone();
        if let Some(good) = self.good.lock().unwrap().get(&hop.trust) {
            addresses.sort_by_key(|address| address != good);
        }
        let mut accept = None;
        let mut replace = false;
        loop {
            let asking = Mutex::new(vec![]);
            let attempts = addresses.iter().map(|address| {
                let (accept, jump, asking) = (accept.clone(), jump.clone(), &asking);
                async move {
                    if !again {
                        let through = through.to_vec();
                        self.state(State::Connecting {
                            address: address.clone(),
                            through,
                        })
                        .await;
                    }
                    let pipe = reach(via, address).await?;
                    let (data_dir, name) = (self.data_dir.clone(), hop.trust.clone());
                    let trust = Trust {
                        data_dir,
                        name,
                        accept,
                        replace,
                    };
                    let opening = Opening::new(pipe, trust, jump).await;
                    if let Err(e) = &opening {
                        let shown = fingerprint(e);
                        asking.lock().unwrap().push((shown, address.clone()));
                    }
                    Ok((address.clone(), opening?))
                }
            });
            // Collected, because the compiler cannot see that the lazy one is `Send`.
            let attempts: Vec<_> = attempts.collect();
            let error = match race(attempts, |e| is(e, UNKNOWN_HOST)).await {
                Ok((address, opening)) => {
                    self.good
                        .lock()
                        .unwrap()
                        .insert(hop.trust.clone(), address.clone());
                    return Ok((address, opening));
                }
                Err(e) => e,
            };
            replace = is(&error, HOST_CHANGED);
            if !replace && !is(&error, UNKNOWN_HOST) {
                return Err(error);
            }
            let fingerprint = fingerprint(&error);
            let asking = asking.into_inner().unwrap();
            let asking = asking.into_iter().find(|(shown, _)| *shown == fingerprint);
            let Some((_, address)) = asking else {
                return Err(error);
            };
            let known = keys::known_host(&self.data_dir, &hop.trust)?;
            let known = known.map(|key| key.fingerprint(HashAlg::Sha256).to_string());
            forget(&self.control).await;
            self.state(State::AskTrust {
                address,
                fingerprint: fingerprint.clone(),
                known,
            })
            .await;
            let yes = |c| {
                if let Control::Trust(yes) = c {
                    Some(yes)
                } else {
                    None
                }
            };
            if !wait(&self.control, yes).await {
                return Err(error);
            }
            accept = Some(fingerprint);
        }
    }

    /// Lets the user answer what the server asks, except for the password that is known: that one
    /// answers once, so that a wrong one is not tried again and again.
    fn ask(&self, password: Arc<Mutex<Option<Secret>>>) -> Auth {
        let (events, control) = (self.events.clone(), self.control.clone());
        let mut unused = true;
        Auth::Interactive(Box::new(move |prompt: Prompt| -> Answers {
            let (events, control) = (events.clone(), control.clone());
            let password = password.clone();
            let is_password = |(text, visible): &(String, bool)| {
                !visible && text.to_lowercase().contains("password")
            };
            let mut known = None;
            if prompt.questions.iter().any(is_password) && unused {
                known = password.lock().unwrap().clone();
                unused = false;
            }
            Box::pin(async move {
                let mut open = prompt.questions.clone();
                open.retain(|question| known.is_none() || !is_password(question));
                let mut given = vec![];
                if !open.is_empty() || prompt.questions.is_empty() {
                    let Prompt {
                        title,
                        instructions,
                        wrong,
                        ..
                    } = prompt;
                    let questions = open.clone();
                    let ask = State::AskLogin {
                        title,
                        instructions,
                        questions,
                        wrong,
                    };
                    forget(&control).await;
                    let _ = events.send(Event::State(ask)).await;
                }
                if !open.is_empty() {
                    let answer = |c| {
                        if let Control::Answer(answer) = c {
                            Some(answer)
                        } else {
                            None
                        }
                    };
                    given = wait(&control, answer).await?;
                }
                let mut given = given.into_iter();
                let mut answers = vec![];
                for question in &prompt.questions {
                    answers.push(match &known {
                        Some(known) if is_password(question) => known.clone(),
                        _ => given.next()?,
                    });
                    if is_password(question) {
                        *password.lock().unwrap() = answers.last().cloned();
                    }
                }
                Some(answers)
            })
        }))
    }

    async fn listen(&self) -> Vec<Forward> {
        let mut forwards = vec![];
        for (rule, forward) in self.target.forwards.iter().enumerate() {
            let (port, to) = match forward {
                Rule::Local { port, to } => (*port, Some(to.clone())),
                Rule::Dynamic { port } => (*port, None),
                Rule::Remote { .. } => continue,
            };
            let forward = listen(port, to, self.client.subscribe()).await;
            let port = forward.as_ref().map(|f| f.port).map_err(|e| e.to_string());
            self.emit(Event::Forward { rule, port }).await;
            forwards.extend(forward);
        }
        forwards
    }

    /// Uses a connection until it or the shell ends.
    async fn live(&mut self, client: Arc<Client>) -> Result<End> {
        loop {
            let open = timeout(Duration::from_secs(30), self.terminal(&client)).await;
            let shell = open.map_err(|_| anyhow!(NO_ANSWER))??;
            let kept = self.shell.as_ref().map_or(Kept::Nothing, |(kept, _)| *kept);
            let state = State::Connected {
                address: self.address.clone(),
                kept,
                answers: true,
            };
            // Ready before anyone hears of it.
            let (typed, typing) = mpsc::channel(64);
            *self.input.lock().unwrap() = shell.is_some().then(|| typed.clone());
            self.client.send_replace(Some(client.clone()));
            self.state(state).await;
            let start = Instant::now();
            let end = self.show(&client, shell, kept, (typed, typing)).await;
            self.input.lock().unwrap().take();
            match end {
                Ok(End::Shell(1..))
                    if kept.tool().is_some() && start.elapsed() < Duration::from_secs(2) =>
                {
                    self.fragile = true; // it could not even start
                    if let (Some((_, name)), Some(tool)) = (self.shell.take(), kept.tool()) {
                        let end = keeper::end(tool, &name);
                        let _ = timeout(Duration::from_secs(5), client.exec(&end)).await;
                    }
                }
                end => {
                    self.client.send_replace(None);
                    return end;
                }
            }
        }
    }

    /// Finds the shell again, or starts a new one.
    async fn terminal(&mut self, client: &Client) -> Result<Option<Shell>> {
        let Some(size) = &self.size else {
            return Ok(None);
        };
        let (cols, rows) = *size.borrow();
        let before = self.shell.clone();
        if let Route::Linked { shell, .. } = &self.target.route {
            let shell = shell.as_deref();
            if let Some((_, name)) = &before {
                let from = Some(self.position);
                let open = client
                    .lasting_shell(name, from, cols, rows, TERM, shell)
                    .await;
                let (input, output, resumed) = open?;
                if let Resumed::Same { start } = resumed {
                    let missing = start.saturating_sub(self.position);
                    let found = if missing == 0 {
                        Return::Exact
                    } else {
                        Return::Partial(missing)
                    };
                    self.emit(Event::Returned(found)).await;
                    return Ok(Some(Shell {
                        input,
                        output,
                        startup: None,
                    }));
                }
                self.start_over().await;
            }
            let name = random_name()?;
            let (input, output, _) = client
                .lasting_shell(&name, None, cols, rows, TERM, shell)
                .await?;
            self.shell = Some((Kept::Exactly, name));
            self.position = 0;
            return Ok(Some(Shell {
                input,
                output,
                startup: self.target.startup.clone(),
            }));
        }

        let old = before
            .as_ref()
            .and_then(|(kept, name)| Some((kept.tool()?, &**name)));
        let mut found = None;
        if self.target.keep != Keep::Nothing || !self.system || self.folder.path.is_some() {
            let question = keeper::probe(old);
            let probe = client.exec(&question);
            // Not every server lets us ask. Without an answer it is only a plain shell.
            if let Ok(Ok(output)) = timeout(Duration::from_secs(10), probe).await {
                found = keeper::found(&String::from_utf8_lossy(&output.stdout));
            }
            ensure!(!client.is_closed(), CLOSED);
        }
        if !self.system {
            self.system = true;
            let system = match &found {
                Some(found) => found.os.clone(),
                None => windows(client).await,
            };
            if let Some(system) = system {
                self.emit(Event::System(system)).await;
            }
        }
        let vars = &self.target.variables;
        if let Some((tool, name)) = old
            && found.as_ref().is_some_and(|found| found.alive)
        {
            let shell = client
                .shell(cols, rows, TERM, Some(&keeper::attach(tool, name)))
                .await;
            let (input, output) = shell?;
            let found = if tool == Tool::Tmux {
                Return::Tmux
            } else {
                Return::Screen
            };
            self.emit(Event::Returned(found)).await;
            return Ok(Some(Shell {
                input,
                output,
                startup: None,
            }));
        }
        let folder = self.folder.path.as_deref();
        let (kept, name) = (self.tool(found.as_ref()), random_name()?);
        let command = match kept {
            Some(tool) => Some(keeper::start(tool, &name, folder, vars)),
            None => found
                .and(folder)
                .map(|folder| keeper::plain(Some(folder), vars)),
        };
        let shell = client
            .shell_with(cols, rows, TERM, vars, command.as_deref())
            .await;
        let (input, output) = shell?;
        if before.is_some() {
            self.start_over().await;
        }
        self.shell = Some((kept.into(), name));
        Ok(Some(Shell {
            input,
            output,
            startup: self.target.startup.clone(),
        }))
    }

    fn tool(&self, found: Option<&Found>) -> Option<Tool> {
        let found = found.filter(|_| !self.fragile)?;
        let wanted = |keep| self.target.keep == Keep::Any || self.target.keep == keep;
        if found.tmux && wanted(Keep::Tmux) {
            Some(Tool::Tmux)
        } else {
            (found.screen && wanted(Keep::Screen)).then_some(Tool::Screen)
        }
    }

    async fn show(
        &mut self,
        client: &Client,
        shell: Option<Shell>,
        kept: Kept,
        (typed, mut typing): (mpsc::Sender<Vec<u8>>, mpsc::Receiver<Vec<u8>>),
    ) -> Result<End> {
        let hopeful = shell.is_some() && kept == Kept::Nothing;
        let (input, mut output, mut startup) = match shell {
            Some(shell) => (Some(shell.input), Some(shell.output), shell.startup),
            None => (None, None, None),
        };
        let type_in = async {
            let (Some(input), Some(mut size)) = (&input, self.size.clone()) else {
                return std::future::pending::<()>().await;
            };
            let mut open = true;
            while open {
                open = tokio::select! {
                    data = typing.recv() => match data {
                        Some(data) => input.write(data).await.is_ok(),
                        None => false,
                    },
                    changed = size.changed() => {
                        let (cols, rows) = *size.borrow_and_update();
                        changed.is_ok() && input.resize(cols, rows).await.is_ok()
                    }
                };
            }
            std::future::pending().await // the output tells how it ended
        };
        let controls = self.control.clone();
        let mut controls = controls.lock().await;
        let events = self.events.clone();
        let address = self.address.clone();
        let (folder, position) = (&mut self.folder, &mut self.position);
        let watch = async {
            let mut waiting: Option<Vec<u8>> = None;
            let mut heard = Instant::now();
            let mut ping: Option<Pin<Box<dyn Future<Output = ()> + Send + '_>>> = None;
            let mut patience = if hopeful { LAST_HOPE } else { PATIENCE };
            let mut answers = true;
            let mut tick = interval(Duration::from_secs(1));
            let connected = |answers| {
                Event::State(State::Connected {
                    address: address.clone(),
                    kept,
                    answers,
                })
            };
            loop {
                tokio::select! {
                    room = events.reserve(), if waiting.is_some() => {
                        let Ok(room) = room else { return End::Lost };
                        room.send(Event::Output(waiting.take().unwrap_or_default()));
                        heard = Instant::now(); // the silence was ours
                    }
                    data = next(client, &mut output), if waiting.is_none() => {
                        let Some(output) = &output else { return End::Lost };
                        *position = output.position();
                        let Some(data) = data else {
                            return output.exit_code().map_or(End::Lost, End::Shell);
                        };
                        folder.read(&data);
                        waiting = Some(data);
                        heard = Instant::now();
                        if let Some(startup) = startup.take() {
                            let _ = typed.try_send((startup + "\r").into_bytes());
                        }
                    }
                    () = async { ping.as_mut().expect("checked").await }, if ping.is_some() => {
                        ping = None;
                        heard = Instant::now();
                    }
                    _ = tick.tick(), if waiting.is_none() => {
                        let silence = heard.elapsed();
                        if silence >= IDLE && ping.is_none() {
                            ping = Some(Box::pin(client.ping()));
                        }
                        if silence >= IDLE + patience {
                            return End::Lost;
                        }
                        if answers != (silence < IDLE + PATIENCE) {
                            answers = !answers;
                            let _ = events.send(connected(answers)).await;
                        }
                    }
                    control = controls.recv() => {
                        if matches!(control, Some(Control::Wake)) && ping.is_none() {
                            ping = Some(Box::pin(client.ping()));
                            heard = Instant::now() - IDLE;
                            if !hopeful {
                                patience = HURRY;
                            }
                        }
                    }
                }
                if ping.is_none() && !hopeful {
                    patience = PATIENCE;
                }
            }
        };
        let end = tokio::select! {
            end = watch => end,
            () = type_in => End::Lost,
            () = back(client, &self.target.forwards, &events) => End::Lost,
        };
        if let (End::Lost, Some(input)) = (&end, input) {
            input.detach(); // or our own server would take it for closed by the user
        }
        Ok(end)
    }
}

struct Shell {
    input: ShellInput,
    output: ShellOutput,
    startup: Option<String>,
}

impl Kept {
    fn tool(self) -> Option<Tool> {
        match self {
            Self::Tmux => Some(Tool::Tmux),
            Self::Screen => Some(Tool::Screen),
            _ => None,
        }
    }
}

impl From<Option<Tool>> for Kept {
    fn from(tool: Option<Tool>) -> Self {
        match tool {
            Some(Tool::Tmux) => Self::Tmux,
            Some(Tool::Screen) => Self::Screen,
            None => Self::Nothing,
        }
    }
}

async fn next(client: &Client, output: &mut Option<ShellOutput>) -> Option<Vec<u8>> {
    match output {
        Some(output) => output.read().await,
        None => {
            client.closed().await;
            None
        }
    }
}

/// Asks the server for the ports it listens on for us. One it refuses may still belong to the
/// connection that was lost, so it is asked again. Never ends.
async fn back(client: &Client, rules: &[Rule], events: &mpsc::Sender<Event>) {
    let mut left: Vec<_> = rules.iter().enumerate().collect();
    let mut first = true;
    loop {
        let mut refused = vec![];
        for (rule, forward) in left {
            let Rule::Remote { port, to } = forward else {
                continue;
            };
            let port = client
                .forward_back(*port, to.clone())
                .await
                .map_err(|e| e.to_string());
            if port.is_err() {
                refused.push((rule, forward));
            }
            if port.is_ok() || first {
                let _ = events.send(Event::Forward { rule, port }).await;
            }
        }
        left = refused;
        first = false;
        sleep(Duration::from_secs(if left.is_empty() { 3600 } else { 10 })).await;
    }
}

async fn windows(client: &Client) -> Option<String> {
    let version = timeout(Duration::from_secs(10), client.exec("cmd /c ver"))
        .await
        .ok()?
        .ok()?;
    let version = String::from_utf8_lossy(&version.stdout).into_owned();
    version.contains("Windows").then(|| "windows".into())
}
