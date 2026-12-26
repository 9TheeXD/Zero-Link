use super::encode::Pipeline;
use super::*;
use crate::stream::tests::{link, open, requests, view};
use crate::stream::{End, share};
use futures_util::FutureExt;
use gstreamer_app::AppSrc;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::mpsc::{Receiver, channel};

const SETTINGS: Settings = Settings {
    max_size: 1280,
    fps: 60,
    bits_per_second: 4_000_000,
    hevc: false,
};
/// One picture, then nothing for a long time, like a desktop where nothing moves.
const STILL: &str = "videotestsrc is-live=true ! video/x-raw,width=2560,height=1440,framerate=1/99";

struct Taking {
    capture: Capture,
    outputs: Receiver<Result<Output>>,
    ready: Arc<AtomicBool>,
}

impl Taking {
    fn of(source: &str) -> Self {
        let (sender, outputs) = channel();
        let ready = Arc::new(AtomicBool::new(true));
        let asked = ready.clone();
        let is_ready = Box::new(move || asked.load(Relaxed));
        let sink = Box::new(move |output| drop(sender.send(output)));
        let capture = Capture::of_source(source, SETTINGS, is_ready, sink).unwrap();
        Self {
            capture,
            outputs,
            ready,
        }
    }

    fn frame_within(&self, time: Duration) -> Option<Frame> {
        match self.outputs.recv_timeout(time).ok()?.unwrap() {
            Output::Frame(frame) => Some(frame),
            other => panic!("{other:?}"),
        }
    }

    fn frame(&self) -> Frame {
        self.frame_within(Duration::from_secs(5)).expect("no frame")
    }
}

/// The colour in the middle of each of the seven bars of the last picture.
fn bars(frames: &[Frame]) -> Vec<[u8; 3]> {
    let decoder = Pipeline::new(
        "appsrc name=in format=time caps=video/x-h264,stream-format=byte-stream,alignment=au \
         ! h264parse ! openh264dec ! videoconvertscale ! video/x-raw,format=RGBx ! appsink name=out sync=false",
    )
    .unwrap();
    let source: AppSrc = decoder.element("in").unwrap();
    let sink: AppSink = decoder.element("out").unwrap();
    decoder.play().unwrap();
    for frame in frames {
        let mut buffer = gst::Buffer::from_slice(frame.data.clone());
        let time = gst::ClockTime::from_useconds(frame.time);
        buffer.get_mut().unwrap().set_pts(time);
        source.push_buffer(buffer).unwrap();
    }
    source.end_of_stream().unwrap();
    let mut last = None;
    while let Ok(sample) = sink.pull_sample() {
        last = Some(sample);
    }
    let failure = decoder.failure().now_or_never();
    let last = last.unwrap_or_else(|| panic!("no picture: {failure:?}"));
    let info = VideoInfo::from_caps(last.caps().unwrap()).unwrap();
    let (width, height) = (info.width() as usize, info.height() as usize);
    let frame = frames.last().unwrap();
    assert_eq!((width, height), (frame.width.into(), frame.height.into()));
    let data = last.buffer().unwrap().map_readable().unwrap();
    let at = |x: usize| height / 3 * info.stride()[0] as usize + x * 4;
    (0..7)
        .map(|bar| at(width * (2 * bar + 1) / 14))
        .map(|at| [data[at], data[at + 1], data[at + 2]])
        .collect()
}

fn assert_bars(frames: &[Frame]) {
    let wanted = [
        [255, 255, 255],
        [255, 255, 0],
        [0, 255, 255],
        [0, 255, 0],
        [255, 0, 255],
        [255, 0, 0],
        [0, 0, 255],
    ];
    let seen = bars(frames);
    let near = |a: &[u8; 3], b: &[u8; 3]| a.iter().zip(b).all(|(a, b)| a.abs_diff(*b) < 14);
    let same = seen.iter().zip(&wanted).all(|(a, b)| near(a, b));
    assert!(same, "{seen:?}");
}

#[test]
fn a_still_screen_gives_one_frame_and_keyframes_on_request() {
    let taking = Taking::of(STILL);
    let first = taking.frame();
    assert_eq!((first.width, first.height), (1280, 720));
    assert!(first.keyframe);
    assert!(taking.frame_within(Duration::from_millis(700)).is_none());
    taking.capture.control(Control::Keyframe);
    let second = taking.frame();
    assert!(second.keyframe && second.time > first.time);
    // Each can be decoded alone, and in the right colours.
    assert_bars(&[first]);
    assert_bars(&[second]);
}

