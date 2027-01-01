use super::*;
use crate::CursorShape;
use quinn::crypto::rustls::QuicClientConfig;
use quinn::{ClientConfig, Connection, Endpoint, ServerConfig};
use rcgen::CertifiedKey;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::mpsc::RecvTimeoutError;
use tokio::net::UdpSocket;

const SETTINGS: Settings = Settings {
    max_size: 1920,
    fps: 60,
    bits_per_second: 8_000_000,
    hevc: false,
};

/// A link whose speed and length the test sets. Holds 50 ms of data like a router would, then loses
/// it.
struct Relay {
    bits_per_second: AtomicU32,
    round_trip_ms: AtomicU32,
}

impl Relay {
    async fn start(server: SocketAddr) -> (SocketAddr, Arc<Self>) {
        let relay = Arc::new(Self {
            bits_per_second: u32::MAX.into(),
            round_trip_ms: 0.into(),
        });
        let front = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let back = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        back.connect(server).await.unwrap();
        let address = front.local_addr().unwrap();
        let settings = relay.clone();
        tokio::spawn(async move {
            let mut client = None;
            let (mut up, mut down) = ([0; 2048], [0; 2048]);
            let (queue, mut queued) = mpsc::unbounded_channel::<(tokio::time::Instant, _)>();
            let mut free = tokio::time::Instant::now();
            let front = Arc::new(front);
            let out = front.clone();
            tokio::spawn(async move {
                while let Some((at, (packet, to))) = queued.recv().await {
                    let packet: Vec<u8> = packet;
                    sleep_until(at).await;
                    let _ = out.send_to(&packet, to).await;
                }
            });
            loop {
                tokio::select! {
                    // The viewer dials in these tests, so the video comes down.
                    Ok((size, from)) = front.recv_from(&mut up) => {
                        client = Some(from);
                        let _ = back.send(&up[..size]).await;
                    }
                    Ok(size) = back.recv(&mut down) => {
                        let now = tokio::time::Instant::now();
                        let speed = settings.bits_per_second.load(Ordering::Relaxed);
                        if speed == 0 || free > now + Duration::from_millis(50) {
                            continue;
                        }
                        free = free.max(now)
                            + Duration::from_secs_f64(size as f64 * 8.0 / f64::from(speed));
                        let way = settings.round_trip_ms.load(Ordering::Relaxed);
                        let there = free + Duration::from_millis(way.into());
                        let _ = queue.send((there, (down[..size].to_vec(), client.unwrap())));
                    }
                }
            }
        });
        (address, relay)
    }
}

/// Both ends of one connection: the viewer's, then the sharer's.
pub(crate) struct Link {
    pub viewer: Connection,
    pub sharer: Connection,
    relay: Arc<Relay>,
    _endpoints: [Endpoint; 2],
}

pub(crate) async fn link() -> Link {
    let CertifiedKey { cert, signing_key } =
        rcgen::generate_simple_self_signed(["test".to_owned()]).unwrap();
    let key = signing_key.serialize_der().try_into().unwrap();
    let server = ServerConfig::with_single_cert(vec![cert.der().clone()], key).unwrap();
    let server = Endpoint::server(server, "127.0.0.1:0".parse().unwrap()).unwrap();
    let (address, relay) = Relay::start(server.local_addr().unwrap()).await;
    let mut roots = rustls::RootCertStore::empty();
    roots.add(cert.der().clone()).unwrap();
    #[allow(deprecated)] // As in core-net.
    let provider = rustls::crypto::ring::default_provider();
    let client = rustls::ClientConfig::builder_with_provider(Arc::new(provider))
        .with_protocol_versions(&[&rustls::version::TLS13])
        .unwrap()
        .with_root_certificates(roots)
        .with_no_client_auth();
    let client = ClientConfig::new(Arc::new(QuicClientConfig::try_from(client).unwrap()));
    let dialer = Endpoint::client("127.0.0.1:0".parse().unwrap()).unwrap();
    let dialing = dialer.connect_with(client, address, "test").unwrap();
    let accepting = async { server.accept().await.unwrap().await };
    let (viewer, sharer) = tokio::join!(dialing, accepting);
    Link {
        viewer: viewer.unwrap(),
        sharer: sharer.unwrap(),
        relay,
        _endpoints: [dialer, server],
    }
}

