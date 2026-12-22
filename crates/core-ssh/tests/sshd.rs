//! The client against the real OpenSSH server, on ports the OS picks.
#![cfg(unix)]
use core_ssh::messages::*;
use core_ssh::{Auth, Client, DeviceKey, Files, Kind, forget_host};
use std::os::unix::fs::symlink;
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::{
    Mutex,
    atomic::{AtomicU64, Ordering::Relaxed},
};
use std::time::{Duration, Instant};
use std::{fs, net::TcpListener};
use tempfile::TempDir;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tokio::time::timeout;

const SSHD: &str = "/usr/sbin/sshd";

struct Server {
    dir: TempDir,
    port: u16,
    user: String,
}

/// An sshd process for each connection, as inetd would start them: nothing has to guess a port.
fn server() -> Option<Server> {
    if !Path::new(SSHD).exists() {
        println!("skipped: {SSHD} is not installed");
        return None;
    }
    let _ = fs::create_dir_all("/run/sshd"); // needed only when the tests run as root
    let dir = tempfile::tempdir().unwrap();
    let path = |name: &str| dir.path().join(name).display().to_string();
    let user = Command::new("id").arg("-un").output().unwrap().stdout;
    let line = DeviceKey::load_or_create(dir.path())
        .unwrap()
        .public_line()
        .unwrap();
    fs::write(path("authorized"), line).unwrap();
    new_host_key(dir.path());
    let config = format!(
        "HostKey {}\nAuthorizedKeysFile {}\nStrictModes no\nUsePAM no\nPermitRootLogin yes\n\
         PasswordAuthentication no\nSubsystem sftp internal-sftp\nPidFile none\nAcceptEnv LC_*\n",
        path("host"),
        path("authorized"),
    );
    fs::write(path("config"), config).unwrap();
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let port = listener.local_addr().unwrap().port();
    let config = path("config");
    std::thread::spawn(move || {
        for tcp in listener.incoming().flatten() {
            let mut sshd = Command::new(SSHD);
            sshd.args(["-i", "-f", &config]).stderr(Stdio::null());
            sshd.stdin(std::os::fd::OwnedFd::from(tcp.try_clone().unwrap()));
            let mut sshd = sshd
                .stdout(std::os::fd::OwnedFd::from(tcp))
                .spawn()
                .unwrap();
            std::thread::spawn(move || sshd.wait());
        }
    });
    Some(Server {
        dir,
        port,
        user: String::from_utf8(user).unwrap().trim().into(),
    })
}

fn new_host_key(dir: &Path) {
    let _ = fs::remove_file(dir.join("host"));
    let mut keygen = Command::new("ssh-keygen");
    keygen
        .args(["-q", "-t", "ed25519", "-N", "", "-f"])
        .arg(dir.join("host"));
    assert!(keygen.status().unwrap().success());
}

impl Server {
    async fn login(&self, auth: Vec<Auth>, accept: Option<&str>) -> anyhow::Result<Client> {
        Client::connect(
            self.dir.path(),
            "127.0.0.1",
            self.port,
            &self.user,
            auth,
            accept,
        )
        .await
    }

    fn device(&self) -> Vec<Auth> {
        vec![Auth::Device(
            DeviceKey::load_or_create(self.dir.path()).unwrap(),
        )]
    }

    async fn connect(&self) -> Client {
        let error = self
            .login(self.device(), None)
            .await
            .err()
            .unwrap()
            .to_string();
        let (sentence, fingerprint) = error.split_once('\n').unwrap();
        assert_eq!(sentence, UNKNOWN_HOST);
        self.login(self.device(), Some(fingerprint)).await.unwrap()
    }
}

fn sentence<T>(result: anyhow::Result<T>) -> String {
    result
        .err()
        .expect("an error")
        .to_string()
        .lines()
        .next()
        .unwrap()
        .into()
}

