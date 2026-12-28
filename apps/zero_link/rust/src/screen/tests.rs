use super::*;
use core_input::Button;
use core_media::mode::{nearest, Extra, Mode, Placed};
use core_media::stream::Event;
use core_media::Output;
use core_net::DeviceKind;
use std::sync::atomic::{AtomicBool, AtomicU32};
use tempfile::TempDir;
use tokio::sync::mpsc::{UnboundedReceiver, UnboundedSender};
use tokio::time::timeout;

const SETTINGS: Settings = Settings {
    max_size: 1920,
    fps: 60,
    bits_per_second: 8_000_000,
    hevc: false,
};
const A: Input = Input::Key {
    usage: 4,
    down: true,
};
/// The fake OS keeps this one.
const KEPT: Input = Input::Button {
    button: Button::Back,
    down: true,
};

#[derive(Default)]
struct Fake {
    captures: AtomicU32,
    injectors: AtomicU32,
    no_injector: AtomicBool,
    /// As while the system asks the owner.
    asking: AtomicBool,
    applied: Mutex<Vec<Input>>,
    listeners: AtomicU32,
    speakers: AtomicU32,
    /// As when headphones are pulled out.
    speaker_stops: AtomicBool,
    speakers_opened: AtomicU32,
    /// The loudest sample that the speaker got last.
    loudness: Mutex<f32>,
    /// None is what the owner chose.
    mode: Mutex<Option<Mode>>,
    /// The extra displays that are on.
    extras: Mutex<Vec<Placed>>,
    /// As after a start of Windows, which can take a while to have them.
    no_extras_yet: AtomicBool,
    /// The fingerprint of this device, once it has a helper.
    guard: Mutex<Option<String>>,
    helpers: AtomicU32,
    told: Mutex<Option<UnboundedSender<crate::guard::Told>>>,
    orders: Mutex<Vec<core_guard::seal::Order>>,
}

const fn mode(width: u32, height: u32) -> Mode {
    Mode {
        width,
        height,
        hz: 60,
    }
}
const OWN: Mode = mode(1920, 1080);

struct Displays(Arc<Fake>, std::path::PathBuf);

impl Arranger for Displays {
    fn modes(&self, _: &str) -> Vec<Mode> {
        vec![OWN, mode(1600, 1200)]
    }

    fn current(&self, display: &str) -> Option<Mode> {
        let extras = lock(&self.0.extras);
        match extras.iter().find(|e| e.name == display) {
            Some(extra) => Some(extra.mode),
            None => Some(lock(&self.0.mode).unwrap_or(OWN)),
        }
    }

    fn change(&self, display: &str, wanted: Mode, lasting: bool) -> Result<bool> {
        let nearest = nearest(&self.modes(display), wanted);
        let mut extras = lock(&self.0.extras);
        let extra = extras.iter_mut().find(|e| e.name == display);
        assert_eq!(extra.is_some(), lasting);
        Ok(match (extra, nearest) {
            (Some(extra), Some(mode)) => std::mem::replace(&mut extra.mode, mode) != mode,
            _ => std::mem::replace(&mut *lock(&self.0.mode), nearest) != nearest,
        })
    }

    fn restore(&self, _: &str) -> Result<()> {
        *lock(&self.0.mode) = None;
        Ok(())
    }

    fn extra(&self) -> Extra {
        let on = self.0.extra_names();
        let all = ["broken", "extra1", "extra2"].map(String::from);
        let off = all.into_iter().filter(|e| !on.contains(e)).collect();
        Extra::Installed { on, off }
    }

    fn placed(&self) -> Vec<Placed> {
        lock(&self.0.extras).clone()
    }

    fn add_extra(&self, display: &str, wanted: &Placed) -> Result<()> {
        anyhow::ensure!(display != "broken", "this output has no display");
        anyhow::ensure!(!self.0.no_extras_yet.load(Relaxed), "not yet");
        lock(&self.0.extras).push(Placed {
            name: display.into(),
            at: wanted.at.or(Some((1920, 0))),
            ..wanted.clone()
        });
        Ok(())
    }

    fn remove_extra(&self, display: &str) -> Result<()> {
        lock(&self.0.extras).retain(|e| e.name != display);
        Ok(())
    }

    fn memory(&self) -> &Path {
        &self.1
    }
}

struct Counted(Arc<Fake>, fn(&Fake) -> &AtomicU32);

impl Counted {
    fn new(fake: &Arc<Fake>, count: fn(&Fake) -> &AtomicU32) -> Self {
        count(fake).fetch_add(1, Relaxed);
        Self(fake.clone(), count)
    }
}

impl Drop for Counted {
    fn drop(&mut self) {
        self.1(&self.0).fetch_sub(1, Relaxed);
    }
}

impl Fake {
    fn extra_names(&self) -> Vec<String> {
        lock(&self.extras).iter().map(|e| e.name.clone()).collect()
    }

    fn machine(self: &Arc<Self>) -> Machine {
        // Without that folder nothing is remembered.
        self.remembering(Path::new("/nonexistent/extras"))
    }

    fn remembering(self: &Arc<Self>, memory: &Path) -> Machine {
        let (captured, injected, listed) = (self.clone(), self.clone(), self.clone());
        Machine {
            displays: Box::new(move || {
                let extras = listed.extra_names();
                let all = std::iter::once("one".into()).chain(extras);
                Ok(all
                    .map(|id| Display {
                        primary: id == "one",
                        name: id.clone(),
                        id,
                        width: 1920,
                        height: 1080,
                    })
                    .collect())
            }),
            capture: Box::new(move |_, _, ready, mut sink| {
                let running = Arc::new(Counted::new(&captured, |f| &f.captures));
                let capture = Arc::downgrade(&running);
                let fake = captured.clone();
                std::thread::spawn(move || {
                    while capture.strong_count() > 0 {
                        std::thread::sleep(Duration::from_millis(5));
                        if !fake.asking.load(Relaxed) && ready() {
                            sink(Ok(Output::Frame(Frame {
                                keyframe: true,
                                hevc: false,
                                time: 0,
                                width: 1920,
                                height: 1080,
                                data: vec![7; 1000].into(),
                            })));
                        }
                    }
                });
                Ok(Box::new(move |_| {
                    let _ = &running;
                }))
            }),
            injector: Box::new(move |feel| {
                anyhow::ensure!(!injected.no_injector.load(Relaxed), "no permission");
                let running = Counted::new(&injected, |f| &f.injectors);
                Ok(Box::new(move |display, input| {
                    assert!(display == "one" || display.starts_with("extra"));
                    let kept = input == KEPT;
                    match input {
                        Input::Pad { id: 3, .. } => feel(Feedback::NoController),
                        Input::Pad {
                            id: pad,
                            pad: Some(asks),
                        } => feel(Feedback::Rumble {
                            pad,
                            heavy: asks.left_trigger,
                            light: asks.right_trigger,
                        }),
                        _ => {}
                    }
                    lock(&running.0.applied).push(input);
                    !kept
                }))
            }),
            sound: {
                let fake = self.clone();
                Box::new(move |heard| fake.play(heard))
            },
            arranger: Some(Box::new(Displays(self.clone(), memory.into()))),
            guard: Some(Box::new(self.clone())),
        }
    }