pub(crate) async fn open(
    connection: Connection,
    kind: u8,
    priority: i32,
) -> Result<SendStream, quinn::WriteError> {
    let mut stream = connection.open_uni().await?;
    let _ = stream.set_priority(priority);
    stream.write_all(&[kind]).await?;
    Ok(stream)
}

/// Accepts the viewer's stream of requests.
pub(crate) async fn requests(connection: &Connection) -> RecvStream {
    let mut stream = connection.accept_uni().await.unwrap();
    assert_eq!(stream.read_u8().await.unwrap(), REQUESTS);
    stream
}

pub(crate) struct Seen {
    /// Times of the frames the decoder got, the only thing the fake ones differ by.
    frames: std::sync::mpsc::Receiver<Frame>,
    events: mpsc::UnboundedReceiver<Event>,
    /// Locked while the decoder is stuck.
    gate: Arc<Mutex<()>>,
    decoder: DecoderEvents,
}

impl Seen {
    pub async fn event(&mut self) -> Event {
        let event = timeout(Duration::from_secs(5), self.events.recv()).await;
        event.expect("no event").expect("viewer gone")
    }

    pub async fn end(&mut self) -> End {
        loop {
            if let Event::Ended(end) = self.event().await {
                return end;
            }
        }
    }

    pub fn frame(&self) -> Frame {
        tokio::task::block_in_place(|| self.frames.recv_timeout(Duration::from_secs(5))).unwrap()
    }
}

pub(crate) async fn view(connection: &Connection) -> (Arc<Viewer>, Seen) {
    let requests = open(connection.clone(), REQUESTS, CONTROL_PRIORITY)
        .await
        .unwrap();
    let (frame, frames) = std::sync::mpsc::channel();
    let (event, events) = mpsc::unbounded_channel();
    let gate = Arc::new(Mutex::new(()));
    let mut decoder = None;
    let viewer = Viewer::new(
        requests,
        |events| {
            decoder = Some(events.clone());
            let gate = gate.clone();
            Ok(move |f: Frame| {
                drop(lock(&gate));
                let _ = frame.send(f);
                events(Decoded::Shown(Duration::from_millis(3)));
                Ok(())
            })
        },
        move |e| drop(event.send(e)),
    );
    let viewer = Arc::new(viewer.unwrap());
    let (weak, connection) = (Arc::downgrade(&viewer), connection.clone());
    tokio::spawn(async move {
        while let Ok(mut stream) = connection.accept_uni().await {
            let kind = stream.read_u8().await;
            if let (Ok(kind), Some(viewer)) = (kind, weak.upgrade()) {
                viewer.stream(kind, stream);
            }
        }
    });
    let seen = Seen {
        frames,
        events,
        gate,
        decoder: decoder.unwrap(),
    };
    (viewer, seen)
}

/// What a `Capture` does, without a screen: frames as large as the bitrate asks for, which hold
/// their own number and the number of the frame they reference.
struct FakeCapture {
    bitrate: AtomicU32,
    keyframe: AtomicBool,
    encoded: AtomicU32,
    running: AtomicBool,
}

impl FakeCapture {
    fn new() -> Arc<Self> {
        Arc::new(Self {
            bitrate: 0.into(),
            keyframe: true.into(),
            encoded: 0.into(),
            running: false.into(),
        })
    }

    fn start(self: &Arc<Self>, settings: Settings, ready: Ready, mut sink: Sink) -> Running {
        self.bitrate
            .store(settings.bits_per_second, Ordering::Relaxed);
        self.keyframe.store(true, Ordering::Relaxed);
        self.running.store(true, Ordering::Relaxed);
        let capture = self.clone();
        let thread = std::thread::spawn(move || {
            let begun = Instant::now();
            while capture.running.load(Ordering::Relaxed) {
                std::thread::sleep(Duration::from_secs(1) / settings.fps);
                if !ready() {
                    continue;
                }
                let number = capture.encoded.fetch_add(1, Ordering::Relaxed);
                let keyframe = capture.keyframe.swap(false, Ordering::Relaxed);
                let bitrate = capture.bitrate.load(Ordering::Relaxed);
                let size = bitrate / 8 / settings.fps * if keyframe { 4 } else { 1 };
                let mut data = vec![7; size.max(8) as usize];
                data[..4].copy_from_slice(&number.to_be_bytes());
                let reference = if keyframe { number } else { number - 1 };
                data[4..8].copy_from_slice(&reference.to_be_bytes());
                sink(Ok(Output::Frame(Frame {
                    keyframe,
                    hevc: settings.hevc,
                    time: begun.elapsed().as_micros() as u64,
                    width: 1920,
                    height: 1080,
                    data: data.into(),
                })));
            }
        });
        Running(self.clone(), Some(thread))
    }
}

