//! A phone or tablet as the camera and the microphone of a linked computer. `crate::screen` brings
//! picture and sound, here is what they come from and where they go.
use anyhow::{ensure, Context, Result};
use core_net::proto::Outcome;
use core_net::quinn::{RecvStream, SendStream};
use core_net::{read_message, write_message, Node};
use std::str::FromStr;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;
use tokio::time::{sleep, timeout};

/// The first byte of a two-way stream with which a phone offers itself. An `Outcome` comes back once
/// the owner of the computer is asked.
pub const CAMERA: u8 = 9;
/// `lib/camera/camera_page.dart` says it in the language of its owner.
pub const NO_PICTURES: &str = "the camera gives no pictures";
const TIMEOUT: Duration = Duration::from_secs(10);
const MAX_ANSWER: usize = 4 << 10;

/// What a computer gets from the phone. Written as text it is the id of a display.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Source {
    /// Without a picture.
    Microphone,
    Lens(Lens),
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Lens {
    pub front: bool,
    pub torch: bool,
    /// Quarter turns clockwise, on top of how the phone is held.
    pub turns: u8,
}

impl std::fmt::Display for Source {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        let Self::Lens(lens) = self else {
            return f.write_str("microphone");
        };
        f.write_str(if lens.front { "front" } else { "back" })?;
        if lens.torch {
            f.write_str(" torch")?;
        }
        match lens.turns % 4 {
            0 => Ok(()),
            turns => write!(f, " {turns}"),
        }
    }
}

impl FromStr for Source {
    type Err = anyhow::Error;

    /// Only what `Display` writes: it comes from the network.
    fn from_str(text: &str) -> Result<Self> {
        let mut words = text.split(' ');
        let first = words.next();
        let mut lens = Lens {
            front: first == Some("front"),
            ..Lens::default()
        };
        for word in words {
            match word {
                "torch" => lens.torch = true,
                turns => lens.turns = turns.parse()?,
            }
        }
        let source = match first {
            Some("microphone") => Self::Microphone,
            _ => Self::Lens(lens),
        };
        ensure!(source.to_string() == text, "no such camera");
        Ok(source)
    }
}

#[cfg(target_os = "android")]
pub use phone::sources;
#[cfg(any(target_os = "android", target_os = "ios"))]
pub use phone::{machine, set_in_front};

#[cfg(any(target_os = "android", target_os = "ios"))]
mod phone {
    use super::{Lens, Source};
    use crate::screen::Machine;
    use core_media::Display;
    use std::sync::atomic::{AtomicBool, Ordering::Relaxed};

    static IN_FRONT: AtomicBool = AtomicBool::new(true);

    /// iOS lets no camera run behind other apps. Android looks by itself.
    pub fn set_in_front(is: bool) {
        IN_FRONT.store(is, Relaxed);
    }

    /// The ids say all that this device has, a lamp too.
    pub fn sources(front: bool, back: bool, torch: bool) -> Vec<Display> {
        let lens = |front, torch| {
            Source::Lens(Lens {
                front,
                torch,
                turns: 0,
            })
        };
        let all = [
            (front, lens(true, false)),
            (back, lens(false, false)),
            (back && torch, lens(false, true)),
            (true, Source::Microphone),
        ];
        let found = all.into_iter().filter(|(is_there, _)| *is_there);
        let display = |(_, source): (bool, Source)| Display {
            id: source.to_string(),
            name: String::new(),
            width: 1920,
            height: 1080,
            primary: false,
        };
        found.map(display).collect()
    }

    #[cfg(target_os = "android")]
    pub fn machine() -> Machine {
        crate::android::camera()
    }

    #[cfg(target_os = "ios")]
    pub fn machine() -> Machine {
        use core_media::camera::{lenses, Camera, Microphone};
        use core_media::stream::End;
        Machine {
            displays: Box::new(|| {
                let (front, back, torch) = lenses();
                Ok(sources(front, back, torch))
            }),
            capture: Box::new(|source, settings, ready, sink| {
                if !IN_FRONT.load(Relaxed) {
                    anyhow::bail!(End::NotInFront);
                }
                let Source::Lens(lens) = source.parse()? else {
                    return Ok(Box::new(|_| {}));
                };
                let lens = (lens.front, lens.torch, lens.turns);
                let camera = Camera::start(lens, settings, ready, sink)?;
                Ok(Box::new(move |control| camera.control(control)))
            }),
            injector: Box::new(|_| anyhow::bail!("a camera takes no input")),
            sound: Box::new(|heard| Ok(Box::new(Microphone::start(heard)?))),
            arranger: None,
            guard: None,
        }
    }
}

type Offered = Box<dyn Fn(String) -> bool + Send>;
/// Asks the owner of this computer.
static OFFERED: Mutex<Option<Offered>> = Mutex::new(None);

pub fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

pub fn on_offer(offer: impl Fn(String) -> bool + Send + 'static) {
    *lock(&OFFERED) = Some(Box::new(offer));
}

