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

/// The machine that runs the tests has them all, as they use them.
#[test]
fn installed_codecs_are_found() {
    assert!(super::has_codecs());
    assert!(!super::has("no-such-element"));
}