struct Running(Arc<FakeCapture>, Option<std::thread::JoinHandle<()>>);

impl Running {
    fn steer(&mut self, control: Control) {
        match control {
            Control::Keyframe => self.0.keyframe.store(true, Ordering::Relaxed),
            Control::Bitrate(bits) => self.0.bitrate.store(bits, Ordering::Relaxed),
        }
    }
}

impl Drop for Running {
    fn drop(&mut self) {
        self.0.running.store(false, Ordering::Relaxed);
        self.1.take().unwrap().join().unwrap();
    }
}

fn a_display() -> Display {
    Display {
        id: "one".into(),
        name: "One".into(),
        width: 1920,
        height: 1080,
        primary: true,
    }
}

fn share_fake(connection: &Connection, capture: &Arc<FakeCapture>) -> JoinHandle<Result<()>> {
    let (connection, capture) = (connection.clone(), capture.clone());
    tokio::spawn(async move {
        let requests = requests(&connection).await;
        share(
            requests,
            |kind, priority| open(connection.clone(), kind, priority),
            || Ok(vec![a_display()]),
            |display, settings, ready, sink| {
                ensure!(display == "one", "no such display");
                let mut running = capture.start(settings, ready, sink);
                Ok(move |control| running.steer(control))
            },
            std::future::pending(),
        )
        .await
    })
}

/// Its own number, after checking that the decoder has what it references.
fn number(frame: &Frame, last: Option<u32>) -> u32 {
    let mut data = &frame.data[..];
    let (number, reference) = (data.get_u32(), data.get_u32());
    let decodable = frame.keyframe || last == Some(reference);
    assert!(
        decodable,
        "{number} needs {reference}, decoder is at {last:?}"
    );
    number
}

#[tokio::test(flavor = "multi_thread")]
async fn frames_arrive_in_order_and_are_measured() {
    let link = link().await;
    let capture = FakeCapture::new();
    let sharing = share_fake(&link.sharer, &capture);
    let (viewer, mut seen) = view(&link.viewer).await;
    viewer.list_displays();
    assert_eq!(seen.event().await, Event::Displays(vec![a_display()]));
    viewer.start("one", SETTINGS);
    let mut last = None;
    for _ in 0..60 {
        last = Some(number(&seen.frame(), last));
    }
    assert_eq!(last, Some(59), "nothing may be skipped on a fast link");
    let resized = Event::Resized {
        width: 1920,
        height: 1080,
    };
    assert_eq!(seen.event().await, resized);
    let stats = viewer.stats();
    assert!((40.0..70.0).contains(&stats.fps), "{stats:?}");
    assert!(
        (5_000_000..12_000_000).contains(&stats.bits_per_second),
        "{stats:?}"
    );
    assert_eq!(stats.decode, Duration::from_millis(3));

    // The surface came back: the picture has to be whole again.
    (seen.decoder)(Decoded::NeedKeyframe);
    let mut wait = 0;
    while !{
        let frame = seen.frame();
        last = Some(number(&frame, last));
        frame.keyframe
    } {
        wait += 1;
        assert!(wait < 30, "no keyframe");
    }

    // Changing the settings starts over without mixing the two.
    viewer.start("one", SETTINGS);
    while !{
        let frame = seen.frame();
        last = Some(number(&frame, last));
        frame.keyframe
    } {}

    drop(viewer);
    timeout(Duration::from_secs(5), sharing)
        .await
        .expect("still sharing")
        .unwrap()
        .unwrap();
    assert!(!capture.running.load(Ordering::Relaxed));
}

