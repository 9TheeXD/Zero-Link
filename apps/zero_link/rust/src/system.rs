//! Media, volumes, load and power of a computer, for the linked devices that its owner lets.
// Phones and tablets only ask.
#![cfg_attr(any(target_os = "android", target_os = "ios"), allow(dead_code))]
use anyhow::{bail, ensure, Context, Result};
use core_net::prost::Message;
use core_net::proto::{MediaAct, MediaAsk, MediaState, SystemAct, SystemAsk, SystemState};
use core_net::proto::{NetworkCards, Outcome};
use core_net::quinn::{RecvStream, SendStream};
use core_net::{read_message, write_message, Event, Grants, Node};
use std::future::Future;
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::{Notify, Semaphore};
use tokio::time::{sleep, timeout};

#[cfg(test)]
mod tests;

pub const MEDIA: u8 = 6;
pub const SYSTEM: u8 = 7;

const MAX_ASK: usize = 4 << 10;
const MAX_ANSWER: usize = 256 << 10;
const MAX_CARDS: usize = 8;
pub const TIMEOUT: Duration = Duration::from_secs(10);
const EVERY: Duration = Duration::from_secs(1);
/// Of all devices together. Each costs a little work every second.
const MAX_WATCHERS: usize = 8;

type Meter = Box<dyn FnMut() -> SystemState + Send>;

/// What the OS does.
pub trait Computer: Send + Sync + 'static {
    fn media(&self) -> impl Future<Output = MediaState> + Send;
    fn act(&self, act: MediaAct) -> impl Future<Output = Result<()>> + Send;
    /// Blocks a little each time.
    fn meter(&self) -> impl Future<Output = Meter> + Send;
    fn cards(&self) -> Vec<[u8; 6]>;
    fn power(&self, act: SystemAct) -> impl Future<Output = Result<()>> + Send;
}

pub struct This;

#[cfg(any(windows, target_os = "linux"))]
impl Computer for This {
    fn media(&self) -> impl Future<Output = MediaState> + Send {
        core_system::media()
    }

    fn act(&self, act: MediaAct) -> impl Future<Output = Result<()>> + Send {
        core_system::act(act)
    }

    async fn meter(&self) -> Meter {
        let mut meter = core_system::Meter::new().await;
        Box::new(move || meter.read())
    }

    fn cards(&self) -> Vec<[u8; 6]> {
        core_system::cards()
    }

    fn power(&self, act: SystemAct) -> impl Future<Output = Result<()>> + Send {
        core_system::power(act)
    }
}

pub struct Served<C> {
    node: Node,
    computer: C,
    /// Something was changed for a device, which all should see at once.
    acted: Notify,
    watchers: Semaphore,
}

impl<C: Computer> Served<C> {
    pub fn new(node: Node, computer: C) -> Arc<Self> {
        Arc::new(Self {
            node,
            computer,
            acted: Notify::new(),
            watchers: Semaphore::new(MAX_WATCHERS),
        })
    }

    /// For streams of the kinds `MEDIA` and `SYSTEM`. Dropping one refuses it.
    pub async fn take(
        self: Arc<Self>,
        peer: String,
        kind: u8,
        mut send: SendStream,
        mut recv: RecvStream,
    ) {
        let may: fn(&Grants) -> bool = match kind {
            MEDIA => |grants| grants.media,
            _ => |grants| grants.system,
        };
        let mut grants = self.node.watch_grants(&peer);
        let serving = async {
            if kind == MEDIA {
                self.media(&mut send, &mut recv).await
            } else {
                self.system(&mut send, &mut recv).await
            }
        };
        tokio::select! {
            biased;
            _ = grants.wait_for(|grants| !may(grants)) => {}
            _ = serving => {}
        }
    }

    async fn media(&self, send: &mut SendStream, recv: &mut RecvStream) -> Result<()> {
        let ask: MediaAsk = timeout(TIMEOUT, read_message(recv, MAX_ASK)).await??;
        if let Some(act) = ask.act {
            let done = self.computer.act(act).await;
            answer(send, done).await?;
            // Programs take a moment to do it.
            sleep(Duration::from_millis(150)).await;
            self.acted.notify_waiters();
            return Ok(());
        }
        let _watcher = self.watchers.try_acquire()?;
        let watch = async {
            loop {
                let acted = self.acted.notified();
                write_message(send, &self.computer.media().await).await?;
                let _ = timeout(EVERY, acted).await;
            }
        };
        until_gone(recv, watch).await
    }

