//! Notifications of a phone on linked devices. The phone hands them out while its owner lets that
//! device read them, and keeps them in memory only while one does.
use crate::api::notices::{NoticeEvent, NoticeInfo};
use anyhow::{ensure, Context, Result};
use core_input::clipboard::picture_size;
use core_net::quinn::{RecvStream, SendStream};
use core_net::{read_message, write_message, Node, Notice, NoticeAsk, NoticeChange};
use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;
use tokio::sync::watch;
use tokio::time::timeout;

#[cfg(all(test, not(any(target_os = "android", target_os = "ios"))))]
mod tests;

/// The first byte of a two-way stream.
pub const NOTICES: u8 = 8;
/// The `PROTOCOL_MINOR` that brought them.
const SINCE: u32 = 3;

/// Of one device, at once.
const MAX_COUNT: usize = 200;
const MAX_LINE: usize = 200;
const MAX_TEXT: usize = 4000;
const MAX_ICON: usize = 32 << 10;
const MAX_ICON_SIDE: u32 = 256;
/// Enough for the longest of all of these in the widest letters.
const MAX_CHANGE: usize = 64 << 10;
const MAX_ASK: usize = 4 * MAX_TEXT + 64;
const TIMEOUT: Duration = Duration::from_secs(10);

type Answer = Box<dyn Fn(&str, &str) -> bool + Send + Sync>;

/// The system whose notifications they are. Both name one by the key it was `posted` with, and say
/// whether it was done.
pub struct Source {
    /// From true on, all that is there and what comes is `posted`, until false.
    pub watch: Box<dyn Fn(bool) + Send + Sync>,
    pub dismiss: Box<dyn Fn(&str) -> bool + Send + Sync>,
    pub answer: Answer,
}

pub struct Notices {
    node: Node,
    /// `None` where no other device can read them.
    source: Option<Source>,
    board: Mutex<Board>,
    changed: watch::Sender<()>,
}

/// What is there while somebody watches.
#[derive(Default)]
struct Board {
    watchers: usize,
    /// By `Notice::id`.
    entries: BTreeMap<u64, Posted>,
    versions: u64,
}

struct Posted {
    key: String,
    version: u64,
    notice: Notice,
}

/// The same for the same key, so that a link that comes back finds the ones shown before.
fn id(key: &str) -> u64 {
    let hash = ring::digest::digest(&ring::digest::SHA256, key.as_bytes());
    let start = hash.as_ref().first_chunk().copied().unwrap_or_default();
    u64::from_be_bytes(start).max(1)
}

impl Notices {
    pub fn new(node: Node, source: Option<Source>) -> Arc<Self> {
        Arc::new(Self {
            node,
            source,
            board: Mutex::default(),
            changed: watch::Sender::default(),
        })
    }

    fn board(&self) -> MutexGuard<'_, Board> {
        self.board.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// `notice` needs no `id`.
    #[cfg_attr(not(target_os = "android"), allow(dead_code))]
    pub fn posted(&self, key: String, mut notice: Notice) {
        let mut board = self.board();
        if board.watchers == 0 {
            return;
        }
        let id = id(&key);
        notice.id = id;
        clean(&mut notice);
        board.versions += 1;
        let version = board.versions;
        let entry = Posted {
            key,
            version,
            notice,
        };
        board.entries.insert(id, entry);
        if board.entries.len() > MAX_COUNT {
            let oldest = board.entries.iter().min_by_key(|(_, e)| e.version);
            if let Some(oldest) = oldest.map(|(id, _)| *id) {
                board.entries.remove(&oldest);
            }
        }
        drop(board);
        self.changed.send_replace(());
    }

    #[cfg_attr(not(target_os = "android"), allow(dead_code))]
    pub fn removed(&self, key: &str) {
        self.board().entries.remove(&id(key));
        self.changed.send_replace(());
    }