#[tokio::test(flavor = "multi_thread")]
async fn trust_and_login() {
    let Some(server) = server() else { return };
    assert_eq!(
        sentence(server.login(server.device(), Some("SHA256:other")).await),
        UNKNOWN_HOST
    );
    server.connect().await.close().await;
    server.login(server.device(), None).await.unwrap(); // known by now

    let wrong = tempfile::tempdir().unwrap();
    let wrong = DeviceKey::load_or_create(wrong.path()).unwrap();
    assert_eq!(
        sentence(server.login(vec![Auth::Device(wrong)], None).await),
        LOGIN_REFUSED
    );
    assert_eq!(sentence(server.login(vec![], None).await), LOGIN_REFUSED);
    let pem = fs::read_to_string(server.dir.path().join("ssh_ed25519")).unwrap();
    let key = Auth::Key {
        pem: pem.into(),
        passphrase: None,
    };
    server.login(vec![key], None).await.unwrap();

    new_host_key(server.dir.path());
    let error = server
        .login(server.device(), None)
        .await
        .err()
        .unwrap()
        .to_string();
    let (first, fingerprint) = error.split_once('\n').unwrap();
    assert_eq!(first, HOST_CHANGED);
    // Not even a confirmed fingerprint replaces a known key.
    assert_eq!(
        sentence(server.login(server.device(), Some(fingerprint)).await),
        HOST_CHANGED
    );
    forget_host(server.dir.path(), "127.0.0.1", server.port).unwrap();
    server.connect().await;
}

#[tokio::test(flavor = "multi_thread")]
async fn commands_and_terminals() {
    let Some(server) = server() else { return };
    let client = server.connect().await;
    let output = client.exec("echo out; echo err >&2; exit 7").await.unwrap();
    assert_eq!(
        (&*output.stdout, &*output.stderr),
        (&b"out\n"[..], &b"err\n"[..])
    );
    assert_eq!(output.code, Some(7));
    assert!(client.shells().await.unwrap().is_empty()); // no Zero Link here

    let (input, mut output) = client.shell(80, 24, "xterm-256color", None).await.unwrap();
    input
        .write(b"stty size; echo $TERM\n".to_vec())
        .await
        .unwrap();
    let seen = read_until(&mut output, "xterm-256color").await;
    assert!(seen.contains("24 80"), "{seen}");
    input.resize(101, 33).await.unwrap();
    input.write(b"stty size; exit 5\n".to_vec()).await.unwrap();
    read_until(&mut output, "33 101").await;
    while output.read().await.is_some() {}
    assert_eq!(output.exit_code(), Some(5));

    // A server that goes away ends everything instead of leaving it waiting.
    let (input, mut output) = client.shell(80, 24, "xterm", Some("cat")).await.unwrap();
    client.close().await;
    timeout(Duration::from_secs(5), async {
        while output.read().await.is_some() {}
    })
    .await
    .unwrap();
    assert_eq!(output.exit_code(), None);
    assert_eq!(sentence(input.write(b"x".to_vec()).await), CLOSED);
}

async fn read_until(output: &mut core_ssh::ShellOutput, text: &str) -> String {
    let mut seen = String::new();
    while !seen.contains(text) {
        let data = timeout(Duration::from_secs(10), output.read()).await;
        let data = data
            .unwrap_or_else(|_| panic!("no {text:?} in {seen:?}"))
            .expect("output");
        seen += &String::from_utf8_lossy(&data);
    }
    seen
}

/// Answers every connection with what it receives.
async fn echo() -> u16 {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((mut tcp, _)) = listener.accept().await {
            tokio::spawn(async move {
                let (mut read, mut write) = tcp.split();
                let _ = tokio::io::copy(&mut read, &mut write).await;
            });
        }
    });
    port
}

async fn echoes(port: u16) -> bool {
    let Ok(mut tcp) = TcpStream::connect(("127.0.0.1", port)).await else {
        return false;
    };
    let sent = vec![7; 1 << 20];
    let (mut read, mut write) = tcp.split();
    let send = async {
        write.write_all(&sent).await?;
        write.shutdown().await
    };
    let mut received = vec![];
    let ok = tokio::join!(send, read.read_to_end(&mut received));
    ok.0.is_ok() && ok.1.is_ok() && received == sent
}

