//! Shares this screen with peers and shows theirs: joins the link, the media and the input.
use crate::camera::Source;
use crate::guard::{self, Guard, Sealing, PROTECTED, SEALED};
use anyhow::{bail, Context, Result};
use core_input::{Coalescer, Input, MAX_PADS, MAX_TEXT};
use core_media::sound::{Ear, Fill, Heard, Packer};
use core_media::stream::{
    self, Control, End, Ready, Sink, Stats, Viewer, CONTROL_PRIORITY, CURSOR, FRAME, REPLIES,
    REQUESTS,
};
use core_media::{DecoderEvents, Display, Frame, Output, Settings};
use core_net::quinn::{RecvStream, SendStream, WriteError};
use core_net::{read_message, write_message, DisplayAnswer, DisplayAsk};
use core_net::{Grants, Link, Node};
use displays::{Arranger, Changed, Restoring};
use std::collections::HashMap;
use std::future::Future;
use std::path::Path;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::sync::{mpsc, watch, Notify};
use tokio::task::{JoinHandle, JoinSet};
use tokio::time::{sleep, timeout};

mod displays;
#[cfg(test)]
mod tests;

/// From the viewer: the view it belongs to (u64), then every `Input`.
const INPUT: u8 = 5;
/// From the sharer, empty: the OS kept some input from it.
pub(crate) const BLOCKED: u8 = 6;
const INPUT_PRIORITY: i32 = 30;
/// From the viewer: the view it belongs to (u64), then the bits per second (u32) at every change. It
/// gets the sound until the stream ends. A device without sound refuses it.
const LISTEN: u8 = 10;
/// From the sharer, once there is something to say: three bytes each time, the controller and how
/// strong its heavy and its light motor run. `NO_PAD` as the controller: there cannot be one yet.
const FEEL: u8 = 11;
const NO_PAD: u8 = 255;
/// The first byte of a two-way stream with a `DisplayAsk`. SSH, files and text have those before.
pub const DISPLAYS: u8 = 5;
const MAX_ASK: usize = 4 << 10;
/// The file with the extra displays of this device.
#[cfg(any(windows, target_os = "linux"))]
const EXTRAS: &str = "extra-displays.json";
const MAX_ANSWER: usize = 64 << 10;
/// The kind of the packets with sound, whose `Packer` has the number of the `LISTEN` stream.
const SOUND: u8 = 1;
/// How long until a refused viewer asks for the sound again.
const ASK_AGAIN: Duration = Duration::from_secs(2);

/// A camera and its microphone go the same way as a screen and its sound, on one-way streams of
/// their own (12 and 13 are in `guard.rs`). The first is the kind for a screen, the second the one for a camera.
const CAMERA_KINDS: [(u8, u8); 5] = [
    (REQUESTS, 14),
    (REPLIES, 15),
    (FRAME, 16),
    (CURSOR, 17),
    (LISTEN, 18),
];
/// As `SOUND`, from a microphone.
const VOICE: u8 = 2;
/// How long a camera may take until its first picture, as its owner may have to allow it first, and then
/// until each next one.
const FIRST_PICTURE: Duration = Duration::from_secs(if cfg!(test) { 3 } else { 30 });
const NEXT_PICTURE: Duration = Duration::from_secs(if cfg!(test) { 1 } else { 8 });

/// What is shared.
#[derive(Clone, Copy, PartialEq)]
enum Role {
    Screen,
    Camera,
}

impl Role {
    fn may_view(self, grants: &Grants) -> bool {
        match self {
            Self::Screen => grants.view,
            Self::Camera => grants.camera,
        }
    }

    fn sound(self) -> u8 {
        match self {
            Self::Screen => SOUND,
            Self::Camera => VOICE,
        }
    }

    async fn open(self, link: &Link, kind: u8, priority: i32) -> Result<SendStream, WriteError> {
        let other = CAMERA_KINDS.iter().find(|(screen, _)| *screen == kind);
        let kind = match (self, other) {
            (Self::Camera, Some((_, camera))) => *camera,
            _ => kind,
        };
        link.open(kind, priority).await
    }
}

pub(crate) type Capturing = Box<dyn FnMut(Control) + Send>;
type StartCapture = dyn Fn(&str, Settings, Ready, Sink) -> Result<Capturing> + Send + Sync;
/// Gets the display that the viewer sees, too. False when the OS keeps the input from this app.
/// Dropping it releases what is held.
type Injecting = Box<dyn FnMut(&str, Input) -> bool>;
/// What the controllers of the viewer get to feel, from any thread.
type Feel = Arc<dyn Fn(Feedback) + Send + Sync>;
/// Dropping it stops the sound, in both directions.
type Sounding = Box<dyn std::any::Any + Send>;

/// What sharing needs from the OS.
pub struct Machine {
    pub(crate) displays: Box<dyn Fn() -> Result<Vec<Display>> + Send + Sync>,
    pub(crate) capture: Box<StartCapture>,
    pub(crate) injector: Box<dyn Fn(Feel) -> Result<Injecting> + Send + Sync>,
    pub(crate) sound: Box<dyn Fn(Heard) -> Result<Sounding> + Send + Sync>,
    /// None where displays stay as they are.
    pub(crate) arranger: Option<Box<dyn Arranger>>,
    /// For what only a helper of this app may see and control.
    pub(crate) guard: Option<Box<dyn Guard>>,
}