    pub async fn take(self: Arc<Self>, peer: String, mut send: SendStream, mut recv: RecvStream) {
        let mut grants = self.node.watch_grants(&peer);
        let ask = timeout(TIMEOUT, read_message::<NoticeAsk>(&mut recv, MAX_ASK));
        let (Ok(Ok(ask)), Some(_)) = (ask.await, &self.source) else {
            return;
        };
        if !self.node.grants(&peer).notices {
            return;
        }
        if ask.id == 0 {
            tokio::select! {
                biased;
                _ = grants.wait_for(|grants| !grants.notices) => {}
                _ = send.stopped() => {}
                _ = self.tell(&mut send) => {}
            }
        } else {
            let done = tokio::task::spawn_blocking(move || self.act(ask));
            let _ = send.write_all(&[done.await.unwrap_or(false).into()]).await;
        }
    }

    fn act(&self, ask: NoticeAsk) -> bool {
        let board = self.board();
        let (Some(entry), Some(source)) = (board.entries.get(&ask.id), &self.source) else {
            return false;
        };
        let (key, notice) = (entry.key.clone(), &entry.notice);
        let (can_answer, can_dismiss) = (notice.can_answer, notice.can_dismiss);
        // The system may tell of the change before it returns.
        drop(board);
        match ask.answer {
            Some(text) if can_answer && !text.is_empty() && text.chars().count() <= MAX_TEXT => {
                (source.answer)(&key, &text)
            }
            None if can_dismiss => (source.dismiss)(&key),
            _ => false,
        }
    }

    /// Only what is new since the last look, however much happened in between.
    async fn tell(&self, send: &mut SendStream) -> Result<()> {
        // What was there before is no news.
        let before = self.board().versions;
        let _watching = Watching::new(self);
        let mut changed = self.changed.subscribe();
        let mut told = BTreeMap::new();
        loop {
            changed.mark_unchanged();
            for change in self.changes(&mut told, before) {
                write_message(send, &change).await?;
            }
            changed.changed().await?;
        }
    }

    /// `told` holds the version of each that the other side has. Up to `before` they are no news.
    fn changes(&self, told: &mut BTreeMap<u64, u64>, before: u64) -> Vec<NoticeChange> {
        let board = self.board();
        let mut changes = vec![];
        told.retain(|id, _| {
            let there = board.entries.contains_key(id);
            if !there {
                changes.push(NoticeChange {
                    shown: None,
                    gone: *id,
                });
            }
            there
        });
        for (id, entry) in &board.entries {
            if told.insert(*id, entry.version) != Some(entry.version) {
                let mut notice = entry.notice.clone();
                notice.alert &= entry.version > before;
                changes.push(NoticeChange {
                    shown: Some(notice),
                    gone: 0,
                });
            }
        }
        changes
    }

    /// Tells what happens to the notifications of `peer`, until the link or its owner ends it, or
    /// `tell` gives false.
    pub async fn watch(&self, peer: &str, tell: impl Fn(NoticeEvent) -> bool) -> Result<()> {
        let link = self.node.link(peer).filter(|link| link.minor >= SINCE);
        let link = link.context("not linked")?;
        let (mut send, mut recv) = link.open_bi(NOTICES, 0).await?;
        write_message(&mut send, &NoticeAsk::default()).await?;
        let mut there = BTreeSet::new();
        loop {
            let change: NoticeChange = read_message(&mut recv, MAX_CHANGE).await?;
            let event = match change.shown {
                Some(mut notice) => {
                    clean(&mut notice);
                    there.insert(notice.id);
                    ensure!(there.len() <= 2 * MAX_COUNT, "too many notifications");
                    NoticeEvent::Shown {
                        notice: NoticeInfo::from(notice),
                    }
                }
                None => {
                    there.remove(&change.gone);
                    NoticeEvent::Gone {
                        id: format!("{:016x}", change.gone),
                    }
                }
            };
            ensure!(tell(event), "nobody listens");
        }
    }

