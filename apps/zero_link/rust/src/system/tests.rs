use super::*;
use core_net::proto::{MediaKey, Player, Press, Volume, VolumeChange, VolumeSet};
use core_net::{DeviceKind, Grants};
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};
use std::sync::Mutex;
use tempfile::TempDir;
use tokio::sync::mpsc::unbounded_channel;

/// Knows only a main volume.
#[derive(Clone, Default)]
struct Fake {
    percent: Arc<AtomicU32>,
    done: Arc<Mutex<Vec<String>>>,
    /// How often it was read.
    read: Arc<AtomicU32>,
}

impl Computer for Fake {
    async fn media(&self) -> MediaState {
        self.read.fetch_add(1, Relaxed);
        MediaState {
            players: vec![Player::default()],
            main: Some(Volume {
                percent: self.percent.load(Relaxed),
                ..Volume::default()
            }),
            programs: vec![],
        }
    }

    async fn act(&self, act: MediaAct) -> Result<()> {
        match act {
            MediaAct::Volume(VolumeSet {
                change: Some(VolumeChange::To(percent)),
                ..
            }) => self.percent.store(percent, Relaxed),
            _ => bail!("Nothing plays there now"),
        }
        Ok(())
    }

    async fn meter(&self) -> Meter {
        let read = self.read.clone();
        Box::new(move || SystemState {
            memory_total: read.fetch_add(1, Relaxed).into(),
            ..SystemState::default()
        })
    }

    fn cards(&self) -> Vec<[u8; 6]> {
        vec![[2; 6]; 100]
    }

    async fn power(&self, act: SystemAct) -> Result<()> {
        self.done.lock().unwrap().push(format!("{act:?}"));
        Ok(())
    }
}

struct Pair {
    pc: Node,
    phone: Node,
    computer: Fake,
    _dirs: [TempDir; 2],
}

impl Pair {
    async fn new() -> Self {
        let dirs = [TempDir::new().unwrap(), TempDir::new().unwrap()];
        let pc = Node::open(dirs[0].path(), "pc", DeviceKind::Computer).unwrap();
        let phone = Node::open(dirs[1].path(), "phone", DeviceKind::Phone).unwrap();
        pc.start_host().await.unwrap();
        let computer = Fake::default();
        let served = Served::new(pc.clone(), computer.clone());
        pc.on_bi_stream(move |peer, kind, send, recv| {
            tokio::spawn(served.clone().take(peer, kind, send, recv));
        });
        let runtime = tokio::runtime::Handle::current();
        let learner = phone.clone();
        phone.listen(move |event| {
            runtime.spawn(learn(learner.clone(), event));
        });
        let uri = pc.new_pairing_code(true).unwrap().uri;
        let (before, after) = uri.split_once("h=").unwrap();
        let (_, after) = after.split_once('&').unwrap();
        let uri = format!("{before}h=127.0.0.1&{after}");
        phone.pair(&uri).await.unwrap();
        Self {
            pc,
            phone,
            computer,
            _dirs: dirs,
        }
    }

    fn id(&self) -> String {
        self.phone.peers()[0].fingerprint.clone()
    }

    fn grant(&self, media: bool, system: bool) {
        let grants = Grants {
            media,
            system,
            ..Grants::default()
        };
        let phone = self.pc.peers()[0].fingerprint.clone();
        self.pc.set_grants(&phone, grants).unwrap();
    }

    async fn wakes(&self, wanted: bool) {
        let changed = async {
            while self.phone.peers()[0].wakes != wanted {
                sleep(Duration::from_millis(20)).await;
            }
        };
        timeout(TIMEOUT, changed).await.unwrap();
    }
}

fn to(percent: u32) -> MediaAct {
    MediaAct::Volume(VolumeSet {
        id: String::new(),
        change: Some(VolumeChange::To(percent)),
    })
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_works_without_its_permission() {
    let pair = Pair::new().await;
    let id = pair.id();
    assert!(act(&pair.phone, &id, to(5)).await.is_err());
    assert!(power(&pair.phone, &id, SystemAct::ShutDown).await.is_err());
    // One is not good for the other.
    pair.grant(false, true);
    assert!(act(&pair.phone, &id, to(5)).await.is_err());
    pair.grant(true, false);
    assert!(power(&pair.phone, &id, SystemAct::Lock).await.is_err());
    assert!(watch_system(&pair.phone, &id, |_| panic!()).await.is_err());
    assert_eq!(pair.computer.percent.load(Relaxed), 0);
    assert!(pair.computer.done.lock().unwrap().is_empty());
}

#[tokio::test(flavor = "multi_thread")]
async fn a_watcher_sees_a_change_until_it_may_not() {
    let pair = Pair::new().await;
    let id = pair.id();
    pair.grant(true, false);
    let (sender, mut seen) = unbounded_channel();
    let watching = tokio::spawn({
        let (phone, id) = (pair.phone.clone(), id.clone());
        async move {
            let told = |state: MediaState| sender.send(state.main.unwrap().percent).is_ok();
            watch_media(&phone, &id, told).await
        }
    });
    assert_eq!(seen.recv().await, Some(0));
    act(&pair.phone, &id, to(35)).await.unwrap();
    let changed = async { while seen.recv().await != Some(35) {} };
    // Well before the next regular look.
    timeout(EVERY * 3 / 4, changed).await.unwrap();
    // What the computer says went wrong gets here.
    let key = MediaAct::Key(MediaKey {
        player: String::new(),
        press: Some(Press::Next(())),
    });
    let error = act(&pair.phone, &id, key).await.unwrap_err();
    assert_eq!(error.to_string(), "Nothing plays there now");

    pair.grant(false, false);
    assert!(timeout(TIMEOUT, watching).await.unwrap().unwrap().is_err());
    let read = pair.computer.read.load(Relaxed);
    sleep(EVERY * 2).await;
    assert_eq!(pair.computer.read.load(Relaxed), read);
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_runs_once_nobody_looks() {
    let pair = Pair::new().await;
    pair.grant(false, true);
    let seen = AtomicU32::new(0);
    let told = |_| seen.fetch_add(1, Relaxed) < 1;
    watch_system(&pair.phone, &pair.id(), told).await.unwrap();
    sleep(EVERY / 5).await;
    let read = pair.computer.read.load(Relaxed);
    sleep(EVERY * 2).await;
    assert_eq!(pair.computer.read.load(Relaxed), read);
}

#[tokio::test(flavor = "multi_thread")]
async fn learns_how_to_wake_it_only_while_allowed() {
    let pair = Pair::new().await;
    pair.grant(true, false);
    sleep(Duration::from_millis(300)).await;
    assert!(!pair.phone.peers()[0].wakes);
    pair.grant(false, true);
    pair.wakes(true).await;
    pair.phone.disconnect(&pair.id());
    assert!(pair.phone.peers()[0].wakes);
    let addresses = [];
    pair.phone.connect(&pair.id(), &addresses).await.unwrap();
    pair.grant(false, false);
    pair.wakes(false).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn power_goes_through_as_asked() {
    let pair = Pair::new().await;
    pair.grant(false, true);
    for action in [SystemAct::Lock, SystemAct::Restart] {
        power(&pair.phone, &pair.id(), action).await.unwrap();
    }
    assert_eq!(*pair.computer.done.lock().unwrap(), ["Lock", "Restart"]);
}
