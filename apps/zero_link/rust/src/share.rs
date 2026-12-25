//! Files and what is copied, which linked devices give each other. Both sides keep a transfer when
//! the link is lost: the sender offers it again, and the receiver says how much it has.
use crate::api::notices::notices;
use crate::api::share::{ClipboardSent, ShareEvent, TransferInfo, TransferState};
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use crate::camera::{self, CAMERA};
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use crate::deck::{self, DECK};
use crate::notices::NOTICES;
use crate::screen::{Screen, DISPLAYS};
use crate::ssh::LAST;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use crate::system::{self, Served, MEDIA, SYSTEM};
use anyhow::{ensure, Context, Result};
pub use call::call_owner;
use core_input::clipboard::{is_picture, Clipboard, Copied, MAX as MAX_TEXT, MAX_PICTURE};
use core_net::quinn::{RecvStream, SendStream};
use core_net::{read_message, write_message, FileAnswer, FileOffer, FileVerdict, OfferedFile};
use core_net::{Link, Node};
use part::Part;
use std::collections::BTreeMap;
use std::io::{ErrorKind, SeekFrom};
use std::path::PathBuf;
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, Instant, SystemTime};
use tokio::io::{AsyncReadExt, AsyncSeekExt, AsyncWriteExt};
use tokio::runtime::Handle;
use tokio::sync::watch;
use tokio::task::JoinSet;
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;

mod call;
mod names;
mod part;
#[cfg(all(test, not(any(target_os = "android", target_os = "ios"))))]
mod tests;

/// The first byte of a two-way stream. SSH has 1 and 2.
const FILES: u8 = 3;
/// The length in bytes (u32) and the text. One byte comes back once it is in the clipboard.
const TEXT: u8 = 4;
/// Like `TEXT`, for a PNG.
const PICTURE: u8 = 11;
/// The `PROTOCOL_MINOR` that brought it.
const PICTURE_SINCE: u32 = 3;

const MAX_FILES: usize = 1000;
/// Enough for that many names of the longest kind.
const MAX_OFFER: usize = 512 << 10;
const MAX_ANSWER: usize = 64;
/// Of one device. More are a mistake, or worse.
const MAX_QUESTIONS: usize = 8;
const SHOWN_NAMES: usize = 20;
const CHUNK: usize = 256 << 10;
const TIMEOUT: Duration = Duration::from_secs(10);
/// For the largest picture on a slow Wi-Fi.
const PICTURE_TIMEOUT: Duration = Duration::from_secs(60);
const RETRY: Duration = Duration::from_millis(500);
/// How long the other device can be away and still hear that a transfer was given up.
const TELL_FOR: Duration = Duration::from_secs(60 * 60);

pub(crate) type WriteCopy = Box<dyn Fn(&Copied) -> Result<()> + Send + Sync>;
type Listener = Box<dyn Fn(ShareEvent) + Send>;

pub struct Share {
    node: Node,
    /// Dart calls from outside of it.
    runtime: Handle,
    listener: Mutex<Option<Listener>>,
    folder: Mutex<PathBuf>,
    /// By `TransferInfo::id`. Incoming ones stay, for a sender that did not hear how they ended.
    transfers: Mutex<BTreeMap<u32, Arc<Transfer>>>,
    /// Fails where only Dart can.
    write_copy: WriteCopy,
    /// What came last from another device, so that it is not sent back, while it is in the
    /// clipboard.
    taken: Mutex<Option<Arc<Copied>>>,
    /// Copied here last.
    copied: watch::Sender<Option<Arc<Copied>>>,
    /// Pictures come one at a time, or they could fill the memory.
    picture: tokio::sync::Mutex<()>,
    /// What came last is written last, however long the one before takes.
    writing: tokio::sync::Mutex<()>,
}

