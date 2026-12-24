use super::*;
use core_net::{DeviceKind, Grants};
use tempfile::TempDir;
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver};

struct Pair {
    phone: Arc<Notices>,
    pc: Arc<Notices>,
    /// What the phone's system was told to do.
    asked: UnboundedReceiver<String>,
    /// The PC at the phone, and the phone at the PC.
    pc_there: String,
    phone_there: String,
    _dirs: [TempDir; 2],
}

fn open(name: &str) -> (Node, TempDir) {
    let dir = TempDir::new().unwrap();
    let node = Node::open(dir.path(), name, DeviceKind::Computer).unwrap();
    (node, dir)
}

fn allow(node: &Node, peer: &str, on: bool) {
    let grants = Grants {
        notices: on,
        ..Grants::default()
    };
    node.set_grants(peer, grants).unwrap();
}

impl Pair {
    async fn new() -> Self {
        let ((phone, dir), (pc, other)) = (open("phone"), open("pc"));
        phone.start_host().await.unwrap();
        let uri = phone.new_pairing_code(true).unwrap().uri;
        let (before, after) = uri.split_once("h=").unwrap();
        let (_, after) = after.split_once('&').unwrap();
        pc.pair(&format!("{before}h=127.0.0.1&{after}"))
            .await
            .unwrap();
        let (sender, asked) = unbounded_channel();
        let says = |what: &'static str| {
            let sender = sender.clone();
            move |said: &str| sender.send(format!("{what} {said}")).is_ok()
        };
        let (watch, dismiss, answer) = (sender.clone(), says("dismiss"), says("answer"));
        let source = Source {
            watch: Box::new(move |on| watch.send(format!("watch {on}")).unwrap()),
            dismiss: Box::new(dismiss),
            answer: Box::new(move |key, text| answer(&format!("{key} {text}"))),
        };
        let (pc_there, phone_there) = (
            phone.peers()[0].fingerprint.clone(),
            pc.peers()[0].fingerprint.clone(),
        );
        let phone = Notices::new(phone, Some(source));
        let taker = phone.clone();
        phone.node.on_bi_stream(move |peer, kind, send, recv| {
            assert_eq!(kind, NOTICES);
            tokio::spawn(taker.clone().take(peer, send, recv));
        });
        Self {
            phone,
            pc: Notices::new(pc, None),
            asked,
            pc_there,
            phone_there,
            _dirs: [dir, other],
        }
    }

    fn watch(&self) -> UnboundedReceiver<NoticeEvent> {
        let (pc, peer) = (self.pc.clone(), self.phone_there.clone());
        let (sender, events) = unbounded_channel();
        tokio::spawn(async move { pc.watch(&peer, |event| sender.send(event).is_ok()).await });
        events
    }
}

async fn next<T>(events: &mut UnboundedReceiver<T>) -> Option<T> {
    let next = timeout(Duration::from_secs(5), events.recv()).await;
    next.expect("nothing came")
}

async fn shown(events: &mut UnboundedReceiver<NoticeEvent>) -> NoticeInfo {
    match next(events).await {
        Some(NoticeEvent::Shown { notice }) => notice,
        other => panic!("{other:?}"),
    }
}

