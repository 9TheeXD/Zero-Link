//! Sessions against the real sshd and our own server, over connections that are cut on purpose.
#![cfg(target_os = "linux")]
mod common;
use common::{Server as Sshd, new_host_key, noise, server};
use core_ssh::messages::*;
use core_ssh::*;
use std::fs;
use std::net::Ipv4Addr;
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt, copy_bidirectional};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{mpsc, watch};
use tokio::time::sleep;

/// A connection to `to` that can be cut, and swallow everything like a phone out of reach.
struct Cable {
    port: u16,
    cuts: watch::Sender<u32>,
    frozen: watch::Sender<bool>,
    used: Arc<AtomicU64>,
}

async fn cable(to: u16) -> Cable {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let (cuts, frozen) = (watch::Sender::new(0), watch::Sender::new(false));
    let used = Arc::new(AtomicU64::new(0));
    let (cut, freeze, count) = (cuts.subscribe(), frozen.subscribe(), used.clone());
    tokio::spawn(async move {
        while let Ok((tcp, _)) = listener.accept().await {
            count.fetch_add(1, Relaxed);
            let (mut cut, freeze) = (cut.clone(), freeze.clone());
            cut.mark_unchanged();
            tokio::spawn(async move {
                let other = TcpStream::connect((Ipv4Addr::LOCALHOST, to)).await.unwrap();
                let ((a, b), (c, d)) = (tcp.into_split(), other.into_split());
                let dead = AtomicBool::new(false);
                tokio::select! {
                    _ = cut.changed() => {}
                    () = carry(a, d, &freeze, &dead) => {}
                    () = carry(c, b, &freeze, &dead) => {}
                }
            });
        }
    });
    Cable {
        port,
        cuts,
        frozen,
        used,
    }
}

async fn carry(
    mut from: tokio::net::tcp::OwnedReadHalf,
    mut to: tokio::net::tcp::OwnedWriteHalf,
    frozen: &watch::Receiver<bool>,
    dead: &AtomicBool,
) {
    let mut buffer = vec![0; 64 << 10];
    while let Ok(n @ 1..) = from.read(&mut buffer).await {
        // This connection never comes back, a new one may.
        if dead.fetch_or(*frozen.borrow(), Relaxed) || *frozen.borrow() {
            std::future::pending::<()>().await;
        }
        if to.write_all(&buffer[..n]).await.is_err() {
            return;
        }
    }
}

impl Cable {
    fn cut(&self) {
        self.cuts.send_modify(|cuts| *cuts += 1);
    }
}

fn at(port: u16) -> Address {
    Address {
        host: "127.0.0.1".into(),
        port,
    }
}

fn hop(sshd: &Sshd, addresses: Vec<Address>) -> Hop {
    Hop {
        name: "home".into(),
        trust: format!("host-{}", sshd.port),
        addresses,
        user: sshd.user.clone(),
        key: None,
        password: None,
    }
}

fn target(hops: Vec<Hop>, keep: Keep) -> Target {
    Target {
        route: Route::Server { hops, proxy: None },
        keep,
        startup: None,
        variables: vec![],
        forwards: vec![],
    }
}

/// Everything that has happened in a session.
struct Seen {
    events: mpsc::Receiver<Event>,
    text: String,
    states: Vec<State>,
    returns: Vec<Return>,
    ports: Vec<Result<u16, String>>,
}

impl Seen {
    fn new(events: mpsc::Receiver<Event>) -> Self {
        Self {
            events,
            text: String::new(),
            states: vec![],
            returns: vec![],
            ports: vec![],
        }
    }