struct Transfer {
    info: Mutex<TransferInfo>,
    /// When its progress was.
    told: Mutex<Instant>,
    /// `FileOffer::id`
    offer: u64,
    /// By the owner of this device, for an incoming one.
    accepted: CancellationToken,
    /// Set together with a state that is an end.
    ended: CancellationToken,
    /// Counts the streams of an incoming one. A new one takes over from one whose link is gone.
    stream: watch::Sender<u32>,
    arriving: tokio::sync::Mutex<Arriving>,
}

#[derive(Default)]
struct Arriving {
    files: Vec<(String, u64)>,
    /// How many are complete.
    complete: usize,
    part: Option<Part>,
}

struct Source {
    path: PathBuf,
    size: u64,
    modified: Option<SystemTime>,
}

/// Why a stream did not get to the end.
enum Stop {
    /// Worth another try.
    Lost,
    End(TransferState, String),
}

impl TransferState {
    fn is_end(self) -> bool {
        !matches!(self, Self::Asked | Self::Running | Self::Paused)
    }
}

impl Share {
    /// Takes over the node's two-way streams, SSH included. Needs a tokio runtime.
    pub fn start(node: &Node, screen: Arc<Screen>) -> Arc<Self> {
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let ssh = crate::ssh::server(node);
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let ssh = |_: String, _: u8, _: SendStream, _: RecvStream| {};
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let system = Served::new(node.clone(), system::This);
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let computer = node.clone();
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let deck = deck::Served::new(node.clone(), deck::This::default());
        let others = move |peer, kind, send, recv| match kind {
            DISPLAYS => drop(tokio::spawn(screen.clone().take_ask(peer, send, recv))),
            NOTICES => {
                if let Ok(notices) = notices() {
                    tokio::spawn(notices.clone().take(peer, send, recv));
                }
            }
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            MEDIA | SYSTEM => drop(tokio::spawn(system.clone().take(peer, kind, send, recv))),
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            CAMERA => drop(tokio::spawn(camera::take(
                computer.clone(),
                peer,
                send,
                recv,
            ))),
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            DECK => drop(tokio::spawn(deck.clone().take(peer, send, recv))),
            _ => ssh(peer, kind, send, recv),
        };
        let clipboard = Arc::new(OnceLock::<Clipboard>::new());
        let writer = clipboard.clone();
        let write = move |copy: &Copied| writer.get().context("no clipboard")?.write(copy);
        let share = Self::new(node.clone(), Box::new(write), others);
        let (asked, told) = (share.clone(), share.clone());
        let opened = Clipboard::open(
            move || !asked.sharers().is_empty(),
            move |copy| told.copied(copy),
        );
        if let Ok(opened) = opened {
            let _ = clipboard.set(opened);
        }
        share
    }

    /// `others` gets the streams of a kind that is not for this.
    pub(crate) fn new(
        node: Node,
        write_copy: WriteCopy,
        others: impl Fn(String, u8, SendStream, RecvStream) + Send + Sync + 'static,
    ) -> Arc<Self> {
        let share = Arc::new(Self {
            node,
            runtime: Handle::current(),
            listener: Mutex::default(),
            folder: Mutex::default(),
            transfers: Mutex::default(),
            write_copy,
            taken: Mutex::default(),
            copied: watch::Sender::default(),
            picture: tokio::sync::Mutex::default(),
            writing: tokio::sync::Mutex::default(),
        });
        let handler = share.clone();
        share
            .node
            .on_bi_stream(move |peer, kind, send, recv| match kind {
                FILES => drop(tokio::spawn(handler.clone().take_files(peer, send, recv))),
                TEXT | PICTURE => {
                    tokio::spawn(handler.clone().take_copy(peer, kind, send, recv));
                }
                _ => others(peer, kind, send, recv),
            });
        tokio::spawn(share.clone().send_copied());
        share
    }

    pub fn listen(&self, folder: PathBuf, listener: impl Fn(ShareEvent) + Send + 'static) {
        *lock(&self.folder) = folder.clone();
        self.runtime.spawn_blocking(move || part::clean_up(&folder));
        let transfers: Vec<_> = lock(&self.transfers).values().cloned().collect();
        for transfer in transfers {
            let transfer = lock(&transfer.info).clone();
            if !transfer.state.is_end() {
                listener(ShareEvent::Transfer { transfer });
            }
        }
        *lock(&self.listener) = Some(Box::new(listener));
    }