impl Machine {
    /// None where a screen cannot be shared yet.
    #[cfg(windows)]
    pub fn this(data_dir: &Path) -> Option<Self> {
        use core_input::{Blocked, Injector, NoController};
        use core_media::windows::{displays, Capture};
        // The driver of the extra displays runs as long as this app.
        std::thread::spawn(|| core_guard::displays::hold());
        let guard = Arc::<guard::Windows>::default();
        let doors = guard.clone();
        Some(Self {
            displays: Box::new(displays),
            capture: Box::new(move |display, settings, ready, sink| {
                let elsewhere = doors.elsewhere(display);
                let capture = Capture::start_with(display, settings, ready, sink, elsewhere)?;
                Ok(Box::new(move |control| match control {
                    Control::Keyframe => capture.request_keyframe(),
                    Control::Bitrate(bits) => capture.set_bitrate(bits),
                }))
            }),
            injector: Box::new(|feel| {
                let mut injector = Injector::new(rumbles(&feel))?;
                Ok(Box::new(move |display, input| {
                    injector.show(display);
                    let Err(error) = injector.apply(input) else {
                        return true;
                    };
                    if error.is::<NoController>() {
                        feel(Feedback::NoController);
                    }
                    !error.is::<Blocked>()
                }))
            }),
            sound: Box::new(|heard| {
                Ok(Box::new(core_media::windows::sound::Listener::start(
                    heard,
                )?))
            }),
            arranger: Some(Box::new(displays::System(data_dir.join(EXTRAS)))),
            guard: Some(Box::new(guard)),
        })
    }

    /// None without Wayland. `data_dir` keeps what the owner agreed to share.
    #[cfg(target_os = "linux")]
    pub fn this(data_dir: &Path) -> Option<Self> {
        use core_input::Injector;
        use core_media::linux::{displays, Capture};
        std::env::var_os("WAYLAND_DISPLAY")?;
        let memory = data_dir.join("shared-displays");
        let kept = memory.clone();
        Some(Self {
            displays: Box::new(move || displays(&kept)),
            capture: Box::new(move |display, settings, ready, sink| {
                let capture = Capture::start(memory.clone(), display, settings, ready, sink)?;
                Ok(Box::new(move |control| capture.control(control)))
            }),
            injector: Box::new(|feel| {
                let mut injector = Injector::new(rumbles(&feel))?;
                Ok(Box::new(move |display, input| {
                    injector.show(display);
                    injector.apply(input).is_ok()
                }))
            }),
            sound: Box::new(|heard| {
                Ok(Box::new(core_media::linux::sound::Listener::start(heard)?))
            }),
            arranger: Some(Box::new(displays::System(data_dir.join(EXTRAS)))),
            guard: None,
        })
    }

    #[cfg(target_os = "android")]
    pub fn this(_: &Path) -> Option<Self> {
        Some(crate::android::machine())
    }

    #[cfg(target_os = "ios")]
    pub fn this(_: &Path) -> Option<Self> {
        use core_media::broadcast::broadcast;
        Some(Self {
            displays: Box::new(|| Ok(broadcast()?.displays())),
            capture: Box::new(|_, settings, ready, sink| {
                let capture = broadcast()?.capture(settings, ready, sink)?;
                Ok(Box::new(move |control| capture.control(control)))
            }),
            // iOS lets no app do that. The other device controls it over Bluetooth, see `hid.rs`.
            injector: Box::new(|_| bail!("iOS has no input for apps")),
            sound: Box::new(|heard| Ok(Box::new(broadcast()?.listen(heard)))),
            arranger: None,
            guard: None,
        })
    }

    /// None where a screen cannot be shared yet.
    #[cfg(not(any(windows, target_os = "linux", target_os = "android", target_os = "ios")))]
    pub fn this(_: &Path) -> Option<Self> {
        None
    }

    /// Of a phone, whose picture and sound go to computers.
    pub fn camera() -> Option<Self> {
        #[cfg(any(target_os = "android", target_os = "ios"))]
        return Some(crate::camera::machine());
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        None
    }
}

#[cfg(any(windows, target_os = "linux"))]
fn rumbles(feel: &Feel) -> core_input::Rumble {
    let feel = feel.clone();
    Arc::new(move |pad, heavy, light| feel(Feedback::Rumble { pad, heavy, light }))
}

/// The view that a peer has of this screen.
pub(crate) type Shown = Arc<Mutex<String>>;

struct Sharing {
    view: u64,
    inputs: mpsc::Sender<RecvStream>,
    listens: mpsc::Sender<RecvStream>,
    sealed: mpsc::Sender<RecvStream>,
    /// Whether it got a picture.
    seen: Arc<AtomicBool>,
    /// The owner of this device ends it.
    stop: Arc<Notify>,
    /// Set at the end, after which nothing may change the displays for it any more.
    over: Arc<AtomicBool>,
    /// Held while it captures. The next view of the same device waits for that.
    turn: Arc<tokio::sync::Mutex<()>>,
    task: JoinHandle<()>,
}

/// A view that this device has of a peer's screen. Dropping it ends the view.
struct View {
    peer: String,
    streams: mpsc::UnboundedSender<(u8, RecvStream)>,
    commands: mpsc::UnboundedSender<Command>,
    inputs: mpsc::UnboundedSender<Input>,
    offers: mpsc::Sender<RecvStream>,
    guarded: Arc<Guarded>,
    /// The bits per second to play it in. None for no sound.
    sound: watch::Sender<Option<u32>>,
    hearing: Arc<Hearing>,
}

