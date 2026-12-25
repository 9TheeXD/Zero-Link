use super::*;
use core_net::{DeviceKind, Grants};
use std::fs;
use tempfile::TempDir;
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver};

struct Device {
    share: Arc<Share>,
    events: UnboundedReceiver<ShareEvent>,
    dir: TempDir,
    /// Its clipboard, and how often it was written.
    clipboard: Arc<Mutex<(Copied, u32)>>,
}

impl Device {
    async fn new(name: &str) -> Self {
        let dir = TempDir::new().unwrap();
        let node = Node::open(dir.path(), name, DeviceKind::Computer).unwrap();
        node.start_host().await.unwrap();
        let clipboard = Arc::new(Mutex::new((text(""), 0)));
        let written = clipboard.clone();
        let write: WriteCopy = Box::new(move |copy| {
            let mut clipboard = lock(&written);
            *clipboard = (copy.clone(), clipboard.1 + 1);
            Ok(())
        });
        let share = Share::new(node, write, |_, _, _, _| {});
        let (sender, events) = unbounded_channel();
        share.listen(dir.path().join("Downloads"), move |event| {
            let _ = sender.send(event);
        });
        Self {
            share,
            events,
            dir,
            clipboard,
        }
    }

    async fn pair(&self, host: &Node) {
        let uri = host.new_pairing_code(true).unwrap().uri;
        let (before, after) = uri.split_once("h=").unwrap();
        let (_, after) = after.split_once('&').unwrap();
        let uri = format!("{before}h=127.0.0.1&{after}");
        self.share.node.pair(&uri).await.unwrap();
    }

    fn peer(&self) -> String {
        self.share.node.peers()[0].fingerprint.clone()
    }

    fn put(&self, name: &str, bytes: &[u8]) -> String {
        let path = self.dir.path().join(name);
        fs::write(&path, bytes).unwrap();
        path.to_str().unwrap().into()
    }

    /// Reads as zeros, and takes a while to send.
    fn put_huge(&self) -> String {
        let path = self.put("huge", b"");
        let file = fs::OpenOptions::new().write(true).open(&path).unwrap();
        file.set_len(8 << 30).unwrap();
        path
    }

    async fn send(&self, paths: &[String]) {
        self.share.send(self.peer(), paths.into()).await.unwrap();
    }

