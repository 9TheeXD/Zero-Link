//! What `core_guard` needs from a view: carries the sealed input of the viewer to the helper of this PC,
//! and on the viewer's side seals it.
#[cfg(windows)]
use crate::screen::lock;
use crate::screen::{may_control, Screen, Shown, BLOCKED};
use anyhow::{ensure, Context, Result};
use core_guard::seal::{Order, Sealer, MAX, OFFER};
use core_guard::Ask;
use core_input::Input;
use core_media::stream::CONTROL_PRIORITY;
#[cfg(windows)]
use core_media::windows::elsewhere::{Elsewhere, News};
use core_net::quinn::{RecvStream, SendStream};
use core_net::{Link, Node};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::sync::mpsc;
use tokio::time::{sleep, timeout};

/// From the sharer: the offer of its helper, then the number (u32) of the protected screen that is on
/// there at every change, 0 for none.
pub const PROTECTED: u8 = 12;
/// From the viewer: the view (u64), the answer to the offer, then every sealed `Order`, each after its
/// size (u16).
pub const SEALED: u8 = 13;
const PRIORITY: i32 = 30;
const PATIENCE: Duration = Duration::from_secs(10);
const TRY_AGAIN: Duration = Duration::from_secs(5);

/// Only Windows has a helper.
#[cfg_attr(not(windows), allow(dead_code))]
#[derive(Debug)]
pub(crate) enum Told {
    Offer([u8; OFFER]),
    Protected(u32),
    Blocked,
}

pub(crate) trait Guard: Send + Sync {
    /// For a view of `peer`, if it is one of the devices that may. `shown` is the display it sees.
    fn door(&self, peer: &str, shown: &Shown) -> Option<Arc<dyn Door>>;
}

pub(crate) trait Door: Send + Sync {
    /// Starts a helper, which ends when the last sender of `asked` is gone. It blocks. `told` is dropped
    /// when the helper ends.
    fn open(
        &self,
        ask: mpsc::WeakSender<Ask>,
        asked: mpsc::Receiver<Ask>,
        told: mpsc::UnboundedSender<Told>,
    ) -> Result<()>;
}

/// The side of the PC, for one view: a helper is there while the viewer may control it.
pub(crate) async fn serve(
    screen: Arc<Screen>,
    link: Link,
    door: Arc<dyn Door>,
    mut streams: mpsc::Receiver<RecvStream>,
    seen: Arc<AtomicBool>,
) {
    let mut grants = screen.node.watch_grants(&link.peer);
    while grants.wait_for(may_control).await.is_ok() {
        tokio::select! {
            _ = grants.wait_for(|g| !may_control(g)) => {}
            _ = relay(&link, &door, &mut streams, &seen) => {}
        }
        sleep(TRY_AGAIN).await;
    }
}

async fn relay(
    link: &Link,
    door: &Arc<dyn Door>,
    streams: &mut mpsc::Receiver<RecvStream>,
    seen: &AtomicBool,
) -> Result<()> {
    let (tell, mut told) = mpsc::unbounded_channel();
    let (ask, asked) = mpsc::channel(64);
    let (opening, weak) = (door.clone(), ask.downgrade());
    tokio::task::spawn_blocking(move || opening.open(weak, asked, tell)).await??;
    let offer = timeout(PATIENCE, told.recv()).await?;
    let Some(Told::Offer(offer)) = offer else {
        anyhow::bail!("the helper is gone");
    };
    let mut news = link.open(PROTECTED, CONTROL_PRIORITY).await?;
    news.write_all(&offer).await?;
    let sealed = async {
        let mut stream = timeout(PATIENCE, streams.recv())
            .await?
            .context("the view is over")?;
        ask.send(Ask::Hello(read(&mut stream).await?)).await?;
        loop {
            let order = read(&mut stream).await?;
            // As with other input: not before there is a picture. None can be left out.
            while !seen.load(Relaxed) {
                sleep(Duration::from_millis(5)).await;
            }
            ask.send(Ask::Order(order)).await?;
        }
    };
    let telling = async {
        let mut blocked: Option<Instant> = None;
        while let Some(told) = told.recv().await {
            match told {
                Told::Protected(number) => news.write_u32(number).await?,
                Told::Blocked if blocked.is_none_or(|b| b.elapsed().as_secs() >= 1) => {
                    blocked = Some(Instant::now());
                    let _ = link.open(BLOCKED, CONTROL_PRIORITY).await;
                }
                Told::Blocked => {}
                Told::Offer(_) => {}
            }
        }
        Ok(())
    };
    tokio::select! {
        result = sealed => result,
        result = telling => result,
    }
}