async fn send_raw(connection: &Connection, header: Header, size: usize) {
    let mut stream = open(connection.clone(), FRAME, 0).await.unwrap();
    let mut data = header.encode().to_vec();
    data.resize(data.len() + size, 0);
    // The viewer may refuse while we write.
    let _ = stream.write_all(&data).await;
    let _ = stream.finish();
}

fn header(view: u64, sequence: u64, keyframe: bool) -> Header {
    Header {
        view,
        sequence,
        keyframe,
        hevc: false,
        time: sequence,
        width: 64,
        height: 64,
        size: 100,
    }
}

async fn expect_request(requests: &mut Messages) -> Request {
    let request = timeout(Duration::from_secs(5), requests.next()).await;
    request.expect("no request").unwrap().unwrap()
}

#[tokio::test(flavor = "multi_thread")]
async fn a_missing_frame_is_replaced_by_a_keyframe() {
    let link = link().await;
    let (_viewer, seen) = view(&link.viewer).await;
    let stream = requests(&link.sharer).await;
    let view = stream.id().index();
    let mut requests = Messages::new(stream);
    // 4 is lost, 2 and 3 only swapped places, and the view before this one is no part of it.
    for (view, sequence) in [
        (view, 0),
        (view, 1),
        (view + 1, 2),
        (view, 3),
        (view, 2),
        (view, 5),
    ] {
        send_raw(&link.sharer, header(view, sequence, sequence == 0), 100).await;
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    for expected in 0..=3 {
        assert_eq!(seen.frame().time, expected);
    }
    let mut answers = Vec::new();
    loop {
        match expect_request(&mut requests).await {
            Request::Keyframe => break,
            Request::Received(sequence) => answers.push(sequence),
            other => panic!("{other:?}"),
        }
    }
    assert_eq!(answers, [0, 1, 2, 3, 5]);
    for sequence in [6, 8, 7] {
        send_raw(&link.sharer, header(view, sequence, sequence == 7), 100).await;
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert_eq!(seen.frame().time, 7);
    assert_eq!(seen.frame().time, 8);
}

#[tokio::test(flavor = "multi_thread")]
async fn a_link_that_froze_recovers_with_a_keyframe() {
    let link = link().await;
    let capture = FakeCapture::new();
    share_fake(&link.sharer, &capture);
    let (viewer, seen) = view(&link.viewer).await;
    viewer.start("one", SETTINGS);
    let mut last = None;
    for _ in 0..20 {
        last = Some(number(&seen.frame(), last));
    }
    link.relay.bits_per_second.store(0, Ordering::Relaxed);
    tokio::time::sleep(Duration::from_millis(1200)).await;
    link.relay
        .bits_per_second
        .store(u32::MAX, Ordering::Relaxed);
    let mut keyframes = 0;
    for _ in 0..60 {
        let frame = seen.frame();
        keyframes += u32::from(frame.keyframe);
        last = Some(number(&frame, last));
    }
    assert!((1..=3).contains(&keyframes), "{keyframes} keyframes");
}

#[tokio::test(flavor = "multi_thread")]
async fn nothing_queues_behind_a_stalled_decoder() {
    let link = link().await;
    let capture = FakeCapture::new();
    share_fake(&link.sharer, &capture);
    let (viewer, seen) = view(&link.viewer).await;
    viewer.start("one", SETTINGS);
    let mut last = None;
    for _ in 0..20 {
        last = Some(number(&seen.frame(), last));
    }
    let gate = seen.gate.clone();
    let stall = |time| {
        tokio::task::block_in_place(|| {
            let closed = lock(&gate);
            let before = capture.encoded.load(Ordering::Relaxed);
            std::thread::sleep(time);
            let during = capture.encoded.load(Ordering::Relaxed) - before;
            drop(closed);
            during
        })
    };
    // Those on their way when it stalled, and the two that may follow.
    let short = stall(Duration::from_millis(300));
    assert!(short <= 4, "{short} frames");
    let long = stall(Duration::from_millis(3000));
    assert!(long <= 10, "{long} frames");
    let newest = capture.encoded.load(Ordering::Relaxed);
    let mut stale = 0;
    loop {
        let number = number(&seen.frame(), last);
        last = Some(number);
        if number >= newest {
            break;
        }
        stale += 1;
    }
    assert!(stale <= 30, "{stale} old frames were shown");
}

#[tokio::test(flavor = "multi_thread")]
async fn the_bitrate_follows_a_slow_link() {
    let link = link().await;
    link.relay
        .bits_per_second
        .store(8_000_000, Ordering::Relaxed);
    let capture = FakeCapture::new();
    share_fake(&link.sharer, &capture);
    let (viewer, seen) = view(&link.viewer).await;
    let bits_per_second = 40_000_000;
    viewer.start(
        "one",
        Settings {
            bits_per_second,
            ..SETTINGS
        },
    );
    tokio::time::sleep(Duration::from_secs(4)).await;
    let slow = capture.bitrate.load(Ordering::Relaxed);
    assert!((2_000_000..10_000_000).contains(&slow), "{slow}");
    viewer.stats();
    tokio::time::sleep(Duration::from_secs(1)).await;
    let stats = viewer.stats();
    assert!(stats.fps > 40.0, "{stats:?}");
    link.relay
        .bits_per_second
        .store(u32::MAX, Ordering::Relaxed);
    tokio::time::sleep(Duration::from_secs(4)).await;
    let fast = capture.bitrate.load(Ordering::Relaxed);
    assert!(fast > slow + bits_per_second / 10, "{slow} to {fast}");
    let mut last = None;
    while let Ok(frame) = seen.frames.recv_timeout(Duration::ZERO) {
        last = Some(number(&frame, last));
    }
}

/// Over the internet, with room for the picture: all frames come, and in full quality.
#[tokio::test(flavor = "multi_thread")]
async fn a_long_way_costs_neither_frames_nor_quality() {
    let link = link().await;
    link.relay.round_trip_ms.store(80, Ordering::Relaxed);
    link.relay
        .bits_per_second
        .store(16_000_000, Ordering::Relaxed);
    let capture = FakeCapture::new();
    share_fake(&link.sharer, &capture);
    let (viewer, _seen) = view(&link.viewer).await;
    viewer.start("one", SETTINGS);
    tokio::time::sleep(Duration::from_secs(4)).await;
    viewer.stats();
    tokio::time::sleep(Duration::from_secs(1)).await;
    let stats = viewer.stats();
    let bitrate = capture.bitrate.load(Ordering::Relaxed);
    println!("{stats:?} {bitrate}");
    assert!(stats.fps > 45.0, "{stats:?}");
    assert!(bitrate > SETTINGS.bits_per_second / 2, "{bitrate}");
}

#[tokio::test(flavor = "multi_thread")]
async fn hostile_frames_end_the_view() {
    let valid = || header(0, 0, true);
    let bad = [
        (Header { size: 0, ..valid() }, 0),
        (
            Header {
                size: MAX_FRAME as u32 + 1,
                ..valid()
            },
            100,
        ),
        (
            Header {
                size: u32::MAX,
                ..valid()
            },
            100,
        ),
        (
            Header {
                width: 0,
                ..valid()
            },
            100,
        ),
        (
            Header {
                height: 0,
                ..valid()
            },
            100,
        ),
        (valid(), 101),
        (valid(), 1_000_000),
    ];
    for (header, size) in bad {
        let link = link().await;
        let (_viewer, mut seen) = view(&link.viewer).await;
        send_raw(&link.sharer, header, size).await;
        let end = seen.end().await;
        assert!(matches!(end, End::Failed(_)), "{end:?}");
        assert_eq!(
            seen.frames.recv_timeout(Duration::from_secs(5)),
            Err(RecvTimeoutError::Disconnected)
        );
    }
    let mut flag = [0; Header::SIZE];
    flag.copy_from_slice(&valid().encode());
    flag[16] = 3;
    let header = Header::decode(&flag).unwrap();
    assert!(header.keyframe && header.hevc);
    flag[16] = 4;
    assert!(Header::decode(&flag).is_err());
}

#[test]
fn devices_before_hevc_get_h264() {
    #[derive(Serialize, Deserialize)]
    enum Before {
        Displays,
        Start {
            display: String,
            settings: (u32, u32, u32),
        },
    }
    let settings = (1920, 60, 8_000_000);
    let display = "one".to_owned();
    let asked = postcard::to_allocvec(&Before::Start { display, settings }).unwrap();
    let Request::Start { settings, .. } = postcard::from_bytes(&asked).unwrap() else {
        panic!("another request");
    };
    assert_eq!(settings, SETTINGS);

    // They do not mind what they do not know.
    let (display, hevc) = ("one".to_owned(), true);
    let settings = Settings { hevc, ..SETTINGS };
    let asked = postcard::to_allocvec(&Request::Start { display, settings }).unwrap();
    let Before::Start { display, settings } = postcard::from_bytes(&asked).unwrap() else {
        panic!("another request");
    };
    assert_eq!((&display[..], settings), ("one", (1920, 60, 8_000_000)));
    let Request::Start { settings, .. } = postcard::from_bytes(&asked).unwrap() else {
        panic!("another request");
    };
    assert!(settings.hevc);
}

#[tokio::test(flavor = "multi_thread")]
async fn without_a_decoder_for_hevc_the_view_goes_on_in_h264() {
    let link = link().await;
    let capture = FakeCapture::new();
    share_fake(&link.sharer, &capture);
    let requests = open(link.viewer.clone(), REQUESTS, CONTROL_PRIORITY).await;
    let (frame, frames) = std::sync::mpsc::channel();
    let (ended, end) = std::sync::mpsc::channel();
    let decoder = |_| {
        Ok(move |f: Frame| {
            ensure!(!f.hevc, "no decoder");
            Ok(frame.send(f)?)
        })
    };
    let on_event = move |event| {
        if let Event::Ended(end) = event {
            let _ = ended.send(end);
        }
    };
    let viewer = Arc::new(Viewer::new(requests.unwrap(), decoder, on_event).unwrap());
    let (streams, connection) = (viewer.clone(), link.viewer.clone());
    tokio::spawn(async move {
        while let Ok(mut stream) = connection.accept_uni().await {
            let kind = stream.read_u8().await.unwrap();
            streams.stream(kind, stream);
        }
    });
    let hevc = Settings {
        hevc: true,
        ..SETTINGS
    };
    let mut last = None;
    // Also after the settings change.
    for _ in 0..2 {
        viewer.start("one", hevc);
        // Frames from before this start can still come first.
        let mut left = 30;
        while left > 0 {
            let frame = tokio::task::block_in_place(|| frames.recv_timeout(Duration::from_secs(5)));
            let frame = frame.unwrap();
            last = Some(number(&frame, last));
            if frame.keyframe || left < 30 {
                left -= 1;
            }
        }
        assert!(!viewer.stats().hevc);
    }
    assert!(end.try_recv().is_err());
}

#[tokio::test(flavor = "multi_thread")]
async fn cut_off_frames_are_only_lost() {
    let link = link().await;
    let (_viewer, seen) = view(&link.viewer).await;
    send_raw(&link.sharer, header(0, 0, true), 99).await;
    let mut stream = open(link.sharer.clone(), FRAME, 0).await.unwrap();
    stream
        .write_all(&header(0, 1, true).encode())
        .await
        .unwrap();
    stream.reset(0u32.into()).unwrap();
    let mut stream = open(link.sharer.clone(), FRAME, 0).await.unwrap();
    stream.write_all(&[0; 10]).await.unwrap();
    stream.finish().unwrap();
    send_raw(&link.sharer, header(0, 2, true), 100).await;
    assert_eq!(seen.frame().time, 2);
}

#[tokio::test(flavor = "multi_thread")]
async fn hostile_messages_end_the_view() {
    let too_long = (MAX_MESSAGE as u32 + 1).to_be_bytes().to_vec();
    let nonsense = vec![0, 0, 0, 2, 0xff, 0xff];
    let shape = CursorShape {
        width: 100,
        height: 100,
        hotspot_x: 0,
        hotspot_y: 0,
        rgba: Bytes::from_static(&[0; 4]),
    };
    let cursor = Cursor {
        x: 0,
        y: 0,
        visible: true,
        shape: Some(shape),
    };
    let mut lying = postcard::to_allocvec(&cursor).unwrap();
    lying.splice(..0, (lying.len() as u32).to_be_bytes());
    for (kind, data) in [
        (REPLIES, too_long.clone()),
        (REPLIES, nonsense),
        (CURSOR, too_long),
        (CURSOR, lying),
    ] {
        let link = link().await;
        let (_viewer, mut seen) = view(&link.viewer).await;
        let mut stream = open(link.sharer.clone(), kind, 0).await.unwrap();
        stream.write_u64(0).await.unwrap();
        stream.write_all(&data).await.unwrap();
        let end = seen.end().await;
        assert!(matches!(end, End::Failed(_)), "{end:?}");
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn the_viewer_hears_why_it_ended() {
    // Refused before it asked for anything.
    let link = link().await;
    let (_viewer, mut seen) = view(&link.viewer).await;
    let nothing = || Err(anyhow::anyhow!("not even asked"));
    share(
        requests(&link.sharer).await,
        |kind, priority| open(link.sharer.clone(), kind, priority),
        nothing,
        |_, _, _, _| Ok(|_| panic!("must not start")),
        std::future::ready(End::NotAllowed),
    )
    .await
    .unwrap();
    assert_eq!(seen.end().await, End::NotAllowed);

    let link = self::link().await;
    let (viewer, mut seen) = view(&link.viewer).await;
    let sharing = share_fake(&link.sharer, &FakeCapture::new());
    viewer.start("unplugged", SETTINGS);
    assert_eq!(seen.end().await, End::Failed("no such display".into()));
    assert!(sharing.await.unwrap().is_err());

    let link = self::link().await;
    let (viewer, mut seen) = view(&link.viewer).await;
    share_fake(&link.sharer, &FakeCapture::new());
    viewer.start("one", SETTINGS);
    seen.frame();
    link.sharer.close(0u32.into(), b"");
    assert_eq!(seen.end().await, End::LinkLost);
}

#[tokio::test(flavor = "multi_thread")]
async fn the_newest_cursor_wins_but_shapes_all_count() {
    let link = link().await;
    let (viewer, mut seen) = view(&link.viewer).await;
    let shape = |id: u8| CursorShape {
        width: 1,
        height: 1,
        hotspot_x: 0,
        hotspot_y: 0,
        rgba: vec![id; 4].into(),
    };
    let cursor = |x, shape| {
        Ok(Output::Cursor(Cursor {
            x,
            y: 0,
            visible: true,
            shape,
        }))
    };
    let connection = link.sharer.clone();
    tokio::spawn(async move {
        share(
            requests(&connection).await,
            |kind, priority| open(connection.clone(), kind, priority),
            || Ok(vec![]),
            |_, _, _, mut sink| {
                sink(cursor(1, Some(shape(1))));
                (2..=1000).for_each(|x| sink(cursor(x, None)));
                Ok(|_| {})
            },
            std::future::pending(),
        )
        .await
    });
    viewer.start("one", SETTINGS);
    let (mut updates, mut last_shape) = (0, None);
    loop {
        let Event::Cursor(cursor) = seen.event().await else {
            panic!("only cursors here");
        };
        updates += 1;
        last_shape = cursor.shape.or(last_shape);
        if cursor.x == 1000 {
            break;
        }
    }
    assert_eq!(last_shape, Some(shape(1)));
    assert!(updates < 100, "{updates} updates");
}

#[test]
fn a_held_up_link_keeps_its_bitrate_and_a_slow_one_loses_it() {
    let bad_ticks = |took: Duration, bytes| {
        let mut rate = Rate::new(&SETTINGS);
        rate.current = 8_000_000;
        rate.max = 8_000_000;
        rate.deliver(Duration::from_millis(4), 1000);
        for _ in 0..8 {
            rate.deliver(took, bytes);
            (rate.late, rate.skipped) = (5, 5);
            rate.tick();
        }
        rate
    };
    // One frame of 40 KB in 20 ms is 16 Mbit/s, whatever became of the others.
    let held = bad_ticks(Duration::from_millis(20), 40_000);
    assert_eq!(held.current, 8_000_000);
    let mut slow = bad_ticks(Duration::from_millis(160), 40_000);
    assert!(slow.current < 3_000_000, "{}", slow.current);
    for _ in 0..8 {
        slow.delivered = 1;
        slow.tick();
    }
    assert_eq!(slow.current, 8_000_000);
}
