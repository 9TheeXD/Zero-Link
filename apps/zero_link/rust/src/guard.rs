//! What `core_guard` needs from a view: carries the sealed input of the viewer to the helper of this PC,
//! and on the viewer's side seals it.
use crate::screen::{lock, may_control, Screen, Shown, Update};
use anyhow::{ensure, Context, Result};
use core_guard::seal::{Order, Sealer, MAX, OFFER};
use core_input::Input;
use core_media::stream::CONTROL_PRIORITY;
use core_net::quinn::{RecvStream, SendStream};
use core_net::{Link, Node};
use std::future::Future;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::Arc;
use std::time::Duration;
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

#[derive(Debug)]
pub(crate) enum Told {
    Offer([u8; OFFER]),
    Protected(u32),
    Blocked,
}

pub(crate) enum Ask {
    Hello(Vec<u8>),
    Order(Vec<u8>),
}

/// False once the helper is gone. Dropping it ends the helper.
pub(crate) type Asking = Box<dyn Fn(Ask) -> bool + Send + Sync>;

pub(crate) trait Guard: Send + Sync {
    /// For a view of `peer`, if it is one of the devices that may. `shown` is the display it sees.
    fn door(&self, peer: &str, shown: &Shown) -> Option<Arc<dyn Door>>;
}

pub(crate) trait Door: Send + Sync {
    /// Starts a helper. It blocks. `told` is dropped when the helper ends.
    fn open(&self, told: mpsc::UnboundedSender<Told>) -> Result<Asking>;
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
    let opening = door.clone();
    let ask = tokio::task::spawn_blocking(move || opening.open(tell)).await??;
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
        ensure!(ask(Ask::Hello(read(&mut stream).await?)), "gone");
        loop {
            let order = read(&mut stream).await?;
            // As with other input: not before there is a picture. None can be left out.
            while !seen.load(Relaxed) {
                sleep(Duration::from_millis(5)).await;
            }
            ensure!(ask(Ask::Order(order)), "gone");
        }
    };
    let telling = async {
        while let Some(told) = told.recv().await {
            match told {
                Told::Protected(number) => news.write_u32(number).await?,
                Told::Blocked => {
                    let _ = link.open(crate::screen::BLOCKED, CONTROL_PRIORITY).await;
                }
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
    news: RecvStream,
}

impl Sealing {
    pub async fn answer(node: &Node, link: &Link, view: u64, mut news: RecvStream) -> Result<Self> {
        let mut offer = [0; OFFER];
        timeout(PATIENCE, news.read_exact(&mut offer)).await??;
        let (hello, sealer) = Sealer::answer(&offer, &link.peer, |message| node.sign(message))?;
        let mut stream = link.open(SEALED, PRIORITY).await?;
        stream.write_u64(view).await?;
        write(&mut stream, &hello).await?;
        Ok(Self {
            sealer,
            stream,
            news,
        })
    }

    /// The next number of `PROTECTED`. Safe to cancel only between them, so it is kept over an `&mut`.
    pub fn number(&mut self) -> impl Future<Output = Result<u32>> + '_ {
        let mut bytes = [0; 4];
        async move {
            self.news.read_exact(&mut bytes).await?;
            Ok(u32::from_be_bytes(bytes))
        }
    }

    pub async fn send(&mut self, agreed: &AtomicU32, shown: &Shown, input: Input) -> Result<()> {
        let order = Order {
            agreed: agreed.load(Relaxed),
            display: lock(shown).clone(),
            input,
        };
        let sealed = self.sealer.seal(&order)?;
        write(&mut self.stream, &sealed).await
    }
}
