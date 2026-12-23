//! A real sshd for each connection, as inetd would start them: nothing has to guess a port.
#![allow(dead_code)]
use core_ssh::messages::*;
use core_ssh::{Auth, Client, Zeroizing, new_key};
use std::fs;
use std::net::TcpListener;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::{Command, Stdio};
use tempfile::TempDir;

const SSHD: &str = "/usr/sbin/sshd";

pub struct Server {
    pub dir: TempDir,
    pub port: u16,
    pub user: String,
}

/// An sshd process for each connection, as inetd would start them: nothing has to guess a port.
pub fn server() -> Option<Server> {
    if !Path::new(SSHD).exists() {
        println!("skipped: {SSHD} is not installed");
        return None;
    }
    let _ = fs::create_dir_all("/run/sshd"); // needed only when the tests run as root
    let dir = tempfile::tempdir().unwrap();
    let path = |name: &str| dir.path().join(name).display().to_string();
    let user = Command::new("id").arg("-un").output().unwrap().stdout;
    let (pem, line) = new_key().unwrap();
    fs::write(path("key"), pem.as_bytes()).unwrap();
    fs::set_permissions(path("key"), fs::Permissions::from_mode(0o600)).unwrap(); // or ssh refuses it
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

pub fn new_host_key(dir: &Path) {
    let _ = fs::remove_file(dir.join("host"));
    let mut keygen = Command::new("ssh-keygen");
    keygen
        .args(["-q", "-t", "ed25519", "-N", "", "-f"])
        .arg(dir.join("host"));
    assert!(keygen.status().unwrap().success());
}

impl Server {
    pub async fn login(&self, auth: Vec<Auth>, accept: Option<&str>) -> anyhow::Result<Client> {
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

    pub fn key(&self) -> Zeroizing<String> {
        let pem = fs::read_to_string(self.dir.path().join("key"));
        pem.unwrap().into()
    }

    pub fn device(&self) -> Vec<Auth> {
        vec![Auth::Key {
            pem: self.key(),
            passphrase: None,
        }]
    }

    pub async fn connect(&self) -> Client {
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

pub fn noise(length: usize) -> Vec<u8> {
    let mut state = 1u64;
    let mut next = || {
        state = state
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (state >> 56) as u8
    };
    (0..length).map(|_| next()).collect()
}