    fn tell(&self, event: ShareEvent) -> bool {
        let listener = lock(&self.listener);
        listener.as_ref().map(|tell| tell(event)).is_some()
    }

    fn add(&self, peer: &str, incoming: bool, offer: &FileOffer) -> Arc<Transfer> {
        static IDS: AtomicU32 = AtomicU32::new(1);
        let files = offer
            .files
            .iter()
            .map(|file| (file.name.clone(), file.size));
        let files: Vec<_> = files.collect();
        let transfer = Arc::new(Transfer {
            info: Mutex::new(TransferInfo {
                id: IDS.fetch_add(1, Relaxed),
                fingerprint: peer.into(),
                incoming,
                names: files
                    .iter()
                    .take(SHOWN_NAMES)
                    .map(|f| f.0.clone())
                    .collect(),
                count: files.len() as u32,
                total: files.iter().map(|f| f.1).sum(),
                done: 0,
                state: TransferState::Asked,
                detail: String::new(),
            }),
            told: Mutex::new(Instant::now()),
            offer: offer.id,
            accepted: CancellationToken::new(),
            ended: CancellationToken::new(),
            stream: watch::Sender::default(),
            arriving: tokio::sync::Mutex::new(Arriving {
                files,
                ..Arriving::default()
            }),
        });
        let info = lock(&transfer.info).clone();
        lock(&self.transfers).insert(info.id, transfer.clone());
        self.tell(ShareEvent::Transfer { transfer: info });
        transfer
    }

    /// Nothing changes any more after an end.
    fn change(&self, transfer: &Transfer, change: impl FnOnce(&mut TransferInfo)) {
        let mut info = lock(&transfer.info);
        if info.state.is_end() {
            return;
        }
        change(&mut info);
        if info.state.is_end() {
            transfer.ended.cancel();
        }
        self.tell(ShareEvent::Transfer {
            transfer: info.clone(),
        });
    }

    fn end(&self, transfer: &Arc<Transfer>, state: TransferState, detail: String) {
        self.change(transfer, |info| (info.state, info.detail) = (state, detail));
        let transfer = transfer.clone();
        // What is not complete goes, once nobody writes to it.
        self.runtime
            .spawn(async move { transfer.arriving.lock().await.part = None });
    }

    fn transfer(&self, id: u32) -> Option<Arc<Transfer>> {
        lock(&self.transfers).get(&id).cloned()
    }

    pub fn answer(&self, id: u32, accept: bool) {
        if let Some(transfer) = self.transfer(id) {
            if accept {
                transfer.accepted.cancel();
            } else {
                self.end(&transfer, TransferState::Refused, String::new());
            }
        }
    }

    pub fn cancel(&self, id: u32) {
        if let Some(transfer) = self.transfer(id) {
            self.end(&transfer, TransferState::Cancelled, String::new());
        }
    }

    /// Ends what goes on with a device that is not paired any more.
    pub fn forget(&self, peer: &str) {
        let transfers: Vec<_> = lock(&self.transfers).values().cloned().collect();
        for transfer in transfers {
            if lock(&transfer.info).fingerprint == peer {
                self.end(&transfer, TransferState::Cancelled, String::new());
            }
        }
    }

    /// Waits for the device. `None` once it is not paired.
    async fn link(&self, peer: &str, waiting: impl Fn()) -> Option<Link> {
        loop {
            if let Some(link) = self.node.link(peer) {
                return Some(link);
            }
            if !self.node.peers().iter().any(|p| p.fingerprint == peer) {
                return None;
            }
            waiting();
            sleep(RETRY).await;
        }
    }
}