    async fn system(&self, send: &mut SendStream, recv: &mut RecvStream) -> Result<()> {
        let ask: SystemAsk = timeout(TIMEOUT, read_message(recv, MAX_ASK)).await??;
        match ask.act() {
            SystemAct::Unknown => bail!("from a newer version"),
            SystemAct::Watch => {}
            SystemAct::Cards => {
                let macs = self.computer.cards().into_iter();
                let macs = macs.take(MAX_CARDS).map(Into::into).collect();
                write_message(send, &NetworkCards { macs }).await?;
                return Ok(send.finish()?);
            }
            act => {
                let done = self.computer.power(act).await;
                return answer(send, done).await;
            }
        }
        let _watcher = self.watchers.try_acquire()?;
        let watch = async {
            let mut meter = self.computer.meter().await;
            // Loads need some time to look back on.
            sleep(EVERY / 4).await;
            loop {
                let read = tokio::task::spawn_blocking(move || (meter(), meter));
                let state;
                (state, meter) = read.await?;
                write_message(send, &state).await?;
                sleep(EVERY).await;
            }
        };
        until_gone(recv, watch).await
    }
}

/// Whoever watches says nothing more until it ends the stream.
pub async fn until_gone(
    recv: &mut RecvStream,
    watch: impl Future<Output = Result<()>>,
) -> Result<()> {
    let mut nothing = [0];
    tokio::select! {
        _ = recv.read(&mut nothing) => Ok(()),
        watched = watch => watched,
    }
}

pub async fn answer(send: &mut SendStream, done: Result<()>) -> Result<()> {
    let error = done.err().map(|e| format!("{e:#}")).unwrap_or_default();
    write_message(send, &Outcome { error }).await?;
    Ok(send.finish()?)
}

/// Asks a linked computer. The answers follow on the second half.
async fn ask(
    node: &Node,
    peer: &str,
    kind: u8,
    ask: &impl Message,
) -> Result<(SendStream, RecvStream)> {
    let link = node.link(peer).context("not linked")?;
    // Before video: these are small, and a key press should be felt.
    let (mut send, recv) = link.open_bi(kind, i32::MAX).await?;
    write_message(&mut send, ask).await?;
    Ok((send, recv))
}

/// Tells `told` about every second, until it answers false or the stream ends.
pub async fn watch<M: Message + Default>(
    node: &Node,
    peer: &str,
    kind: u8,
    asked: impl Message,
    told: impl Fn(M) -> bool,
) -> Result<()> {
    let (_send, mut recv) = ask(node, peer, kind, &asked).await?;
    while told(read_message(&mut recv, MAX_ANSWER).await?) {}
    Ok(())
}

pub async fn watch_media(node: &Node, peer: &str, told: impl Fn(MediaState) -> bool) -> Result<()> {
    watch(node, peer, MEDIA, MediaAsk { act: None }, told).await
}

pub async fn watch_system(
    node: &Node,
    peer: &str,
    told: impl Fn(SystemState) -> bool,
) -> Result<()> {
    let act = SystemAct::Watch.into();
    watch(node, peer, SYSTEM, SystemAsk { act }, told).await
}

pub async fn once<M: Message + Default>(
    node: &Node,
    peer: &str,
    kind: u8,
    asked: impl Message,
) -> Result<M> {
    let answer = async {
        let (_send, mut recv) = ask(node, peer, kind, &asked).await?;
        read_message(&mut recv, MAX_ANSWER).await
    };
    timeout(TIMEOUT, answer).await?
}

pub async fn act(node: &Node, peer: &str, act: MediaAct) -> Result<()> {
    let ask = MediaAsk { act: Some(act) };
    let done: Outcome = once(node, peer, MEDIA, ask).await?;
    ensure!(done.error.is_empty(), done.error);
    Ok(())
}

pub async fn power(node: &Node, peer: &str, act: SystemAct) -> Result<()> {
    let ask = SystemAsk { act: act.into() };
    let done: Outcome = match once(node, peer, SYSTEM, ask).await {
        // It was quicker than its answer.
        Err(_) if act != SystemAct::Lock && node.link(peer).is_none() => return Ok(()),
        done => done?,
    };
    ensure!(done.error.is_empty(), done.error);
    Ok(())
}

/// Remembers how to wake a computer for as long as it lets this device do so.
pub async fn learn(node: Node, event: Event) -> Result<()> {
    // Just connected, it has not said yet what it allows.
    let known = matches!(event, Event::Changed(_));
    let (Event::Connected(peer) | Event::Changed(peer)) = event else {
        return Ok(());
    };
    if !peer.connected || !peer.allowed.system {
        if peer.connected && known && peer.wakes {
            node.set_cards(&peer.fingerprint, vec![])?;
        }
        return Ok(());
    }
    let act = SystemAct::Cards.into();
    let peer = peer.fingerprint;
    let cards: NetworkCards = once(&node, &peer, SYSTEM, SystemAsk { act }).await?;
    let cards = cards.macs.into_iter().filter_map(|mac| mac.try_into().ok());
    node.set_cards(&peer, cards.take(MAX_CARDS).collect())
}