/// Offers the camera of this device to a computer, which may use it already.
pub async fn offer(node: &Node, peer: &str) -> Result<()> {
    let link = node.link(peer).context("not linked")?;
    let answer = async {
        let (_send, mut recv) = link.open_bi(CAMERA, 0).await?;
        anyhow::Ok(read_message::<Outcome>(&mut recv, MAX_ANSWER).await?)
    };
    let answer = timeout(TIMEOUT, answer).await??;
    ensure!(answer.error.is_empty(), answer.error);
    Ok(())
}

/// For streams of the kind `CAMERA`.
#[cfg_attr(any(target_os = "android", target_os = "ios"), allow(dead_code))]
pub async fn take(node: Node, peer: String, mut send: SendStream, _recv: RecvStream) -> Result<()> {
    let is_allowed = || {
        let peers = node.peers();
        let mut peers = peers.iter();
        peers.any(|p| p.fingerprint == peer && p.allowed.camera)
    };
    // What it allows comes on another stream, maybe after this one.
    let known = async {
        while !is_allowed() {
            sleep(Duration::from_millis(100)).await;
        }
    };
    timeout(TIMEOUT / 2, known).await?;
    let asked = lock(&OFFERED)
        .as_ref()
        .is_some_and(|offer| offer(peer.clone()));
    let error = if asked { "" } else { "nobody can be asked" }.into();
    write_message(&mut send, &Outcome { error }).await?;
    send.finish()?;
    // Or the answer goes with the stream.
    let _ = send.stopped().await;
    Ok(())
}

#[cfg(any(windows, target_os = "linux"))]
pub use computer::{add_outlet, outlet, remove_outlet, Told};

#[cfg(any(windows, target_os = "linux"))]
mod computer {
    use super::lock;
    use anyhow::{Context, Result};
    use core_media::sound::Fill;
    use core_media::webcam::{Microphone, Webcam};
    use core_media::{Speaker, Surface};
    use std::collections::BTreeMap;
    use std::sync::{Arc, Mutex};

    type Size = (u32, u32);

    /// By the texture that shows the same.
    static OUTLETS: Mutex<BTreeMap<i64, Arc<Mutex<Outlet>>>> = Mutex::new(BTreeMap::new());

    pub fn add_outlet(texture: i64, tell: impl Fn(Told) + Send + 'static) -> Arc<Mutex<Outlet>> {
        let outlet = Arc::new(Mutex::new(Outlet::new(tell)));
        lock(&OUTLETS).insert(texture, outlet.clone());
        outlet
    }

    pub fn outlet(texture: i64) -> Option<Arc<Mutex<Outlet>>> {
        lock(&OUTLETS).get(&texture).cloned()
    }

    pub fn remove_outlet(texture: i64) -> Option<Arc<Mutex<Outlet>>> {
        lock(&OUTLETS).remove(&texture)
    }

    /// How it went for the programs of this computer, each time that changes.
    pub enum Told {
        Camera(Result<()>),
        Microphone(Result<()>),
    }

    /// Where picture and sound of a phone go on this computer.
    pub struct Outlet {
        tell: Box<dyn Fn(Told) + Send>,
        size: Option<Size>,
        webcam: Option<Webcam>,
        microphone: Option<Microphone>,
    }

    impl Outlet {
        fn new(tell: impl Fn(Told) + Send + 'static) -> Self {
            Self {
                tell: Box::new(tell),
                size: None,
                webcam: None,
                microphone: None,
            }
        }

        /// Blocks a little. No size is no camera.
        pub fn set(&mut self, size: Option<Size>, sound: bool) {
            if self.size != size || (size.is_some() && self.webcam.is_none()) {
                self.size = size;
                // Before the next one, which has the same name.
                self.webcam = None;
                let started = size.map(Webcam::start).transpose();
                self.keep(started);
            }
            if sound != self.microphone.is_some() {
                self.microphone = None;
                if sound {
                    match Microphone::open() {
                        Ok(microphone) => self.microphone = Some(microphone),
                        Err(error) => return (self.tell)(Told::Microphone(Err(error))),
                    }
                }
                (self.tell)(Told::Microphone(Ok(())));
            }
        }

        fn keep(&mut self, webcam: Result<Option<Webcam>>) {
            let told = webcam.map(|webcam| self.webcam = webcam);
            (self.tell)(Told::Camera(told));
        }

        pub fn show(&mut self, surface: &Surface) {
            let shown = self.webcam.as_mut().map(|webcam| webcam.push(surface));
            if let Some(Err(error)) = shown {
                self.webcam = None;
                self.keep(Err(error));
            }
        }

        pub fn play(&self, fill: Fill) -> Result<Speaker> {
            let microphone = self.microphone.as_ref();
            microphone.context("no microphone")?.play(fill)
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_what_a_phone_has_is_a_source() {
        for front in [false, true] {
            for torch in [false, true] {
                for turns in 0..4 {
                    let source = Source::Lens(Lens {
                        front,
                        torch,
                        turns,
                    });
                    assert_eq!(source.to_string().parse::<Source>().unwrap(), source);
                }
            }
        }
        assert_eq!("microphone".parse::<Source>().unwrap(), Source::Microphone);
        let wrong = [
            "",
            "side",
            "back 4",
            "back 0",
            "back 1 torch",
            "back torch torch",
            "microphone 1",
            "front ",
        ];
        for wrong in wrong {
            assert!(wrong.parse::<Source>().is_err(), "{wrong:?}");
        }
    }
}