#[tokio::test(flavor = "multi_thread")]
async fn forwarding_both_ways() {
    let Some(server) = server() else { return };
    let client = server.connect().await;
    let target = echo().await;
    let forward = client.forward(0, "127.0.0.1", target).await.unwrap();
    assert!(echoes(forward.port).await);
    // A port in use is no error, only not the one that was preferred.
    let other = client
        .forward(forward.port, "127.0.0.1", target)
        .await
        .unwrap();
    assert!(other.port != forward.port && echoes(other.port).await);
    let port = forward.port;
    drop(forward);
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert!(TcpStream::connect(("127.0.0.1", port)).await.is_err());

    let remote = client.forward_back(0, target).await.unwrap();
    assert!(remote != 0 && echoes(remote).await);
    client.stop_forward_back(remote).await.unwrap();
    assert!(!echoes(remote).await);
}

fn noise(length: usize) -> Vec<u8> {
    let mut state = 1u64;
    let mut next = || {
        state = state
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (state >> 56) as u8
    };
    (0..length).map(|_| next()).collect()
}

/// Copies with `copy` and stops it once `enough` bytes are done.
async fn cancelled<T>(
    enough: u64,
    copy: impl AsyncFnOnce(&(dyn Fn(core_ssh::Progress) + Sync)) -> T,
) {
    let (stop, stopped) = tokio::sync::watch::channel(false);
    let progress = move |p: core_ssh::Progress| {
        if p.done >= enough {
            stop.send_replace(true);
        }
    };
    let mut stopped = stopped;
    tokio::select! {
        biased;
        _ = stopped.wait_for(|stop| *stop) => {}
        _ = copy(&progress) => panic!("it should have been stopped"),
    }
}

async fn round_trip(files: &Files, dir: &Path) {
    let data = noise(50 << 20);
    let (here, there, back) = (dir.join("here"), dir.join("there"), dir.join("back"));
    for folder in [&here, &there, &back] {
        fs::create_dir(folder).unwrap();
    }
    let source = here.join("big file");
    fs::write(&source, &data).unwrap();
    let into = there.as_os_str().as_encoded_bytes();

    cancelled(10 << 20, async |p| {
        files.upload(&source, into, false, p).await
    })
    .await;
    assert!(!there.join("big file").exists());
    let first = Mutex::new(vec![]);
    let progress = |p: core_ssh::Progress| first.lock().unwrap().push(p.done);
    let sent = files.upload(&source, into, false, progress).await.unwrap();
    // The first report says how much was there already.
    assert!(
        first.lock().unwrap()[1] > 1 << 20,
        "{:?}",
        &first.lock().unwrap()[..3]
    );
    assert!(fs::read(there.join("big file")).unwrap() == data);
    assert_eq!(
        sentence(files.upload(&source, into, false, |_| {}).await),
        EXISTS
    );
    files.upload(&source, into, true, |_| {}).await.unwrap();

    cancelled(10 << 20, async |p| {
        files.download(&sent.path, &back, false, p).await
    })
    .await;
    assert!(!back.join("big file").exists());
    first.lock().unwrap().clear();
    files
        .download(&sent.path, &back, false, progress)
        .await
        .unwrap();
    assert!(first.lock().unwrap()[1] > 1 << 20);
    assert!(fs::read(back.join("big file")).unwrap() == data);
    assert_eq!(
        sentence(files.download(&sent.path, &back, false, |_| {}).await),
        EXISTS
    );
    // Nothing partial is left behind by a copy that ended well.
    assert_eq!(
        fs::read_dir(&there).unwrap().count() + fs::read_dir(&back).unwrap().count(),
        2
    );
}