/// Sending files.
impl Share {
    pub async fn send(self: &Arc<Self>, peer: String, paths: Vec<String>) -> Result<u32> {
        let count = paths.len();
        ensure!(
            (1..=MAX_FILES).contains(&count),
            "Too many files at once\n{count} of {MAX_FILES}"
        );
        let (mut sources, mut files) = (vec![], vec![]);
        for path in paths {
            let path = PathBuf::from(path);
            let metadata = tokio::fs::metadata(&path).await;
            let metadata = metadata.with_context(|| path.display().to_string())?;
            ensure!(metadata.is_file(), "{} is not a file", path.display());
            let name = path.file_name().unwrap_or_default().to_string_lossy();
            files.push(OfferedFile {
                name: names::clean(&name),
                size: metadata.len(),
            });
            sources.push(Source {
                path,
                size: metadata.len(),
                modified: metadata.modified().ok(),
            });
        }
        let mut id = [0; 8];
        ring::rand::SecureRandom::fill(&ring::rand::SystemRandom::new(), &mut id)
            .ok()
            .context("no random numbers")?;
        let offer = FileOffer {
            id: u64::from_be_bytes(id),
            files,
            cancel: false,
        };
        let transfer = self.add(&peer, false, &offer);
        let id = lock(&transfer.info).id;
        self.runtime
            .spawn(self.clone().deliver(peer, transfer, offer, sources));
        Ok(id)
    }

    async fn deliver(
        self: Arc<Self>,
        peer: String,
        transfer: Arc<Transfer>,
        offer: FileOffer,
        sources: Vec<Source>,
    ) {
        let tries = async {
            let pause = || {
                if lock(&transfer.info).state != TransferState::Paused {
                    self.change(&transfer, |info| info.state = TransferState::Paused);
                }
            };
            while let Some(link) = self.link(&peer, pause).await {
                match self.offer(&link, &transfer, &offer, &sources).await {
                    Err(Stop::Lost) => sleep(RETRY).await,
                    Ok(()) => return (TransferState::Done, String::new()),
                    Err(Stop::End(state, detail)) => return (state, detail),
                }
            }
            (TransferState::Cancelled, String::new())
        };
        tokio::select! {
            biased;
            () = transfer.ended.cancelled() => {}
            (state, detail) = tries => self.end(&transfer, state, detail),
        }
        let (id, state) = {
            let info = lock(&transfer.info);
            (info.id, info.state)
        };
        lock(&self.transfers).remove(&id);
        if [TransferState::Cancelled, TransferState::Unreadable].contains(&state) {
            let given_up = FileOffer {
                files: vec![],
                cancel: true,
                ..offer
            };
            let _ = timeout(TELL_FOR, self.give_up(&peer, given_up)).await;
        }
    }

    async fn give_up(&self, peer: &str, offer: FileOffer) {
        while let Some(link) = self.link(peer, || ()).await {
            let told: Result<_> = async {
                let (mut send, _) = link.open_bi(FILES, 0).await?;
                write_message(&mut send, &offer).await?;
                send.finish()?;
                Ok(send.stopped().await?)
            }
            .await;
            if told.is_ok() {
                return;
            }
            sleep(RETRY).await;
        }
    }

    async fn offer(
        &self,
        link: &Link,
        transfer: &Transfer,
        offer: &FileOffer,
        sources: &[Source],
    ) -> Result<(), Stop> {
        let (mut send, mut recv) = link.open_bi(FILES, LAST).await.map_err(|_| Stop::Lost)?;
        let offered = write_message(&mut send, offer).await;
        offered.map_err(|_| Stop::Lost)?;
        self.change(transfer, |info| info.state = TransferState::Asked);
        let answer = read_answer(&mut recv).await?;
        let (file, offset) = (answer.file as usize, answer.offset);
        let there = sources.get(file).is_some_and(|f| offset <= f.size);
        if answer.verdict() != FileVerdict::Go || !there {
            return verdict(answer);
        }
        let before: u64 = sources[..file].iter().map(|f| f.size).sum();
        self.change(transfer, |info| {
            (info.state, info.done) = (TransferState::Running, before + offset);
        });
        let last = read_answer(&mut recv);
        tokio::pin!(last);
        let sent = async {
            let mut offset = offset;
            for source in &sources[file..] {
                self.pour(transfer, source, offset, &mut send).await?;
                offset = 0;
            }
            Ok(())
        };
        tokio::select! {
            // The receiver ends it in the middle.
            answer = &mut last => return verdict(answer?),
            sent = sent => match sent {
                Err(Stop::Lost) => {
                    // Perhaps because it does not want any more, and then it says so.
                    let answer = timeout(TIMEOUT, last).await;
                    return verdict(answer.unwrap_or(Err(Stop::Lost))?);
                }
                sent => sent?,
            }
        }
        let _ = send.finish();
        verdict(last.await?)
    }

