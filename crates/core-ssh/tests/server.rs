//! The client against our own server, over a stream as a link would give it.
#![cfg(target_os = "linux")]
use core_ssh::messages::*;
use core_ssh::{Address, Client, Permissions, Resumed, Server, ShellOutput, Transfer};
use std::fs;
use std::path::Path;
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt, copy_bidirectional, duplex};
use tokio::net::{TcpListener, TcpStream};
use tokio::task::JoinHandle;
use tokio::time::{sleep, timeout};

const ALL: Permissions = Permissions {
    terminal: true,
    files: true,
    forward: true,
};
const KEEP: Duration = Duration::from_secs(60);

/// A client, and the task that is its connection: aborting it cuts the connection.
async fn link(
    server: &Arc<Server>,
    peer: &str,
    permissions: Permissions,
) -> (Arc<Client>, JoinHandle<()>) {
    let (here, there) = duplex(64 << 10);
    let (server, name) = (server.clone(), peer.to_owned());
    let task = tokio::spawn(async move {
        let _ = server.serve(there, &name, permissions).await;
    });
    (Client::over(here, peer).await.unwrap().into(), task)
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

async fn read_until(output: &mut ShellOutput, text: &str) -> String {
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

async fn eventually(what: &str, done: impl Fn() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(
            start.elapsed() < Duration::from_secs(5),
            "not in time: {what}"
        );
        sleep(Duration::from_millis(20)).await;
    }
}

/// Whether a process with this text in its command line runs.
fn runs(text: &str) -> bool {
    let command = |entry: fs::DirEntry| fs::read(entry.path().join("cmdline")).unwrap_or_default();
    let mut commands = fs::read_dir("/proc").unwrap().flatten().map(command);
    commands.any(|c| c.split(|b| *b == 0).any(|word| word == text.as_bytes()))
}

#[tokio::test(flavor = "multi_thread")]
async fn commands_and_terminals() {
    let server = Arc::new(Server::new(KEEP));
    let (client, _task) = link(&server, "a", ALL).await;
    let output = client.exec("echo out; echo err >&2; exit 7").await.unwrap();
    assert_eq!(
        (&*output.stdout, &*output.stderr),
        (&b"out\n"[..], &b"err\n"[..])
    );
    assert_eq!(output.code, Some(7));
    assert_eq!(client.exec("cat").await.unwrap().code, Some(0)); // its input ends
    let output = client.exec("head -c 3000000 /dev/zero").await.unwrap();
    assert_eq!(output.stdout.len(), 3_000_000);

    let shells = client.shells().await.unwrap();
    assert!(!shells.is_empty());
    let (input, mut output) = client.shell(80, 24, "xterm-256color", None).await.unwrap();
    input
        .write(b"stty size; echo $TERM $0\n".to_vec())
        .await
        .unwrap();
    let shell = shells[0].rsplit('/').next().unwrap();
    let seen = read_until(&mut output, &format!("xterm-256color -{shell}")).await;
    assert!(seen.contains("24 80"), "{seen}");
    input.resize(101, 33).await.unwrap();
    input.write(b"stty size; exit 5\n".to_vec()).await.unwrap();
    read_until(&mut output, "33 101").await;
    while output.read().await.is_some() {}
    assert_eq!(output.exit_code(), Some(5));
}

#[tokio::test(flavor = "multi_thread")]
async fn a_fast_program_waits_for_a_slow_reader() {
    let server = Arc::new(Server::new(KEEP));
    let (client, _task) = link(&server, "a", ALL).await;
    let (input, mut output) = client.shell(80, 24, "xterm", Some("yes")).await.unwrap();
    sleep(Duration::from_secs(1)).await; // nobody reads
    let memory = || {
        let status = fs::read_to_string("/proc/self/status").unwrap();
        let line = status
            .lines()
            .find(|l| l.starts_with("VmRSS"))
            .unwrap()
            .to_owned();
        line.split_whitespace()
            .nth(1)
            .unwrap()
            .parse::<u64>()
            .unwrap()
            / 1024
    };
    let before = memory();
    let (start, mut bytes) = (Instant::now(), 0);
    while bytes < 100 << 20 {
        bytes += output.read().await.unwrap().len();
    }
    println!("yes: {:.0} MB/s", 104.9 / start.elapsed().as_secs_f64());
    assert!(
        memory() < before + 64,
        "{before} MB grew to {} MB",
        memory()
    );
    input.write(vec![3]).await.unwrap(); // Ctrl-C
    while output.read().await.is_some() {}
    assert!(output.exit_code().is_some());
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_is_allowed_by_itself() {
    let server = Arc::new(Server::new(KEEP));
    let dir = tempfile::tempdir().unwrap();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let check = async |permissions: Permissions| {
        let (client, _task) = link(&server, "a", permissions).await;
        let refused = |r: anyhow::Result<()>| {
            r.map_or_else(|e| sentence::<()>(Err(e)) == REFUSED, |()| false)
        };
        let marker = dir.path().join("marker");
        let exec = client
            .exec(&format!("touch {}", marker.display()))
            .await
            .map(drop);
        assert_eq!(!permissions.terminal, refused(exec));
        assert_eq!(marker.exists(), permissions.terminal);
        let _ = fs::remove_file(&marker);
        let shell = client.shell(80, 24, "xterm", None).await.map(drop);
        assert_eq!(!permissions.terminal, refused(shell));
        let shell = client
            .lasting_shell("k", None, 80, 24, "xterm", None)
            .await
            .map(drop);
        assert_eq!(!permissions.terminal, refused(shell));
        assert_eq!(
            client.shells().await.unwrap().is_empty(),
            !permissions.terminal
        );
        assert_eq!(!permissions.files, refused(client.files().await.map(drop)));
        let forward = client.forward(0, "127.0.0.1", port).await.unwrap();
        let mut tcp = TcpStream::connect(("127.0.0.1", forward.port))
            .await
            .unwrap();
        let reached = timeout(Duration::from_millis(500), async {
            tokio::select! {
                Ok(_) = listener.accept() => true,
                _ = tcp.read_u8() => false,
            }
        });
        assert_eq!(reached.await, Ok(permissions.forward));
        assert!(refused(
            client
                .forward_back(
                    0,
                    Address {
                        host: "127.0.0.1".into(),
                        port
                    }
                )
                .await
                .map(drop)
        )); // the server never listens
    };
    let none = Permissions::default();
    check(none).await;
    check(Permissions {
        terminal: true,
        ..none
    })
    .await;
    check(Permissions {
        files: true,
        ..none
    })
    .await;
    check(Permissions {
        forward: true,
        ..none
    })
    .await;

    // Only this device, not the network behind it.
    let (client, _task) = link(&server, "a", ALL).await;
    for host in ["0.0.0.0", "127.0.0.2", "example.com", "192.168.0.1"] {
        let forward = client.forward(0, host, port).await.unwrap();
        let mut tcp = TcpStream::connect(("127.0.0.1", forward.port))
            .await
            .unwrap();
        assert!(matches!(tcp.read(&mut [0]).await, Ok(0) | Err(_)), "{host}");
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_outlives_the_connection() {
    let server = Arc::new(Server::new(KEEP));
    let (client, task) = link(&server, "a", ALL).await;
    let dir = tempfile::tempdir().unwrap();
    let marker = dir.path().join("half");
    // One in the terminal's foreground, one in its background, and one that ignores a hangup.
    let (input, mut output) = client.shell(80, 24, "xterm", Some("sh")).await.unwrap();
    input
        .write(b"sleep 98761 & (trap '' HUP TERM; sleep 98762) &\necho rea''dy\n".to_vec())
        .await
        .unwrap();
    read_until(&mut output, "ready").await;
    // A line without Enter must not run because the connection ends.
    input
        .write(format!("touch {}", marker.display()).into_bytes())
        .await
        .unwrap();
    read_until(&mut output, "touch").await;
    let (_cat, _output) = client
        .shell(80, 24, "xterm", Some("sleep 98763"))
        .await
        .unwrap();
    let exec = tokio::spawn({
        let client = client.clone();
        async move { client.exec("sleep 98764 & sleep 98765").await }
    });
    let all = ["98761", "98762", "98763", "98764", "98765"];
    eventually("start", || all.iter().all(|n| runs(n))).await;
    task.abort();
    eventually("end", || !all.iter().any(|n| runs(n))).await;
    assert_eq!(sentence(exec.await.unwrap()), CLOSED);
    assert!(!marker.exists());
    timeout(Duration::from_secs(1), client.closed())
        .await
        .unwrap();

    // Closing one terminal, or giving up a command, ends just that.
    let (client, _task) = link(&server, "a", ALL).await;
    let shell = client
        .shell(80, 24, "xterm", Some("sleep 98766"))
        .await
        .unwrap();
    let exec = timeout(Duration::from_secs(1), client.exec("sleep 98767"));
    assert!(exec.await.is_err());
    drop(shell);
    eventually("close", || !runs("98766") && !runs("98767")).await;
    assert_eq!(client.exec("echo x").await.unwrap().stdout, b"x\n");
}

#[tokio::test(flavor = "multi_thread")]
async fn a_lasting_terminal_misses_and_repeats_nothing() {
    let server = Arc::new(Server::new(KEEP));
    let (mut client, mut task) = link(&server, "a", ALL).await;
    // More than the history holds, so that it also has to wait for the client.
    let count = "i=0; while [ $i -lt 1500000 ]; do i=$((i+1)); echo $i; done; exit 3";
    let shell = |client: Arc<Client>, from| async move {
        let shell = client
            .lasting_shell("key", from, 80, 24, "xterm", Some(count))
            .await
            .unwrap();
        (client, shell)
    };
    let (kept, (mut input, mut output, resumed)) = shell(client, None).await;
    client = kept;
    assert_eq!(resumed, Resumed::New);
    let mut seen: Vec<u8> = vec![];
    let mut cuts = 0;
    loop {
        match output.read().await {
            Some(data) => seen.extend(data),
            None if output.exit_code().is_some() => break,
            None => {}
        }
        if seen.len() > (cuts + 1) * 1_500_000 && cuts < 5 {
            cuts += 1;
            task.abort();
            let _ = (&mut task).await;
            assert_eq!(output.position(), seen.len() as u64);
            (client, task) = link(&server, "a", ALL).await;
            let (kept, again) = shell(client, Some(seen.len() as u64)).await;
            client = kept;
            assert_eq!(
                again.2,
                Resumed::Same {
                    start: seen.len() as u64
                }
            );
            (input, output) = (again.0, again.1);
        }
    }
    assert_eq!((cuts, output.exit_code()), (5, Some(3)));
    let expected: String = (1..=1_500_000).map(|i| format!("{i}\r\n")).collect();
    assert!(String::from_utf8(seen).unwrap() == expected);
    drop(input);

    // Closed by its user, it is gone.
    sleep(Duration::from_millis(200)).await;
    let (_client, (_, _, resumed)) = shell(client, Some(5)).await;
    assert_eq!(resumed, Resumed::Gone);
}

#[tokio::test(flavor = "multi_thread")]
async fn how_a_lasting_terminal_ends() {
    let server = Arc::new(Server::new(Duration::from_secs(1)));
    let (client, task) = link(&server, "a", ALL).await;
    let open = async |client: &Client, key, from, sleep: &str| {
        let sleep = format!("exec sleep {sleep}");
        client
            .lasting_shell(key, from, 80, 24, "xterm", Some(&sleep))
            .await
            .unwrap()
    };
    let _kept = open(&client, "kept", None, "87651").await;
    let closed = open(&client, "closed", None, "87652").await;
    eventually("start", || runs("87651") && runs("87652")).await;
    drop(closed);
    eventually("close", || !runs("87652")).await;

    // Another peer cannot reach it, even with its key.
    let (other, _other) = link(&server, "b", ALL).await;
    assert_eq!(open(&other, "kept", Some(0), "1").await.2, Resumed::Gone);

    // A second connection of the same peer takes over, and the first cannot end it any more.
    let (second, second_task) = link(&server, "a", ALL).await;
    let (_input, _output, resumed) = open(&second, "kept", Some(0), "1").await;
    assert_eq!(resumed, Resumed::Same { start: 0 });
    drop(_kept);
    sleep(Duration::from_millis(1500)).await; // longer than it is kept without a client
    assert!(runs("87651"));

    task.abort();
    second_task.abort();
    sleep(Duration::from_millis(300)).await;
    assert!(runs("87651"));
    eventually("time runs out", || !runs("87651")).await;

    let (client, task) = link(&server, "a", ALL).await;
    let _kept = open(&client, "revoked", None, "87653").await;
    eventually("start", || runs("87653")).await;
    task.abort();
    let _ = task.await;
    server.revoke("a");
    eventually("revoke", || !runs("87653")).await;

    let (client, task) = link(&server, "a", ALL).await;
    let _kept = open(&client, "exit", None, "87654").await;
    eventually("start", || runs("87654")).await;
    task.abort();
    let _ = task.await;
    drop(server);
    eventually("exit", || !runs("87654")).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn files() {
    let server = Arc::new(Server::new(KEEP));
    let (client, _task) = link(&server, "a", ALL).await;
    let files = client.files().await.unwrap();
    let dir = tempfile::tempdir().unwrap();
    let at = |name: &str| dir.path().join(name).into_os_string().into_encoded_bytes();
    fs::create_dir_all(dir.path().join("tree/a/b")).unwrap();
    fs::write(dir.path().join("tree/a/file"), "hello").unwrap();
    fs::create_dir(dir.path().join("keep")).unwrap();
    std::os::unix::fs::symlink(dir.path().join("keep"), dir.path().join("tree/link")).unwrap();
    assert!(
        std::process::Command::new("mkfifo")
            .arg(dir.path().join("tree/pipe"))
            .status()
            .unwrap()
            .success()
    );

    let copied = files
        .download(
            &at("tree"),
            &dir.path().join("back"),
            false,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    assert_eq!(copied.skipped.len(), 2);
    assert_eq!(
        fs::read(dir.path().join("back/tree/a/file")).unwrap(),
        b"hello"
    );
    files
        .upload(
            &dir.path().join("back/tree"),
            &at("tree/a"),
            false,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    assert_eq!(
        fs::read(dir.path().join("tree/a/tree/a/file")).unwrap(),
        b"hello"
    );
    files
        .upload(
            &dir.path().join("back/tree"),
            &at("tree/a"),
            true,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    assert_eq!(
        sentence(files.rename(&at("tree"), &at("keep")).await),
        EXISTS
    );
    assert_eq!(sentence(files.list(&at("none")).await), NOT_FOUND);
    files.remove(&at("tree"), true).await.unwrap();
    assert!(!dir.path().join("tree").exists() && dir.path().join("keep").exists());

    let many = dir.path().join("many");
    fs::create_dir(&many).unwrap();
    for i in 0..1000 {
        fs::write(many.join(i.to_string()), vec![1; i]).unwrap();
    }
    assert_eq!(files.list(&at("many")).await.unwrap().len(), 1000);
    files
        .download(
            &at("many"),
            &dir.path().join("back"),
            false,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    assert_eq!(
        fs::read(dir.path().join("back/many/999")).unwrap().len(),
        999
    );
}

/// The programs of OpenSSH against our server, through a socket file and socat.
#[tokio::test(flavor = "multi_thread")]
async fn openssh_as_the_client() {
    if ["ssh", "sftp", "socat"]
        .iter()
        .any(|p| !Path::new("/usr/bin").join(p).exists())
    {
        println!("skipped: ssh, sftp or socat is not installed");
        return;
    }
    let dir = tempfile::tempdir().unwrap();
    let socket = dir.path().join("socket");
    let listener = tokio::net::UnixListener::bind(&socket).unwrap();
    tokio::spawn(async move {
        let server = Arc::new(Server::new(KEEP));
        while let Ok((mut stream, _)) = listener.accept().await {
            let server = server.clone();
            tokio::spawn(async move {
                let (mut here, there) = duplex(64 << 10);
                let copy = copy_bidirectional(&mut stream, &mut here);
                let _ = tokio::join!(copy, server.serve(there, "openssh", ALL));
            });
        }
    });
    let run = async |program: &str, before: &[&str], after: &[&str], input: &str| {
        let mut command = tokio::process::Command::new(program);
        let proxy = format!("ProxyCommand=socat - UNIX-CONNECT:{}", socket.display());
        command.args([
            "-F",
            "none",
            "-o",
            "StrictHostKeyChecking=no",
            "-o",
            "LogLevel=ERROR",
        ]);
        command.args(["-o", "UserKnownHostsFile=/dev/null", "-o", &proxy]);
        command.args(before).arg("x@zero-link").args(after);
        command
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped());
        let mut child = command.kill_on_drop(true).spawn().unwrap();
        child
            .stdin
            .take()
            .unwrap()
            .write_all(input.as_bytes())
            .await
            .unwrap();
        let output = timeout(Duration::from_secs(20), child.wait_with_output()).await;
        let output = output
            .unwrap_or_else(|_| panic!("{program} hangs"))
            .unwrap();
        (
            String::from_utf8_lossy(&output.stdout).into_owned(),
            output.status.code(),
        )
    };
    let (output, code) = run("ssh", &[], &["cat; exit 4"], "typed").await;
    assert_eq!((&*output, code), ("typed", Some(4)));
    let (output, code) = run("ssh", &["-tt"], &[], "echo a''b; exit 6\n").await;
    assert!(output.contains("ab") && code == Some(6), "{output}");
    let (output, code) = run("ssh", &["-T"], &[], "echo a''b; exit 6\n").await;
    assert_eq!((&*output, code), ("ab\n", Some(6)));

    let path = |name: &str| dir.path().join(name).display().to_string();
    fs::write(path("one"), vec![5; 3 << 20]).unwrap();
    let batch = format!(
        "put {} {}\nget {} {}\n",
        path("one"),
        path("two"),
        path("two"),
        path("three")
    );
    let batch = format!(
        "{batch}mkdir {}\nrename {} {}/x\nls {}\n",
        path("d"),
        path("two"),
        path("d"),
        path("d")
    );
    let (output, code) = run("sftp", &["-b", "-"], &[], &batch).await;
    assert_eq!(code, Some(0), "{output}");
    assert_eq!(
        fs::read(path("three")).unwrap(),
        fs::read(path("one")).unwrap()
    );
    assert!(dir.path().join("d/x").exists() && !dir.path().join("two").exists());
}

/// cargo test -p core-ssh --release --test server -- --ignored --nocapture
#[tokio::test(flavor = "multi_thread")]
#[ignore = "takes a while"]
async fn speed() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let (tcp, _) = listener.accept().await.unwrap();
        tcp.set_nodelay(true).unwrap();
        Server::new(KEEP).serve(tcp, "a", ALL).await.unwrap();
    });
    let tcp = TcpStream::connect(address).await.unwrap();
    tcp.set_nodelay(true).unwrap();
    let files = Client::over(tcp, "a").await.unwrap().files().await.unwrap();
    let dir = tempfile::tempdir().unwrap();
    let source = dir.path().join("1g");
    fs::write(&source, vec![7; 1 << 30]).unwrap();
    for folder in ["up", "down"] {
        fs::create_dir(dir.path().join(folder)).unwrap();
    }
    let start = Instant::now();
    let up = dir.path().join("up").into_os_string().into_encoded_bytes();
    let sent = files
        .upload(&source, &up, false, &Transfer::default(), |_| {})
        .await
        .unwrap();
    println!("up {:.0} MB/s", 1073.7 / start.elapsed().as_secs_f64());
    let start = Instant::now();
    files
        .download(
            &sent.path,
            &dir.path().join("down"),
            false,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    println!("down {:.0} MB/s", 1073.7 / start.elapsed().as_secs_f64());
}