/// What this device seals with its input.
#[derive(Default)]
struct Guarded {
    /// The number of the protected screen that its owner agreed to use.
    agreed: AtomicU32,
    shown: Mutex<String>,
}

#[derive(Default)]
struct Hearing {
    /// None while nobody listens.
    ear: Mutex<Option<Ear>>,
    arrived: Notify,
}

enum Command {
    ListDisplays,
    Show(String, Settings),
}

pub enum Update {
    Stream(stream::Event),
    Stats(Stats, Way),
    /// The other device's OS kept some input from it.
    InputBlocked,
    /// Its system shows a protected screen: a question for administrator rights or the lock screen. It
    /// takes input once the owner of this device agreed to use this one. 0 when it is gone.
    Protected(u32),
    Feedback(Feedback),
}

/// How the network did in the last second.
#[derive(Clone, Copy, Debug)]
pub struct Way {
    pub worst_round_trip: Duration,
    /// Share of the sound that got lost. None without sound.
    pub sound_lost: Option<f32>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Feedback {
    /// Until told otherwise. Zeros stop it.
    Rumble { pad: u8, heavy: u8, light: u8 },
    /// The other device needs its owner to install something first.
    NoController,
}

pub struct Screen {
    pub(crate) node: Node,
    role: Role,
    machine: Option<Machine>,
    /// By the peer that views.
    sharing: Mutex<HashMap<String, Sharing>>,
    // shortcut: one device views a display at a time, the next is told `Busy`; share the capture
    // when two people want to watch together.
    /// Which peer sees which display.
    captured: Arc<Mutex<HashMap<String, String>>>,
    /// Held while displays change, one after the other.
    changed: Mutex<Changed>,
    views: Mutex<HashMap<i64, View>>,
    /// Who sees this screen now, for its owner to know. The last one came last.
    pub viewers: watch::Sender<Vec<String>>,
}

/// Until it is dropped, however the view ends.
struct Seen<'a>(&'a Screen, &'a str);

impl Drop for Seen<'_> {
    fn drop(&mut self) {
        self.0.viewers.send_if_modified(|viewers| {
            let before = viewers.len();
            viewers.retain(|viewer| viewer != self.1);
            viewers.len() < before
        });
    }
}

/// A display that nobody else can view until this is dropped.
struct Held(Arc<Mutex<HashMap<String, String>>>, String);

impl Drop for Held {
    fn drop(&mut self) {
        lock(&self.0).remove(&self.1);
    }
}

impl Screen {
    /// Takes over the node's one-way streams, for its camera too.
    pub fn new(
        node: Node,
        machine: Option<Machine>,
        camera: Option<Machine>,
    ) -> (Arc<Self>, Arc<Self>) {
        let camera = Self::of(node.clone(), Role::Camera, camera);
        let screen = Self::of(node.clone(), Role::Screen, machine);
        screen.keep_extras();
        let both = (screen.clone(), camera.clone());
        node.on_stream(move |peer, kind, stream| {
            match CAMERA_KINDS.iter().find(|(_, camera)| *camera == kind) {
                Some((kind, _)) => camera.take(peer, *kind, stream),
                None => screen.take(peer, kind, stream),
            }
        });
        let (screen, camera) = both.clone();
        node.on_packet(move |peer, kind, data| match kind {
            SOUND => screen.take_packet(peer, data),
            VOICE => camera.take_packet(peer, data),
            _ => {}
        });
        both
    }

    fn of(node: Node, role: Role, machine: Option<Machine>) -> Arc<Self> {
        Arc::new(Self {
            node,
            role,
            machine,
            sharing: Mutex::default(),
            captured: Arc::default(),
            changed: Mutex::default(),
            views: Mutex::default(),
            viewers: watch::Sender::default(),
        })
    }

    fn take(self: &Arc<Self>, peer: String, kind: u8, stream: RecvStream) {
        match kind {
            REQUESTS => self.share(peer, stream),
            INPUT | LISTEN | SEALED => {
                drop(tokio::spawn(self.clone().join_view(peer, kind, stream)))
            }
            PROTECTED => {
                if let Some(view) = lock(&self.views).values().find(|v| v.peer == peer) {
                    let _ = view.offers.try_send(stream);
                }
            }
            REPLIES | FRAME | CURSOR | BLOCKED | FEEL => {
                if let Some(view) = lock(&self.views).values().find(|v| v.peer == peer) {
                    let _ = view.streams.send((kind, stream));
                }
            }
            _ => {}
        }
    }

    fn take_packet(&self, peer: &str, data: &[u8]) {
        if let Some(view) = lock(&self.views).values().find(|v| v.peer == peer) {
            if let Some(ear) = &mut *lock(&view.hearing.ear) {
                ear.push(data);
                view.hearing.arrived.notify_one();
            }
        }
    }