    async fn pour(
        &self,
        transfer: &Transfer,
        source: &Source,
        offset: u64,
        send: &mut SendStream,
    ) -> Result<(), Stop> {
        let failed = |why: String| {
            let detail = format!("{}: {why}", source.path.display());
            Stop::End(TransferState::Unreadable, detail)
        };
        let io = |e: std::io::Error| failed(e.to_string());
        let mut file = tokio::fs::File::open(&source.path).await.map_err(io)?;
        let now = file.metadata().await.map_err(io)?;
        let same = now.len() == source.size && now.modified().ok() == source.modified;
        // Its beginning may be there already, and must not get another ending.
        if !same {
            return Err(failed("it has changed".into()));
        }
        file.seek(SeekFrom::Start(offset)).await.map_err(io)?;
        let mut left = file.take(source.size - offset);
        let mut buffer = vec![0; CHUNK];
        while left.limit() > 0 {
            let n = left.read(&mut buffer).await.map_err(io)?;
            if n == 0 {
                return Err(failed("it has changed".into()));
            }
            let sent = send.write_all(&buffer[..n]).await;
            sent.map_err(|_| Stop::Lost)?;
            self.progress(transfer, n);
        }
        Ok(())
    }

    fn progress(&self, transfer: &Transfer, bytes: usize) {
        let mut info = lock(&transfer.info);
        if info.state.is_end() {
            return;
        }
        info.done += bytes as u64;
        let mut told = lock(&transfer.told);
        // A fast one would drown the screen in numbers.
        if told.elapsed() > Duration::from_millis(100) {
            *told = Instant::now();
            self.tell(ShareEvent::Transfer {
                transfer: info.clone(),
            });
        }
    }
}

async fn read_answer(recv: &mut RecvStream) -> Result<FileAnswer, Stop> {
    let answer = read_message(recv, MAX_ANSWER).await;
    answer.map_err(|_| Stop::Lost)
}

fn verdict(answer: FileAnswer) -> Result<(), Stop> {
    let state = match answer.verdict() {
        FileVerdict::Done => return Ok(()),
        FileVerdict::Refused => TransferState::Refused,
        FileVerdict::Cancelled => TransferState::Cancelled,
        FileVerdict::NoSpace => TransferState::NoSpace,
        FileVerdict::Unavailable => TransferState::Unavailable,
        // `Go` with a place that is in none of the files.
        FileVerdict::Failed | FileVerdict::Go => TransferState::NotSaved,
    };
    Err(Stop::End(state, String::new()))
}

/// Receiving files.
impl Share {
    async fn take_files(self: Arc<Self>, peer: String, mut send: SendStream, mut recv: RecvStream) {
        let _ = send.set_priority(LAST);
        let offer = timeout(TIMEOUT, read_message(&mut recv, MAX_OFFER)).await;
        let Ok(Ok(offer)) = offer else {
            return;
        };
        let Some(verdict) = self.receive(&peer, offer, &mut send, &mut recv).await else {
            return;
        };
        let answer = FileAnswer {
            verdict: verdict.into(),
            ..FileAnswer::default()
        };
        let _ = write_message(&mut send, &answer).await;
    }

