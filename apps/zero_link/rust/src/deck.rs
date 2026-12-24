//! What the buttons of a deck do on a linked computer, and which program is in front there.
// Phones and tablets only ask.
#![cfg_attr(any(target_os = "android", target_os = "ios"), allow(dead_code))]
use crate::system::{answer, once, until_gone, watch, watch_media, watch_system, TIMEOUT};
use anyhow::{ensure, Context, Result};
use core_input::{Input, MAX_TEXT};
use core_net::proto::SystemState;
use core_net::proto::{DeckAct, DeckAsk, FrontProgram, MediaState, OpenThere, Outcome, Part};
use core_net::quinn::{RecvStream, SendStream};
use core_net::{read_message, write_message, Grants, Node};
use rhai::{Dynamic, Map};
use script::Read;
use std::future::{pending, Future};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;
use tokio::sync::Semaphore;
use tokio::time::{sleep, timeout};

pub mod script;
#[cfg(all(test, not(any(target_os = "android", target_os = "ios"))))]
mod tests;

pub const DECK: u8 = 10;

/// Enough for a text or a program with its arguments, each of `MAX_TEXT`.
const MAX_ASK: usize = 16 << 10;
const MAX_KEYS: usize = 8;
const MAX_NAME: usize = 200;
/// Of all devices together.
const MAX_WATCHERS: usize = 8;
const LOOK: Duration = Duration::from_millis(300);

/// Asks which program has the focus. None once nothing tells any more.
type Front = Box<dyn FnMut() -> Option<String> + Send>;

/// What the OS does.
pub trait Desk: Send + Sync + 'static {
    /// One after the other. Nothing stays held.
    fn input(&self, inputs: Vec<Input>) -> impl Future<Output = Result<()>> + Send;
    fn open(&self, what: &OpenThere) -> impl Future<Output = Result<()>> + Send;
    /// None where the system does not tell.
    fn front(&self) -> impl Future<Output = Option<Front>> + Send;
}

pub struct Served<D> {
    node: Node,
    desk: D,
    watchers: Semaphore,
}

impl<D: Desk> Served<D> {
    pub fn new(node: Node, desk: D) -> Arc<Self> {
        Arc::new(Self {
            node,
            desk,
            watchers: Semaphore::new(MAX_WATCHERS),
        })
    }

    /// For streams of the kind `DECK`. Dropping one refuses it.
    pub async fn take(self: Arc<Self>, peer: String, mut send: SendStream, mut recv: RecvStream) {
        let ask = timeout(TIMEOUT, read_message(&mut recv, MAX_ASK)).await;
        let Ok(Ok(DeckAsk { act: Some(act) })) = ask else {
            return;
        };
        let may: fn(&Grants) -> bool = match act {
            DeckAct::Keys(_) | DeckAct::Text(_) => |grants| grants.control,
            // Whoever opens any program can do there what a terminal can.
            DeckAct::Open(_) => |grants| grants.terminal,
            DeckAct::Watch(()) => |grants| grants.system,
        };
        let mut grants = self.node.watch_grants(&peer);
        let serving = async {
            let done = match act {
                DeckAct::Watch(()) => return self.watch(&mut send, &mut recv).await,
                DeckAct::Keys(keys) => self.press(keys.usages).await,
                DeckAct::Text(text) => self.desk.input(vec![Input::Text(text)]).await,
                DeckAct::Open(what) => self.open(what).await,
            };
            answer(&mut send, done).await
        };
        tokio::select! {
            biased;
            _ = grants.wait_for(|grants| !may(grants)) => {}
            _ = serving => {}
        }
    }

    async fn press(&self, usages: Vec<u32>) -> Result<()> {
        ensure!(usages.len() <= MAX_KEYS, "too many keys");
        let down = |usage: u32| {
            let usage = usage.try_into()?;
            Ok(Input::Key { usage, down: true })
        };
        let keys: Result<_> = usages.into_iter().map(down).collect();
        self.desk.input(keys?).await
    }

    async fn open(&self, what: OpenThere) -> Result<()> {
        ensure!(what.what.len() <= MAX_TEXT, "too long");
        ensure!(what.arguments.len() <= MAX_TEXT, "too long");
        // Windows may be asking somebody there first, and then this has done what it can.
        let opened = timeout(TIMEOUT * 3 / 4, self.desk.open(&what)).await;
        opened.unwrap_or(Ok(()))
    }

    async fn watch(&self, send: &mut SendStream, recv: &mut RecvStream) -> Result<()> {
        let _watcher = self.watchers.try_acquire()?;
        let watch = async {
            let Some(mut front) = self.desk.front().await else {
                let unknown = FrontProgram {
                    unknown: true,
                    ..FrontProgram::default()
                };
                write_message(send, &unknown).await?;
                return pending().await;
            };
            let mut told = None;
            loop {
                let read = tokio::task::spawn_blocking(move || (front(), front));
                let name;
                (name, front) = read.await?;
                let name = name.context("nothing tells any more")?;
                let name: String = name.chars().take(MAX_NAME).collect();
                if told.as_ref() != Some(&name) {
                    let now = FrontProgram {
                        unknown: false,
                        name: name.clone(),
                    };
                    write_message(send, &now).await?;
                    told = Some(name);
                }
                sleep(LOOK).await;
            }
        };
        until_gone(recv, watch).await
    }
}