    fn share(self: &Arc<Self>, peer: String, requests: RecvStream) {
        let Some(link) = self.node.link(&peer) else {
            return;
        };
        let mut sharing = lock(&self.sharing);
        sharing.retain(|_, s| !s.task.is_finished());
        // Elsewhere the system shares one display at a time, which its owner may have to choose.
        let alone = self.machine.as_ref().is_some_and(|m| m.arranger.is_none());
        let taken = alone && sharing.keys().any(|viewer| *viewer != peer);
        let refusal = if self.machine.is_none() {
            Some(End::Unsupported)
        } else if !self.role.may_view(&self.node.grants(&peer)) {
            Some(End::NotAllowed)
        } else if taken {
            Some(End::Busy)
        } else {
            None
        };
        if let Some(end) = refusal {
            tokio::spawn(refuse(self.role, link, requests, end));
            return;
        }
        let turn = sharing.remove(&peer).map(|before| {
            before.task.abort();
            before.turn
        });
        let turn = turn.unwrap_or_default();
        let requests_id = requests.id().index();
        let (inputs, input) = mpsc::channel(1);
        let (listens, listen) = mpsc::channel(1);
        let (sealed, seal) = mpsc::channel(1);
        let (shown, seen) = (Shown::default(), Arc::<AtomicBool>::default());
        let over = Arc::<AtomicBool>::default();
        let restoring = Restoring(self.clone(), over.clone());
        let served = (shown, seen.clone());
        let stop = Arc::<Notify>::default();
        let serving =
            self.clone()
                .serve(link, requests, input, (listen, seal), served, stop.clone());
        let waits = turn.clone();
        let sharer = Sharing {
            view: requests_id,
            inputs,
            listens,
            sealed,
            seen,
            stop,
            over,
            turn,
            task: tokio::spawn(async move {
                let _restoring = restoring;
                // The capture before this one may still be stopping.
                let _turn = waits.lock_owned().await;
                serving.await;
            }),
        };
        sharing.insert(peer, sharer);
    }

    async fn serve(
        self: Arc<Self>,
        link: Link,
        requests: RecvStream,
        mut inputs: mpsc::Receiver<RecvStream>,
        (listens, sealed): (mpsc::Receiver<RecvStream>, mpsc::Receiver<RecvStream>),
        (shown, seen): (Shown, Arc<AtomicBool>),
        stop: Arc<Notify>,
    ) {
        let Some(machine) = &self.machine else {
            return;
        };
        let _seen = Seen(&self, &link.peer);
        let mut grants = self.node.watch_grants(&link.peer);
        // When the next picture of a camera has to be there. Whatever stops one without a word must
        // not leave the viewer waiting for ever.
        let due = Mutex::new(None);
        let end = async {
            tokio::select! {
                () = passed(&due) => End::Failed(crate::camera::NO_PICTURES.into()),
                _ = grants.wait_for(|g| !self.role.may_view(g)) => End::NotAllowed,
                _ = link.closed() => End::LinkLost,
                () = stop.notified() => End::Stopped,
            }
        };
        // Not before there is a picture: until then the system may be asking the owner, and the
        // viewer must not be the one who answers.
        let start = |display: &str, settings, ready: Ready, mut sink: Sink| {
            seen.store(false, Relaxed);
            let held = self.hold(display, &link.peer)?;
            *lock(&shown) = display.into();
            let (seen, screen, peer) = (seen.clone(), self.clone(), link.peer.clone());
            let is_camera = self.role == Role::Camera;
            let see = move || {
                if !seen.swap(true, Relaxed) {
                    screen.viewers.send_if_modified(|viewers| {
                        let new = !viewers.contains(&peer);
                        if new {
                            viewers.push(peer.clone());
                        }
                        new
                    });
                }
            };
            // The sign that a camera or microphone runs comes before it does, and a microphone
            // alone has no picture.
            if is_camera {
                see();
            }
            let has_picture = is_camera && display != Source::Microphone.to_string();
            // One of its own, as the capture before may still have a last picture.
            let next = Arc::new(Mutex::new(Instant::now() + FIRST_PICTURE));
            *lock(&due) = has_picture.then(|| next.clone());
            let skipped = next.clone();
            let ready: Ready = Box::new(move || {
                let is_ready = ready();
                // Then it is the link that takes no picture.
                if !is_ready {
                    *lock(&skipped) = Instant::now() + NEXT_PICTURE;
                }
                is_ready
            });
            let sink = Box::new(move |output| {
                if matches!(output, Ok(Output::Frame(_))) {
                    see();
                    *lock(&next) = Instant::now() + NEXT_PICTURE;
                }
                sink(output);
            });
            // In this order: the capture ends before the display is free.
            let mut capture = ((machine.capture)(display, settings, ready, sink)?, held);
            Ok(move |control| {
                let capture = &mut capture;
                (capture.0)(control)
            })
        };
        let displays = || self.free_displays(machine, &link.peer);
        let shared = stream::share(requests, opener(self.role, &link), displays, start, end);
        let controlled = async {
            while let Some(stream) = inputs.recv().await {
                if seen.load(Relaxed) {
                    self.be_controlled(&link, stream, &seen, &shown).await;
                }
            }
        };
        // Opening an audio device can take a while, which the picture must not wait for. Dropping
        // the set ends the task.
        let mut sound = JoinSet::new();
        sound.spawn(
            self.clone()
                .share_sound(link.clone(), listens, seen.clone()),
        );
        let guard = machine.guard.as_ref().filter(|_| link.minor >= 3);
        if let Some(door) = guard.and_then(|guard| guard.door(&link.peer, &shown)) {
            let serving = guard::serve(self.clone(), link.clone(), door, sealed, seen.clone());
            sound.spawn(serving);
        }
        tokio::select! {
            _ = shared => {}
            () = controlled => {}
        }
    }

    pub fn node(&self) -> &Node {
        &self.node
    }

