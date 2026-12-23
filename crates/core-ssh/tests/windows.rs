//! Our server on Windows: its shells, its drives, and the end of what it started.
#![cfg(windows)]
use core_ssh::{Client, Kind, Permissions, Server, Transfer};
use std::time::{Duration, Instant};
use tokio::io::duplex;
use tokio::time::{sleep, timeout};

async fn link() -> (Client, tokio::task::JoinHandle<()>) {
    let (here, there) = duplex(64 << 10);
    let task = tokio::spawn(async move {
        let all = Permissions {
            terminal: true,
            files: true,
            forward: true,
        };
        let _ = Server::new(Duration::from_secs(60))
            .serve(there, "a", all)
            .await;
    });
    (Client::over(here, "a").await.unwrap(), task)
}

#[tokio::test(flavor = "multi_thread")]
async fn commands() {
    let (client, _task) = link().await;
    let output = client
        .exec("echo \"a b\"& echo err>&2& exit 7")
        .await
        .unwrap();
    assert_eq!(output.stdout, b"\"a b\"\r\n");
    assert_eq!(output.stderr, b"err\r\n");
    assert_eq!(output.code, Some(7));
    assert_eq!(client.shells().await.unwrap()[0], "powershell.exe");
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_outlives_the_connection() {
    let (client, task) = link().await;
    let dir = tempfile::tempdir().unwrap();
    let log = dir.path().join("log");
    let endless = format!(
        "cmd /c for /l %i in (1,1,9999999) do @echo x>>{}",
        log.display()
    );
    let client = std::sync::Arc::new(client);
    let other = client.clone();
    let exec = tokio::spawn(async move { other.exec(&endless).await });
    let size = || std::fs::metadata(&log).map_or(0, |m| m.len());
    let start = Instant::now();
    while size() == 0 {
        assert!(!exec.is_finished() && start.elapsed() < Duration::from_secs(20));
        sleep(Duration::from_millis(50)).await;
    }
    task.abort();
    sleep(Duration::from_secs(1)).await;
    let before = size();
    sleep(Duration::from_secs(1)).await;
    assert_eq!(size(), before);
}

/// Wine 9 cannot run this one: cmd ends at once in its ConPTY.
#[tokio::test(flavor = "multi_thread")]
async fn a_terminal() {
    let (client, _task) = link().await;
    let (input, mut output) = client
        .shell(80, 24, "xterm", Some("cmd.exe"))
        .await
        .unwrap();
    input.write(b"echo a^b& exit 5\r".to_vec()).await.unwrap();
    let mut seen = String::new();
    let read = async {
        while let Some(data) = output.read().await {
            seen += &String::from_utf8_lossy(&data);
            if seen.contains("\x1b[6n") {
                seen.clear();
                input.write(b"\x1b[1;1R".to_vec()).await.unwrap(); // as a terminal answers
            }
        }
    };
    let ended = timeout(Duration::from_secs(20), read).await;
    assert!(ended.is_ok() && seen.contains("ab"), "{seen:?}");
    assert_eq!(output.exit_code(), Some(5));
}

#[tokio::test(flavor = "multi_thread")]
async fn files() {
    let (client, _task) = link().await;
    let files = client.files().await.unwrap();
    let home = files.home().await.unwrap();
    assert!(home[0] == b'/' && home[2] == b':', "{home:?}");
    let drives = files.list(b"/").await.unwrap();
    let system = drives.iter().find(|d| d.name == "C:").unwrap();
    assert_eq!((system.kind, &*system.path), (Kind::Folder, &b"/C:"[..]));
    assert!(
        files
            .list(&system.path)
            .await
            .unwrap()
            .iter()
            .any(|e| e.name == "windows" || e.name == "Windows")
    );

    let dir = tempfile::tempdir().unwrap();
    let there = format!("/{}", dir.path().display())
        .replace('\\', "/")
        .into_bytes();
    let source = dir.path().join("source");
    std::fs::create_dir_all(source.join("deep")).unwrap();
    std::fs::write(source.join("deep/file"), vec![9; 3 << 20]).unwrap();
    let into = [&there[..], b"/into"].concat();
    files.create_folder(&into).await.unwrap();
    let sent = files
        .upload(&source, &into, false, &Transfer::default(), |_| {})
        .await
        .unwrap();
    files
        .upload(&source, &into, true, &Transfer::default(), |_| {})
        .await
        .unwrap();
    files
        .download(
            &sent.path,
            &dir.path().join("back"),
            false,
            &Transfer::default(),
            |_| {},
        )
        .await
        .unwrap();
    let back = std::fs::read(dir.path().join("back/source/deep/file")).unwrap();
    assert!(back == vec![9; 3 << 20]);
    files.remove(&into, true).await.unwrap();
    assert!(!dir.path().join("into").exists());
    for bad in ["NUL", "a:b", "x."] {
        assert!(
            files
                .create_folder(&[&there[..], b"/", bad.as_bytes()].concat())
                .await
                .is_err()
        );
    }
}
