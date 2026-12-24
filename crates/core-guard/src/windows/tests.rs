//! One test, because there is only one screen and one pointer. A desktop of our own stands in for the ones
//! of Windows, which a test cannot bring up.
use super::helper::{enter_desktop, run};
use super::pipe::Pipe;
use super::setup::Allowed;
use super::{Ask, Tell};
use crate::seal::{Order, Sealer};
use core_input::Input;
use core_media::windows::elsewhere::News;
use ring::signature::Ed25519KeyPair;
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};
use std::sync::mpsc::{self, Receiver};
use std::thread::sleep;
use std::time::{Duration, Instant};
use windows::Win32::Foundation::{GENERIC_ALL, POINT};
use windows::Win32::Storage::FileSystem::*;
use windows::Win32::System::Pipes::*;
use windows::Win32::System::StationsAndDesktops::*;
use windows::Win32::UI::HiDpi::*;
use windows::Win32::UI::WindowsAndMessaging::GetCursorPos;
use windows::core::{HSTRING, Owned, PCWSTR, w};

struct Device {
    cert: Vec<u8>,
    key: Ed25519KeyPair,
    fingerprint: String,
}

fn device() -> Device {
    let key = rcgen::KeyPair::generate_for(&rcgen::PKCS_ED25519).unwrap();
    let cert = rcgen::CertificateParams::default().self_signed(&key);
    let cert = cert.unwrap().der().to_vec();
    let hash = ring::digest::digest(&ring::digest::SHA256, &cert);
    Device {
        fingerprint: hash.as_ref().iter().map(|b| format!("{b:02x}")).collect(),
        key: Ed25519KeyPair::from_pkcs8_maybe_unchecked(&key.serialize_der()).unwrap(),
        cert,
    }
}

/// Both ends of a pipe: of the helper, then of the app.
fn pipes() -> (Pipe, Pipe) {
    static COUNT: AtomicU32 = AtomicU32::new(0);
    let count = COUNT.fetch_add(1, Relaxed);
    let name = HSTRING::from(format!(
        r"\\.\pipe\zero-link-test-{}-{count}",
        std::process::id()
    ));
    unsafe {
        let ours = CreateNamedPipeW(
            &name,
            PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED,
            PIPE_TYPE_BYTE,
            1,
            4096,
            4096,
            0,
            None,
        );
        let theirs = CreateFileW(
            &name,
            GENERIC_ALL.0,
            FILE_SHARE_NONE,
            None,
            OPEN_EXISTING,
            FILE_FLAG_OVERLAPPED,
            None,
        );
        (Pipe(Owned::new(ours)), Pipe(Owned::new(theirs.unwrap())))
    }
}

struct App {
    pipe: std::sync::Arc<Pipe>,
    told: Receiver<Tell>,
    helper: std::thread::JoinHandle<anyhow::Result<()>>,
    attended: std::sync::Arc<AtomicU32>,
}

impl App {
    fn new(allowed: Allowed) -> Self {
        let (ours, theirs) = pipes();
        let attended = std::sync::Arc::new(AtomicU32::new(0));
        let attend = attended.clone();
        let helper = std::thread::spawn(move || {
            let attend = || {
                attend.fetch_add(1, Relaxed);
            };
            run(&ours, &allowed, || true, attend)
        });
        let pipe = std::sync::Arc::new(theirs);
        let (sender, told) = mpsc::channel();
        let from = pipe.clone();
        std::thread::spawn(move || {
            while let Ok(tell) = from.receive(2 << 20) {
                println!("{:.120}", format!("{tell:?}"));
                if sender.send(tell).is_err() {
                    return;
                }
            }
        });
        Self {
            pipe,
            told,
            helper,
            attended,
        }
    }

    fn offer(&self) -> [u8; 32] {
        let Ok(Tell::Offer(offer)) = self.told.recv_timeout(Duration::from_secs(5)) else {
            panic!("no offer");
        };
        offer
    }

    /// The number of the protected screen, once it changes.
    fn protected(&self) -> u32 {
        loop {
            let told = self.told.recv_timeout(Duration::from_secs(5));
            if let Tell::Protected(number) = told.expect("nothing about the screen") {
                return number;
            }
        }
    }

    fn is_shown(&self, within: Duration) -> bool {
        let end = Instant::now() + within;
        let mut texture = false;
        while let Ok(told) = self.told.recv_timeout(end - Instant::now()) {
            match told {
                Tell::News(News::Texture { handle, .. }) => {
                    assert_ne!(handle, 0);
                    texture = true;
                }
                Tell::News(News::Image(_)) if texture => return true,
                _ => {}
            }
        }
        false
    }

    fn ends_badly(self) {
        let since = Instant::now();
        while !self.helper.is_finished() {
            assert!(since.elapsed() < Duration::from_secs(5), "it goes on");
            sleep(Duration::from_millis(10));
        }
        assert!(self.helper.join().unwrap().is_err());
    }
}