    /// Something loud plays here.
    fn play(self: &Arc<Self>, mut heard: Heard) -> Result<Sounding> {
        let running = Arc::new(Counted::new(self, |f| &f.listeners));
        let listener = Arc::downgrade(&running);
        std::thread::spawn(move || {
            let tone: Vec<_> = (0..960).map(|i| (i as f32 * 0.1).sin()).collect();
            while listener.strong_count() > 0 {
                heard(Ok(&tone));
                std::thread::sleep(Duration::from_millis(10));
            }
        });
        Ok(Box::new(running))
    }

    fn speaker(self: &Arc<Self>, mut fill: Fill) -> Result<Sounding> {
        self.speakers_opened.fetch_add(1, Relaxed);
        let running = Arc::new(Counted::new(self, |f| &f.speakers));
        let (speaker, fake) = (Arc::downgrade(&running), self.clone());
        std::thread::spawn(move || {
            while speaker.strong_count() > 0 && !fake.speaker_stops.load(Relaxed) {
                let mut samples = [0f32; 960];
                fill(&mut samples);
                *lock(&fake.loudness) = samples.iter().fold(0.0, |a, b| a.max(b.abs()));
                std::thread::sleep(Duration::from_millis(10));
            }
            *lock(&fake.loudness) = 0.0;
        });
        Ok(Box::new(running))
    }

    fn is_loud(&self) -> bool {
        *lock(&self.loudness) > 0.5
    }

    fn applied(&self) -> Vec<Input> {
        lock(&self.applied).clone()
    }
}

struct Device {
    screen: Arc<Screen>,
    camera: Arc<Screen>,
    fake: Arc<Fake>,
    fingerprint: String,
    _dir: TempDir,
}

impl Device {
    async fn new(name: &str, shares: bool) -> Self {
        Self::with(name, |fake| shares.then(|| fake.machine())).await
    }

    async fn with(name: &str, machine: impl Fn(&Arc<Fake>) -> Option<Machine>) -> Self {
        let dir = TempDir::new().unwrap();
        let node = Node::open(dir.path(), name, DeviceKind::Computer).unwrap();
        let fingerprint = node.start_host().await.unwrap().fingerprint;
        let fake = Arc::new(Fake::default());
        let (screen, camera) = Screen::new(node.clone(), machine(&fake), machine(&fake));
        let asked = screen.clone();
        node.on_bi_stream(move |peer, kind, send, recv| {
            assert_eq!(kind, DISPLAYS);
            tokio::spawn(asked.clone().take_ask(peer, send, recv));
        });
        Self {
            screen,
            camera,
            fake,
            fingerprint,
            _dir: dir,
        }
    }

    async fn pair_with(&self, host: &Self) {
        let uri = host.screen.node.new_pairing_code(true).unwrap().uri;
        let (before, after) = uri.split_once("h=").unwrap();
        let (_, after) = after.split_once('&').unwrap();
        let uri = format!("{before}h=127.0.0.1&{after}");
        self.screen.node.pair(&uri).await.unwrap();
        eventually(|| host.screen.node.link(&self.fingerprint).is_some()).await;
    }

    /// Waits until `peer` knows, because it looks before it sends.
    async fn allow(&self, peer: &Self, view: bool, control: bool) {
        let grants = Grants {
            view,
            control,
            ..Grants::default()
        };
        let node = &self.screen.node;
        node.set_grants(&peer.fingerprint, grants).unwrap();
        eventually(|| {
            let peers = peer.screen.node.peers();
            let mut found = peers.iter().filter(|p| p.fingerprint == self.fingerprint);
            found.any(|p| p.allowed == grants)
        })
        .await;
    }

    fn view(&self, id: i64, host: &Self) -> Watching {
        self.view_of(&self.screen, id, host)
    }

    fn view_of(&self, screen: &Screen, id: i64, host: &Self) -> Watching {
        let (sender, events) = mpsc::unbounded_channel();
        let frames = Arc::new(AtomicU32::new(0));
        let shown = frames.clone();
        let decoder = move |_| {
            Ok(move |_| {
                shown.fetch_add(1, Relaxed);
                Ok(())
            })
        };
        let peer = host.fingerprint.clone();
        let on_event = move |event| sender.send(event).is_ok();
        let fake = self.fake.clone();
        let speaker = move |fill| fake.speaker(fill);
        tokio::spawn(screen.view(id, peer, decoder, speaker, on_event));
        Watching { events, frames }
    }

    /// A view that shows the picture.
    async fn watch(&self, id: i64, host: &Self) -> Watching {
        let mut view = self.view(id, host);
        let Event::Displays(displays) = view.next().await else {
            panic!("no displays");
        };
        self.screen.show(id, displays[0].id.clone(), SETTINGS);
        view.more_frames().await;
        view
    }

    /// Input that did not go through this device's own checks.
    async fn forge(&self, host: &Self, view: u64, bytes: &[u8]) -> SendStream {
        let link = self.screen.node.link(&host.fingerprint).unwrap();
        let mut stream = open_input(&link, view).await.unwrap();
        let _ = stream.write_all(bytes).await;
        stream
    }

    fn shared_view(&self) -> u64 {
        lock(&self.screen.sharing).values().next().unwrap().view
    }
}

struct Watching {
    events: UnboundedReceiver<Update>,
    frames: Arc<AtomicU32>,
}

impl Watching {
    async fn next(&mut self) -> Event {
        loop {
            let event = timeout(Duration::from_secs(5), self.events.recv()).await;
            if let Update::Stream(event) = event.expect("no event in time").expect("closed") {
                return event;
            }
        }
    }

    async fn end(&mut self) -> End {
        loop {
            if let Event::Ended(end) = self.next().await {
                return end;
            }
        }
    }

    async fn more_frames(&self) {
        let before = self.frames.load(Relaxed);
        eventually(|| self.frames.load(Relaxed) > before + 3).await;
    }
}

async fn eventually(done: impl Fn() -> bool) {
    let waiting = async {
        while !done() {
            sleep(Duration::from_millis(5)).await;
        }
    };
    let waited = timeout(Duration::from_secs(5), waiting).await;
    waited.expect("did not happen in time");
}

async fn refused(stream: &mut SendStream) {
    let stopped = timeout(Duration::from_secs(5), stream.stopped()).await;
    stopped.expect("the stream is still open").unwrap();
}

