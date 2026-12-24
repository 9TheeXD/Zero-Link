use super::*;
use core_net::proto::KeysTogether;
use core_net::DeviceKind;
use std::collections::VecDeque;
use tempfile::TempDir;
use tokio::sync::mpsc::unbounded_channel;

#[derive(Clone, Default)]
struct Fake {
    done: Arc<Mutex<Vec<String>>>,
    /// The programs that get the focus, one at each look. Without any, it does not tell.
    programs: Arc<Mutex<VecDeque<String>>>,
}

impl Desk for Fake {
    async fn input(&self, inputs: Vec<Input>) -> Result<()> {
        self.done.lock().unwrap().push(format!("{inputs:?}"));
        Ok(())
    }

    async fn open(&self, what: &OpenThere) -> Result<()> {
        ensure!(what.what != "nothing", "There is no program nothing");
        let opened = format!("{} {}", what.what, what.arguments);
        self.done.lock().unwrap().push(opened);
        Ok(())
    }

    async fn front(&self) -> Option<Front> {
        let programs = self.programs.clone();
        if programs.lock().unwrap().is_empty() {
            return None;
        }
        Some(Box::new(move || {
            let mut programs = programs.lock().unwrap();
            match programs.len() {
                1 => programs.front().cloned(),
                _ => programs.pop_front(),
            }
        }))
    }
}

struct Pair {
    pc: Node,
    phone: Node,
    desk: Fake,
    _dirs: [TempDir; 2],
}

impl Pair {
    async fn new() -> Self {
        let dirs = [TempDir::new().unwrap(), TempDir::new().unwrap()];
        let pc = Node::open(dirs[0].path(), "pc", DeviceKind::Computer).unwrap();
        let phone = Node::open(dirs[1].path(), "phone", DeviceKind::Phone).unwrap();
        pc.start_host().await.unwrap();
        let desk = Fake::default();
        let served = Served::new(pc.clone(), desk.clone());
        pc.on_bi_stream(move |peer, kind, send, recv| {
            assert_eq!(kind, DECK);
            tokio::spawn(served.clone().take(peer, send, recv));
        });
        let uri = pc.new_pairing_code(true).unwrap().uri;
        let (before, after) = uri.split_once("h=").unwrap();
        let (_, after) = after.split_once('&').unwrap();
        let uri = format!("{before}h=127.0.0.1&{after}");
        phone.pair(&uri).await.unwrap();
        Self {
            pc,
            phone,
            desk,
            _dirs: dirs,
        }
    }

    fn grant(&self, grants: Grants) {
        let phone = self.pc.peers()[0].fingerprint.clone();
        self.pc.set_grants(&phone, grants).unwrap();
    }

    fn id(&self) -> String {
        self.phone.peers()[0].fingerprint.clone()
    }

    async fn act(&self, what: DeckAct) -> Result<()> {
        act(&self.phone, &self.id(), what).await
    }

    fn done(&self) -> Vec<String> {
        std::mem::take(&mut self.desk.done.lock().unwrap())
    }
}

fn keys(usages: &[u32]) -> DeckAct {
    let usages = usages.to_vec();
    DeckAct::Keys(KeysTogether { usages })
}

fn open(what: &str) -> DeckAct {
    DeckAct::Open(OpenThere {
        what: what.into(),
        arguments: "-n".into(),
    })
}

#[tokio::test(flavor = "multi_thread")]
async fn each_act_needs_its_own_permission() {
    let pair = Pair::new().await;
    pair.desk.programs.lock().unwrap().push_back("code".into());
    let all = Grants {
        view: true,
        control: true,
        terminal: true,
        files: true,
        forward: true,
        clipboard: true,
        media: true,
        system: true,
        notices: true,
        camera: true,
    };
    let (mut control, mut terminal, mut system) = (all, all, all);
    (control.control, terminal.terminal, system.system) = (false, false, false);
    let watch = |_: FrontProgram| -> bool { panic!("told without permission") };
    for grants in [Grants::default(), control] {
        pair.grant(grants);
        assert!(pair.act(keys(&[4])).await.is_err());
        assert!(pair.act(DeckAct::Text("a".into())).await.is_err());
    }
    for grants in [Grants::default(), terminal] {
        pair.grant(grants);
        assert!(pair.act(open("code")).await.is_err());
    }
    for grants in [Grants::default(), system] {
        pair.grant(grants);
        let watched = watch_front(&pair.phone, &pair.id(), watch).await;
        assert!(watched.is_err());
    }
    assert_eq!(pair.done(), [""; 0]);

    pair.grant(all);
    pair.act(keys(&[0xe0, 6])).await.unwrap();
    pair.act(DeckAct::Text("สวัสดี".into())).await.unwrap();
    pair.act(open("code")).await.unwrap();
    let down = |usage| Input::Key { usage, down: true };
    let typed = vec![Input::Text("สวัสดี".into())];
    let pressed = format!("{:?}", vec![down(0xe0), down(6)]);
    assert_eq!(
        pair.done(),
        [pressed, format!("{typed:?}"), "code -n".into()]
    );
}

#[tokio::test(flavor = "multi_thread")]
async fn hostile_asks_do_nothing() {
    let pair = Pair::new().await;
    pair.grant(Grants {
        control: true,
        terminal: true,
        ..Grants::default()
    });
    assert!(pair.act(keys(&[4; MAX_KEYS + 1])).await.is_err());
    assert!(pair.act(keys(&[70_000])).await.is_err());
    assert!(pair.act(open(&"a".repeat(MAX_TEXT + 1))).await.is_err());
    let huge = DeckAct::Text("a".repeat(MAX_ASK));
    assert!(pair.act(huge).await.is_err());
    let link = pair.phone.link(&pair.id()).unwrap();
    let (mut send, mut recv) = link.open_bi(DECK, 0).await.unwrap();
    write_message(&mut send, &DeckAsk { act: None })
        .await
        .unwrap();
    assert!(read_message::<Outcome>(&mut recv, 100).await.is_err());
    let why = pair.act(open("nothing")).await.unwrap_err();
    assert_eq!(why.to_string(), "There is no program nothing");
    assert_eq!(pair.done(), [""; 0]);
}

#[tokio::test(flavor = "multi_thread")]
async fn tells_the_program_in_front_at_each_change() {
    let pair = Pair::new().await;
    let system = Grants {
        system: true,
        ..Grants::default()
    };
    pair.grant(system);
    let long = "x".repeat(5000);
    for program in ["code", "code", "firefox", "", &long] {
        pair.desk.programs.lock().unwrap().push_back(program.into());
    }
    let (sender, mut seen) = unbounded_channel();
    let watching = tokio::spawn({
        let (phone, id) = (pair.phone.clone(), pair.id());
        async move { watch_front(&phone, &id, |front| sender.send(front).is_ok()).await }
    });
    for wanted in ["code", "firefox", "", &long[..MAX_NAME]] {
        let front = timeout(TIMEOUT, seen.recv()).await.unwrap().unwrap();
        assert_eq!((front.unknown, &*front.name), (false, wanted));
    }
    pair.grant(Grants::default());
    assert!(timeout(TIMEOUT, watching).await.unwrap().unwrap().is_err());

    // One that cannot tell says so once.
    pair.desk.programs.lock().unwrap().clear();
    pair.grant(system);
    let unknown = Mutex::new(false);
    let told = |front: FrontProgram| {
        *unknown.lock().unwrap() = front.unknown;
        false
    };
    watch_front(&pair.phone, &pair.id(), told).await.unwrap();
    assert!(unknown.into_inner().unwrap());
}