fn message(text: &str) -> Notice {
    Notice {
        app: "Chat".into(),
        title: "Ann".into(),
        text: text.into(),
        can_answer: true,
        can_dismiss: true,
        alert: true,
        ..Notice::default()
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn only_who_may_reads_and_answers_them() {
    let mut pair = Pair::new().await;
    let phone = pair.phone.clone();
    // Refused, whatever this device believes.
    assert_eq!(next(&mut pair.watch()).await, None);
    let refused = pair.pc.ask(&pair.phone_there, "01", None).await;
    assert!(refused.is_err());
    phone.posted("a".into(), message("before"));

    allow(&phone.node, &pair.pc_there, true);
    let mut events = pair.watch();
    assert_eq!(next(&mut pair.asked).await.unwrap(), "watch true");
    assert_eq!(phone.board().entries.len(), 0, "nobody watched");
    phone.posted("a".into(), message("hi"));
    let first = shown(&mut events).await;
    assert_eq!((&*first.text, first.alert), ("hi", true));
    phone.posted("a".into(), message("hi again"));
    let again = shown(&mut events).await;
    assert_eq!((&again.id, &*again.text), (&first.id, "hi again"));

    // What was there before is no news for one that comes later.
    let mut later = pair.watch();
    assert!(!shown(&mut later).await.alert);

    let ask = |id: &str, answer: Option<&str>| {
        let (pc, peer) = (pair.pc.clone(), pair.phone_there.clone());
        let (id, answer) = (id.to_owned(), answer.map(String::from));
        async move { pc.ask(&peer, &id, answer).await.unwrap() }
    };
    assert!(ask(&first.id, Some("on my way")).await);
    assert_eq!(next(&mut pair.asked).await.unwrap(), "answer a on my way");
    assert!(ask(&first.id, None).await);
    assert_eq!(next(&mut pair.asked).await.unwrap(), "dismiss a");
    assert!(!ask("01", None).await, "there is none");
    assert!(!ask(&first.id, Some("")).await);
    let silent = Notice {
        can_answer: false,
        can_dismiss: false,
        ..message("fixed")
    };
    phone.posted("a".into(), silent);
    shown(&mut events).await;
    assert!(!ask(&first.id, Some("x")).await);
    assert!(!ask(&first.id, None).await);

    phone.removed("a");
    let gone = NoticeEvent::Gone { id: first.id };
    assert_eq!(next(&mut events).await, Some(gone));
    assert!(pair.asked.try_recv().is_err());
    allow(&phone.node, &pair.pc_there, false);
    assert_eq!(next(&mut events).await, None);
    assert_eq!(next(&mut pair.asked).await.unwrap(), "watch false");
    phone.posted("b".into(), message("private"));
    assert_eq!(phone.board().entries.len(), 0);
}

#[tokio::test(flavor = "multi_thread")]
async fn there_are_never_too_many() {
    let mut pair = Pair::new().await;
    allow(&pair.phone.node, &pair.pc_there, true);
    let mut events = pair.watch();
    next(&mut pair.asked).await;
    for i in 0..MAX_COUNT + 50 {
        pair.phone.posted(format!("{i}"), message(&format!("{i}")));
    }
    let last = format!("{}", MAX_COUNT + 49);
    let mut there = BTreeSet::new();
    let mut texts = vec![];
    while !texts.contains(&last) || there.len() > MAX_COUNT {
        match next(&mut events).await.expect("still there") {
            NoticeEvent::Shown { notice } => {
                there.insert(notice.id);
                texts.push(notice.text);
            }
            NoticeEvent::Gone { id } => drop(there.remove(&id)),
            NoticeEvent::Opened => unreachable!(),
        }
    }
    assert_eq!(pair.phone.board().entries.len(), MAX_COUNT);
}

#[test]
fn what_is_shown_is_safe() {
    let icon = |side: u32, len| {
        let mut png = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR".to_vec();
        png.extend([side.to_be_bytes(), side.to_be_bytes()].concat());
        png.resize(len, 0);
        png
    };
    let cleaned = |icon: Vec<u8>| {
        let mut notice = Notice {
            app: "a\nb\u{202e}\0".into(),
            title: "x".repeat(MAX_LINE + 1),
            text: " one\r\ntwo\u{7} ".into(),
            icon,
            ..Notice::default()
        };
        clean(&mut notice);
        notice
    };
    let notice = cleaned(icon(48, 60));
    assert_eq!((&*notice.app, &*notice.text), ("a b", "one\ntwo"));
    assert_eq!(notice.title.len(), MAX_LINE);
    assert_eq!(notice.icon.len(), 60);
    for wrong in [icon(5000, 60), icon(48, MAX_ICON + 1), b"GIF89a".to_vec()] {
        assert!(cleaned(wrong).icon.is_empty());
    }
}