async fn pc_and_phone() -> (Device, Device) {
    let (pc, phone) = (Device::new("PC", true).await, Device::new("P", false).await);
    phone.pair_with(&pc).await;
    (pc, phone)
}

#[tokio::test(flavor = "multi_thread")]
async fn a_view_lasts_as_long_as_it_is_allowed() {
    let (pc, phone) = pc_and_phone().await;
    assert_eq!(phone.view(1, &pc).end().await, End::NotAllowed);
    // Control alone is not enough.
    pc.allow(&phone, false, true).await;
    assert_eq!(phone.view(1, &pc).end().await, End::NotAllowed);
    assert_eq!(pc.fake.captures.load(Relaxed), 0);

    pc.allow(&phone, true, true).await;
    let mut view = phone.watch(1, &pc).await;
    phone.screen.input(1, A);
    eventually(|| pc.fake.applied() == [A]).await;
    pc.allow(&phone, false, true).await;
    assert_eq!(view.end().await, End::NotAllowed);
    assert_eq!(pc.fake.captures.load(Relaxed), 0);
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;

    pc.allow(&phone, true, false).await;
    let view = phone.watch(1, &pc).await;
    phone.screen.close(1);
    eventually(|| pc.fake.captures.load(Relaxed) == 0).await;
    assert!(view.events.is_closed());
    assert!(pc.screen.viewers.borrow().is_empty());
}

#[tokio::test(flavor = "multi_thread")]
async fn control_lasts_as_long_as_it_is_allowed() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, false).await;
    let mut view = phone.watch(1, &pc).await;
    phone.screen.input(1, A);
    let bytes = A.encode().unwrap();
    refused(&mut phone.forge(&pc, pc.shared_view(), &bytes).await).await;
    assert_eq!(pc.fake.applied(), []);

    pc.allow(&phone, true, true).await;
    let text = "ก".repeat(MAX_TEXT);
    phone.screen.input(1, Input::Text(text.clone()));
    phone.screen.input(1, KEPT);
    eventually(|| pc.fake.applied().contains(&KEPT)).await;
    let mut typed = String::new();
    for input in pc.fake.applied() {
        if let Input::Text(part) = input {
            typed += &part;
        }
    }
    assert!(typed == text);
    loop {
        let event = timeout(Duration::from_secs(5), view.events.recv()).await;
        if matches!(event.unwrap().unwrap(), Update::InputBlocked) {
            break;
        }
    }

    // Without permission to inject anything, the viewer hears it too.
    pc.allow(&phone, true, false).await;
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;
    pc.fake.no_injector.store(true, Relaxed);
    pc.allow(&phone, true, true).await;
    loop {
        phone.screen.input(1, Input::Text("a".into()));
        let event = timeout(Duration::from_secs(5), view.events.recv()).await;
        if matches!(event.unwrap().unwrap(), Update::InputBlocked) {
            break;
        }
    }

    pc.allow(&phone, true, false).await;
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;
    let applied = pc.fake.applied();
    phone.screen.input(1, A);
    refused(&mut phone.forge(&pc, pc.shared_view(), &bytes).await).await;
    view.more_frames().await;
    assert_eq!(pc.fake.applied(), applied);
}

fn pad(id: u8, heavy: u8, light: u8) -> Input {
    let pad = core_input::Pad {
        left_trigger: heavy,
        right_trigger: light,
        ..Default::default()
    };
    let pad = Some(pad);
    Input::Pad { id, pad }
}

#[tokio::test(flavor = "multi_thread")]
async fn a_controller_feels_what_the_game_says() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, true).await;
    let mut view = phone.watch(1, &pc).await;
    let mut feels = async |wanted| loop {
        let event = timeout(Duration::from_secs(5), view.events.recv()).await;
        if let Update::Feedback(feedback) = event.unwrap().unwrap() {
            // One that came before the newest may be left out.
            if feedback == wanted {
                return;
            }
        }
    };
    let rumble = |pad, heavy, light| Feedback::Rumble { pad, heavy, light };
    phone.screen.input(1, pad(1, 200, 3));
    feels(rumble(1, 200, 3)).await;
    phone.screen.input(1, pad(3, 0, 0));
    feels(Feedback::NoController).await;

    // Whatever ends the control also ends the rumbling.
    pc.allow(&phone, true, false).await;
    feels(rumble(1, 0, 0)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn an_older_device_gets_only_what_it_can_read() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, true).await;
    let _view = phone.watch(1, &pc).await;
    let mut link = phone.screen.node.link(&pc.fingerprint).unwrap();
    link.minor = 2;
    let (inputs, input) = mpsc::unbounded_channel();
    for input in [pad(0, 1, 1), A] {
        inputs.send(input).unwrap();
    }
    let (_, offers) = mpsc::channel(1);
    let guarded = Guarded::default();
    let sending = send_inputs(
        &phone.screen.node,
        &link,
        pc.shared_view(),
        input,
        (offers, &guarded),
        &|_| true,
    );
    let arrived = eventually(|| !pc.fake.applied().is_empty());
    tokio::select! {
        () = sending => unreachable!(),
        () = arrived => {}
    }
    assert_eq!(pc.fake.applied(), [A]);
}

#[tokio::test(flavor = "multi_thread")]
async fn input_needs_a_running_view_and_good_bytes() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, true).await;
    let bytes = A.encode().unwrap();
    refused(&mut phone.forge(&pc, 0, &bytes).await).await;

    let mut asking = phone.view(1, &pc);
    assert!(matches!(asking.next().await, Event::Displays(_)));
    refused(&mut phone.forge(&pc, pc.shared_view(), &bytes).await).await;
    assert_eq!(pc.fake.applied(), []);

    let view = phone.watch(2, &pc).await;
    let mut other = phone.forge(&pc, pc.shared_view() + 1, &bytes).await;
    refused(&mut other).await;
    assert_eq!(pc.fake.applied(), []);
    let mut stream = phone.forge(&pc, pc.shared_view(), &bytes).await;
    eventually(|| pc.fake.applied() == [A]).await;
    assert_eq!(pc.fake.injectors.load(Relaxed), 1);
    stream.write_all(&[0xff; 20]).await.unwrap();
    refused(&mut stream).await;
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;
    view.more_frames().await;
}

/// Or the viewer could press the button that lets it see the screen.
#[tokio::test(flavor = "multi_thread")]
async fn no_input_before_the_first_picture() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, true).await;
    let bytes = A.encode().unwrap();
    pc.fake.asking.store(true, Relaxed);
    let mut view = phone.view(1, &pc);
    assert!(matches!(view.next().await, Event::Displays(_)));
    phone.screen.show(1, "one".into(), SETTINGS);
    eventually(|| pc.fake.captures.load(Relaxed) == 1).await;
    refused(&mut phone.forge(&pc, pc.shared_view(), &bytes).await).await;
    assert_eq!(pc.fake.applied(), []);

    pc.fake.asking.store(false, Relaxed);
    view.more_frames().await;
    assert_eq!(*pc.screen.viewers.borrow(), [phone.fingerprint.as_str()]);
    let mut stream = phone.forge(&pc, pc.shared_view(), &bytes).await;
    eventually(|| pc.fake.applied() == [A]).await;

    // It asks again when something else is to be shown.
    pc.fake.asking.store(true, Relaxed);
    phone.screen.show(1, "one".into(), SETTINGS);
    sleep(Duration::from_millis(200)).await;
    let _ = stream.write_all(&bytes).await;
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;
    assert_eq!(pc.fake.applied(), [A]);
}