    /// Ends the view that `peer` has of this screen. It may still open another one.
    pub fn stop_viewer(&self, peer: &str) {
        if let Some(sharing) = lock(&self.sharing).get(peer) {
            sharing.stop.notify_one();
        }
    }

    /// What one device has at a time: a display, but all of a camera.
    fn unit<'a>(&self, display: &'a str) -> &'a str {
        match self.role {
            Role::Screen => display,
            Role::Camera => "",
        }
    }

    fn hold(&self, display: &str, peer: &str) -> Result<Held> {
        let display = self.unit(display);
        let mut captured = lock(&self.captured);
        if captured.contains_key(display) {
            bail!(End::Busy);
        }
        captured.insert(display.into(), peer.into());
        Ok(Held(self.captured.clone(), display.into()))
    }

    /// Those that no other peer views.
    fn free_displays(&self, machine: &Machine, peer: &str) -> Result<Vec<Display>> {
        let mut displays = (machine.displays)()?;
        let captured = lock(&self.captured);
        let busy = |display: &Display| {
            captured
                .get(self.unit(&display.id))
                .is_some_and(|by| by != peer)
        };
        if !displays.is_empty() && displays.iter().all(busy) {
            bail!(End::Busy);
        }
        displays.retain(|display| !busy(display));
        Ok(displays)
    }

    async fn share_sound(
        self: Arc<Self>,
        link: Link,
        mut listens: mpsc::Receiver<RecvStream>,
        seen: Arc<AtomicBool>,
    ) {
        while let Some(stream) = listens.recv().await {
            if seen.load(Relaxed) {
                let _ = self.be_heard(&link, stream, &seen).await;
            }
        }
    }

    /// Gives a stream of the viewer to the view that it names.
    async fn join_view(self: Arc<Self>, peer: String, kind: u8, mut stream: RecvStream) {
        let Ok(view) = stream.read_u64().await else {
            return;
        };
        if let Some(sharing) = lock(&self.sharing).get(&peer) {
            if sharing.view == view {
                let streams = match kind {
                    INPUT => &sharing.inputs,
                    SEALED => &sharing.sealed,
                    _ => &sharing.listens,
                };
                let _ = streams.try_send(stream);
            }
        }
    }

    /// Until the stream ends or there is nothing to hear any more.
    async fn be_heard(
        self: &Arc<Self>,
        link: &Link,
        mut stream: RecvStream,
        seen: &Arc<AtomicBool>,
    ) -> Result<()> {
        let machine = self.machine.as_ref().context("nothing to share")?;
        let mut packer = Packer::new(stream.id().index())?;
        let ended = Arc::new(Notify::new());
        let running = Arc::new(());
        // Zero when there is nothing to change.
        let bitrate = Arc::new(AtomicU32::new(0));
        let hear = {
            let bitrate = bitrate.clone();
            let sound = self.role.sound();
            let (screen, link, seen) = (self.clone(), link.clone(), seen.clone());
            let (running, ended) = (Arc::downgrade(&running), ended.clone());
            move |samples: Result<&[f32]>| {
                let Ok(samples) = samples else {
                    return ended.notify_one();
                };
                // What this device plays may be the sound of the viewer, which would go round and
                // round between the two.
                let allowed = seen.load(Relaxed) && !screen.hears(&link.peer);
                if running.strong_count() == 0 || !allowed {
                    return;
                }
                let bits = bitrate.swap(0, Relaxed);
                if bits != 0 {
                    let _ = packer.set_bitrate(bits);
                }
                let sent = packer.push(samples, |packet| {
                    // Only fails when the link is gone.
                    let _ = link.send_packet(sound, packet);
                });
                if sent.is_err() {
                    ended.notify_one();
                }
            }
        };
        let _sound = (machine.sound)(Box::new(hear))?;
        let steered = async {
            while let Ok(bits) = stream.read_u32().await {
                bitrate.store(bits, Relaxed);
            }
        };
        tokio::select! {
            () = steered => {}
            () = ended.notified() => {}
        }
        Ok(())
    }

    fn hears(&self, peer: &str) -> bool {
        let views = lock(&self.views);
        let mut views = views.values();
        views.any(|v| v.peer == peer && lock(&v.hearing.ear).is_some())
    }

    /// Until the stream ends, is malformed, control is revoked, or `seen` is false again.
    async fn be_controlled(
        self: &Arc<Self>,
        link: &Link,
        stream: RecvStream,
        seen: &Arc<AtomicBool>,
        shown: &Shown,
    ) {
        let mut grants = self.node.watch_grants(&link.peer);
        let (sender, mut inputs) = mpsc::channel::<Input>(64);
        let blocked = Arc::new(Notify::new());
        let (feel, felt) = mpsc::unbounded_channel();
        let running = Arc::new(());
        let inject = {
            let (screen, blocked, grants) = (self.clone(), blocked.clone(), grants.clone());
            let (running, seen) = (Arc::downgrade(&running), seen.clone());
            let shown = shown.clone();
            move || {
                let Some(machine) = &screen.machine else {
                    return;
                };
                let feel = Arc::new(move |feedback| {
                    let _ = feel.send(feedback);
                });
                let mut apply = (machine.injector)(feel).unwrap_or_else(|_| Box::new(|_, _| false));
                while let Some(input) = inputs.blocking_recv() {
                    // What is still queued when it ends must not be typed.
                    let allowed = seen.load(Relaxed) && may_control(&grants.borrow());
                    if running.strong_count() == 0 || !allowed {
                        break;
                    }
                    let display = lock(&shown).clone();
                    if !apply(&display, input) {
                        blocked.notify_one();
                    }
                }
            }
        };
        let thread = std::thread::Builder::new().name("input".into());
        if thread.spawn(inject).is_err() {
            return;
        }
        let tell_blocked = async {
            loop {
                blocked.notified().await;
                let _ = link.open(BLOCKED, CONTROL_PRIORITY).await;
                sleep(Duration::from_secs(1)).await;
            }
        };
        tokio::select! {
            biased;
            _ = grants.wait_for(|g| !may_control(g)) => {}
            _ = read_inputs(stream, sender) => {}
            () = tell_blocked => {}
            () = tell_feedback(link, felt) => {}
        }
    }

    /// Shows the screen of `peer` as the view `id`, in place of any other view of that peer. Once
    /// `Event::Displays` came, `show` starts it. The future runs until `Event::Ended`, `close`, or
    /// `on_event` returning false. `id` is known as soon as this returns.
    pub fn view<D, S>(
        &self,
        id: i64,
        peer: String,
        decoder: impl FnOnce(DecoderEvents) -> Result<D> + Send + 'static,
        speaker: impl Fn(Fill) -> Result<S> + Send + Sync + 'static,
        on_event: impl Fn(Update) -> bool + Send + Sync + 'static,
    ) -> impl Future<Output = ()> + Send + 'static
    where
        D: FnMut(Frame) -> Result<()> + Send + 'static,
        S: Send + 'static,
    {
        let (streams, streamed) = mpsc::unbounded_channel();
        let (commands, commanded) = mpsc::unbounded_channel();
        let (inputs, input) = mpsc::unbounded_channel();
        let (offers, offered) = mpsc::channel(1);
        let guarded = Arc::<Guarded>::default();
        let (sound, wanted) = watch::channel(None);
        let hearing = Arc::<Hearing>::default();
        let mut views = lock(&self.views);
        views.retain(|_, view| view.peer != peer);
        let view = View {
            peer: peer.clone(),
            streams,
            commands,
            inputs,
            offers,
            guarded: guarded.clone(),
            sound,
            hearing: hearing.clone(),
        };
        views.insert(id, view);
        let (node, role) = (self.node.clone(), self.role);
        async move {
            let ended = |end| on_event(Update::Stream(stream::Event::Ended(end)));
            let Some(link) = node.link(&peer) else {
                ended(End::LinkLost);
                return;
            };
            let Ok(requests) = role.open(&link, REQUESTS, CONTROL_PRIORITY).await else {
                ended(End::LinkLost);
                return;
            };
            let view = requests.id().index();
            let (events, happened) = mpsc::unbounded_channel();
            let on_media = move |event| drop(events.send(event));
            let viewer = match Viewer::new(requests, decoder, on_media) {
                Ok(viewer) => viewer,
                Err(error) => {
                    ended(End::Failed(format!("{error:#}")));
                    return;
                }
            };
            // As in `serve`.
            let mut sound = JoinSet::new();
            sound.spawn(listen(
                role,
                link.clone(),
                view,
                wanted,
                hearing.clone(),
                speaker,
            ));
            tokio::select! {
                () = watch(viewer, (&link, &hearing), streamed, commanded, happened, &on_event) => {}
                () = send_inputs(&node, &link, view, input, (offered, &guarded), &on_event) => {}
            }
            sound.shutdown().await;
            *lock(&hearing.ear) = None;
        }
    }

    pub fn close(&self, id: i64) {
        lock(&self.views).remove(&id);
    }

    /// The answer is `Event::Displays`.
    pub fn list_displays(&self, id: i64) {
        self.command(id, Command::ListDisplays);
    }

    /// Starts the picture, or changes what it shows.
    pub fn show(&self, id: i64, display: String, settings: Settings) {
        if let Some(view) = lock(&self.views).get(&id) {
            lock(&view.guarded.shown).clone_from(&display);
        }
        self.command(id, Command::Show(display, settings));
    }

    fn command(&self, id: i64, command: Command) {
        if let Some(view) = lock(&self.views).get(&id) {
            let _ = view.commands.send(command);
        }
    }

    /// In so many bits per second. Off at first; turn it on when there is a picture.
    pub fn set_sound(&self, id: i64, wanted: Option<u32>) {
        if let Some(view) = lock(&self.views).get(&id) {
            view.sound.send_replace(wanted);
        }
    }

    /// The owner of this device agreed to use the protected screen with this number.
    pub fn use_protected(&self, id: i64, number: u32) {
        if let Some(view) = lock(&self.views).get(&id) {
            view.guarded.agreed.store(number, Relaxed);
        }
    }

    /// Ignored while the other device does not allow control.
    pub fn input(&self, id: i64, input: Input) {
        let views = lock(&self.views);
        let Some(view) = views.get(&id) else {
            return;
        };
        match input {
            Input::Text(text) => {
                let mut rest = &text[..];
                while !rest.is_empty() {
                    let (part, after) = rest.split_at(rest.floor_char_boundary(MAX_TEXT));
                    let _ = view.inputs.send(Input::Text(part.into()));
                    rest = after;
                }
            }
            input => drop(view.inputs.send(input)),
        }
    }
}