#[tokio::test(flavor = "multi_thread")]
async fn files() {
    use std::os::unix::ffi::OsStrExt;
    let Some(server) = server() else { return };
    let client = server.connect().await;
    let files = client.files().await.unwrap();
    let dir = tempfile::tempdir().unwrap();
    let at = |name: &str| dir.path().join(name).into_os_string().into_encoded_bytes();
    assert!(files.home().await.unwrap().starts_with(b"/"));
    round_trip(&files, dir.path()).await;

    // A folder with names no other system would take, and links that lead out of it.
    let tree = dir.path().join("tree");
    let keep = dir.path().join("keep");
    fs::create_dir_all(tree.join("a/b")).unwrap();
    fs::create_dir(&keep).unwrap();
    fs::write(keep.join("precious"), "x").unwrap();
    for name in [
        &b"plain"[..],
        b"a\\b",
        b"\xff\xfe",
        b"NUL",
        b"c:d",
        b"new\nline",
    ] {
        fs::write(tree.join(std::ffi::OsStr::from_bytes(name)), name).unwrap();
    }
    fs::write(tree.join("a/b/empty"), "").unwrap();
    symlink(&keep, tree.join("link")).unwrap();
    symlink("nowhere", tree.join("broken")).unwrap();
    let list = files.list(&at("tree")).await.unwrap();
    assert_eq!(list.len(), 9);
    let plain = list.iter().find(|e| e.name == "plain").unwrap();
    assert_eq!(
        (plain.kind, plain.size, plain.permissions),
        (Kind::File, 5, 0o644)
    );
    assert!(plain.modified > 1_600_000_000);
    assert_eq!(list.iter().filter(|e| e.kind == Kind::Link).count(), 2);

    let back = dir.path().join("back");
    let copied = files
        .download(&at("tree"), &back, false, |_| {})
        .await
        .unwrap();
    assert_eq!(copied.path, back.join("tree"));
    assert_eq!(copied.skipped.len(), 2, "{:?}", copied.skipped);
    assert_eq!(
        fs::read(back.join("tree/\u{fffd}\u{fffd}")).unwrap(),
        b"\xff\xfe"
    );
    assert!(back.join("tree/a/b/empty").exists() && !back.join("tree/link").exists());

    let total = AtomicU64::new(0);
    let progress = |p: core_ssh::Progress| total.store(p.total, Relaxed);
    let sent = files
        .upload(&back.join("tree"), &at("there"), false, progress)
        .await
        .unwrap();
    assert!(sent.skipped.is_empty() && total.load(Relaxed) > 0);
    assert_eq!(files.list(&sent.path).await.unwrap().len(), 7);

    assert_eq!(
        sentence(files.rename(&at("tree"), &at("keep")).await),
        EXISTS
    );
    files.rename(&at("tree"), &at("moved")).await.unwrap();
    assert!(files.remove(&at("moved"), false).await.is_err());
    assert!(dir.path().join("moved/plain").exists());
    files.remove(&at("moved"), true).await.unwrap();
    assert!(!dir.path().join("moved").exists() && keep.join("precious").exists());
    assert_eq!(sentence(files.stat(&at("moved")).await), NOT_FOUND);
    files.create_folder(&at("new")).await.unwrap();
    assert_eq!(files.stat(&at("new")).await.unwrap().kind, Kind::Folder);
}

/// cargo test -p core-ssh --release --test sshd -- --ignored --nocapture
#[tokio::test(flavor = "multi_thread")]
#[ignore = "takes a while"]
async fn speed() {
    let Some(server) = server() else { return };
    let client = server.connect().await;
    let files = client.files().await.unwrap();
    let dir = tempfile::tempdir().unwrap();
    measure(&files, dir.path()).await;
}

async fn measure(files: &Files, dir: &Path) {
    let source = dir.join("1g");
    fs::write(&source, vec![7; 1 << 30]).unwrap();
    for folder in ["up", "down"] {
        fs::create_dir(dir.join(folder)).unwrap();
    }
    let start = Instant::now();
    let up = dir.join("up").into_os_string().into_encoded_bytes();
    let sent = files.upload(&source, &up, false, |_| {}).await.unwrap();
    println!("up {:.0} MB/s", 1073.7 / start.elapsed().as_secs_f64());
    let start = Instant::now();
    files
        .download(&sent.path, &dir.join("down"), false, |_| {})
        .await
        .unwrap();
    println!("down {:.0} MB/s", 1073.7 / start.elapsed().as_secs_f64());
}