    /// `watch`, and a computer shows the new ones as its own, too.
    pub async fn watch_here(
        &self,
        peer: &str,
        tell: impl Fn(NoticeEvent) -> bool + Send + Sync + 'static,
    ) -> Result<()> {
        #[cfg(not(any(windows, target_os = "linux")))]
        return self.watch(peer, tell).await;
        #[cfg(any(windows, target_os = "linux"))]
        {
            use crate::toast::{self, Toast};
            let peers = self.node.peers();
            let from = peers.into_iter().find(|p| p.fingerprint == peer);
            let from = from.context("not paired")?.name;
            let tell = Arc::new(tell);
            // Windows may keep what it calls for longer than this.
            let clicked = Arc::downgrade(&tell);
            let opened = move || {
                if let Some(tell) = clicked.upgrade() {
                    tell(NoticeEvent::Opened);
                }
            };
            let (toasts, shown) = tokio::sync::mpsc::unbounded_channel();
            let show = async {
                // Without them there is still the list in the app.
                let _ = toast::run(peer, &from, shown, opened).await;
                std::future::pending::<()>().await
            };
            let watch = self.watch(peer, |event| {
                match &event {
                    NoticeEvent::Shown { notice } if notice.alert => {
                        let _ = toasts.send(Toast::Show(notice.clone()));
                    }
                    NoticeEvent::Gone { id } => drop(toasts.send(Toast::Hide(id.clone()))),
                    _ => {}
                }
                tell(event)
            });
            tokio::select! {
                ended = watch => ended,
                () = show => Ok(()),
            }
        }
    }

    /// Dismisses one of `peer`, or answers it. False when it was not done.
    pub async fn ask(&self, peer: &str, id: &str, answer: Option<String>) -> Result<bool> {
        let link = self.node.link(peer).context("not linked")?;
        let id = u64::from_str_radix(id, 16)?;
        ensure!(id != 0, "no notification");
        let ask = NoticeAsk { id, answer };
        let asked = async {
            let (mut send, mut recv) = link.open_bi(NOTICES, 0).await?;
            write_message(&mut send, &ask).await?;
            let mut done = [0];
            recv.read_exact(&mut done).await?;
            anyhow::Ok(done == [1])
        };
        timeout(TIMEOUT, asked).await?
    }
}

struct Watching<'a>(&'a Notices);

impl<'a> Watching<'a> {
    fn new(notices: &'a Notices) -> Self {
        notices.count(1);
        Self(notices)
    }
}

impl Drop for Watching<'_> {
    fn drop(&mut self) {
        self.0.count(-1);
    }
}

impl Notices {
    fn count(&self, change: isize) {
        let mut board = self.board();
        let before = board.watchers;
        board.watchers = before.saturating_add_signed(change);
        let (was, is) = (before > 0, board.watchers > 0);
        if !is {
            board.entries.clear();
        }
        // While it is locked, so that the last call is the true one.
        if let Some(source) = self.source.as_ref().filter(|_| was != is) {
            (source.watch)(is);
        }
    }
}

/// Safe to show, whoever made it.
fn clean(notice: &mut Notice) {
    for line in [&mut notice.app, &mut notice.title] {
        *line = tidy(line, MAX_LINE).replace('\n', " ");
    }
    notice.text = tidy(&notice.text, MAX_TEXT);
    let small = picture_size(&notice.icon)
        .is_some_and(|(width, height)| width.max(height) <= MAX_ICON_SIDE);
    if notice.icon.len() > MAX_ICON || !small {
        notice.icon.clear();
    }
}

fn tidy(text: &str, max: usize) -> String {
    // These change the order of the letters around them.
    let hidden = |c: &char| matches!(c, '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}');
    let shown = |c: &char| (*c == '\n' || !c.is_control()) && !hidden(c);
    text.trim().chars().filter(shown).take(max).collect()
}