async fn passed(due: &Mutex<Option<Arc<Mutex<Instant>>>>) {
    let is_time = || {
        lock(due)
            .as_ref()
            .is_some_and(|due| *lock(due) < Instant::now())
    };
    while !is_time() {
        sleep(Duration::from_millis(250)).await;
    }
}

pub(crate) fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

pub(crate) fn may_control(grants: &Grants) -> bool {
    grants.view && grants.control
}

fn opener(role: Role, link: &Link) -> impl Fn(u8, i32) -> Opening {
    let link = link.clone();
    move |kind, priority| {
        let link = link.clone();
        Box::pin(async move { role.open(&link, kind, priority).await })
    }
}

type Opening = std::pin::Pin<Box<dyn Future<Output = Result<SendStream, WriteError>> + Send>>;

async fn refuse(role: Role, link: Link, requests: RecvStream, end: End) {
    let start = |_: &str, _, _, _| -> Result<Capturing> { anyhow::bail!("refused") };
    let displays = || Ok(Vec::new());
    let end = std::future::ready(end);
    let _ = stream::share(requests, opener(role, &link), displays, start, end).await;
}

/// Never ends, like what it tells about.
async fn tell_feedback(link: &Link, mut felt: mpsc::UnboundedReceiver<Feedback>) {
    let mut stream: Option<SendStream> = None;
    while let Some(first) = felt.recv().await {
        // Only the newest counts, if the link was slower than the game.
        let mut news = vec![first];
        while let Ok(next) = felt.try_recv() {
            news.retain(|earlier| match (earlier, next) {
                (Feedback::Rumble { pad: a, .. }, Feedback::Rumble { pad: b, .. }) => *a != b,
                _ => *earlier != next,
            });
            news.push(next);
        }
        let bytes: Vec<u8> = news
            .into_iter()
            .flat_map(|feedback| match feedback {
                Feedback::Rumble { pad, heavy, light } => [pad, heavy, light],
                Feedback::NoController => [NO_PAD, 0, 0],
            })
            .collect();
        if stream.is_none() {
            stream = link.open(FEEL, INPUT_PRIORITY).await.ok();
        }
        if let Some(open) = &mut stream {
            if open.write_all(&bytes).await.is_err() {
                stream = None;
            }
        }
    }
    std::future::pending().await
}