#[test]
fn what_was_skipped_is_offered_until_it_is_taken() {
    let taking = Taking::of(STILL);
    taking.ready.store(false, Relaxed);
    let early = taking.frame_within(Duration::from_millis(800));
    taking.capture.control(Control::Keyframe);
    assert!(taking.frame_within(Duration::from_millis(500)).is_none());
    taking.ready.store(true, Relaxed);
    assert!(taking.frame().keyframe, "{:?}", early.is_some());
}

#[test]
fn every_frame_comes_out_and_the_bitrate_can_change() {
    let source = "videotestsrc is-live=true pattern=zone-plate kx2=20 ky2=20 kt=3 ! video/x-raw,width=640,height=360,framerate=30/1";
    let taking = Taking::of(source);
    assert!(taking.frame().keyframe);
    let bits = |seconds: usize| {
        let frames: Vec<_> = (0..30 * seconds).map(|_| taking.frame()).collect();
        // Some encoders begin anew after the first change.
        assert!(frames.iter().filter(|f| f.keyframe).count() <= 1);
        assert!(frames.is_sorted_by(|a, b| a.time < b.time));
        let time = frames.last().unwrap().time - frames[0].time;
        assert!(time < 1_300_000 * seconds as u64, "{time} us");
        frames.iter().map(|f| f.data.len() * 8).sum::<usize>() / seconds
    };
    bits(1);
    let before = bits(2);
    taking.capture.control(Control::Bitrate(1_000_000));
    bits(1);
    let after = bits(2);
    assert!((2_500_000..5_500_000).contains(&before), "{before}");
    assert!((500_000..1_600_000).contains(&after), "{after}");
}

#[test]
fn a_new_size_starts_over() {
    // The picture only gets its size from the desktop, which may change it.
    let taking = Taking::of(
        "concat name=c videotestsrc num-buffers=5 ! video/x-raw,width=640,height=480 ! c. \
         videotestsrc is-live=true ! video/x-raw,width=800,height=600 ! c. c.",
    );
    let sizes = std::iter::repeat_with(|| taking.frame());
    let resized = sizes.take(100).find(|f| f.width == 800).expect("no resize");
    assert!(resized.keyframe);
    assert_bars(&[resized]);
}

#[test]
fn a_source_that_fails_says_why() {
    let error = |source| {
        let taking = Taking::of(source);
        let outputs = taking.outputs.iter();
        let error = outputs.filter_map(Result::err).next().unwrap();
        format!("{error:#}")
    };
    let missing = error("nosuchsource");
    assert!(missing.contains("lacks a plugin") && missing.contains("nosuchsource"));
    let gone = error("videotestsrc num-buffers=3");
    assert_eq!(gone, "GStreamer: no more pictures");
}

#[tokio::test(flavor = "multi_thread")]
async fn a_viewer_gets_the_picture_over_a_link() {
    let link = link().await;
    let sharer = link.sharer.clone();
    let sharing = tokio::spawn(async move {
        let requests = requests(&sharer).await;
        share(
            requests,
            |kind, priority| open(sharer.clone(), kind, priority),
            || Ok(vec![]),
            |_, settings, ready, sink| {
                let source =
                    "videotestsrc is-live=true ! video/x-raw,width=1920,height=1080,framerate=60/1";
                let capture = Capture::of_source(source, settings, ready, sink)?;
                Ok(move |control| capture.control(control))
            },
            std::future::pending(),
        )
        .await
    });
    let (viewer, seen) = view(&link.viewer).await;
    viewer.start("any", SETTINGS);
    let frames: Vec<_> = (0..30).map(|_| seen.frame()).collect();
    assert!(frames[0].keyframe);
    assert_bars(&frames);
    drop(viewer);
    let left = tokio::time::timeout(Duration::from_secs(5), sharing).await;
    left.expect("still sharing").unwrap().unwrap();
}

