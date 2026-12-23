use super::*;
use core_net::{DeviceKind, Grants};
use core_ssh::{Return, State};
use std::fs;
use tempfile::TempDir;

struct Device {
    dir: TempDir,
    ssh: Arc<Ssh>,
}

impl Device {
    async fn new(name: &str) -> Self {
        let dir = TempDir::new().unwrap();
        let node = Node::open(dir.path(), name, DeviceKind::Computer).unwrap();
        node.start_host().await.unwrap();
        node.on_bi_stream(server(&node));
        let ssh = Arc::new(Ssh::new(node, dir.path()));
        Self { dir, ssh }
    }

    fn peer(&self) -> String {
        self.ssh.node.peers()[0].fingerprint.clone()
    }

    /// Waits until the other one knows, because it looks before it asks.
    async fn allow(&self, other: &Self, terminal: bool, files: bool, forward: bool) {
        let grants = Grants {
            terminal,
            files,
            forward,
            ..Grants::default()
        };
        self.ssh.node.set_grants(&self.peer(), grants).unwrap();
        while other.ssh.node.peers()[0].allowed != grants {
            sleep(Duration::from_millis(20)).await;
        }
    }

    fn open(&self, size: Option<(u16, u16)>, rule: Option<Rule>) -> u64 {
        let place = Place::Device {
            fingerprint: self.peer(),
        };
        self.ssh.open(place, size, rule).unwrap()
    }

    /// Takes events until one is the wanted one.
    async fn until<T>(&self, id: u64, mut wanted: impl FnMut(Event) -> Option<T>) -> T {
        let find = async {
            loop {
                let event = self.ssh.next_event(id).await.expect("closed");
                if let Some(found) = wanted(event) {
                    return found;
                }
            }
        };
        timeout(Duration::from_secs(30), find)
            .await
            .expect("not in time")
    }

    async fn connected(&self, id: u64) {
        self.until(id, |event| match event {
            Event::State(State::Connected { .. }) => Some(()),
            Event::State(State::Ended { error, .. }) => panic!("{error:?}"),
            _ => None,
        })
        .await;
    }

    async fn ended(&self, id: u64) -> String {
        self.until(id, |event| match event {
            Event::State(State::Ended { error, .. }) => Some(error.unwrap_or_default()),
            _ => None,
        })
        .await
    }

    async fn prints(&self, id: u64, wanted: &str) {
        let mut text = String::new();
        self.until(id, |event| {
            if let Event::Output(data) = event {
                text.push_str(&String::from_utf8_lossy(&data));
            }
            text.contains(wanted).then_some(())
        })
        .await;
    }

    async fn types(&self, id: u64, text: &str) {
        assert!(self.ssh.sessions.write(id, text.into()).await);
    }
}

fn runs(text: &str) -> bool {
    let commands = fs::read_dir("/proc").unwrap().flatten();
    let mut commands = commands.map(|e| fs::read(e.path().join("cmdline")).unwrap_or_default());
    commands.any(|c| {
        String::from_utf8_lossy(&c)
            .replace('\0', " ")
            .contains(text)
    })
}