    /// The names in its Downloads, unfinished ones included.
    fn arrived(&self) -> Vec<String> {
        let entries = fs::read_dir(self.dir.path().join("Downloads"));
        let entries = entries.into_iter().flatten().flatten();
        let mut names: Vec<_> = entries
            .map(|e| e.file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }

    fn read(&self, name: &str) -> Vec<u8> {
        fs::read(self.dir.path().join("Downloads").join(name)).unwrap()
    }

    async fn until(&mut self, wanted: impl Fn(&TransferInfo) -> bool) -> TransferInfo {
        let find = async {
            loop {
                if let ShareEvent::Transfer { transfer } = self.events.recv().await.unwrap() {
                    if wanted(&transfer) {
                        return transfer;
                    }
                }
            }
        };
        let found = timeout(Duration::from_secs(60), find).await;
        found.expect("not in time")
    }

    async fn reaches(&mut self, state: TransferState) -> TransferInfo {
        self.until(|t| {
            let over = t.state.is_end() && t.state != state;
            assert!(!over, "{t:?}");
            t.state == state
        })
        .await
    }

    /// Past the first file, where that has one byte.
    async fn runs(&mut self) -> TransferInfo {
        self.until(|t| t.state == TransferState::Running && t.done > 1)
            .await
    }

    async fn accept(&mut self) -> TransferInfo {
        let asked = self.reaches(TransferState::Asked).await;
        assert!(asked.incoming);
        self.share.answer(asked.id, true);
        asked
    }

    /// Unfinished files go in the background.
    async fn cleared(&self) {
        let cleared = async {
            while self.arrived().iter().any(|name| name.ends_with(".part")) {
                sleep(Duration::from_millis(20)).await;
            }
        };
        let cleared = timeout(Duration::from_secs(5), cleared).await;
        assert!(cleared.is_ok(), "{:?}", self.arrived());
    }
}

async fn linked() -> (Device, Device) {
    let (pc, phone) = (Device::new("pc").await, Device::new("phone").await);
    phone.pair(&pc.share.node).await;
    (pc, phone)
}

#[tokio::test(flavor = "multi_thread")]
async fn files_arrive_beside_those_that_are_there() {
    let (mut pc, mut phone) = linked().await;
    fs::create_dir(pc.dir.path().join("Downloads")).unwrap();
    pc.put("Downloads/a.txt", b"old");
    fs::create_dir(phone.dir.path().join("more")).unwrap();
    let big: Vec<u8> = (0..5_000_000u32).map(|i| (i % 251) as u8).collect();
    let files = [
        phone.put("a.txt", b"new"),
        phone.put("more/a.txt", b"newer"),
        phone.put("empty", b""),
        phone.put("รูป.jpg", &big),
    ];
    phone.send(&files).await;
    let asked = pc.reaches(TransferState::Asked).await;
    assert_eq!(asked.names, ["a.txt", "a.txt", "empty", "รูป.jpg"]);
    assert_eq!((asked.count, asked.total), (4, 5_000_008));
    assert_eq!(pc.arrived(), ["a.txt"], "nothing before the answer");
    pc.share.answer(asked.id, true);
    assert_eq!(phone.reaches(TransferState::Done).await.done, 5_000_008);
    pc.reaches(TransferState::Done).await;
    let names = ["a (1).txt", "a (2).txt", "a.txt", "empty", "รูป.jpg"];
    assert_eq!(pc.arrived(), names);
    assert_eq!(pc.read("a.txt"), b"old");
    assert_eq!(pc.read("a (1).txt"), b"new");
    assert_eq!(pc.read("a (2).txt"), b"newer");
    assert!(pc.read("รูป.jpg") == big);

    // The other way, only an empty one.
    let empty = pc.put("nothing", b"");
    pc.send(&[empty]).await;
    phone.accept().await;
    pc.reaches(TransferState::Done).await;
    assert_eq!(phone.arrived(), ["nothing"]);
}

#[tokio::test(flavor = "multi_thread")]
async fn either_side_can_refuse_or_cancel() {
    let (mut pc, mut phone) = linked().await;
    let small = phone.put("small", b"1");
    let huge = phone.put_huge();
    phone.send(std::slice::from_ref(&small)).await;
    let asked = pc.reaches(TransferState::Asked).await;
    pc.share.answer(asked.id, false);
    pc.reaches(TransferState::Refused).await;
    phone.reaches(TransferState::Refused).await;

    // Taken back before the answer.
    phone.send(std::slice::from_ref(&small)).await;
    let sent = phone.reaches(TransferState::Asked).await;
    pc.reaches(TransferState::Asked).await;
    phone.share.cancel(sent.id);
    pc.reaches(TransferState::Cancelled).await;
    assert!(pc.arrived().is_empty());

    // In the middle, first by the sender, then by the receiver. What is complete stays.
    for by_sender in [true, false] {
        phone.send(&[small.clone(), huge.clone()]).await;
        pc.accept().await;
        let (sent, got) = (phone.runs().await, pc.runs().await);
        if by_sender {
            phone.share.cancel(sent.id);
            pc.reaches(TransferState::Cancelled).await;
        } else {
            pc.share.cancel(got.id);
            phone.reaches(TransferState::Cancelled).await;
        }
        pc.cleared().await;
    }
    assert_eq!(pc.arrived(), ["small", "small (1)"]);
}

#[tokio::test(flavor = "multi_thread")]
async fn a_transfer_goes_on_after_the_link_was_lost() {
    let (mut pc, mut phone) = linked().await;
    let data: Vec<u8> = (0..300_000_000u32).map(|i| (i % 251) as u8).collect();
    let files = [phone.put("first", b"1"), phone.put("data", &data)];
    phone.send(&files).await;
    let asked = pc.accept().await;
    for _ in 0..2 {
        pc.runs().await;
        phone.share.node.disconnect(&phone.peer());
        phone.reaches(TransferState::Paused).await;
        pc.reaches(TransferState::Paused).await;
        assert!(pc.arrived().iter().all(|name| name != "data"));
        phone.share.node.connect(&phone.peer(), &[]).await.unwrap();
        let on = pc.reaches(TransferState::Running).await;
        assert_eq!(on.id, asked.id, "nobody is asked again");
        assert!(on.done > 1, "it began again");
    }
    phone.reaches(TransferState::Done).await;
    pc.reaches(TransferState::Done).await;
    assert_eq!(pc.arrived(), ["data", "first"]);
    assert!(pc.read("data") == data);

    // Given up while the other one is away: it hears of it later.
    for by_sender in [true, false] {
        phone.send(&[phone.put_huge()]).await;
        pc.accept().await;
        let (sent, got) = (phone.runs().await, pc.runs().await);
        phone.share.node.disconnect(&phone.peer());
        phone.reaches(TransferState::Paused).await;
        pc.reaches(TransferState::Paused).await;
        if by_sender {
            phone.share.cancel(sent.id);
        } else {
            pc.share.cancel(got.id);
        }
        phone.share.node.connect(&phone.peer(), &[]).await.unwrap();
        let other = if by_sender { &mut pc } else { &mut phone };
        other.reaches(TransferState::Cancelled).await;
        pc.cleared().await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn a_file_that_changed_or_cannot_be_saved_ends_it_on_both_sides() {
    let (mut pc, mut phone) = linked().await;
    let file = phone.put("a", b"1234");
    assert!(phone
        .share
        .send(phone.peer(), vec!["/none".into()])
        .await
        .is_err());
    let many = vec![file.clone(); MAX_FILES + 1];
    assert!(phone.share.send(phone.peer(), many).await.is_err());

    phone.send(std::slice::from_ref(&file)).await;
    let asked = pc.reaches(TransferState::Asked).await;
    phone.put("a", b"12345");
    pc.share.answer(asked.id, true);
    let failed = phone.reaches(TransferState::Unreadable).await;
    assert!(failed.detail.contains(&file), "{}", failed.detail);
    pc.reaches(TransferState::Cancelled).await;
    pc.cleared().await;
    assert!(pc.arrived().is_empty());

    // A file where the folder should be.
    fs::remove_dir(pc.dir.path().join("Downloads")).unwrap();
    pc.put("Downloads", b"");
    phone.send(&[file]).await;
    pc.accept().await;
    phone.reaches(TransferState::NotSaved).await;
    let failed = pc.reaches(TransferState::NotSaved).await;
    assert!(!failed.detail.is_empty());
    let full = not_saved(ErrorKind::StorageFull.into());
    assert!(matches!(full, Stop::End(TransferState::NoSpace, _)));
}

/// `mount -t tmpfs -o size=20m none <folder>`, then this with `SMALL_DISK=<folder>`.
#[tokio::test(flavor = "multi_thread")]
#[ignore]
async fn a_full_disk_ends_it_on_both_sides() {
    let (mut pc, mut phone) = linked().await;
    let disk = PathBuf::from(std::env::var("SMALL_DISK").unwrap());
    *lock(&pc.share.folder) = disk.clone();
    phone.send(&[phone.put_huge()]).await;
    pc.accept().await;
    phone.reaches(TransferState::NoSpace).await;
    pc.reaches(TransferState::NoSpace).await;
    sleep(Duration::from_millis(500)).await;
    assert_eq!(fs::read_dir(disk).unwrap().count(), 0);
}

fn offer(id: u64, files: &[(&str, u64)]) -> FileOffer {
    let files = files.iter().map(|(name, size)| OfferedFile {
        name: (*name).into(),
        size: *size,
    });
    FileOffer {
        id,
        files: files.collect(),
        cancel: false,
    }
}

/// A sender that does as it likes. `None` when it is not even answered.
async fn send_raw(from: &Device, offer: &FileOffer, bytes: &[u8]) -> Option<FileVerdict> {
    let link = from.share.node.link(&from.peer()).unwrap();
    let (mut send, mut recv) = link.open_bi(FILES, 0).await.unwrap();
    // Refused before all of it was read, this fails.
    let _ = write_message(&mut send, offer).await;
    let answer: FileAnswer = read_message(&mut recv, MAX_ANSWER).await.ok()?;
    if answer.verdict() != FileVerdict::Go {
        return Some(answer.verdict());
    }
    let _ = send.write_all(bytes).await;
    let _ = send.finish();
    let last: FileAnswer = read_message(&mut recv, MAX_ANSWER).await.ok()?;
    Some(last.verdict())
}

#[tokio::test(flavor = "multi_thread")]
async fn a_hostile_sender_gets_nothing_past_the_checks() {
    let (mut pc, phone) = linked().await;
    let many = vec![("x", 1); MAX_FILES + 1];
    let endless = [("x", u64::MAX), ("y", 5)];
    for files in [&many[..], &[], &endless] {
        let refused = send_raw(&phone, &offer(1, files), b"").await;
        assert_eq!(refused, Some(FileVerdict::Refused));
    }
    let long = "x".repeat(MAX_OFFER);
    assert_eq!(send_raw(&phone, &offer(1, &[(&long, 1)]), b"").await, None);

    // Two more bytes than it said.
    let longer = offer(2, &[("../../a\u{202e}txt.exe", 2), ("CON", 2)]);
    let (answer, asked) = tokio::join!(send_raw(&phone, &longer, b"123456"), pc.accept());
    assert_eq!(answer, Some(FileVerdict::Failed));
    assert_eq!(asked.names, ["atxt.exe", "_CON"]);
    pc.reaches(TransferState::NotSaved).await;
    pc.cleared().await;
    assert_eq!(pc.arrived(), ["atxt.exe"]);
    // It hears the same again, and nobody is asked.
    let again = send_raw(&phone, &longer, b"1234").await;
    assert_eq!(again, Some(FileVerdict::Failed));

    // Shorter than it said: it may go on, but nothing has its name yet.
    let short = offer(3, &[("short", 9)]);
    let (_, _) = tokio::join!(send_raw(&phone, &short, b"1234"), pc.accept());
    let paused = pc.reaches(TransferState::Paused).await;
    assert_eq!(paused.done, 4);
    assert!(!pc.arrived().contains(&"short".into()));
    let rest = send_raw(&phone, &short, b"56789").await;
    assert_eq!(rest, Some(FileVerdict::Done));
    pc.reaches(TransferState::Done).await;
    assert_eq!(pc.read("short"), b"123456789");

    // Only so many questions at a time.
    let mut open = Vec::new();
    for id in 0..MAX_QUESTIONS as u64 {
        let link = phone.share.node.link(&phone.peer()).unwrap();
        let mut stream = link.open_bi(FILES, 0).await.unwrap();
        let one = offer(100 + id, &[("x", 1)]);
        write_message(&mut stream.0, &one).await.unwrap();
        open.push(stream);
        pc.reaches(TransferState::Asked).await;
    }
    let busy = send_raw(&phone, &offer(200, &[("x", 1)]), b"").await;
    assert_eq!(busy, Some(FileVerdict::Unavailable));
}

fn text(text: &str) -> Copied {
    Copied::Text(text.into())
}

/// Every device that it is paired with.
fn allow(device: &Device, on: bool) {
    let node = &device.share.node;
    for peer in node.peers() {
        let grants = Grants {
            clipboard: on,
            ..Grants::default()
        };
        node.set_grants(&peer.fingerprint, grants).unwrap();
    }
}

/// From `from`, as if copied there. A busy machine takes its time.
async fn copy_reaches(from: &Device, to: &Device, copy: Copied) -> bool {
    copy_arrives(from, to, copy, Duration::from_secs(20)).await
}

async fn copy_stays(from: &Device, to: &Device, copy: Copied) -> bool {
    !copy_arrives(from, to, copy, Duration::from_millis(500)).await
}

async fn copy_arrives(from: &Device, to: &Device, copy: Copied, within: Duration) -> bool {
    from.share.copied(Some(copy.clone()));
    let arrives = async {
        while lock(&to.clipboard).0 != copy {
            sleep(Duration::from_millis(10)).await;
        }
    };
    timeout(within, arrives).await.is_ok()
}

#[tokio::test(flavor = "multi_thread")]
async fn text_is_shared_once_both_sides_agree() {
    let (pc, phone) = linked().await;
    assert!(copy_stays(&pc, &phone, text("neither")).await);
    allow(&pc, true);
    assert!(copy_stays(&pc, &phone, text("one side")).await);
    // Whatever the sender believes, the receiver checks.
    let link = pc.share.node.link(&pc.peer()).unwrap();
    let (mut send, mut recv) = link.open_bi(TEXT, 0).await.unwrap();
    let _ = send.write_all(b"\0\0\0\x01x").await;
    assert!(recv.read_u8().await.is_err());
    allow(&phone, true);
    sleep(Duration::from_millis(300)).await;
    assert!(copy_reaches(&pc, &phone, text("both")).await);
    assert!(copy_reaches(&phone, &pc, text("สวัสดี\n👋")).await);
    let long = "x".repeat(MAX_TEXT);
    assert!(copy_reaches(&pc, &phone, text(&long)).await);
    assert!(copy_stays(&pc, &phone, text(&(long + "x"))).await);

    // What was written there is told there as a copy, and does not come back.
    let writes = lock(&pc.clipboard).1;
    assert!(copy_reaches(&pc, &phone, text("echo")).await);
    for _ in 0..3 {
        phone.share.copied(Some(text("echo")));
        pc.share.copied(Some(text("echo")));
    }
    sleep(Duration::from_millis(300)).await;
    assert_eq!(lock(&pc.clipboard).1, writes);
    // Unless its owner copies it again after something else.
    phone.share.copied(None);
    assert!(copy_reaches(&phone, &pc, text("echo")).await);
    // Quickly one after the other: the last one stays.
    for i in 0..50 {
        pc.share.copied(Some(text(&format!("quick {i}"))));
    }
    assert!(copy_reaches(&pc, &phone, text("last")).await);

    for lie in [&b"\0\x10\0\x01x"[..], b"\0\0\0\x02x", b"\0\0\0\x01\xff"] {
        let link = pc.share.node.link(&pc.peer()).unwrap();
        let (mut send, mut recv) = link.open_bi(TEXT, 0).await.unwrap();
        let _ = send.write_all(lie).await;
        let _ = send.finish();
        assert!(recv.read_u8().await.is_err());
    }
    assert_eq!(lock(&phone.clipboard).0, text("last"));
    allow(&phone, false);
    assert!(copy_stays(&pc, &phone, text("off")).await);
    assert!(copy_stays(&phone, &pc, text("off")).await);
}

#[tokio::test(flavor = "multi_thread")]
async fn by_hand_only_the_receiver_has_to_agree() {
    let (pc, phone) = linked().await;
    let by_hand = async |copy| pc.share.send_copy(&pc.peer(), &copy).await;
    assert!(!by_hand(text("refused")).await);
    allow(&pc, true);
    assert!(!by_hand(text("refused")).await);
    allow(&pc, false);
    allow(&phone, true);
    sleep(Duration::from_millis(300)).await;
    assert!(by_hand(text("by hand")).await);
    assert_eq!(lock(&phone.clipboard).0, text("by hand"));
    assert!(by_hand(picture(1, 40)).await);
    assert!(copy_stays(&pc, &phone, text("by itself")).await);
    // It does not go the other way.
    assert!(!phone.share.send_copy(&phone.peer(), &text("back")).await);
    assert_eq!(lock(&pc.clipboard).1, 0);
}

#[tokio::test(flavor = "multi_thread")]
async fn what_came_from_a_device_goes_nowhere_else() {
    let (pc, phone) = linked().await;
    let tablet = Device::new("tablet").await;
    phone.pair(&tablet.share.node).await;
    for device in [&pc, &phone, &tablet] {
        allow(device, true);
    }
    sleep(Duration::from_millis(300)).await;
    // Told there with other ends of its lines than it was sent with.
    pc.share.copied(Some(text("one\r\ntwo")));
    let arrives = async {
        while lock(&phone.clipboard).0 != text("one\ntwo") {
            sleep(Duration::from_millis(10)).await;
        }
    };
    timeout(Duration::from_secs(20), arrives).await.unwrap();
    phone.share.copied(Some(text("one\ntwo")));
    sleep(Duration::from_millis(500)).await;
    assert_eq!(lock(&tablet.clipboard).1, 0);
    assert_eq!(lock(&pc.clipboard).1, 0);
    // What its owner copies goes to both.
    assert!(copy_reaches(&phone, &tablet, text("own")).await);
    assert!(copy_reaches(&phone, &pc, text("own")).await);
}

#[tokio::test(flavor = "multi_thread")]
async fn what_is_copied_without_a_link_is_not_sent_later() {
    let (pc, phone) = linked().await;
    allow(&pc, true);
    allow(&phone, true);
    sleep(Duration::from_millis(300)).await;
    assert!(copy_reaches(&pc, &phone, text("before")).await);
    phone.share.node.disconnect(&phone.peer());
    while pc.share.node.link(&pc.peer()).is_some() {
        sleep(Duration::from_millis(10)).await;
    }
    pc.share.copied(Some(text("alone")));
    sleep(Duration::from_millis(300)).await;
    phone.share.node.connect(&phone.peer(), &[]).await.unwrap();
    sleep(Duration::from_millis(500)).await;
    assert_eq!(lock(&phone.clipboard).0, text("before"));
    assert!(copy_reaches(&pc, &phone, text("again")).await);
    assert!(copy_reaches(&phone, &pc, text("both ways")).await);
}

/// The start of a PNG of that size, and as many bytes as asked for.
fn picture(width: u32, len: usize) -> Copied {
    let mut png = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR".to_vec();
    png.extend([width.to_be_bytes(), [0, 0, 0, 1]].concat());
    png.resize(len, 7);
    Copied::Picture(png)
}

#[tokio::test(flavor = "multi_thread")]
async fn pictures_are_shared_like_text() {
    let (pc, phone) = linked().await;
    allow(&pc, true);
    assert!(copy_stays(&pc, &phone, picture(1, 40)).await);
    allow(&phone, true);
    sleep(Duration::from_millis(300)).await;
    assert!(copy_reaches(&pc, &phone, picture(1, 40)).await);
    assert!(copy_reaches(&phone, &pc, picture(2, 3 << 20)).await);
    // It does not come back.
    let writes = lock(&phone.clipboard).1;
    pc.share.copied(Some(picture(2, 3 << 20)));
    sleep(Duration::from_millis(300)).await;
    assert_eq!(lock(&phone.clipboard).1, writes);

    // A text does not wait for the largest picture, and is the last.
    pc.share.copied(Some(picture(3, MAX_PICTURE)));
    sleep(Duration::from_millis(5)).await;
    assert!(copy_reaches(&pc, &phone, text("after")).await);
    sleep(Duration::from_millis(500)).await;
    assert_eq!(lock(&phone.clipboard).0, text("after"));

    for wrong in [picture(1, MAX_PICTURE + 1), picture(u32::MAX, 40)] {
        let sent = pc.share.send_copy(&pc.peer(), &wrong).await;
        assert!(!sent);
        // Nor does the receiver believe the sender.
        let Copied::Picture(png) = wrong else {
            unreachable!()
        };
        let link = pc.share.node.link(&pc.peer()).unwrap();
        let (mut send, mut recv) = link.open_bi(PICTURE, 0).await.unwrap();
        let _ = send.write_u32(png.len() as u32).await;
        let _ = send.write_all(&png).await;
        assert!(recv.read_u8().await.is_err());
    }
    allow(&phone, false);
    assert!(copy_stays(&pc, &phone, picture(4, 40)).await);
    assert_eq!(lock(&phone.clipboard).0, text("after"));
}

/// The whole way, with the real clipboard.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "needs a desktop"]
async fn the_clipboard_of_this_computer_is_shared() {
    let (pc, phone) = linked().await;
    let _pc = Share::start(
        &pc.share.node,
        crate::screen::Screen::new(pc.share.node.clone(), None, None).0,
    );
    let (sender, mut told) = unbounded_channel();
    let program = Clipboard::open(|| true, move |text| drop(sender.send(text))).unwrap();
    program.write(&text("before")).unwrap();
    allow(&pc, true);
    allow(&phone, true);
    sleep(Duration::from_millis(300)).await;
    assert_eq!(lock(&phone.clipboard).1, 0);
    program.write(&text("from the pc")).unwrap();
    sleep(Duration::from_millis(500)).await;
    assert_eq!(*lock(&phone.clipboard), (text("from the pc"), 1));

    while told.try_recv().is_ok() {}
    assert!(phone.share.send_copy(&phone.peer(), &text("สวัสดี")).await);
    assert_eq!(told.recv().await.unwrap(), Some(text("สวัสดี")));
    sleep(Duration::from_millis(500)).await;
    assert_eq!(lock(&phone.clipboard).1, 1, "it came back");
    let by_hand = pc.share.send_clipboard(&pc.peer()).await;
    assert_eq!(by_hand, ClipboardSent::Sent);
    assert_eq!(lock(&phone.clipboard).0, text("สวัสดี"));
}

/// A phone without this feature has no handler at all, a computer refuses the kinds it does not
/// know.
#[tokio::test(flavor = "multi_thread")]
async fn a_peer_without_this_takes_nothing_and_stays_linked() {
    for computer in [false, true] {
        let dir = TempDir::new().unwrap();
        let old = Node::open(dir.path(), "old", DeviceKind::Computer).unwrap();
        old.start_host().await.unwrap();
        if computer {
            old.on_bi_stream(crate::ssh::server(&old));
        }
        let mut new = Device::new("new").await;
        new.pair(&old).await;
        let all = Grants {
            clipboard: true,
            files: true,
            ..Grants::default()
        };
        new.share.node.set_grants(&new.peer(), all).unwrap();
        let us = old.peers()[0].fingerprint.clone();
        old.set_grants(&us, all).unwrap();
        sleep(Duration::from_millis(300)).await;
        assert!(!new.share.send_copy(&new.peer(), &text("x")).await);
        new.send(&[new.put("a", b"1")]).await;
        let sent = new.reaches(TransferState::Asked).await;
        sleep(Duration::from_secs(1)).await;
        new.share.cancel(sent.id);
        new.reaches(TransferState::Cancelled).await;
        assert!(old.peers()[0].connected);
    }
}