    async fn until(&mut self, what: &str, done: impl Fn(&Self) -> bool) {
        let end = tokio::time::Instant::now() + Duration::from_secs(25);
        while !done(self) {
            let event = tokio::time::timeout_at(end, self.events.recv()).await;
            let Ok(Some(event)) = event else {
                panic!(
                    "no {what}: {:?} {:?} {:?}",
                    self.states, self.returns, self.text
                )
            };
            match event {
                Event::State(state) => self.states.push(state),
                Event::Output(data) => self.text += &String::from_utf8_lossy(&data),
                Event::Returned(found) => self.returns.push(found),
                Event::Forward { port, .. } => self.ports.push(port),
                Event::System(system) => assert_ne!(system, ""),
            }
        }
    }

    async fn text(&mut self, text: &str) {
        self.until(text, |s| s.text.contains(text)).await;
    }

    async fn connected(&mut self) -> Kept {
        self.until("connection", |s| s.kept().is_some()).await;
        self.kept().unwrap()
    }

    fn kept(&self) -> Option<Kept> {
        match self.states.last() {
            Some(State::Connected { kept, .. }) => Some(*kept),
            _ => None,
        }
    }

    /// Waits for the next reconnect, says yes to a new host.
    async fn returned(&mut self) -> Return {
        self.returns.clear();
        self.until("return", |s| !s.returns.is_empty()).await;
        self.states.clear();
        self.connected().await;
        self.returns[0]
    }

    async fn ended(&mut self) -> (Option<u32>, Option<String>) {
        self.until("end", |s| {
            matches!(s.states.last(), Some(State::Ended { .. }))
        })
        .await;
        let last = self.states.pop();
        self.states.clear();
        match last {
            Some(State::Ended { code, error }) => {
                (code, error.map(|e| e.lines().next().unwrap().into()))
            }
            _ => unreachable!(),
        }
    }
}

/// Opens a session and trusts the server the first time.
async fn open(sessions: &Sessions, target: Target) -> (u64, Seen) {
    let (id, events) = sessions.open(target, Some((80, 24)));
    let mut seen = Seen::new(events);
    let asks = |s: &Seen| matches!(s.states.last(), Some(State::AskTrust { .. }));
    loop {
        seen.until("connection", |s| asks(s) || s.kept().is_some())
            .await;
        if !asks(&seen) {
            return (id, seen);
        }
        seen.states.clear();
        sessions.trust(id, true);
    }
}

async fn typed(sessions: &Sessions, id: u64, text: &str) {
    assert!(sessions.write(id, text.as_bytes().to_vec()).await);
}

#[tokio::test(flavor = "multi_thread")]
async fn another_address_takes_over() {
    let (Some(sshd), Some(other)) = (server(), server()) else {
        return;
    };
    let sessions = Sessions::new(sshd.dir.path());
    let silent = TcpListener::bind("127.0.0.1:0").await.unwrap(); // never says a word
    let one = target(vec![hop(&sshd, vec![at(sshd.port)])], Keep::Nothing);
    let (id, _seen) = open(&sessions, one).await;
    sessions.close(id);

    let sessions = Sessions::new(sshd.dir.path()); // has not seen which address is good
    let (good, wrong) = (cable(sshd.port).await, cable(other.port).await);
    // After all the others, or one of them could be given the same port.
    let refused = TcpListener::bind("127.0.0.1:0")
        .await
        .unwrap()
        .local_addr()
        .unwrap()
        .port();
    let silent = at(silent.local_addr().unwrap().port());
    // `wrong` is another machine that has this address at the place we are now.
    let addresses = vec![at(refused), silent, at(wrong.port), at(good.port)];
    let many = target(vec![hop(&sshd, addresses)], Keep::Nothing);
    let start = Instant::now();
    let (id, events) = sessions.open(many.clone(), Some((80, 24)));
    let mut seen = Seen::new(events);
    seen.connected().await;
    assert!(start.elapsed() < Duration::from_secs(5));
    let connecting = seen
        .states
        .iter()
        .filter(|s| matches!(s, State::Connecting { .. }));
    assert_eq!(connecting.count(), 4);
    assert!(
        !seen
            .states
            .iter()
            .any(|s| matches!(s, State::AskTrust { .. }))
    );
    assert_eq!(wrong.used.load(Relaxed), 1);
    sessions.close(id);

    let (id, mut seen) = open(&sessions, many).await;
    let first = State::Connecting {
        address: at(good.port),
        through: vec![],
    };
    assert_eq!(seen.states[0], first);
    typed(&sessions, id, "exit 3\n").await;
    assert_eq!(seen.ended().await, (Some(3), None));
    assert!(!sessions.write(id, b"x".to_vec()).await);
    sessions.retry(id);
    seen.connected().await;

    sessions.close(id);

    // Only the user can put a new key in the place of the known one, also in the middle.
    let one = target(vec![hop(&sshd, vec![at(good.port)])], Keep::Nothing);
    let (id, mut seen) = open(&sessions, one).await;
    new_host_key(sshd.dir.path());
    good.cut();
    seen.until("question", |s| {
        matches!(s.states.last(), Some(State::AskTrust { .. }))
    })
    .await;
    let Some(State::AskTrust {
        fingerprint,
        known: Some(known),
        ..
    }) = seen.states.last()
    else {
        panic!("{:?}", seen.states.last());
    };
    assert_ne!(fingerprint, known);
    sessions.trust(id, true);
    sessions.trust(id, true); // a second click answers nothing later
    seen.states.clear();
    seen.connected().await;
    new_host_key(sshd.dir.path());
    good.cut();
    seen.until("question", |s| {
        matches!(s.states.last(), Some(State::AskTrust { .. }))
    })
    .await;
    sessions.trust(id, false);
    assert_eq!(seen.ended().await.1.as_deref(), Some(HOST_CHANGED));
}