    /// `None` when the sender comes back, or gave it up.
    async fn receive(
        self: &Arc<Self>,
        peer: &str,
        mut offer: FileOffer,
        send: &mut SendStream,
        recv: &mut RecvStream,
    ) -> Option<FileVerdict> {
        let from_peer = |transfer: &&Arc<Transfer>| {
            let info = lock(&transfer.info);
            info.incoming && info.fingerprint == peer
        };
        let known = lock(&self.transfers)
            .values()
            .find(|t| t.offer == offer.id && from_peer(t))
            .cloned();
        if offer.cancel {
            if let Some(transfer) = known {
                self.end(&transfer, TransferState::Cancelled, String::new());
            }
            return None;
        }
        let transfer = match known {
            Some(transfer) => transfer,
            None => {
                let sizes = offer.files.iter().map(|f| f.size);
                let total = sizes.reduce(|sum, size| sum.saturating_add(size));
                if offer.files.len() > MAX_FILES || total.is_none_or(|total| total == u64::MAX) {
                    return Some(FileVerdict::Refused);
                }
                for file in &mut offer.files {
                    file.name = names::clean(&file.name);
                }
                let asked = lock(&self.transfers)
                    .values()
                    .filter(from_peer)
                    .filter(|t| lock(&t.info).state == TransferState::Asked)
                    .count();
                if asked >= MAX_QUESTIONS || lock(&self.listener).is_none() {
                    return Some(FileVerdict::Unavailable);
                }
                self.add(peer, true, &offer)
            }
        };
        let id = lock(&transfer.info).id;
        let mut streams = transfer.stream.subscribe();
        transfer.stream.send_modify(|count| *count += 1);
        streams.mark_unchanged();
        let mut asking = !transfer.accepted.is_cancelled();
        let taken = async {
            if asking {
                tokio::select! {
                    () = transfer.accepted.cancelled() => asking = false,
                    // Nothing comes before the answer but the end.
                    _ = recv.read_u8() => return Err(Stop::Lost),
                }
            }
            self.save(&transfer, send, recv).await
        };
        let taken = tokio::select! {
            biased;
            () = transfer.ended.cancelled() => Err(Stop::Lost),
            _ = streams.changed() => return None,
            taken = taken => taken,
        };
        match taken {
            Ok(()) => self.end(&transfer, TransferState::Done, String::new()),
            Err(Stop::End(state, detail)) => self.end(&transfer, state, detail),
            // It asks again when it is back.
            Err(Stop::Lost) if asking => {
                self.end(&transfer, TransferState::Cancelled, String::new());
            }
            Err(Stop::Lost) => self.change(&transfer, |info| info.state = TransferState::Paused),
        }
        if asking {
            lock(&self.transfers).remove(&id);
        }
        let state = lock(&transfer.info).state;
        Some(match state {
            TransferState::Done => FileVerdict::Done,
            TransferState::Refused => FileVerdict::Refused,
            TransferState::Cancelled => FileVerdict::Cancelled,
            TransferState::NoSpace => FileVerdict::NoSpace,
            state if state.is_end() => FileVerdict::Failed,
            _ => return None,
        })
    }