#[tokio::test(flavor = "multi_thread")]
async fn a_linked_device_gets_what_its_owner_allows() {
    let (pc, phone) = (Device::new("pc").await, Device::new("phone").await);
    let uri = pc.ssh.node.new_pairing_code(true).unwrap().uri;
    let (before, after) = uri.split_once("h=").unwrap();
    let (_, after) = after.split_once('&').unwrap();
    let uri = format!("{before}h=127.0.0.1&{after}");
    phone.ssh.node.pair(&uri).await.unwrap();

    let id = phone.open(Some((80, 24)), None);
    assert_eq!(phone.ended(id).await, REFUSED);

    pc.allow(&phone, true, false, false).await;
    phone.ssh.sessions.retry(id);
    phone.connected(id).await;
    phone.types(id, "sleep 34567.8 & echo o''k\n").await;
    phone.prints(id, "ok").await;
    assert!(phone.ssh.files(id).await.is_err());

    // More rights need a new connection, but the terminal does not notice.
    pc.allow(&phone, true, true, true).await;
    let exact = |event| (event == Event::Returned(Return::Exact)).then_some(());
    phone.until(id, exact).await;
    phone.connected(id).await;

    let folder = pc.dir.path().join("shared");
    fs::create_dir(&folder).unwrap();
    let path = |path: &Path| path.to_str().unwrap().as_bytes().to_vec();
    let from = phone.dir.path().join("big");
    fs::write(&from, vec![7; 300 << 20]).unwrap();
    let files = phone.open(None, None);
    phone.connected(files).await;
    let copy = Copy::new(phone.ssh.clone(), files, true, path(&from), path(&folder));
    let copy = Arc::new(copy);
    let (steps, mut step) = mpsc::unbounded_channel();
    let run = |overwrite| {
        let steps = steps.clone();
        copy.run(overwrite, move |step| drop(steps.send(step)));
    };
    run(false);
    while !matches!(step.recv().await.unwrap(), Step::Progress(p) if p.done > 100 << 20) {}
    copy.pause().await;
    while let Ok(step) = step.try_recv() {
        assert!(matches!(step, Step::Progress(_)));
    }
    sleep(Duration::from_millis(200)).await;
    assert!(step.try_recv().is_err() && !folder.join("big").exists());
    assert_eq!(fs::read_dir(&folder).unwrap().count(), 1);
    run(false);
    let mut first = None;
    loop {
        match step.recv().await.unwrap() {
            Step::Progress(progress) => drop(first.get_or_insert(progress.done)),
            Step::Done(skipped) => break assert!(skipped.is_empty()),
            Step::Failed(e) => panic!("{e:#}"),
        }
    }
    assert!(first > Some(50 << 20), "it began again");
    assert_eq!(fs::metadata(folder.join("big")).unwrap().len(), 300 << 20);
    let list = phone
        .ssh
        .files(files)
        .await
        .unwrap()
        .list(&path(&folder))
        .await;
    assert_eq!(list.unwrap().len(), 1);

    // It would say it is open although nothing gets through.
    pc.allow(&phone, true, true, false).await;
    let to = core_ssh::Address {
        host: "localhost".into(),
        port: 1,
    };
    let tunnel = phone.open(None, Some(Rule::Local { port: 0, to }));
    assert_eq!(phone.ended(tunnel).await, REFUSED);
    phone.until(id, exact).await;

    // Another link, the same terminal.
    phone.ssh.node.disconnect(&phone.peer());
    let lost = |event| matches!(event, Event::State(State::Reconnecting { .. })).then_some(());
    phone.until(id, lost).await;
    phone.ssh.node.connect(&phone.peer(), &[]).await.unwrap();
    phone.ssh.sessions.wake();
    phone.until(id, exact).await;

    assert!(runs("sleep 34567.8"));
    pc.allow(&phone, false, true, false).await;
    assert_eq!(phone.ended(id).await, REFUSED);
    timeout(Duration::from_secs(5), async {
        while runs("sleep 34567.8") {
            sleep(Duration::from_millis(20)).await;
        }
    })
    .await
    .expect("the terminal outlives its permission");
    phone.ssh.close(id);
    assert!(phone.ssh.next_event(id).await.is_none());
}

/// The device may still answer for what is left when the permission is gone, and tell of it later.
#[tokio::test(flavor = "multi_thread")]
async fn a_forward_ends_with_its_permission_while_others_stay() {
    let (pc, phone) = (Device::new("pc").await, Device::new("phone").await);
    let uri = pc.ssh.node.new_pairing_code(true).unwrap().uri;
    let (before, after) = uri.split_once("h=").unwrap();
    let (_, after) = after.split_once('&').unwrap();
    let uri = format!("{before}h=127.0.0.1&{after}");
    phone.ssh.node.pair(&uri).await.unwrap();
    for _ in 0..10 {
        pc.allow(&phone, false, true, true).await;
        let to = core_ssh::Address {
            host: "localhost".into(),
            port: 1,
        };
        let tunnel = phone.open(None, Some(Rule::Local { port: 0, to }));
        phone.connected(tunnel).await;
        pc.allow(&phone, false, true, false).await;
        assert_eq!(phone.ended(tunnel).await, REFUSED);
        phone.ssh.close(tunnel);
    }
}

/// The linked device of `integration_test/ssh_test.dart`. It takes what it allows from the file
/// named by `ALLOWED`, for as long as that is there.
#[tokio::test(flavor = "multi_thread")]
#[ignore]
async fn the_device_of_the_app_test() {
    let allowed = std::env::var("ALLOWED").unwrap();
    let pc = Device::new("test-pc").await;
    println!("\n{}", pc.ssh.node.new_pairing_code(true).unwrap().uri);
    let mut last = Grants::default();
    while let Ok(allowed) = fs::read_to_string(&allowed) {
        let grants = Grants {
            terminal: allowed.contains("terminal"),
            files: allowed.contains("files"),
            forward: allowed.contains("forward"),
            ..Grants::default()
        };
        if grants != last {
            if let Some(peer) = pc.ssh.node.peers().pop() {
                pc.ssh.node.set_grants(&peer.fingerprint, grants).unwrap();
                last = grants;
            }
        }
        sleep(Duration::from_millis(100)).await;
    }
}