async fn read(stream: &mut RecvStream) -> Result<Vec<u8>> {
    let size = usize::from(stream.read_u16().await?);
    ensure!(size <= MAX, "{size} bytes");
    let mut bytes = vec![0; size];
    stream.read_exact(&mut bytes).await?;
    Ok(bytes)
}

async fn write(stream: &mut SendStream, bytes: &[u8]) -> Result<()> {
    let size = u16::try_from(bytes.len())?.to_be_bytes();
    Ok(stream.write_all(&[&size, bytes].concat()).await?)
}

/// The side of the viewer, once the other device offered it.
pub(crate) struct Sealing {
    sealer: Sealer,
    stream: SendStream,
}

impl Sealing {
    /// What follows in `offer` are the numbers of `PROTECTED`.
    pub async fn answer(
        node: &Node,
        link: &Link,
        view: u64,
        offer: &mut RecvStream,
    ) -> Result<Self> {
        let mut key = [0; OFFER];
        timeout(PATIENCE, offer.read_exact(&mut key)).await??;
        let (hello, sealer) = Sealer::answer(&key, &link.peer, |message| node.sign(message))?;
        let mut stream = link.open(SEALED, PRIORITY).await?;
        stream.write_u64(view).await?;
        write(&mut stream, &hello).await?;
        Ok(Self { sealer, stream })
    }

    pub async fn send(&mut self, agreed: u32, display: String, input: Input) -> Result<()> {
        let order = Order {
            agreed,
            display,
            input,
        };
        let sealed = self.sealer.seal(&order)?;
        write(&mut self.stream, &sealed).await
    }
}

/// The doors of this PC.
#[cfg(windows)]
#[derive(Default)]
pub(crate) struct Windows(std::sync::Mutex<Vec<std::sync::Weak<WindowsDoor>>>);

#[cfg(windows)]
pub(crate) struct WindowsDoor {
    shown: Shown,
    news: Arc<std::sync::Mutex<std::sync::mpsc::Receiver<News>>>,
    tell_news: std::sync::mpsc::Sender<News>,
    /// To the helper that is there now.
    ask: std::sync::Mutex<Option<mpsc::WeakSender<Ask>>>,
}

#[cfg(windows)]
impl Windows {
    /// Shows `display`, which one device views at a time, while Windows keeps it from this app.
    pub fn elsewhere(&self, display: &str) -> Option<Box<dyn Elsewhere>> {
        let doors = lock(&self.0);
        let mut doors = doors.iter().filter_map(std::sync::Weak::upgrade);
        let door = doors.find(|door| *lock(&door.shown) == display)?;
        let news = door.news.clone();
        let ask = move |ask| {
            let helper = lock(&door.ask).as_ref().and_then(mpsc::WeakSender::upgrade);
            if let Some(helper) = helper {
                // One that is lost for want of room is said again.
                let _ = helper.try_send(ask);
            }
        };
        Some(Box::new(core_guard::door::Seen::new(news, ask)))
    }
}

#[cfg(windows)]
impl Guard for Arc<Windows> {
    fn door(&self, peer: &str, shown: &Shown) -> Option<Arc<dyn Door>> {
        let allowed = core_guard::setup::state().ok()??;
        if !allowed.has(peer) {
            return None;
        }
        let (tell_news, news) = std::sync::mpsc::channel();
        let door = Arc::new(WindowsDoor {
            shown: shown.clone(),
            news: Arc::new(news.into()),
            tell_news,
            ask: Default::default(),
        });
        let mut doors = lock(&self.0);
        doors.retain(|door| door.strong_count() > 0);
        doors.push(Arc::downgrade(&door));
        Some(door)
    }
}

#[cfg(windows)]
impl Door for WindowsDoor {
    fn open(
        &self,
        ask: mpsc::WeakSender<Ask>,
        mut asked: mpsc::Receiver<Ask>,
        told: mpsc::UnboundedSender<Told>,
    ) -> Result<()> {
        use core_guard::Tell;
        *lock(&self.ask) = Some(ask.clone());
        // What is still queued when it ends must not be typed.
        let asked =
            std::iter::from_fn(move || asked.blocking_recv().filter(|_| ask.strong_count() > 0));
        core_guard::door::open(asked, self.tell_news.clone(), move |tell| {
            let _ = match tell {
                Tell::Offer(offer) => told.send(Told::Offer(offer)),
                Tell::Protected(number) => told.send(Told::Protected(number)),
                Tell::Blocked => told.send(Told::Blocked),
                Tell::News(_) => return,
            };
        })
    }
}
