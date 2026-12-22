//! Terminals that outlive the connection they were opened on.
use crate::ACK;
use crate::process::{Control, Output};
use crate::server::{Kept, feed, narrow};
use russh::server::Msg;
use russh::{ChannelMsg, ChannelReadHalf, ChannelWriteHalf};
use std::collections::VecDeque;
use std::sync::{Arc, Mutex, Weak};
use std::time::{Duration, Instant};
use tokio::sync::watch;
use tokio::time::timeout;

/// How much past output a client that comes back can get.
const HISTORY: usize = 4 << 20;
/// How far a connected client may be behind before the program has to wait for it.
const UNACKED: u64 = 1 << 20;

pub struct Lasting {
    pub control: Control,
    state: watch::Sender<State>,
}

#[derive(Default)]
struct State {
    /// The last bytes of the output, up to `end` counted from its start.
    history: VecDeque<u8>,
    end: u64,
    acked: u64,
    code: Option<u32>,
    /// Changes with every client that takes over, so that the one before it lets go.
    owner: u64,
    /// `None` while a client is there.
    left: Option<Instant>,
}

impl Lasting {
    pub fn new(control: Control) -> Arc<Self> {
        let state = State {
            left: Some(Instant::now()),
            ..Default::default()
        };
        Arc::new(Self {
            control,
            state: watch::Sender::new(state),
        })
    }

    pub fn left(&self) -> Option<Instant> {
        self.state.borrow().left
    }

    /// Collects the output until its end, and forgets the terminal when no client has been there
    /// for `keep`.
    pub fn record(
        self: &Arc<Self>,
        output: Output,
        kept: Weak<Mutex<Kept>>,
        key: (String, String),
        keep: Duration,
    ) -> impl Future<Output = ()> + Send + use<> {
        let state = self.state.subscribe();
        // Not to hold on to what `kept` drops.
        let lasting = Arc::downgrade(self);
        async move {
            let expire = async {
                if expired(state.clone(), keep).await
                    && let Some(kept) = kept.upgrade()
                {
                    let mut kept = kept.lock().unwrap();
                    if kept
                        .get(&key)
                        .is_some_and(|l| Arc::as_ptr(l) == lasting.as_ptr())
                    {
                        kept.remove(&key);
                    }
                }
            };
            tokio::join!(collect(&lasting, state.clone(), output), expire);
        }
    }

    /// Shows the terminal to a client from the byte `from` on, until the client goes. `true` if
    /// that client has closed it.
    pub async fn show(
        &self,
        header: &str,
        from: u64,
        mut read: ChannelReadHalf,
        write: ChannelWriteHalf<Msg>,
    ) -> bool {
        let (mut me, mut at) = (0, 0);
        self.state.send_modify(|state| {
            state.owner += 1;
            state.left = None;
            state.acked = from.clamp(state.end - state.history.len() as u64, state.end);
            (me, at) = (state.owner, state.acked);
        });
        let _leave = Leave(&self.state, me);
        let input = async {
            loop {
                match read.wait().await? {
                    ChannelMsg::Data { data } => drop(feed(&self.control, data.into()).await),
                    ChannelMsg::ExtendedData { data, ext: ACK } => {
                        let acked = u64::from_be_bytes(data[..].try_into().ok()?);
                        self.state.send_modify(|state| {
                            if state.owner == me {
                                state.acked = acked.clamp(state.acked, state.end);
                            }
                        });
                    }
                    ChannelMsg::WindowChange {
                        col_width,
                        row_height,
                        ..
                    } => {
                        self.control.resize(narrow(col_width), narrow(row_height));
                    }
                    ChannelMsg::Close => return Some(()),
                    _ => {}
                }
            }
        };
        let output = async {
            let header = format!("{header} {at}\n");
            write.extended_data_bytes(1, header).await.ok()?;
            let mut state = self.state.subscribe();
            loop {
                let data: Vec<u8> = {
                    let news = |s: &State| s.owner != me || s.end > at || s.code.is_some();
                    let state = state.wait_for(news).await.ok()?;
                    if state.owner != me {
                        return None;
                    }
                    let start = state.history.len() - (state.end - at) as usize;
                    state
                        .history
                        .range(start..)
                        .take(32 << 10)
                        .copied()
                        .collect()
                };
                if data.is_empty() {
                    break;
                }
                at += data.len() as u64;
                write.data_bytes(data).await.ok()?;
            }
            let code = self.state.borrow().code?;
            write.exit_status(code).await.ok()?;
            write.eof().await.ok()?;
            // The client closes the channel once it has all of this. Until then it may come back.
            std::future::pending().await
        };
        let closed: Option<()> = tokio::select! { end = input => end, end = output => end };
        closed.is_some() && self.state.borrow().owner == me
    }
}

struct Leave<'a>(&'a watch::Sender<State>, u64);

impl Drop for Leave<'_> {
    fn drop(&mut self) {
        self.0.send_modify(|state| {
            if state.owner == self.1 {
                state.left = Some(Instant::now());
            }
        });
    }
}

async fn collect(lasting: &Weak<Lasting>, mut state: watch::Receiver<State>, mut output: Output) {
    while let Some((_, data)) = output.next().await {
        // While a client is there, the program waits for it. Alone, it runs on, and the oldest
        // output is lost first.
        let room = |s: &State| s.left.is_some() || s.end - s.acked < UNACKED;
        if state.wait_for(room).await.is_err() {
            return;
        }
        let Some(lasting) = lasting.upgrade() else {
            return;
        };
        lasting.state.send_modify(|state| {
            state.end += data.len() as u64;
            state.history.extend(data);
            let excess = state.history.len().saturating_sub(HISTORY);
            state.history.drain(..excess);
        });
    }
    let code = output.code().await;
    if let Some(lasting) = lasting.upgrade() {
        lasting.state.send_modify(|state| state.code = Some(code));
    }
}

/// Resolves when no client has been there for `keep`: `false` if the terminal is gone already.
async fn expired(mut state: watch::Receiver<State>, keep: Duration) -> bool {
    loop {
        if state.wait_for(|s| s.left.is_some()).await.is_err() {
            return false;
        }
        match timeout(keep, state.wait_for(|s| s.left.is_none())).await {
            Ok(Ok(_)) => {}
            Ok(Err(_)) => return false,
            Err(_) => return true,
        }
    }
}