/// Where it is on the desktop that is on the screen, which only a thread there sees.
fn pointer() -> (i32, i32) {
    let look = || {
        let mut at = POINT::default();
        enter_desktop().unwrap();
        unsafe {
            SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
            GetCursorPos(&mut at).unwrap();
        }
        (at.x, at.y)
    };
    std::thread::spawn(look).join().unwrap()
}

fn arrives(at: (i32, i32)) {
    let since = Instant::now();
    while pointer() != at {
        let late = since.elapsed() > Duration::from_secs(2);
        assert!(!late, "{:?} is not {at:?}", pointer());
    }
}

struct Desktops {
    before: HDESK,
    other: HDESK,
}

impl Desktops {
    fn new() -> Option<Self> {
        let all = DESKTOP_ACCESS_FLAGS(0x1ff);
        unsafe {
            let before = match OpenInputDesktop(DESKTOP_CONTROL_FLAGS(0), false, all) {
                Ok(before) => before,
                Err(e) => {
                    println!("skipped: no desktop: {e}");
                    return None;
                }
            };
            let other = CreateDesktopW(
                w!("Zero Link test"),
                PCWSTR::null(),
                None,
                DESKTOP_CONTROL_FLAGS(0),
                all.0,
                None,
            );
            Some(Self {
                before,
                other: other.unwrap(),
            })
        }
    }

    fn show(&self, other: bool) {
        let which = if other { self.other } else { self.before };
        unsafe { SwitchDesktop(which) }.unwrap();
    }
}

impl Drop for Desktops {
    fn drop(&mut self) {
        self.show(false);
    }
}

#[test]
fn only_the_device_that_agreed_uses_a_protected_screen() {
    unsafe { SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) };
    let (phone, thief) = (device(), device());
    let host = "f".repeat(64);
    let allowed = Allowed {
        host: host.clone(),
        devices: vec![(phone.fingerprint.clone(), "Phone".into())],
    };
    let hello = |by: &Device, offer: &[u8; 32]| {
        let sign = |m: &[u8]| Ok((by.cert.clone(), by.key.sign(m).as_ref().to_vec()));
        Sealer::answer(offer, &host, sign).unwrap()
    };

    // The app alone, and with a device that is not on the list.
    let app = App::new(allowed.clone());
    app.offer();
    app.pipe.send(&Ask::Order(vec![0; 40])).unwrap();
    app.ends_badly();
    let app = App::new(allowed.clone());
    let (answer, _) = hello(&thief, &app.offer());
    app.pipe.send(&Ask::Hello(answer)).unwrap();
    app.ends_badly();

    let Some(desktops) = Desktops::new() else {
        return;
    };
    let displays = core_media::windows::displays().unwrap_or_default();
    println!("{displays:?}");
    let Some(display) = displays.into_iter().find(|d| d.primary) else {
        return println!("skipped: no display");
    };
    let app = App::new(allowed);
    let (answer, mut sealer) = hello(&phone, &app.offer());
    app.pipe.send(&Ask::Hello(answer)).unwrap();
    let mut order = |agreed, input| {
        let order = Order {
            agreed,
            display: display.id.clone(),
            input,
        };
        let sealed = sealer.seal(&order).unwrap();
        app.pipe.send(&Ask::Order(sealed)).unwrap();
    };
    let to = |x, y| Input::MoveTo {
        display: display.id.clone(),
        x,
        y,
    };
    let (right, bottom) = (display.width as i32 - 1, display.height as i32 - 1);
    order(0, to(0, 0));
    arrives((0, 0));
    order(0, to(65535, 65535));
    arrives((right, bottom));

    for (number, wrong) in [(1, 0), (2, 1)] {
        desktops.show(true);
        if std::thread::spawn(enter_desktop).join().unwrap().unwrap() {
            println!("skipped: Wine has only one desktop");
            break;
        }
        assert_eq!(app.protected(), number);
        let before = pointer();
        order(wrong, to(0, 0));
        sleep(Duration::from_millis(500));
        assert_eq!(pointer(), before, "nobody agreed to it");
        order(number, to(0, 0));
        arrives((0, 0));
        order(number, to(65535, 65535));
        arrives((right, bottom));

        app.pipe
            .send(&Ask::Show(Some((display.id.clone(), number))))
            .unwrap();
        println!("shown: {}", app.is_shown(Duration::from_secs(3)));
        app.pipe.send(&Ask::Show(None)).unwrap();
        desktops.show(false);
        assert_eq!(app.protected(), 0);
    }

    let key = |usage, down| Input::Key { usage, down };
    for (usage, down) in [(0xe0, true), (0xe6, true), (0x4c, true)] {
        order(0, key(usage, down));
    }
    sleep(Duration::from_millis(500));
    assert_eq!(app.attended.load(Relaxed), 1);
    order(0, Input::ReleaseAll);
    order(0, key(0x4c, true));
    order(0, key(0x4c, false));

    app.pipe.send(&Ask::End).unwrap();
    assert!(app.helper.join().unwrap().is_ok());
    assert_eq!(app.attended.load(Relaxed), 1);
}