#[tokio::test(flavor = "multi_thread")]
async fn sound_lasts_as_long_as_it_is_wanted_and_allowed() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, false).await;
    let sounds = || {
        (
            pc.fake.listeners.load(Relaxed),
            phone.fake.speakers.load(Relaxed),
        )
    };
    let view = phone.watch(1, &pc).await;
    // An older viewer never asks.
    sleep(Duration::from_millis(100)).await;
    assert_eq!(sounds(), (0, 0));

    phone.screen.set_sound(1, Some(64_000));
    eventually(|| phone.fake.is_loud()).await;
    assert_eq!(sounds(), (1, 1));
    view.more_frames().await;
    phone.screen.set_sound(1, None);
    eventually(|| sounds() == (0, 0)).await;
    view.more_frames().await;

    phone.screen.set_sound(1, Some(64_000));
    eventually(|| phone.fake.is_loud()).await;
    pc.allow(&phone, false, true).await;
    eventually(|| sounds() == (0, 0)).await;

    pc.allow(&phone, true, false).await;
    let _view = phone.watch(1, &pc).await;
    phone.screen.set_sound(1, Some(64_000));
    eventually(|| phone.fake.is_loud()).await;
    phone.screen.close(1);
    eventually(|| sounds() == (0, 0)).await;

    let _view = phone.watch(1, &pc).await;
    phone.screen.set_sound(1, Some(64_000));
    eventually(|| phone.fake.is_loud()).await;
    phone.screen.node.disconnect(&pc.fingerprint);
    eventually(|| sounds() == (0, 0)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sound_needs_a_running_view() {
    let (pc, phone) = pc_and_phone().await;
    let link = phone.screen.node.link(&pc.fingerprint).unwrap();
    let ask = async |view: u64| {
        let mut stream = link.open(LISTEN, 0).await.unwrap();
        let _ = stream.write_u64(view).await;
        stream
    };
    refused(&mut ask(0).await).await;
    pc.allow(&phone, true, false).await;
    pc.fake.asking.store(true, Relaxed);
    let mut view = phone.view(1, &pc);
    assert!(matches!(view.next().await, Event::Displays(_)));
    phone.screen.show(1, "one".into(), SETTINGS);
    eventually(|| pc.fake.captures.load(Relaxed) == 1).await;
    refused(&mut ask(pc.shared_view()).await).await;
    // Too early, so it asks once more.
    phone.screen.set_sound(1, Some(64_000));
    sleep(Duration::from_millis(100)).await;
    pc.fake.asking.store(false, Relaxed);
    view.more_frames().await;
    refused(&mut ask(pc.shared_view() + 1).await).await;
    assert_eq!(pc.fake.listeners.load(Relaxed), 0);
    eventually(|| phone.fake.is_loud()).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn a_speaker_that_stops_is_opened_again() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, false).await;
    let _view = phone.watch(1, &pc).await;
    phone.screen.set_sound(1, Some(64_000));
    eventually(|| phone.fake.is_loud()).await;
    phone.fake.speaker_stops.store(true, Relaxed);
    eventually(|| !phone.fake.is_loud()).await;
    phone.fake.speaker_stops.store(false, Relaxed);
    eventually(|| phone.fake.is_loud()).await;
    assert_eq!(phone.fake.speakers_opened.load(Relaxed), 2);
    assert_eq!(phone.fake.speakers.load(Relaxed), 1);
}

