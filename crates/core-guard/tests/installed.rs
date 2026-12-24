//! The service as it is on a PC. Needs administrator rights, and changes this system for a moment.
//! `cargo test -p core-guard --test installed -- --ignored`
#![cfg(windows)]
use core_guard::seal::{Order, Sealer};
use core_guard::setup::{self, Allowed};
use core_guard::{Ask, PROGRAM, Tell, door};
use core_input::Input;
use ring::signature::Ed25519KeyPair;
use std::path::Path;
use std::process::Command;
use std::sync::mpsc;
use std::time::Duration;
use windows::Win32::System::RemoteDesktop::{ProcessIdToSessionId, WTSGetActiveConsoleSessionId};

const ROLE: &str = "ZL_TEST_ROLE";
const SOON: Duration = Duration::from_secs(10);

fn host() -> String {
    "f".repeat(64)
}

fn fingerprint(cert: &[u8]) -> String {
    let hash = ring::digest::digest(&ring::digest::SHA256, cert);
    hash.as_ref().iter().map(|b| format!("{b:02x}")).collect()
}

/// This test again, as a program at `path`.
fn run_as(path: &Path, role: &str) -> bool {
    let mut run = Command::new(path);
    run.args(["the_service", "--ignored", "--nocapture"]);
    run.env(ROLE, role).status().unwrap().success()
}

#[test]
#[ignore = "installs a service"]
fn the_service_is_there_for_the_app_alone() {
    match std::env::var(ROLE).as_deref() {
        Ok("install") => return install(),
        Ok("app") => return app(),
        Ok("state") => {
            let state = setup::state().unwrap();
            return assert_eq!(state.unwrap().host, host());
        }
        _ => {}
    }
    let folder = Path::new(&std::env::var("ProgramFiles").unwrap()).join("Zero Link Test");
    std::fs::create_dir_all(&folder).unwrap();
    let (program, app) = (folder.join(PROGRAM), folder.join("zero_link.exe"));
    std::fs::copy(env!("CARGO_BIN_EXE_zero_link_guard"), &program).unwrap();
    std::fs::copy(std::env::current_exe().unwrap(), &app).unwrap();

    // Twice, as after an update.
    assert!(run_as(&app, "install"));
    assert!(run_as(&app, "install"));
    assert!(run_as(&app, "state"));
    // Not for a copy of the app elsewhere, and this program gets no helper.
    assert!(setup::state().unwrap().is_none());
    assert!(!setup::possible());
    let (_asks, told) = open();
    assert!(told.recv_timeout(SOON).is_err(), "another program got in");
    let worked = run_as(&app, "app");

    let remove = || Command::new(&program).arg("remove").status().unwrap();
    assert!(remove().success());
    assert!(remove().success(), "again");
    let left = std::fs::read_dir(&folder).unwrap().count();
    assert_eq!(left, 2, "only the two programs");
    assert!(!run_as(&app, "state"));
    // Fails while the service or a helper still runs.
    std::fs::remove_dir_all(&folder).unwrap();
    assert!(worked);
}

fn key() -> (Vec<u8>, Ed25519KeyPair) {
    // The same one for both roles.
    let key = Ed25519KeyPair::from_seed_unchecked(&[7; 32]).unwrap();
    let public = ring::signature::KeyPair::public_key(&key);
    let start = [48, 42, 48, 5, 6, 3, 43, 101, 112, 3, 33, 0];
    ([&start[..], public.as_ref()].concat(), key)
}

fn install() {
    let allowed = Allowed {
        host: host(),
        devices: vec![(fingerprint(&key().0), "Test".into())],
    };
    setup::allow(&allowed).unwrap();
}

fn open() -> (mpsc::Sender<Ask>, mpsc::Receiver<Tell>) {
    let (asks, asked) = mpsc::channel();
    let (tell, told) = mpsc::channel();
    // The service has only just started.
    let news = mpsc::channel().0;
    let since = std::time::Instant::now();
    let asked = std::sync::Arc::new(std::sync::Mutex::new(asked));
    loop {
        let (asked, tell) = (asked.clone(), tell.clone());
        let next = std::iter::from_fn(move || asked.lock().unwrap().recv().ok());
        let tell = move |what| drop(tell.send(what));
        match door::open(next, news.clone(), tell) {
            Ok(()) => return (asks, told),
            Err(e) if since.elapsed() > SOON => panic!("{e:?}"),
            Err(_) => std::thread::sleep(Duration::from_millis(100)),
        }
    }
}

fn app() {
    let mut own = 0;
    unsafe { ProcessIdToSessionId(std::process::id(), &mut own) }.unwrap();
    let console = unsafe { WTSGetActiveConsoleSessionId() };
    let (asks, told) = open();
    let offer = told.recv_timeout(SOON);
    if own != console {
        println!("skipped the rest: session {own}, and {console} is at the display");
        return assert!(offer.is_err());
    }
    let Ok(Tell::Offer(offer)) = offer else {
        panic!("no offer: {offer:?}");
    };
    let sign = |m: &[u8]| Ok((key().0, key().1.sign(m).as_ref().to_vec()));
    let (hello, mut sealer) = Sealer::answer(&offer, &host(), sign).unwrap();
    asks.send(Ask::Hello(hello)).unwrap();
    let order = |usage, down| Order {
        agreed: 0,
        display: String::new(),
        input: Input::Key { usage, down },
    };
    // Shift, which does nothing.
    for down in [true, false] {
        let sealed = sealer.seal(&order(0xe1, down)).unwrap();
        asks.send(Ask::Order(sealed)).unwrap();
    }
    let quiet = told.recv_timeout(Duration::from_secs(1));
    assert!(
        matches!(quiet, Err(mpsc::RecvTimeoutError::Timeout)),
        "{quiet:?}"
    );
    drop(asks);
    assert_eq!(
        told.recv_timeout(SOON).unwrap_err(),
        mpsc::RecvTimeoutError::Disconnected,
        "the helper goes on"
    );
}