    /// Goes on where the last stream stopped.
    async fn save(
        &self,
        transfer: &Transfer,
        send: &mut SendStream,
        recv: &mut RecvStream,
    ) -> Result<(), Stop> {
        let mut arriving = transfer.arriving.lock().await;
        let Arriving {
            files,
            complete,
            part,
        } = &mut *arriving;
        let mut offset = match part {
            Some(part) => part.settle().await.map_err(not_saved)?,
            None => 0,
        };
        let before: u64 = files[..*complete].iter().map(|f| f.1).sum();
        self.change(transfer, |info| {
            (info.state, info.done) = (TransferState::Running, before + offset);
        });
        let go = FileAnswer {
            verdict: FileVerdict::Go.into(),
            file: *complete as u32,
            offset,
        };
        write_message(send, &go).await.map_err(|_| Stop::Lost)?;
        let folder = lock(&self.folder).clone();
        let mut buffer = vec![0; CHUNK];
        while let Some((name, size)) = files.get(*complete) {
            let open = match part {
                Some(part) => part,
                None => part.insert(Part::create(&folder, name).map_err(not_saved)?),
            };
            while offset < *size {
                let wanted = buffer
                    .len()
                    .min((size - offset).try_into().unwrap_or(CHUNK));
                let read = recv.read(&mut buffer[..wanted]).await;
                let n = read.ok().flatten().ok_or(Stop::Lost)?;
                let written = open.file.write_all(&buffer[..n]).await;
                written.map_err(not_saved)?;
                offset += n as u64;
                self.progress(transfer, n);
            }
            if *complete + 1 == files.len() {
                match recv.read(&mut buffer).await {
                    Ok(None) => {}
                    Ok(Some(_)) => {
                        let why = "it is longer than was announced".into();
                        return Err(Stop::End(TransferState::NotSaved, why));
                    }
                    Err(_) => return Err(Stop::Lost),
                }
            }
            open.settle().await.map_err(not_saved)?;
            // Without a pause in between, or a file could be there twice.
            if let Some(part) = part.take() {
                part.finish().map_err(not_saved)?;
            }
            *complete += 1;
            offset = 0;
        }
        Ok(())
    }
}

fn not_saved(error: std::io::Error) -> Stop {
    let state = match error.kind() {
        ErrorKind::StorageFull | ErrorKind::QuotaExceeded => TransferState::NoSpace,
        _ => TransferState::NotSaved,
    };
    Stop::End(state, error.to_string())
}

/// What is copied.
impl Share {
    /// Linked devices that get what is copied here by itself: both sides turned it on.
    fn sharers(&self) -> Vec<String> {
        let peers = self.node.peers().into_iter();
        peers
            .filter(|p| p.connected && p.granted.clipboard && p.allowed.clipboard)
            .map(|p| p.fingerprint)
            .collect()
    }

    /// `None` for anything that is not shared: no text or picture, too long, or a secret.
    pub fn copied(&self, copy: Option<Copied>) {
        let mut taken = lock(&self.taken);
        // Clipboard managers offer again what they find, so more than our own copy comes back.
        if copy.is_some() && taken.as_deref() == copy.as_ref() {
            return;
        }
        *taken = None;
        if let Some(copy) = copy.filter(fits) {
            self.copied.send_replace(Some(copy.into()));
        }
    }

    /// One after the other, so that the last one copied is the last to arrive.
    async fn send_copied(self: Arc<Self>) {
        let mut copied = self.copied.subscribe();
        while copied.changed().await.is_ok() {
            let Some(copy) = copied.borrow_and_update().clone() else {
                continue;
            };
            let mut sends = JoinSet::new();
            for peer in self.sharers() {
                let (share, copy) = (self.clone(), copy.clone());
                sends.spawn(async move { share.send_copy(&peer, &copy).await });
            }
            let long = matches!(*copy, Copied::Picture(_));
            tokio::select! {
                _ = async { while sends.join_next().await.is_some() {} } => {}
                // A new copy does not wait for a picture that nobody wants any more.
                _ = copied.changed(), if long => copied.mark_changed(),
            }
        }
    }

    /// What is in the clipboard of this computer, for its owner who asked for it.
    pub async fn send_clipboard(&self, peer: &str) -> ClipboardSent {
        let read = tokio::task::spawn_blocking(core_input::clipboard::read);
        let Ok(Some(copy)) = read.await else {
            return ClipboardSent::Nothing;
        };
        let old = |link: Link| link.minor < PICTURE_SINCE;
        if matches!(copy, Copied::Picture(_)) && self.node.link(peer).is_some_and(old) {
            return ClipboardSent::TooOld;
        }
        if self.send_copy(peer, &copy).await {
            ClipboardSent::Sent
        } else {
            ClipboardSent::NotSent
        }
    }