/// Or each would send the other its own sound back, for ever.
#[tokio::test(flavor = "multi_thread")]
async fn two_that_view_each_other_send_no_sound() {
    let (pc, other) = (
        Device::new("PC", true).await,
        Device::new("Other", true).await,
    );
    other.pair_with(&pc).await;
    pc.allow(&other, true, false).await;
    other.allow(&pc, true, false).await;
    let (_a, _b) = (other.watch(1, &pc).await, pc.watch(1, &other).await);
    other.screen.set_sound(1, Some(64_000));
    eventually(|| other.fake.is_loud()).await;
    pc.screen.set_sound(1, Some(64_000));
    eventually(|| !other.fake.is_loud()).await;
    sleep(Duration::from_millis(200)).await;
    assert!(!other.fake.is_loud() && !pc.fake.is_loud());
    // An ended view hears nothing, even before it is closed.
    other.allow(&pc, false, false).await;
    eventually(|| other.fake.is_loud()).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn a_lost_link_ends_everything_and_a_new_one_works() {
    let (pc, phone) = pc_and_phone().await;
    pc.allow(&phone, true, true).await;
    let mut view = phone.watch(1, &pc).await;
    phone.screen.input(1, A);
    eventually(|| pc.fake.injectors.load(Relaxed) == 1).await;
    phone.screen.node.disconnect(&pc.fingerprint);
    assert_eq!(view.end().await, End::LinkLost);
    eventually(|| pc.fake.injectors.load(Relaxed) == 0).await;
    eventually(|| pc.fake.captures.load(Relaxed) == 0).await;
    assert_eq!(phone.view(1, &pc).end().await, End::LinkLost);

    phone.pair_with(&pc).await;
    phone.watch(1, &pc).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn one_device_views_a_display_at_a_time() {
    let (pc, phone) = pc_and_phone().await;
    let tablet = Device::new("Tablet", false).await;
    tablet.pair_with(&pc).await;
    pc.allow(&phone, true, false).await;
    pc.allow(&tablet, true, false).await;
    let first = phone.watch(1, &pc).await;
    assert_eq!(tablet.view(1, &pc).end().await, End::Busy);
    first.more_frames().await;
    // The same device again takes over from itself.
    let _second = phone.watch(2, &pc).await;
    eventually(|| pc.fake.captures.load(Relaxed) == 1).await;
    phone.screen.close(2);
    eventually(|| pc.fake.captures.load(Relaxed) == 0).await;
    tablet.watch(1, &pc).await;

    phone.allow(&pc, true, false).await;
    assert_eq!(pc.view(1, &phone).end().await, End::Unsupported);
}

/// As on Linux and Android, even with a display that nobody views.
#[tokio::test(flavor = "multi_thread")]
async fn one_device_views_at_a_time_where_displays_stay_as_they_are() {
    let pc = Device::with("PC", |fake| {
        lock(&fake.extras).push(placed("extra1", OWN, 1920));
        Some(Machine {
            arranger: None,
            ..fake.machine()
        })
    })
    .await;
    let (phone, tablet) = (
        Device::new("P", false).await,
        Device::new("Tablet", false).await,
    );
    for viewer in [&phone, &tablet] {
        viewer.pair_with(&pc).await;
        pc.allow(viewer, true, false).await;
    }
    let _view = phone.watch(1, &pc).await;
    assert_eq!(tablet.view(1, &pc).end().await, End::Busy);
}

fn placed(name: &str, mode: Mode, x: i32) -> Placed {
    Placed {
        name: name.into(),
        mode,
        at: Some((x, 0)),
    }
}

/// Like a monitor that stays plugged in: over views, lost links and starts of this app.
#[tokio::test(flavor = "multi_thread")]
async fn extra_displays_stay_as_their_owner_left_them() {
    let dir = TempDir::new().unwrap();
    let memory = dir.path().join("extras");
    let start = async || Device::with("PC", |fake| Some(fake.remembering(&memory))).await;
    let kept = || -> Vec<Placed> {
        let kept = std::fs::read(&memory).unwrap_or_default();
        serde_json::from_slice(&kept).unwrap_or_default()
    };
    let (pc, phone) = (start().await, Device::new("Phone", false).await);
    phone.pair_with(&pc).await;
    pc.allow(&phone, true, true).await;
    pc.screen.own_extras(true, None).unwrap();
    pc.screen.own_extras(true, None).unwrap();
    assert_eq!(kept().len(), 2);

    // Its viewer makes one the shape of a tablet, and its owner moves it.
    let mut view = phone.watch(1, &pc).await;
    phone.screen.show(1, "extra2".into(), SETTINGS);
    view.more_frames().await;
    let ask = DisplayAsk {
        display: "extra2".into(),
        mode: Some(core_net::DisplayMode {
            width: 2048,
            height: 1536,
            hz: 60,
        }),
    };
    let answer = phone.screen.ask(1, ask).await.unwrap();
    assert_eq!(answer.current.unwrap().width, 1600);
    assert_eq!(answer.extras, ["extra1", "extra2"]);
    lock(&pc.fake.extras)[1].at = Some((-1600, 0));
    phone.screen.node.disconnect(&pc.fingerprint);
    assert_eq!(view.end().await, End::LinkLost);
    let both = [
        placed("extra1", OWN, 1920),
        placed("extra2", mode(1600, 1200), -1600),
    ];
    eventually(|| kept() == both).await;
    assert_eq!(*lock(&pc.fake.extras), both);

    // As when Windows took one away, or its driver starts again: that is not its owner.
    lock(&pc.fake.extras).pop();
    sleep(2 * displays::LOOK).await;
    assert_eq!(kept(), both);
    drop(pc);

    // After a start the system has none, one under another name, or takes a while.
    let pc = start().await;
    eventually(|| *lock(&pc.fake.extras) == both).await;
    drop(pc);
    let pc = Device::with("PC", |fake| {
        *lock(&fake.extras) = vec![placed("extra1", mode(1600, 1200), -1600)];
        fake.no_extras_yet.store(true, Relaxed);
        Some(fake.remembering(&memory))
    })
    .await;
    sleep(Duration::from_millis(200)).await;
    assert_eq!(pc.fake.extra_names(), ["extra1"]);
    pc.fake.no_extras_yet.store(false, Relaxed);
    let now = [
        placed("extra1", mode(1600, 1200), -1600),
        placed("extra2", OWN, 1920),
    ];
    eventually(|| *lock(&pc.fake.extras) == now && kept() == now).await;

    for name in ["extra1", "extra2"] {
        pc.screen.own_extras(false, Some(name)).unwrap();
    }
    assert!(kept().is_empty());
    drop(pc);

    // Windows turns on by itself what its driver has. Only what the owner wanted stays.
    let windows = [placed("extra1", OWN, 1920), placed("extra2", OWN, 3840)];
    let starts = async || {
        Device::with("PC", |fake| {
            *lock(&fake.extras) = windows.to_vec();
            Some(fake.remembering(&memory))
        })
        .await
    };
    let pc = starts().await;
    eventually(|| pc.fake.extra_names().is_empty()).await;
    drop(pc);
    std::fs::write(&memory, serde_json::to_vec(&windows[1..]).unwrap()).unwrap();
    let pc = starts().await;
    eventually(|| *lock(&pc.fake.extras) == windows[1..]).await;
    drop(pc);
    // Those of somebody else are none of its business.
    std::fs::remove_file(&memory).unwrap();
    let pc = starts().await;
    sleep(2 * displays::LOOK).await;
    assert_eq!(*lock(&pc.fake.extras), windows);
}

/// Seven bars, with noise in the lower right corner.
#[cfg(target_os = "linux")]
fn capture_bars(settings: Settings, ready: Ready, sink: Sink) -> Result<Capturing> {
    let source = "videotestsrc is-live=true ! video/x-raw,width=1280,height=720,framerate=30/1";
    let capture = core_media::linux::Capture::of_source(source, settings, ready, sink)?;
    Ok(Box::new(move |control| capture.control(control)))
}

/// The same from a clip, for a Mac around an iPhone simulator.
#[cfg(not(target_os = "linux"))]
fn capture_bars(_: Settings, ready: Ready, mut sink: Sink) -> Result<Capturing> {
    let clip = include_bytes!("../../../../../crates/core-media/src/ios/bars.h264");
    // Every frame is a keyframe, and starts with its parameters.
    let starts = |i: &usize| clip[*i..].starts_with(&[0, 0, 0, 1, 0x67]);
    let mut starts: Vec<_> = (0..clip.len()).filter(starts).collect();
    starts.push(clip.len());
    let (capture, stopped) = std::sync::mpsc::channel::<Control>();
    std::thread::spawn(move || {
        let begun = Instant::now();
        for frame in starts.windows(2).cycle() {
            let second = Duration::from_secs(1);
            while stopped.recv_timeout(second / 30).is_ok() {}
            if stopped.try_recv() == Err(std::sync::mpsc::TryRecvError::Disconnected) {
                return;
            }
            if ready() {
                sink(Ok(Output::Frame(Frame {
                    keyframe: true,
                    hevc: false,
                    time: begun.elapsed().as_micros() as u64,
                    width: 640,
                    height: 360,
                    data: clip[frame[0]..frame[1]].into(),
                })));
            }
        }
    });
    Ok(Box::new(move |control| {
        let _ = capture.send(control);
    }))
}

/// What `tools/android-link-test.sh` and `tools/ios-link-test.sh` run around the phone. The other
/// half is `integration_test/link_test.dart`.
#[tokio::test(flavor = "multi_thread")]
#[ignore]
async fn the_pc_of_the_phone_test() {
    let fake = Arc::new(Fake::default());
    let machine = Machine {
        capture: Box::new(|_, settings, ready, sink| capture_bars(settings, ready, sink)),
        ..fake.machine()
    };
    let dir = TempDir::new().unwrap();
    let node = Node::open(dir.path(), "test-pc", DeviceKind::Computer).unwrap();
    node.start_host().await.unwrap();
    let _screen = Screen::new(node.clone(), Some(machine), None);
    println!("\n{}", node.new_pairing_code(true).unwrap().uri);
    let visit = async {
        let phone = loop {
            if let Some(peer) = node.peers().pop() {
                break peer.fingerprint;
            }
            sleep(Duration::from_millis(50)).await;
        };
        let grants = Grants {
            view: true,
            control: true,
            ..Grants::default()
        };
        node.set_grants(&phone, grants).unwrap();
        println!("paired");
        let click = Input::Button {
            button: Button::Left,
            down: true,
        };
        while !fake.applied().contains(&click) {
            sleep(Duration::from_millis(50)).await;
        }
        node.set_grants(&phone, Grants::default()).unwrap();
        println!("clicked");
        eventually(|| fake.injectors.load(Relaxed) == 0).await;
        // The phone still has to hear it.
        sleep(Duration::from_secs(5)).await;
    };
    let visited = timeout(Duration::from_secs(900), visit).await;
    visited.expect("the phone did not click");
}

/// What `tools/android-link-test.sh` runs around the emulator to view and control it. The other half
/// is in `integration_test/link_test.dart`, which answers every step with the next colour.
#[cfg(target_os = "linux")]
#[tokio::test(flavor = "multi_thread")]
#[ignore]
async fn the_viewer_of_the_phone_test() {
    use crate::share::Share;
    use core_input::clipboard::Copied;
    let dir = TempDir::new().unwrap();
    let node = Node::open(dir.path(), "test-viewer", DeviceKind::Computer).unwrap();
    node.start_host().await.unwrap();
    let (screen, _) = Screen::new(node.clone(), None, None);
    let copies = Arc::new(Mutex::new(Vec::new()));
    let written = copies.clone();
    let write = move |copy: &Copied| {
        println!("{copy:?}");
        lock(&written).push(copy.clone());
        Ok(())
    };
    let _share = Share::new(node.clone(), Box::new(write), |_, _, _, _| {});
    println!("\n{}", node.new_pairing_code(true).unwrap().uri);
    let visit = async {
        let phone = loop {
            let peers = node.peers();
            if let Some(peer) = peers.iter().find(|p| p.allowed.view && p.allowed.control) {
                break peer.fingerprint.clone();
            }
            sleep(Duration::from_millis(50)).await;
        };
        let grants = Grants {
            clipboard: true,
            ..Grants::default()
        };
        node.set_grants(&phone, grants).unwrap();
        extern "C" fn redraw(_: *mut std::ffi::c_void) {}
        unsafe { zl_video_add(1, 0, redraw, std::ptr::null_mut()) };
        let decoder = |events| {
            let mut decoder = core_media::Decoder::new(1, events)?;
            Ok(move |frame| decoder.push(frame))
        };
        let (sender, events) = mpsc::unbounded_channel();
        let on_event = move |event| sender.send(event).is_ok();
        let speaker = |_| anyhow::bail!("no sound here") as Result<()>;
        tokio::spawn(screen.view(1, phone.clone(), decoder, speaker, on_event));
        let mut view = Watching {
            events,
            frames: Arc::default(),
        };
        let Event::Displays(displays) = view.next().await else {
            panic!("no display");
        };
        let small = Settings {
            max_size: 960,
            bits_per_second: 4_000_000,
            ..SETTINGS
        };
        let display = displays[0].id.clone();
        screen.show(1, display.clone(), small);
        let point = |x: f32, y: f32| {
            let part = |at: f32| (at * 65535.0) as u16;
            let (display, x, y) = (display.clone(), part(x), part(y));
            screen.input(1, Input::MoveTo { display, x, y });
        };
        let key = |usage| {
            for down in [true, false] {
                screen.input(1, Input::Key { usage, down });
            }
        };
        let press = |down| {
            screen.input(
                1,
                Input::Button {
                    button: Button::Left,
                    down,
                },
            )
        };

        picture_shows([255, 0, 0], async || ()).await;
        point(0.5, 0.42);
        let tap = async || {
            press(true);
            press(false);
        };
        picture_shows([0, 255, 0], tap).await;
        let hold = async || {
            press(true);
            sleep(Duration::from_millis(900)).await;
            press(false);
        };
        picture_shows([0, 0, 255], hold).await;
        point(0.5, 0.55);
        let scroll = async || {
            for _ in 0..12 {
                screen.input(1, Input::Scroll { dx: 0.0, dy: 0.25 });
                sleep(Duration::from_millis(16)).await;
            }
        };
        picture_shows([255, 255, 0], scroll).await;
        point(0.5, 0.27);
        picture_shows([255, 0, 255], tap).await;
        let write = async || {
            screen.input(1, Input::Text("สวัสดี 👋x".into()));
            key(0x2a);
        };
        picture_shows([0, 255, 255], write).await;
        // The first Back may only close the keyboard. After it the phone turns to landscape, where
        // Flutter paints nothing on some emulators, so only the shape counts.
        while with_picture(|_, width, height| width > height) != Some(true) {
            assert!(!view.events.is_closed(), "{:?}", view.end().await);
            key(0x29);
            sleep(Duration::from_secs(3)).await;
        }
        println!("turned");
        point(0.5, 0.42);
        while !view.events.is_closed() {
            tap().await;
            sleep(Duration::from_secs(1)).await;
        }
        assert_eq!(view.end().await, End::NotAllowed);
        // Without what was typed through the clipboard of the phone.
        let copied = |text: &str| lock(&copies).contains(&Copied::Text(text.into()));
        eventually(|| !lock(&copies).is_empty()).await;
        let first = lock(&copies)[0].clone();
        let behind = first == Copied::Text("in front, then behind".into());
        assert!(
            behind || first == Copied::Text("in front".into()),
            "{first:?}"
        );

        // The script leaves the app and turns the screen off when it reads this.
        println!("LEAVE");
        let (sender, mut events) = mpsc::unbounded_channel();
        node.listen(move |event| drop(sender.send(event)));
        let left = Instant::now();
        while left.elapsed() < Duration::from_secs(45) {
            let event = timeout(Duration::from_secs(10), events.recv()).await;
            let event = event.expect("the phone went silent");
            assert!(!matches!(event, Some(core_net::Event::Disconnected { .. })));
        }
        assert_eq!(copied("behind"), behind, "{:?}", lock(&copies));
        node.disconnect(&phone);
    };
    let visited = timeout(Duration::from_secs(900), visit).await;
    visited.expect("the phone took too long");
}

#[cfg(target_os = "linux")]
#[repr(C)]
struct Picture {
    data: *const u8,
    width: u32,
    height: u32,
}

#[cfg(target_os = "linux")]
extern "C" {
    fn zl_video_add(
        texture: i64,
        adapter: i64,
        redraw: extern "C" fn(*mut std::ffi::c_void),
        user: *mut std::ffi::c_void,
    );
    fn zl_video_picture(texture: i64, picture: *mut Picture) -> bool;
}

#[cfg(target_os = "linux")]
fn with_picture<T>(look: impl FnOnce(&[u8], usize, usize) -> T) -> Option<T> {
    let mut picture = std::mem::MaybeUninit::uninit();
    // SAFETY: it stays as it is until the next call, and only this test calls.
    unsafe { zl_video_picture(1, picture.as_mut_ptr()) }.then(|| {
        let Picture {
            data,
            width,
            height,
        } = unsafe { picture.assume_init() };
        let (width, height) = (width as usize, height as usize);
        let data = unsafe { std::slice::from_raw_parts(data, width * height * 4) };
        look(data, width, height)
    })
}

/// Repeats `act` until the bar at the top has this colour, as Android drops a gesture that comes in
/// the wrong moment, and connects a field to the keyboard a little after it was tapped. Older encoders
/// ignore the wish for BT.709, which shifts colours a bit.
#[cfg(target_os = "linux")]
async fn picture_shows(wanted: [u8; 3], act: impl AsyncFn()) {
    let mut seen = None;
    for i in 0..1200 {
        if i % 50 == 0 {
            act().await;
        }
        seen = with_picture(|data, width, height| {
            let at = (height * 13 / 100 * width + width / 2) * 4;
            [data[at], data[at + 1], data[at + 2]]
        });
        if seen.is_some_and(|seen| seen.iter().zip(wanted).all(|(a, b)| a.abs_diff(b) < 60)) {
            println!("{wanted:?}");
            return;
        }
        sleep(Duration::from_millis(100)).await;
    }
    panic!("waited for {wanted:?}, but saw {seen:?}");
}

#[tokio::test(flavor = "multi_thread")]
async fn displays_change_for_a_view_with_control_and_come_back() {
    let (pc, phone) = pc_and_phone().await;
    let ask = |mode: Option<(u32, u32)>| {
        let ask = DisplayAsk {
            display: "one".into(),
            mode: mode.map(|(width, height)| core_net::DisplayMode {
                width,
                height,
                hz: 60,
            }),
        };
        phone.screen.ask(1, ask)
    };
    let tablet = Some((1400, 1050));
    let fake = pc.fake.clone();

    pc.allow(&phone, true, false).await;
    assert!(ask(None).await.is_err(), "without a view");
    let _view = phone.watch(1, &pc).await;
    assert!(ask(tablet).await.is_err(), "without control");
    assert_eq!(*lock(&fake.mode), None);

    pc.allow(&phone, true, true).await;
    let answer = ask(None).await.unwrap();
    assert_eq!((answer.display.as_str(), answer.modes.len()), ("one", 2));
    assert_eq!(answer.current.unwrap().width, 1920);
    let answer = ask(tablet).await.unwrap();
    assert_eq!(answer.current.unwrap().width, 1600);
    assert_eq!(answer.error, "");
    phone.screen.close(1);
    eventually(|| lock(&fake.mode).is_none()).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn several_devices_are_extra_displays_at_once() {
    let dir = TempDir::new().unwrap();
    let memory = dir.path().join("extras");
    let pc = Device::with("PC", |fake| Some(fake.remembering(&memory))).await;
    let phone = Device::new("Phone", false).await;
    phone.pair_with(&pc).await;
    let tablet = Device::new("Tablet", false).await;
    tablet.pair_with(&pc).await;
    for _ in 0..2 {
        pc.screen.own_extras(true, None).unwrap();
    }
    assert!(pc.screen.own_extras(true, None).is_err(), "there are two");
    let mut views = Vec::new();
    for (viewer, id) in [(&phone, "extra1"), (&tablet, "extra2")] {
        pc.allow(viewer, true, true).await;
        let view = viewer.watch(1, &pc).await;
        viewer.screen.show(1, id.into(), SETTINGS);
        view.more_frames().await;
        views.push(view);
    }
    for (view, (viewer, id)) in views
        .iter_mut()
        .zip([(&phone, "extra1"), (&tablet, "extra2")])
    {
        viewer.screen.list_displays(1);
        let displays = loop {
            if let Event::Displays(displays) = view.next().await {
                break displays;
            }
        };
        // Not the one that the other device is.
        let displays: Vec<_> = displays.iter().map(|d| d.id.as_str()).collect();
        assert_eq!(displays, ["one", id]);
    }
    assert_eq!(pc.fake.captures.load(Relaxed), 2);
    for view in &views {
        view.more_frames().await;
    }
    let both = [phone.fingerprint.clone(), tablet.fingerprint.clone()];
    assert_eq!(*pc.screen.viewers.borrow(), both);
    phone.screen.input(1, A);
    tablet.screen.input(1, A);
    eventually(|| pc.fake.applied() == [A, A]).await;

    phone.screen.close(1);
    views[1].more_frames().await;
    assert_eq!(*pc.screen.viewers.borrow(), both[1..]);
    // Nobody takes it from the tablet.
    let mut view = phone.watch(1, &pc).await;
    phone.screen.show(1, "extra2".into(), SETTINGS);
    assert_eq!(view.end().await, End::Busy);
    views[1].more_frames().await;

    // Their owner ends one of them. It may come back, as it still has the permission.
    let mut view = phone.watch(1, &pc).await;
    pc.screen.stop_viewer(&tablet.fingerprint);
    assert_eq!(views[1].end().await, End::Stopped);
    eventually(|| *pc.screen.viewers.borrow() == both[..1]).await;
    view.more_frames().await;
    let mut again = tablet.watch(2, &pc).await;
    assert_eq!(*pc.screen.viewers.borrow(), both);
    // One that is not viewing cannot be stopped.
    pc.screen.stop_viewer("nobody");
    pc.screen.stop_viewer(&phone.fingerprint);
    assert_eq!(view.end().await, End::Stopped);
    // A display that its owner takes away ends the view of it.
    tablet.screen.show(2, "extra2".into(), SETTINGS);
    again.more_frames().await;
    pc.screen.own_extras(false, Some("extra2")).unwrap();
    assert_eq!(again.end().await, End::Stopped);
    assert_eq!(pc.fake.extra_names(), ["extra1"]);
}

#[tokio::test(flavor = "multi_thread")]
async fn a_camera_goes_beside_the_screen_and_has_its_own_permission() {
    let (pc, phone) = pc_and_phone().await;
    // Here the device that shares is the phone of the two.
    let (computer, camera) = (&phone, &pc);
    camera.allow(computer, true, false).await;
    let mut refused = computer.view_of(&computer.camera, 1, camera);
    assert_eq!(refused.end().await, End::NotAllowed);
    let screen = computer.watch(1, camera).await;

    let grants = Grants {
        view: true,
        camera: true,
        ..Grants::default()
    };
    let node = &camera.screen.node;
    node.set_grants(&computer.fingerprint, grants).unwrap();
    let mut view = computer.view_of(&computer.camera, 2, camera);
    assert!(matches!(view.next().await, Event::Displays(_)));
    // Its owner sees that it runs before there is a picture, and hears nothing of it without one.
    camera.fake.asking.store(true, Relaxed);
    computer.camera.show(2, "microphone".into(), SETTINGS);
    let users = || camera.camera.viewers.borrow().clone();
    eventually(|| users() == [computer.fingerprint.as_str()]).await;
    computer.camera.set_sound(2, Some(64_000));
    eventually(|| computer.fake.is_loud()).await;
    camera.fake.asking.store(false, Relaxed);
    view.more_frames().await;
    screen.more_frames().await;
    // All of it belongs to one computer, whatever that uses.
    let other = Device::new("Other", true).await;
    other.pair_with(camera).await;
    node.set_grants(&other.fingerprint, grants).unwrap();
    let mut late = other.view_of(&other.camera, 1, camera);
    assert_eq!(late.end().await, End::Busy);

    camera.camera.stop_viewer(&computer.fingerprint);
    assert_eq!(view.end().await, End::Stopped);
    eventually(|| users().is_empty() && !computer.fake.is_loud()).await;
    screen.more_frames().await;

    let mut view = computer.view_of(&computer.camera, 2, camera);
    assert!(matches!(view.next().await, Event::Displays(_)));
    computer.camera.show(2, "one".into(), SETTINGS);
    view.more_frames().await;
    camera.allow(computer, true, false).await;
    assert_eq!(view.end().await, End::NotAllowed);
    screen.more_frames().await;
}

#[tokio::test(flavor = "multi_thread")]
async fn a_camera_without_a_picture_ends_with_a_reason() {
    let (camera, computer) = pc_and_phone().await;
    let grants = Grants {
        camera: true,
        ..Grants::default()
    };
    let node = &camera.screen.node;
    node.set_grants(&computer.fingerprint, grants).unwrap();
    let mut view = computer.view_of(&computer.camera, 1, &camera);
    assert!(matches!(view.next().await, Event::Displays(_)));
    let silent = End::Failed(crate::camera::NO_PICTURES.into());
    // A microphone alone has none to wait for.
    camera.fake.asking.store(true, Relaxed);
    computer.camera.show(1, "microphone".into(), SETTINGS);
    sleep(FIRST_PICTURE + NEXT_PICTURE).await;
    camera.fake.asking.store(false, Relaxed);
    computer.camera.show(1, "one".into(), SETTINGS);
    view.more_frames().await;
    sleep(2 * NEXT_PICTURE).await;
    view.more_frames().await;
    camera.fake.asking.store(true, Relaxed);
    assert_eq!(view.end().await, silent);

    let mut view = computer.view_of(&computer.camera, 1, &camera);
    assert!(matches!(view.next().await, Event::Displays(_)));
    computer.camera.show(1, "one".into(), SETTINGS);
    assert_eq!(view.end().await, silent);
}

/// Starts the helper of the PC with this fingerprint.
struct FakeDoor(Arc<Fake>, String);

impl crate::guard::Guard for Arc<Fake> {
    fn door(&self, _: &str, _: &Shown) -> Option<Arc<dyn crate::guard::Door>> {
        let host = lock(&self.guard).clone()?;
        Some(Arc::new(FakeDoor(self.clone(), host)))
    }
}

impl crate::guard::Door for FakeDoor {
    fn open(
        &self,
        _: mpsc::WeakSender<core_guard::Ask>,
        mut asked: mpsc::Receiver<core_guard::Ask>,
        told: UnboundedSender<crate::guard::Told>,
    ) -> Result<()> {
        use crate::guard::Told;
        use core_guard::{seal::Offer, Ask};
        let offer = Offer::new()?;
        told.send(Told::Offer(offer.bytes()))?;
        *lock(&self.0.told) = Some(told);
        let running = Counted::new(&self.0, |f| &f.helpers);
        let host = self.1.clone();
        std::thread::spawn(move || {
            let Some(Ask::Hello(hello)) = asked.blocking_recv() else {
                return;
            };
            let mut opener = offer.accept(&hello, &host, |_| true).unwrap();
            while let Some(Ask::Order(sealed)) = asked.blocking_recv() {
                lock(&running.0.orders).push(opener.open(&sealed).unwrap());
            }
            *lock(&running.0.told) = None;
        });
        Ok(())
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn sealed_input_reaches_the_helper_while_control_is_allowed() {
    let (pc, phone) = pc_and_phone().await;
    *lock(&pc.fake.guard) = Some(pc.fingerprint.clone());
    pc.allow(&phone, true, false).await;
    let mut view = phone.watch(1, &pc).await;
    assert_eq!(pc.fake.helpers.load(Relaxed), 0);

    pc.allow(&phone, true, true).await;
    eventually(|| pc.fake.helpers.load(Relaxed) == 1).await;
    let tell = |number| {
        let told = lock(&pc.fake.told).clone().unwrap();
        told.send(crate::guard::Told::Protected(number)).unwrap();
    };
    let mut protected = async || loop {
        let event = timeout(Duration::from_secs(5), view.events.recv()).await;
        if let Update::Protected(number) = event.unwrap().unwrap() {
            return number;
        }
    };
    tell(1);
    assert_eq!(protected().await, 1);
    phone.screen.input(1, A);
    eventually(|| lock(&pc.fake.orders).len() == 1).await;
    phone.screen.use_protected(1, 1);
    phone.screen.input(1, A);
    eventually(|| lock(&pc.fake.orders).len() == 2).await;
    let orders = lock(&pc.fake.orders).clone();
    let agreed: Vec<_> = orders.iter().map(|order| order.agreed).collect();
    assert_eq!(agreed, [0, 1]);
    assert!(orders.iter().all(|o| o.input == A && o.display == "one"));
    assert_eq!(pc.fake.applied(), [], "it went both ways");

    // Without the helper it goes the way of old.
    *lock(&pc.fake.guard) = None;
    pc.allow(&phone, true, false).await;
    assert_eq!(protected().await, 0);
    eventually(|| pc.fake.helpers.load(Relaxed) == 0).await;
    pc.allow(&phone, true, true).await;
    eventually(|| {
        phone.screen.input(1, A);
        pc.fake.applied().contains(&A)
    })
    .await;
    assert_eq!(lock(&pc.fake.orders).len(), 2);
}