#[tokio::test(flavor = "multi_thread")]
async fn a_viewer_hears_what_the_owner_did() {
    let link = link().await;
    let sharer = link.sharer.clone();
    tokio::spawn(async move {
        let requests = requests(&sharer).await;
        let start = |display: &str, _, _, mut sink: Sink| {
            match display {
                "refused" => sink(Err(anyhow::Error::msg(End::Stopped))),
                _ => sink(Ok(Output::Displays(vec![display_of("B")]))),
            }
            Ok(|_| {})
        };
        let open = |kind, priority| open(sharer.clone(), kind, priority);
        share(requests, open, || Ok(vec![]), start, std::future::pending()).await
    });
    let (viewer, mut seen) = view(&link.viewer).await;
    viewer.start("A", SETTINGS);
    let others = crate::stream::Event::Displays(vec![display_of("B")]);
    assert_eq!(seen.event().await, others);
    viewer.start("refused", SETTINGS);
    assert_eq!(seen.end().await, End::Stopped);
}

fn display_of(name: &str) -> Display {
    display(&monitor(name, 0, 100), true)
}

fn monitor(name: &str, x: i32, size: i32) -> Monitor {
    let mut monitor = Monitor::default();
    (monitor.name, monitor.x) = (name.into(), x);
    (monitor.width, monitor.height, monitor.pixels) = (size, size, (size, size));
    monitor
}

#[test]
fn consent_is_remembered_per_display() {
    let path = std::env::temp_dir().join(format!("zl-memory-{}", std::process::id()));
    let _ = std::fs::remove_file(&path);
    let token = |display| Memory::read(&path).token(display).map(str::to_owned);
    assert!(Memory::read(&path).newest().is_none() && token("A").is_none());
    Memory::keep(&path, "one", &["A", "B"]);
    Memory::keep(&path, "two", &["C"]);
    assert_eq!(token("B").as_deref(), Some("one"));
    assert_eq!(Memory::read(&path).newest(), Some("C"));
    // Every use gives a new token, and the old one is worth nothing.
    Memory::keep(&path, "three", &["B", "A"]);
    assert_eq!(token("A").as_deref(), Some("three"));
    assert_eq!(token("C").as_deref(), Some("two"));
    std::fs::write(&path, "\n\t\nbroken").unwrap();
    assert!(Memory::read(&path).newest().is_none());
    std::fs::remove_file(&path).unwrap();
}

#[test]
fn displays_are_recognised() {
    let monitors = [
        monitor("A", 0, 100),
        monitor("B", 100, 100),
        monitor("C", 200, 50),
    ];
    let name = |at| portal::name_of(at, &monitors);
    assert_eq!(name(Some((100, 0))).as_deref(), Some("B"));
    assert_eq!((name(None), name(Some((7, 0)))), (None, None));
    assert_eq!(portal::name_of(None, &monitors[..1]).as_deref(), Some("A"));
    let which = |wanted, size| {
        let (memory, token) = (Path::new(""), None);
        let monitors = &monitors;
        Check {
            memory,
            token,
            monitors,
            wanted,
        }
        .which(size, size)
    };
    assert_eq!(
        (which("A", 50), which("B", 100), which("C", 100)),
        ("C", "B", "A")
    );
    assert_eq!(which("B", 7), "B");
}

/// Needs a desktop, and somebody to say yes there: `cargo test -p core-media -- --ignored real`.
#[test]
#[ignore]
fn a_real_screen_can_be_shared_and_asks_once() {
    let memory = std::env::temp_dir().join("zl-real-screen");
    let _ = std::fs::remove_file(&memory);
    let displays = displays(&memory).unwrap();
    println!("{displays:#?}");
    for round in 0..2 {
        let (sender, outputs) = channel();
        let sink = Box::new(move |output| drop(sender.send(output)));
        let ready = Box::new(|| true);
        let id = &displays[0].id;
        let capture = Capture::start(memory.clone(), id, SETTINGS, ready, sink).unwrap();
        match outputs.recv_timeout(Duration::from_secs(60)).unwrap() {
            Ok(Output::Frame(frame)) => {
                assert!(frame.keyframe);
                let size = (frame.width, frame.height);
                println!("{round}: {size:?}, {:?}", bars(&[frame]));
            }
            other => panic!("{other:?}"),
        }
        drop(capture);
        let agreed = Memory::read(&memory).token(id).map(str::to_owned);
        assert!(agreed.is_some(), "it will ask every time");
    }
}