    /// Only the other device has to allow it.
    pub async fn send_copy(&self, peer: &str, copy: &Copied) -> bool {
        let link = self.node.link(peer);
        let peers = self.node.peers();
        let mut peers = peers.iter().filter(|p| p.fingerprint == peer);
        let (Some(link), true) = (link, peers.any(|p| p.allowed.clipboard)) else {
            return false;
        };
        if !fits(copy) {
            return false;
        }
        let (kind, bytes, patience) = match copy {
            Copied::Text(text) => (TEXT, text.as_bytes(), TIMEOUT),
            Copied::Picture(_) if link.minor < PICTURE_SINCE => return false,
            Copied::Picture(png) => (PICTURE, &png[..], PICTURE_TIMEOUT),
        };
        let sent = async {
            // Copied and pasted at once, a short one has to win. A long one must not stop the
            // picture.
            let priority = if bytes.len() <= 64 << 10 { 0 } else { LAST };
            let (mut send, mut recv) = link.open_bi(kind, priority).await?;
            send.write_u32(bytes.len() as u32).await?;
            send.write_all(bytes).await?;
            anyhow::Ok(recv.read_u8().await?)
        };
        timeout(patience, sent).await.is_ok_and(|sent| sent.is_ok())
    }

    async fn take_copy(
        self: Arc<Self>,
        peer: String,
        kind: u8,
        mut send: SendStream,
        mut recv: RecvStream,
    ) {
        if !self.node.grants(&peer).clipboard {
            return;
        }
        let picture = kind == PICTURE;
        let copy = async {
            let _alone = if picture {
                Some(self.picture.lock().await)
            } else {
                None
            };
            let len = recv.read_u32().await? as usize;
            let max = if picture { MAX_PICTURE } else { MAX_TEXT };
            ensure!(len <= max, "too long");
            let mut bytes = vec![0; len];
            recv.read_exact(&mut bytes).await?;
            if !picture {
                // As it is told when it comes back, or it would be taken for a new one.
                let text = String::from_utf8(bytes)?.replace("\r\n", "\n");
                return Ok(Copied::Text(text));
            }
            ensure!(is_picture(&bytes), "not a picture");
            Ok(Copied::Picture(bytes))
        };
        let patience = if picture { PICTURE_TIMEOUT } else { TIMEOUT };
        let Ok(Ok(copy)) = timeout(patience, copy).await else {
            return;
        };
        let _in_turn = self.writing.lock().await;
        // Turned off while a long one was on its way.
        if !self.node.grants(&peer).clipboard {
            return;
        }
        let share = self.clone();
        let written = tokio::task::spawn_blocking(move || share.write(peer, copy.into()));
        if written.await.unwrap_or(false) {
            let _ = send.write_u8(1).await;
        }
    }

    fn write(&self, fingerprint: String, copy: Arc<Copied>) -> bool {
        // Before it is written, as the change is told at once.
        let before = lock(&self.taken).replace(copy.clone());
        if before.as_ref() == Some(&copy) || (self.write_copy)(&copy).is_ok() {
            return true;
        }
        *lock(&self.taken) = None;
        self.tell(match Arc::unwrap_or_clone(copy) {
            // Android takes at most a megabyte from an app, in UTF-16, and this is not alone in
            // there.
            Copied::Text(text)
                if cfg!(target_os = "android") && text.encode_utf16().count() > 400_000 =>
            {
                return false;
            }
            Copied::Text(text) => ShareEvent::Text { fingerprint, text },
            // Dart has a way of its own for them only there.
            Copied::Picture(_) if cfg!(not(any(target_os = "android", target_os = "ios"))) => {
                return false;
            }
            Copied::Picture(png) => ShareEvent::Picture { fingerprint, png },
        })
    }
}

fn fits(copy: &Copied) -> bool {
    match copy {
        Copied::Text(text) => text.len() <= MAX_TEXT,
        Copied::Picture(png) => is_picture(png),
    }
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}