/// Asks a linked computer to do it.
pub async fn act(node: &Node, peer: &str, act: DeckAct) -> Result<()> {
    let done: Outcome = once(node, peer, DECK, DeckAsk { act: Some(act) }).await?;
    ensure!(done.error.is_empty(), done.error);
    Ok(())
}

/// Tells `told` at every change, until it answers false or the stream ends.
pub async fn watch_front(
    node: &Node,
    peer: &str,
    told: impl Fn(FrontProgram) -> bool,
) -> Result<()> {
    let act = Some(DeckAct::Watch(()));
    watch(node, peer, DECK, DeckAsk { act }, told).await
}

/// For scripts: what the computer tells once. What it does not know is left out.
pub async fn read(node: &Node, peer: &str, what: Read) -> Result<Map> {
    let map = Mutex::new(Map::new());
    let tell = |facts: Vec<(&str, Option<Dynamic>)>| {
        let known = facts.into_iter().filter_map(|(k, v)| Some((k.into(), v?)));
        map.lock()
            .unwrap_or_else(PoisonError::into_inner)
            .extend(known);
        false
    };
    let number = |n: u32| Dynamic::from(i64::from(n));
    let media = |state: MediaState| {
        let players = &state.players;
        let player = players.iter().find(|p| p.playing).or(players.first());
        let main = state.main.as_ref();
        tell(vec![
            ("playing", Some(player.is_some_and(|p| p.playing).into())),
            ("title", player.map(|p| p.title.clone().into())),
            ("artist", player.map(|p| p.artist.clone().into())),
            ("volume", main.map(|m| number(m.percent))),
            ("muted", main.map(|m| m.muted.into())),
        ])
    };
    let load = |state: SystemState| {
        let used = (state.memory_used * 100).checked_div(state.memory_total);
        let mut heats = state.temperatures.iter();
        let heat = heats.find(|t| t.part() == Part::Cpu);
        tell(vec![
            ("cpu", state.cpu.map(number)),
            ("gpu", state.gpu.map(number)),
            ("memory", used.map(|n| number(n as u32))),
            ("heat", heat.map(|t| Dynamic::from(i64::from(t.celsius)))),
        ])
    };
    let told = async {
        match what {
            Read::Load => watch_system(node, peer, load).await,
            Read::Media => watch_media(node, peer, media).await,
        }
    };
    timeout(TIMEOUT, told).await.context("No answer")??;
    Ok(map.into_inner().unwrap_or_else(PoisonError::into_inner))
}

#[cfg(any(windows, target_os = "linux"))]
mod this {
    use super::*;
    use core_input::Injector;
    use std::sync::mpsc;
    use tokio::sync::oneshot;

    type Job = (Vec<Input>, oneshot::Sender<Result<()>>);

    /// How long keys stay down. Some programs look only once in a while.
    const HELD: Duration = Duration::from_millis(20);
    /// Until a desktop on Linux takes a new keyboard for one.
    const NEW: Duration = Duration::from_millis(500);

    /// The keyboard comes with the first key, and stays.
    #[derive(Default)]
    pub struct This(Mutex<Option<mpsc::Sender<Job>>>);

    impl This {
        fn hand(&self, job: Job) {
            let mut keyboard = self.0.lock().unwrap_or_else(PoisonError::into_inner);
            let job = match &*keyboard {
                Some(jobs) => match jobs.send(job) {
                    Ok(()) => return,
                    Err(back) => back.0,
                },
                None => job,
            };
            let (jobs, taken) = mpsc::channel();
            let _ = jobs.send(job);
            std::thread::spawn(move || type_all(&taken));
            *keyboard = Some(jobs);
        }
    }

    fn type_all(jobs: &mpsc::Receiver<Job>) {
        let mut injector = Injector::new(Arc::new(|_, _, _| {}));
        if cfg!(target_os = "linux") && injector.is_ok() {
            std::thread::sleep(NEW);
        }
        for (inputs, done) in jobs {
            let injector = match &mut injector {
                Ok(injector) => injector,
                Err(e) => {
                    let _ = done.send(Err(anyhow::anyhow!("{e:#}")));
                    // The next key tries again.
                    return;
                }
            };
            let typed = inputs.into_iter().try_for_each(|i| injector.apply(i));
            std::thread::sleep(HELD);
            let released = injector.apply(Input::ReleaseAll);
            let _ = done.send(typed.and(released));
        }
    }

    impl Desk for This {
        async fn input(&self, inputs: Vec<Input>) -> Result<()> {
            let (done, typed) = oneshot::channel();
            self.hand((inputs, done));
            typed.await?
        }

        fn open(&self, what: &OpenThere) -> impl Future<Output = Result<()>> + Send {
            core_system::open(&what.what, &what.arguments)
        }

        fn front(&self) -> impl Future<Output = Option<Front>> + Send {
            core_system::front()
        }
    }
}
#[cfg(any(windows, target_os = "linux"))]
pub use this::This;