#[test]
#[ignore = "changes the displays of this PC"]
fn extra_displays_come_change_and_go() {
    use crate::mode::{Extra, Mode, Placed};
    let names = || -> Vec<String> {
        let outputs = core_input::outputs().unwrap();
        outputs.into_iter().map(|output| output.name).collect()
    };
    let before = names();
    let on = || extra::extra().on().to_vec();
    assert!(matches!(extra::extra(), Extra::Installed { .. }));
    let mode = |width, height| Mode {
        width,
        height,
        hz: 60,
    };
    let pixels = |display: &str| {
        let outputs = core_input::outputs().unwrap();
        outputs.iter().find(|o| o.name == display).unwrap().pixels
    };
    let new = |mode| Placed {
        name: String::new(),
        mode,
        at: None,
    };
    let first = extra::add(&new(mode(1561, 720))).unwrap();
    let second = extra::add(&new(mode(1280, 800))).unwrap();
    println!("{first} and {second}, {:?}", core_input::outputs());
    assert_eq!(on(), [&first[..], &second]);
    assert_eq!(pixels(&first), (1560, 720));
    assert_eq!(pixels(&second), (1280, 800));

    let ours = extra::pictures(&first).is_some();
    println!("without asking the owner: {ours}");
    let capture = ours.then(|| {
        let (sender, outputs) = channel();
        let sink = Box::new(move |output| drop(sender.send(output)));
        let memory = PathBuf::from("/nonexistent");
        let capture = Capture::start(memory, &first, SETTINGS, Box::new(|| true), sink);
        (capture.unwrap(), outputs)
    });
    let size = || {
        let (capture, outputs) = capture.as_ref()?;
        capture.control(Control::Keyframe);
        // What still comes in the size before does not count.
        std::thread::sleep(Duration::from_secs(1));
        let last = outputs.try_iter().last().expect("no picture").unwrap();
        capture.control(Control::Keyframe);
        match last {
            Output::Frame(frame) => Some((frame.width, frame.height)),
            other => panic!("{other:?}"),
        }
    };
    std::thread::sleep(Duration::from_secs(1));
    assert!(
        size().is_none_or(|size| size == (1280, 590)),
        "{:?}",
        size()
    );
    assert!(extra::change(&first, mode(1200, 900)).unwrap());
    assert!(!extra::change(&first, mode(1200, 900)).unwrap());
    std::thread::sleep(Duration::from_secs(2));
    assert_eq!(pixels(&first), (1200, 900));
    assert_eq!(extra::current(&first), Some(mode(1200, 900)));
    assert!(
        size().is_none_or(|size| size == (1200, 900)),
        "{:?}",
        size()
    );
    assert!(extra::change(&before[0], mode(1200, 900)).is_err());

    drop(capture);
    extra::remove(&second);
    std::thread::sleep(Duration::from_secs(1));
    assert_eq!(on(), [&first[..]]);
    // The rest goes when this process ends, which who runs this test has to look at.
}

#[test]
#[ignore = "changes the displays of this PC"]
fn extra_displays_come_back_to_their_place() {
    use crate::mode::{Mode, Placed};
    let mode = |width, height| Mode {
        width,
        height,
        hz: 60,
    };
    // Above and to the left of the first display, which some desktops let begin at 0.
    let wanted = [
        ("zero-link-1", mode(1280, 800), (-1280, 0)),
        ("zero-link-2", mode(1024, 768), (0, -768)),
    ];
    let places = || -> Vec<_> {
        std::thread::sleep(Duration::from_secs(1));
        let mut placed: Vec<_> = extra::placed().iter().map(|p| (p.mode, p.at)).collect();
        placed.sort_by_key(|(_, at)| *at);
        placed
    };
    let both = wanted.map(|(_, mode, at)| (mode, Some(at)));
    let mut names = Vec::new();
    for (name, mode, at) in wanted {
        let placed = Placed {
            name: name.into(),
            mode,
            at: Some(at),
        };
        names.push(extra::add(&placed).unwrap());
    }
    assert_eq!(places(), both);
    extra::change(&names[0], mode(1280, 1024)).unwrap();
    assert_eq!(places(), [(mode(1280, 1024), Some((-1280, 0))), both[1]]);
    let before = extra::placed();
    for name in &names {
        extra::remove(name);
    }
    assert_eq!(places(), []);
    for placed in &before {
        extra::add(placed).unwrap();
    }
    assert_eq!(places(), [(mode(1280, 1024), Some((-1280, 0))), both[1]]);
}

/// The machine that runs the tests has them all, as they use them.
#[test]
fn installed_codecs_are_found() {
    assert!(super::has_codecs());
    assert!(!super::has("no-such-element"));
}