/// A proxy that knows only CONNECT.
async fn http_proxy() -> u16 {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((mut tcp, _)) = listener.accept().await {
            tokio::spawn(async move {
                let mut head = vec![];
                while !head.ends_with(b"\r\n\r\n") {
                    head.push(tcp.read_u8().await.unwrap());
                }
                let head = String::from_utf8(head).unwrap();
                let to = head
                    .strip_prefix("CONNECT ")
                    .unwrap()
                    .split(' ')
                    .next()
                    .unwrap();
                match TcpStream::connect(to).await {
                    Ok(mut other) => {
                        tcp.write_all(b"HTTP/1.1 200 OK\r\nX: y\r\n\r\n")
                            .await
                            .unwrap();
                        let _ = copy_bidirectional(&mut tcp, &mut other).await;
                    }
                    Err(_) => tcp.write_all(b"HTTP/1.1 502 Bad\r\n\r\n").await.unwrap(),
                }
            });
        }
    });
    port
}

async fn free_port() -> u16 {
    TcpListener::bind("127.0.0.1:0")
        .await
        .unwrap()
        .local_addr()
        .unwrap()
        .port()
}

#[tokio::test(flavor = "multi_thread")]
async fn through_other_hosts_and_proxies() {
    let (Some(a), Some(b), Some(c)) = (server(), server(), server()) else {
        return;
    };
    // All three let the same key in.
    let sessions = Sessions::new(a.dir.path());
    for sshd in [&b, &c] {
        fs::copy(
            a.dir.path().join("authorized"),
            sshd.dir.path().join("authorized"),
        )
        .unwrap();
    }
    let way = cable(a.port).await;
    let mut hops = vec![
        hop(&a, vec![at(way.port)]),
        hop(&b, vec![at(b.port)]),
        hop(&c, vec![at(free_port().await), at(c.port)]),
    ];
    hops[0].name = "first".into();
    hops[1].name = "second".into();
    let chain = target(hops.clone(), Keep::Nothing);
    let (id, mut seen) = open(&sessions, chain).await;
    let through = vec!["first".to_owned(), "second".into()];
    assert!(seen.states.contains(&State::Connecting {
        address: at(c.port),
        through
    }));
    typed(&sessions, id, "echo $SSH_CONNECTION\n").await;
    seen.text(&format!(" {}", c.port)).await;
    way.cut();
    assert_eq!(seen.returned().await, Return::Nothing);
    sessions.close(id);

    // OpenSSH as the SOCKS5 proxy, and as a check that ours is one too.
    let port = free_port().await;
    let key = a.dir.path().join("ssh_ed25519");
    let mut ssh = tokio::process::Command::new("ssh");
    ssh.args([
        "-F",
        "none",
        "-N",
        "-o",
        "StrictHostKeyChecking=no",
        "-o",
        "LogLevel=ERROR",
    ]);
    ssh.args(["-o", "UserKnownHostsFile=/dev/null", "-i"])
        .arg(key);
    ssh.args([
        "-D",
        &format!("127.0.0.1:{port}"),
        "-p",
        &a.port.to_string(),
    ]);
    let _ssh = ssh
        .arg(format!("{}@127.0.0.1", a.user))
        .kill_on_drop(true)
        .spawn()
        .unwrap();
    while TcpStream::connect(("127.0.0.1", port)).await.is_err() {
        sleep(Duration::from_millis(50)).await;
    }
    for (kind, port) in [
        (ProxyKind::Socks5, port),
        (ProxyKind::Http, http_proxy().await),
    ] {
        let proxy = Some(Proxy {
            kind,
            address: at(port),
        });
        let route = Route::Server {
            hops: hops[1..].to_vec(),
            proxy,
        };
        let (id, mut seen) = open(
            &sessions,
            Target {
                route,
                ..target(vec![], Keep::Nothing)
            },
        )
        .await;
        typed(&sessions, id, "echo o''k\n").await;
        seen.text("ok").await;
        sessions.close(id);
        let mut lost = hops[1].clone();
        lost.addresses = vec![at(free_port().await)];
        let route = Route::Server {
            hops: vec![lost],
            proxy: Some(Proxy {
                kind,
                address: at(port),
            }),
        };
        let (_, events) = sessions.open(
            Target {
                route,
                ..target(vec![], Keep::Nothing)
            },
            None,
        );
        assert_eq!(
            Seen::new(events).ended().await.1.as_deref(),
            Some(PROXY_REFUSED)
        );
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn what_runs_in_tmux_or_screen_goes_on() {
    let Some(sshd) = server() else { return };
    let sessions = Sessions::new(sshd.dir.path());
    let cable = cable(sshd.port).await;
    for (tool, keep, kept, found) in [
        ("tmux", Keep::Any, Kept::Tmux, Return::Tmux),
        ("screen", Keep::Screen, Kept::Screen, Return::Screen),
    ] {
        if !Path::new("/usr/bin").join(tool).exists() {
            println!("skipped: {tool} is not installed");
            continue;
        }
        let mut target = target(vec![hop(&sshd, vec![at(cable.port)])], keep);
        target.variables = vec![("GREETING".into(), "it's \"me\" \u{e9}".into())];
        target.startup = Some("echo start''ed; cd /usr/share".into());
        let (id, mut seen) = open(&sessions, target).await;
        assert_eq!(seen.kept(), Some(kept));
        seen.text("started").await;
        typed(&sessions, id, "echo \"[$GREETING]$PWD\"\n").await;
        seen.text("[it's \"me\" \u{e9}]/usr/share").await;
        sessions.resize(id, 90, 30);
        let sized = "until stty size | grep '30 90'; do sleep 0.1; done; echo [$TMUX$STY]\n";
        typed(&sessions, id, sized).await;
        seen.text("\n[]").await;
        // In a shell of its own: bash now and then goes on with a loop after Ctrl-C.
        let counter = "sh -c 'i=0; while sleep 0.1; do i=$((i+1)); echo n=$i=; done'\n";
        typed(&sessions, id, counter).await;
        seen.text("n=5=").await;
        cable.cut();
        seen.until("loss", |s| {
            matches!(s.states.last(), Some(State::Reconnecting { .. }))
        })
        .await;
        assert!(!sessions.write(id, b"echo lost\n".to_vec()).await);
        assert_eq!(seen.returned().await, found);
        assert_eq!(seen.kept(), Some(kept));
        seen.text("n=40=").await;
        assert!(!seen.text.contains("n=1=\r\nn=2=\r\nn=3=\r\nn=1="));
        typed(&sessions, id, "\x03").await;
        typed(&sessions, id, "echo al''ive; exit\n").await;
        seen.text("alive").await;
        assert_eq!(seen.ended().await, (None, None));

        // Closed by the user, it is gone from the server too.
        sessions.retry(id);
        seen.states.clear();
        seen.connected().await;
        typed(&sessions, id, "sleep 45678.9\n").await;
        eventually("start", || runs("45678.9")).await;
        sessions.close(id);
        eventually("end", || !runs("45678.9")).await;
    }
}

async fn eventually(what: &str, done: impl Fn() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(
            start.elapsed() < Duration::from_secs(8),
            "not in time: {what}"
        );
        sleep(Duration::from_millis(20)).await;
    }
}

fn runs(text: &str) -> bool {
    let command = |entry: fs::DirEntry| fs::read(entry.path().join("cmdline")).unwrap_or_default();
    let mut commands = fs::read_dir("/proc").unwrap().flatten().map(command);
    commands.any(|c| c.split(|b| *b == 0).any(|word| word == text.as_bytes()))
}

#[tokio::test(flavor = "multi_thread")]
async fn without_a_keeper_it_says_that_programs_have_ended() {
    let Some(sshd) = server() else { return };
    let sessions = Sessions::new(sshd.dir.path());
    let cable = cable(sshd.port).await;
    let folder = sshd.dir.path().join("it's a folder");
    fs::create_dir(&folder).unwrap();
    let mut target = target(vec![hop(&sshd, vec![at(cable.port)])], Keep::Nothing);
    target.variables = vec![("LC_GREETING".into(), "hello".into())];
    let (id, mut seen) = open(&sessions, target).await;
    typed(
        &sessions,
        id,
        "echo \"[$LC_GREETING]\"; sleep 0.5; exec sleep 34567.8\n",
    )
    .await;
    seen.text("[hello]").await;
    eventually("start", || runs("34567.8")).await;
    cable.cut();
    assert_eq!(seen.returned().await, Return::Nothing);
    eventually("end", || !runs("34567.8")).await;
    typed(
        &sessions,
        id,
        &format!(
            "cd \"{}\"; printf '\\033]7;file://h%s\\007' \"$PWD\"; echo th''ere\n",
            folder.display()
        ),
    )
    .await;
    seen.text("there").await;
    cable.cut();
    assert_eq!(seen.returned().await, Return::Nothing);
    seen.text.clear();
    typed(&sessions, id, "echo \"<$PWD>\"\n").await;
    seen.text(&format!("<{}>", folder.display())).await;

    let bad = Target {
        variables: vec![("A;reboot".into(), "".into())],
        ..self::target(vec![], Keep::Nothing)
    };
    let (_, events) = sessions.open(bad, None);
    assert_eq!(
        Seen::new(events).ended().await.1.as_deref(),
        Some(WRONG_SETTINGS)
    );
}

#[tokio::test(flavor = "multi_thread")]
async fn a_dead_link_is_noticed_and_a_hint_helps() {
    let Some(sshd) = server() else { return };
    let sessions = Sessions::new(sshd.dir.path());
    let cable = cable(sshd.port).await;
    let keep = target(vec![hop(&sshd, vec![at(cable.port)])], Keep::Tmux);
    let (id, mut seen) = open(&sessions, keep).await;
    if seen.kept() != Some(Kept::Tmux) {
        return println!("skipped: tmux is not installed");
    }
    sleep(Duration::from_secs(6)).await; // idle, but alive
    let lost = async |seen: &mut Seen, wake: bool| {
        seen.states.clear();
        cable.frozen.send_replace(true);
        typed(&sessions, id, "x").await;
        sleep(Duration::from_millis(200)).await;
        cable.frozen.send_replace(false);
        let start = Instant::now();
        if wake {
            sessions.wake();
        }
        let gone = |s: &Seen| matches!(s.states.last(), Some(State::Reconnecting { .. }));
        seen.until("loss", gone).await;
        let noticed = start.elapsed();
        assert_eq!(seen.returned().await, Return::Tmux);
        noticed
    };
    let alone = lost(&mut seen, false).await;
    let woken = lost(&mut seen, true).await;
    println!("noticed after {alone:?}, with a hint after {woken:?}");
    assert!(alone > Duration::from_secs(8) && alone < Duration::from_secs(16));
    assert!(woken < Duration::from_secs(5));
    sessions.close(id);
}

#[tokio::test(flavor = "multi_thread")]
async fn a_linked_device_loses_nothing() {
    let ours = Arc::new(Server::new(Duration::from_secs(60)));
    let dir = tempfile::tempdir().unwrap();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((tcp, _)) = listener.accept().await {
            let ours = ours.clone();
            tokio::spawn(async move {
                let allowed = Permissions {
                    terminal: true,
                    ..Default::default()
                };
                let _ = ours.serve(tcp, "me", allowed).await;
            });
        }
    });
    let cable = cable(port).await;
    let to = cable.port;
    let open: Opener = Arc::new(move || {
        Box::pin(async move { Ok(Box::new(TcpStream::connect(("127.0.0.1", to)).await?) as Pipe) })
    });
    let count =
        "i=0; while [ $i -lt 600000 ]; do i=$((i+1)); echo $i; done; sleep 23456.7 & exec cat";
    let route = Route::Linked {
        peer: "pc".into(),
        open,
        shell: Some(count.into()),
    };
    let sessions = Sessions::new(dir.path());
    let (id, events) = sessions.open(
        Target {
            route,
            ..target(vec![], Keep::Any)
        },
        Some((80, 24)),
    );
    let mut seen = Seen::new(events);
    assert_eq!(seen.connected().await, Kept::Exactly);
    for cut in 1..=4 {
        seen.until("output", |s| s.text.len() > cut * 800_000).await;
        cable.cut();
        assert_eq!(seen.returned().await, Return::Exact);
    }
    seen.text("\n600000\r\n").await;
    let expected: String = (1..=600_000).map(|i| format!("{i}\r\n")).collect();
    assert!(seen.text == expected);
    typed(&sessions, id, "a word\n").await;
    seen.text("a word\r\na word").await;
    typed(&sessions, id, "\x04").await;
    assert_eq!(seen.ended().await, (Some(0), None));

    // Closed by the user, nothing waits for a return.
    sessions.retry(id);
    seen.connected().await;
    seen.text.clear();
    let size = expected.len();
    seen.until("output", |s| s.text.len() >= size).await;
    eventually("start", || runs("23456.7")).await;
    sessions.close(id);
    eventually("end", || !runs("23456.7")).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn ports_and_copies_come_back() {
    let Some(sshd) = server() else { return };
    let sessions = Arc::new(Sessions::new(sshd.dir.path()));
    let cable = cable(sshd.port).await;
    let web = sshd.dir.path().join("web");
    fs::create_dir(&web).unwrap();
    fs::write(web.join("page"), "hello").unwrap();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let to = at(listener.local_addr().unwrap().port());
    tokio::spawn(async move {
        while let Ok((mut tcp, _)) = listener.accept().await {
            let _ = tcp.read(&mut [0; 4096]).await;
            let _ = tcp
                .write_all(b"HTTP/1.0 200 OK\r\nContent-Length: 5\r\n\r\nhello")
                .await;
        }
    });
    let mut target = target(vec![hop(&sshd, vec![at(cable.port)])], Keep::Any);
    target.forwards = vec![
        Rule::Local {
            port: 0,
            to: to.clone(),
        },
        Rule::Dynamic { port: 0 },
        Rule::Remote {
            port: 0,
            to: to.clone(),
        },
    ];
    // Without a terminal.
    let (id, events) = sessions.open(target, None);
    let mut seen = Seen::new(events);
    seen.until("question", |s| {
        matches!(s.states.last(), Some(State::AskTrust { .. }))
    })
    .await;
    sessions.trust(id, true);
    seen.until("ports", |s| s.ports.len() == 3).await;
    let ports: Vec<u16> = seen.ports.iter().map(|p| *p.as_ref().unwrap()).collect();
    let pages = async |remote: u16| {
        let get = async |proxy: &str, port: u16| {
            let url = format!("http://127.0.0.1:{port}/page");
            let mut curl = tokio::process::Command::new("curl");
            curl.args(["-s", "-m", "20", "--noproxy", "", "-x", proxy, &url]);
            curl.env_clear().output().await.unwrap().stdout
        };
        assert_eq!(get("", ports[0]).await, b"hello");
        assert_eq!(
            get(&format!("socks5h://127.0.0.1:{}", ports[1]), to.port).await,
            b"hello"
        );
        assert_eq!(get("", remote).await, b"hello");
    };
    pages(ports[2]).await;
    seen.ports.clear();
    cable.cut();
    // At once, while the connection is still being restored.
    let url = format!("http://127.0.0.1:{}/page", ports[0]);
    let mut curl = tokio::process::Command::new("curl");
    let page = curl
        .args(["-s", "-m", "20", &url])
        .env_clear()
        .output()
        .await
        .unwrap();
    assert_eq!(page.stdout, b"hello");
    seen.until("port", |s| !s.ports.is_empty()).await;
    pages(*seen.ports[0].as_ref().unwrap()).await;

    let data = noise(40 << 20);
    let from = sshd.dir.path().join("big");
    fs::write(&from, &data).unwrap();
    let (there, back) = (sshd.dir.path().join("there"), sshd.dir.path().join("back"));
    fs::create_dir(&there).unwrap();
    fs::create_dir(&back).unwrap();
    let cable = Arc::new(cable);
    let cuts = Arc::new(AtomicU64::new(0));
    let progress = || {
        let (cable, cuts, limit) = (cable.clone(), cuts.clone(), AtomicU64::new(10 << 20));
        move |p: Progress| {
            if p.done > limit.load(Relaxed) {
                limit.fetch_add(10 << 20, Relaxed);
                cuts.fetch_add(1, Relaxed);
                cable.cut();
            }
        }
    };
    let drain = tokio::spawn(async move { while seen.events.recv().await.is_some() {} });
    // So many cuts in a row would make it wait longer and longer.
    let all = sessions.clone();
    let hurry = tokio::spawn(async move {
        loop {
            sleep(Duration::from_millis(300)).await;
            all.wake();
        }
    });
    let into = there.as_os_str().as_encoded_bytes().to_vec();
    let (all, path) = (sessions.clone(), from.clone());
    let report = progress();
    // In a task of its own, as the app does it.
    let up = tokio::spawn(async move {
        all.upload(id, &path, &into, false, &Transfer::default(), report)
            .await
    });
    let sent = up.await.unwrap().unwrap();
    assert!(fs::read(there.join("big")).unwrap() == data);
    let transfer = Transfer::default();
    let down = sessions.download(id, &sent.path, &back, false, &transfer, progress());
    down.await.unwrap();
    assert!(fs::read(back.join("big")).unwrap() == data);
    assert!(cuts.load(Relaxed) >= 4, "{cuts:?}");
    let transfer = Transfer::default();
    let missing = sessions.download(id, b"/no such", &back, false, &transfer, |_| {});
    assert!(is(&missing.await.unwrap_err(), NOT_FOUND)); // no loss of connection, no second try
    sessions.close(id);
    drain.await.unwrap();
    hurry.abort();
}