/// When the stream ends, so does what still rumbles.
async fn read_feedback(mut stream: RecvStream, news: mpsc::Sender<Feedback>) {
    let mut running = [false; MAX_PADS];
    let mut bytes = [0; 3];
    while stream.read_exact(&mut bytes).await.is_ok() {
        let [pad, heavy, light] = bytes;
        let feedback = match running.get_mut(usize::from(pad)) {
            Some(running) => {
                *running = heavy > 0 || light > 0;
                Feedback::Rumble { pad, heavy, light }
            }
            None if pad == NO_PAD => Feedback::NoController,
            None => return,
        };
        if news.send(feedback).await.is_err() {
            return;
        }
    }
    for (pad, _) in (0..).zip(running).filter(|(_, running)| *running) {
        let (heavy, light) = (0, 0);
        let _ = news.send(Feedback::Rumble { pad, heavy, light }).await;
    }
}

async fn read_inputs(mut stream: RecvStream, inputs: mpsc::Sender<Input>) -> Result<()> {
    let mut buffer = Vec::new();
    loop {
        while let Some((input, used)) = Input::decode(&buffer)? {
            buffer.drain(..used);
            inputs.send(input).await.context("no injector")?;
        }
        if stream.read_buf(&mut buffer).await? == 0 {
            return Ok(());
        }
    }
}

async fn watch(
    viewer: Viewer,
    (link, hearing): (&Link, &Hearing),
    mut streams: mpsc::UnboundedReceiver<(u8, RecvStream)>,
    mut commands: mpsc::UnboundedReceiver<Command>,
    mut events: mpsc::UnboundedReceiver<stream::Event>,
    on_event: &impl Fn(Update) -> bool,
) {
    viewer.list_displays();
    let second = Duration::from_secs(1);
    let mut ticks = tokio::time::interval_at(tokio::time::Instant::now() + second, second);
    let (feeling, mut felt) = mpsc::channel(16);
    let mut feelings = JoinSet::new();
    let mut worst = Duration::ZERO;
    loop {
        // At least once for each frame.
        worst = worst.max(link.stats().path.rtt);
        let event = tokio::select! {
            command = commands.recv() => {
                match command {
                    Some(Command::ListDisplays) => viewer.list_displays(),
                    Some(Command::Show(display, settings)) => viewer.start(&display, settings),
                    None => return,
                }
                continue;
            }
            Some((kind, stream)) = streams.recv() => match kind {
                BLOCKED => Update::InputBlocked,
                FEEL => {
                    while feelings.try_join_next().is_some() {}
                    feelings.spawn(read_feedback(stream, feeling.clone()));
                    continue;
                }
                _ => {
                    viewer.stream(kind, stream);
                    continue;
                }
            },
            Some(feedback) = felt.recv() => Update::Feedback(feedback),
            Some(event) = events.recv() => Update::Stream(event),
            _ = ticks.tick() => {
                let way = Way {
                    worst_round_trip: std::mem::take(&mut worst),
                    sound_lost: lock(&hearing.ear).as_mut().and_then(Ear::lost),
                };
                Update::Stats(viewer.stats(), way)
            }
        };
        let last = matches!(event, Update::Stream(stream::Event::Ended(_)));
        if !on_event(event) || last {
            return;
        }
    }
}

async fn send_inputs(
    node: &Node,
    link: &Link,
    view: u64,
    mut inputs: mpsc::UnboundedReceiver<Input>,
    (mut offers, guarded): (mpsc::Receiver<RecvStream>, &Guarded),
    on_event: &impl Fn(Update) -> bool,
) {
    let allowed = || {
        let peers = node.peers();
        peers
            .iter()
            .any(|p| p.fingerprint == link.peer && p.allowed.control)
    };
    let mut coalescer = Coalescer::default();
    let mut stream: Option<SendStream> = None;
    let mut next_try = Instant::now();
    let mut sealing: Option<Sealing> = None;
    // Which protected screen is on there, and None once the helper there is gone.
    let (tell, mut told) = mpsc::channel(8);
    let mut listening = JoinSet::new();
    loop {
        let deadline = coalescer.deadline();
        let due = tokio::select! {
            input = inputs.recv() => match input {
                // An older device would end the stream over it.
                Some(input) if input.minor() > link.minor => continue,
                Some(input) => coalescer.push(input, Instant::now()),
                None => return,
            },
            Some(mut offer) = offers.recv() => {
                listening.shutdown().await;
                while told.try_recv().is_ok() {}
                sealing = Sealing::answer(node, link, view, &mut offer).await.ok();
                if sealing.is_some() {
                    // Lets go of what was held on the way before.
                    stream = None;
                    let tell = tell.clone();
                    listening.spawn(async move {
                        while let Ok(number) = offer.read_u32().await {
                            let _ = tell.send(Some(number)).await;
                        }
                        let _ = tell.send(None).await;
                    });
                }
                continue;
            }
            Some(number) = told.recv() => {
                if number.is_none() {
                    sealing = None;
                }
                on_event(Update::Protected(number.unwrap_or_default()));
                continue;
            }
            () = tokio::time::sleep_until(deadline.unwrap_or_else(Instant::now).into()),
                if deadline.is_some() => coalescer.take_due(Instant::now()),
        };
        let mut rest = Vec::new();
        for input in due {
            let sealable = core_guard::seal::takes(&input);
            let Some(sealed) = sealing.as_mut().filter(|_| sealable) else {
                rest.push(input);
                continue;
            };
            if input == Input::ReleaseAll {
                rest.push(Input::ReleaseAll);
            }
            let agreed = guarded.agreed.load(Relaxed);
            let display = lock(&guarded.shown).clone();
            if sealed.send(agreed, display, input).await.is_err() {
                sealing = None;
            }
        }
        // Only to let go, there is no need to open it.
        if stream.is_none() && rest == [Input::ReleaseAll] && sealing.is_some() {
            continue;
        }
        if rest.is_empty() {
            continue;
        }
        if stream.is_none() && allowed() && Instant::now() >= next_try {
            next_try = Instant::now() + Duration::from_secs(1);
            stream = open_input(link, view).await.ok();
        }
        if let Some(open) = &mut stream {
            let bytes: Vec<u8> = rest.iter().flat_map(Input::encode).flatten().collect();
            // Refused or revoked. The other device released everything.
            if open.write_all(&bytes).await.is_err() {
                stream = None;
            }
        }
    }
}

async fn open_input(link: &Link, view: u64) -> Result<SendStream> {
    let mut stream = link.open(INPUT, INPUT_PRIORITY).await?;
    stream.write_u64(view).await?;
    Ok(stream)
}

/// Asks for the sound of the view and plays it, while it is `wanted`.
async fn listen<S>(
    role: Role,
    link: Link,
    view: u64,
    mut wanted: watch::Receiver<Option<u32>>,
    hearing: Arc<Hearing>,
    speaker: impl Fn(Fill) -> Result<S>,
) {
    while wanted.wait_for(Option::is_some).await.is_ok() {
        let mut quality = wanted.clone();
        let asked = async {
            let mut stream = role.open(&link, LISTEN, INPUT_PRIORITY).await?;
            *lock(&hearing.ear) = Some(Ear::new(stream.id().index())?);
            stream.write_u64(view).await?;
            // An older device takes more bytes for the end.
            let steers = link.minor >= 2;
            loop {
                let bits = *quality.borrow_and_update();
                if let Some(bits) = bits.filter(|_| steers) {
                    stream.write_u32(bits).await?;
                }
                tokio::select! {
                    stopped = stream.stopped() => {
                        stopped?;
                        return anyhow::Ok(());
                    }
                    changed = quality.changed() => changed?,
                }
            }
        };
        let refused = async {
            let _ = asked.await;
            sleep(ASK_AGAIN).await;
        };
        tokio::select! {
            _ = wanted.wait_for(Option::is_none) => {}
            () = refused => {}
            () = play(&hearing, &speaker) => {}
        }
        *lock(&hearing.ear) = None;
    }
}

/// Opens the speaker with the first packet, and again when it stops taking them: a device was
/// unplugged, or a phone call took it.
async fn play<S>(hearing: &Arc<Hearing>, speaker: impl Fn(Fill) -> Result<S>) {
    loop {
        hearing.arrived.notified().await;
        let source = hearing.clone();
        let _playing = speaker(Box::new(move |samples| match &mut *lock(&source.ear) {
            Some(ear) => ear.fill(samples),
            None => samples.fill(0.0),
        }));
        let is_unheard = || lock(&hearing.ear).as_mut().is_some_and(Ear::is_unheard);
        is_unheard();
        loop {
            sleep(Duration::from_secs(2)).await;
            if is_unheard() {
                break;
            }
        }
    }
}
