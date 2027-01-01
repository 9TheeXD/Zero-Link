//! Video from the device that shares to the one that views, over QUIC streams somebody else opens
//! and hands over. Every frame has its own stream, and the viewer confirms each frame it took:
//! QUIC acknowledges data that nobody has read yet, so its own answer would hide a queue.
use crate::{Cursor, Decoded, DecoderEvents, Display, Frame, HEVC_FAILED, Output, Settings};
use anyhow::{Result, bail, ensure};
use bytes::{Buf, BufMut, Bytes, BytesMut};
use quinn::{ReadToEndError, RecvStream, SendStream};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use std::collections::{BTreeMap, VecDeque};
use std::sync::atomic::Ordering::Relaxed;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::sync::{Notify, mpsc, oneshot};
use tokio::task::{JoinHandle, JoinSet};
use tokio::time::{MissedTickBehavior, interval, sleep, sleep_until, timeout};

/// The first byte of a stream from viewer to sharer: `Request`s. One per view.
pub const REQUESTS: u8 = 1;
/// The first byte of the streams from sharer to viewer. Give them to `Viewer::stream`.
pub const REPLIES: u8 = 2;
pub const FRAME: u8 = 3;
pub const CURSOR: u8 = 4;

/// Frames are all below zero, so anything else on the connection goes before them.
pub const CONTROL_PRIORITY: i32 = 10;
const CURSOR_PRIORITY: i32 = 20;

const MAX_FRAME: usize = 16 << 20;
/// Fits a cursor of 512 x 512.
const MAX_MESSAGE: usize = 2 << 20;

/// One that arrives while the next is on its way. A longer way holds more.
const MIN_IN_FLIGHT: usize = 2;
const MAX_IN_FLIGHT: usize = 32;
const TICK: Duration = Duration::from_millis(250);
const STUCK: Duration = Duration::from_millis(500);
const MAX_STUCK: Duration = Duration::from_secs(4);
const MIN_BITRATE: u32 = 500_000;
const MAX_BITRATE: u32 = 500_000_000;
/// What the link carried this recently, it can carry.
const PROVEN: Duration = Duration::from_secs(2);

/// Streams are accepted in order but may be handed over out of order.
const GAP_PATIENCE: Duration = Duration::from_millis(100);
const KEYFRAME_INTERVAL: Duration = Duration::from_millis(250);
const MAX_READS: usize = 4;

#[derive(Debug, Serialize, Deserialize)]
enum Request {
    Displays,
    /// Again to change the display or the settings.
    Start {
        display: String,
        settings: Settings,
    },
    Keyframe,
    /// The viewer is done with this frame and all before it.
    Received(u64),
}

#[derive(Debug, Serialize, Deserialize)]
enum Reply {
    Displays(Vec<Display>),
    End(End),
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum End {
    /// Its owner stopped sharing.
    Stopped,
    NotAllowed,
    Failed(String),
    /// Never sent, only noticed.
    LinkLost,
    /// Another device is viewing.
    Busy,
    /// That system cannot share its screen yet.
    Unsupported,
    /// Its owner has to be asked, which needs the app on the screen there.
    NotInFront,
}

/// So that a capture can fail with it.
impl std::fmt::Display for End {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        write!(f, "{self:?}")
    }
}

fn failed_with(error: &anyhow::Error) -> End {
    let end = error.downcast_ref::<End>().cloned();
    end.unwrap_or_else(|| End::Failed(format!("{error:#}")))
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

async fn write_message(stream: &mut SendStream, message: &impl Serialize) -> Result<()> {
    let mut data = vec![0; 4];
    data = postcard::to_extend(message, data)?;
    let size = u32::try_from(data.len() - 4)?;
    data[..4].copy_from_slice(&size.to_be_bytes());
    Ok(stream.write_all(&data).await?)
}

struct Messages {
    stream: RecvStream,
    buffer: BytesMut,
}

impl Messages {
    fn new(stream: RecvStream) -> Self {
        let buffer = BytesMut::new();
        Self { stream, buffer }
    }

    /// None at the end of the stream. Safe to cancel.
    async fn next<T: DeserializeOwned>(&mut self) -> Result<Option<T>> {
        loop {
            if let Some((size, rest)) = self.buffer.split_first_chunk::<4>() {
                let size = u32::from_be_bytes(*size) as usize;
                ensure!(size <= MAX_MESSAGE, "message of {size} bytes");
                if let Some(message) = rest.get(..size) {
                    let message = postcard::from_bytes(message)?;
                    self.buffer.advance(4 + size);
                    return Ok(Some(message));
                }
            }
            if self.stream.read_buf(&mut self.buffer).await? == 0 {
                return Ok(None);
            }
        }
    }
}

struct Header {
    view: u64,
    sequence: u64,
    keyframe: bool,
    hevc: bool,
    time: u64,
    width: u16,
    height: u16,
    size: u32,
}

impl Header {
    const SIZE: usize = 33;

    fn encode(&self) -> Bytes {
        let mut out = BytesMut::with_capacity(Self::SIZE);
        out.put_u64(self.view);
        out.put_u64(self.sequence);
        out.put_u8(u8::from(self.keyframe) | u8::from(self.hevc) << 1);
        out.put_u64(self.time);
        out.put_u16(self.width);
        out.put_u16(self.height);
        out.put_u32(self.size);
        out.freeze()
    }

    fn decode(data: &[u8; Self::SIZE]) -> Result<Self> {
        let mut data = data.as_slice();
        let (view, sequence, flags) = (data.get_u64(), data.get_u64(), data.get_u8());
        ensure!(flags < 4, "frame flags {flags}");
        let header = Self {
            view,
            sequence,
            keyframe: flags & 1 != 0,
            hevc: flags & 2 != 0,
            time: data.get_u64(),
            width: data.get_u16(),
            height: data.get_u16(),
            size: data.get_u32(),
        };
        let (width, height, size) = (header.width, header.height, header.size);
        ensure!(width > 0 && height > 0, "frame of {width} x {height}");
        ensure!(
            (1..=MAX_FRAME).contains(&(size as usize)),
            "frame of {size} bytes"
        );
        Ok(header)
    }
}

/// Lowers the bitrate when frames are late or skipped, and raises it when none are. Wi-Fi also holds
/// everything up for a moment now and then, whatever the bitrate, so what the link has just carried
/// with room to spare is not lowered: that would only blur the picture.
struct Rate {
    current: u32,
    max: u32,
    frame_interval: Duration,
    /// The quickest delivery so far, so close to one round trip.
    fastest: Duration,
    delivered: u32,
    late: u32,
    skipped: u32,
    last_skip: Option<Instant>,
    /// Bits per second at which each of the newest frames got there.
    speeds: VecDeque<(Instant, f64)>,
}

impl Rate {
    fn new(settings: &Settings) -> Self {
        Self {
            current: settings.bits_per_second,
            max: settings.bits_per_second,
            frame_interval: Duration::from_secs(1) / settings.fps,
            fastest: Duration::MAX,
            delivered: 0,
            late: 0,
            skipped: 0,
            last_skip: None,
            speeds: VecDeque::new(),
        }
    }

    /// As many as leave during one round trip, or a distant viewer would get only a few each second.
    fn max_in_flight(&self) -> usize {
        if self.fastest == Duration::MAX {
            return MIN_IN_FLIGHT;
        }
        let on_the_way = self.fastest.as_nanos() / self.frame_interval.as_nanos().max(1);
        (MIN_IN_FLIGHT + on_the_way as usize).min(MAX_IN_FLIGHT)
    }

    /// The capture may ask many times about the same frame.
    fn skip(&mut self) {
        if self
            .last_skip
            .is_none_or(|at| at.elapsed() >= self.frame_interval)
        {
            self.last_skip = Some(Instant::now());
            self.skipped += 1;
        }
    }

    fn deliver(&mut self, took: Duration, bytes: usize) {
        // The whole way counts, so this is never more than the link can carry.
        let speed = bytes as f64 * 8.0 / took.as_secs_f64().max(1e-4);
        self.speeds.push_back((Instant::now(), speed));
        self.fastest = self.fastest.min(took);
        self.delivered += 1;
        if took > self.fastest + 2 * self.frame_interval {
            self.late += 1;
        }
    }

    fn lower(&mut self) {
        self.current = (self.current / 4 * 3).max(MIN_BITRATE);
    }

    fn tick(&mut self) {
        let old = |(at, _): &mut (Instant, f64)| at.elapsed() > PROVEN;
        while self.speeds.pop_front_if(old).is_some() {}
        let bad = self.late + self.skipped;
        if bad * 6 > self.delivered + self.skipped {
            let proven = self.speeds.iter().fold(0.0, |most, s| s.1.max(most));
            if f64::from(self.current) > proven * 0.75 {
                self.lower();
            }
        } else if bad == 0 && self.delivered > 0 {
            self.current = (self.current + self.current / 4).min(self.max);
        }
        (self.delivered, self.late, self.skipped) = (0, 0, 0);
    }
}

struct InFlight {
    sequence: u64,
    since: Instant,
    bytes: usize,
    /// Dropping it resets the stream, unless everything arrived.
    _stream: oneshot::Sender<()>,
}

/// Decides which frames may be encoded, so that none ever waits in a queue.
struct Pacer {
    next: u64,
    in_flight: VecDeque<InFlight>,
    /// Frames were given up, so nothing before the next keyframe can be decoded.
    broken: bool,
    patience: Duration,
    rate: Rate,
}

impl Pacer {
    fn new(next: u64, settings: &Settings) -> Self {
        Self {
            next,
            in_flight: VecDeque::new(),
            broken: true,
            patience: STUCK,
            rate: Rate::new(settings),
        }
    }

    fn ready(&mut self) -> bool {
        let ready = self.in_flight.len() < self.rate.max_in_flight();
        if !ready {
            self.rate.skip();
        }
        ready
    }

    fn admit(&mut self, frame: Frame) -> Option<Outgoing> {
        self.broken &= !frame.keyframe;
        if self.broken {
            return None;
        }
        let (stream, given_up) = oneshot::channel();
        let sequence = self.next;
        self.next += 1;
        self.in_flight.push_back(InFlight {
            sequence,
            since: Instant::now(),
            bytes: frame.data.len(),
            _stream: stream,
        });
        Some(Outgoing {
            sequence,
            frame,
            given_up,
        })
    }

    fn received(&mut self, sequence: u64) {
        while let Some(frame) = self.in_flight.pop_front_if(|f| f.sequence <= sequence) {
            self.rate.deliver(frame.since.elapsed(), frame.bytes);
            self.patience = STUCK;
        }
    }

    /// True when frames were given up and a keyframe has to replace them.
    fn give_up_stuck(&mut self) -> bool {
        let oldest = self.in_flight.front();
        let stuck = oldest.is_some_and(|f| f.since.elapsed() > self.patience);
        if stuck {
            self.in_flight.clear();
            self.broken = true;
            // The link may just be too slow for a keyframe this large.
            self.patience = (self.patience * 2).min(MAX_STUCK);
            self.rate.lower();
        }
        stuck
    }
}

struct Outgoing {
    sequence: u64,
    frame: Frame,
    given_up: oneshot::Receiver<()>,
}

impl Outgoing {
    async fn send(self, view: u64, mut stream: SendStream) {
        let Frame {
            keyframe,
            hevc,
            time,
            width,
            height,
            data,
        } = self.frame;
        let header = Header {
            view,
            sequence: self.sequence,
            keyframe,
            hevc,
            time,
            width,
            height,
            size: data.len() as u32,
        };
        let sent = async {
            stream.write_all(&header.encode()).await?;
            stream.write_chunk(data).await?;
            stream.finish()?;
            stream.stopped().await?;
            anyhow::Ok(())
        };
        tokio::select! {
            _ = self.given_up => { let _ = stream.reset(0u32.into()); }
            _ = sent => {}
        }
    }
}

/// The newest position wins, but a shape stays until it was sent.
#[derive(Default)]
struct Pointer {
    pending: Mutex<Option<Cursor>>,
    changed: Notify,
}

impl Pointer {
    fn set(&self, mut cursor: Cursor) {
        let mut pending = lock(&self.pending);
        if cursor.shape.is_none() {
            cursor.shape = pending.take().and_then(|old| old.shape);
        }
        *pending = Some(cursor);
        self.changed.notify_one();
    }
}

/// How a capture is steered while it runs.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Control {
    Keyframe,
    Bitrate(u32),
}

/// The two callbacks of `Capture::start`.
pub type Ready = Box<dyn Fn() -> bool + Send>;
pub type Sink = Box<dyn FnMut(Result<Output>) + Send>;

/// Shares this screen with the viewer that opened `requests`, until it leaves (`Ok`), something
/// fails, or `end` completes. Call it only for a peer that may view; to refuse one, pass an `end`
/// that is already `NotAllowed`. Dropping the future stops at once, without telling why.
///
/// `open` opens a stream to the viewer, given its first byte and its priority. `start` starts a
/// capture and returns what steers it; dropping that stops the capture.
pub async fn share<O, S, C>(
    requests: RecvStream,
    open: impl Fn(u8, i32) -> O,
    displays: impl Fn() -> Result<Vec<Display>>,
    start: impl FnMut(&str, Settings, Ready, Sink) -> Result<C>,
    end: impl Future<Output = End>,
) -> Result<()>
where
    O: Future<Output = Result<SendStream, S>>,
    S: std::error::Error + Send + Sync + 'static,
    C: FnMut(Control),
{
    let view = requests.id().index();
    let mut replies = timeout(Duration::from_secs(5), open(REPLIES, CONTROL_PRIORITY)).await??;
    replies.write_u64(view).await?;
    let result = tokio::select! {
        biased;
        end = end => Ok(Some(end)),
        served = serve(view, requests, &mut replies, open, displays, start) => served.map(|()| None),
    };
    let last = match &result {
        Ok(end) => end.clone(),
        Err(error) => Some(failed_with(error)),
    };
    if let Some(end) = last {
        let telling = async {
            write_message(&mut replies, &Reply::End(end)).await?;
            replies.finish()?;
            // The caller may close the connection next, which would overtake it.
            let _ = replies.stopped().await;
            anyhow::Ok(())
        };
        // A viewer that does not read must not hold this up.
        let _ = timeout(Duration::from_secs(1), telling).await;
    }
    result.map(drop)
}

async fn serve<O, S, C>(
    view: u64,
    requests: RecvStream,
    replies: &mut SendStream,
    open: impl Fn(u8, i32) -> O,
    displays: impl Fn() -> Result<Vec<Display>>,
    mut start: impl FnMut(&str, Settings, Ready, Sink) -> Result<C>,
) -> Result<()>
where
    O: Future<Output = Result<SendStream, S>>,
    S: std::error::Error + Send + Sync + 'static,
    C: FnMut(Control),
{
    let mut requests = Messages::new(requests);
    let pointer = Arc::new(Pointer::default());
    let pointing = async {
        let mut stream = open(CURSOR, CURSOR_PRIORITY).await?;
        stream.write_u64(view).await?;
        loop {
            pointer.changed.notified().await;
            let cursor = lock(&pointer.pending).take();
            if let Some(cursor) = cursor {
                write_message(&mut stream, &cursor).await?;
            }
        }
    };
    tokio::pin!(pointing);
    let mut ticks = interval(TICK);
    ticks.set_missed_tick_behavior(MissedTickBehavior::Delay);
    let mut capture: Option<(C, Arc<Mutex<Pacer>>)> = None;
    let (_, mut frames) = mpsc::unbounded_channel::<Result<Outgoing>>();
    let (others, mut other_displays) = mpsc::unbounded_channel();
    loop {
        tokio::select! {
            result = &mut pointing => return result,
            request = requests.next() => match (request?, &mut capture) {
                (None, _) => return Ok(()),
                (Some(Request::Displays), _) => {
                    write_message(replies, &Reply::Displays(displays()?)).await?;
                }
                (Some(Request::Start { display, mut settings }), capture) => {
                    settings.fps = settings.fps.clamp(1, 240);
                    settings.max_size = settings.max_size.clamp(64, 16_384);
                    settings.bits_per_second =
                        settings.bits_per_second.clamp(MIN_BITRATE, MAX_BITRATE);
                    let next = capture.take().map_or(0, |(_, pacer)| lock(&pacer).next);
                    let pacer = Arc::new(Mutex::new(Pacer::new(next, &settings)));
                    let sink;
                    (sink, frames) = sink_to(pacer.clone(), pointer.clone(), others.clone());
                    let asked = pacer.clone();
                    let ready = Box::new(move || lock(&asked).ready());
                    *capture = Some((start(&display, settings, ready, sink)?, pacer));
                }
                (Some(Request::Keyframe), Some((control, pacer))) => {
                    // When broken, one is already on its way.
                    if !lock(pacer).broken {
                        control(Control::Keyframe);
                    }
                }
                (Some(Request::Received(sequence)), Some((_, pacer))) => {
                    lock(pacer).received(sequence);
                }
                (Some(_), None) => bail!("nothing is being shared yet"),
            },
            Some(others) = other_displays.recv() => {
                let now = match others {
                    Some(others) => others,
                    None => displays().unwrap_or_default(),
                };
                if !now.is_empty() {
                    write_message(replies, &Reply::Displays(now)).await?;
                }
            }
            Some(frame) = frames.recv() => {
                let frame = frame?;
                // Awaited here, because the streams have to be opened in order. Older frames go
                // first, or two in flight would share the link and both arrive late.
                let priority = -1 - (frame.sequence % (1 << 30)) as i32;
                let stream = open(FRAME, priority).await?;
                tokio::spawn(frame.send(view, stream));
            }
            _ = ticks.tick() => if let Some((control, pacer)) = &mut capture {
                let (stuck, before, now) = {
                    let mut pacer = lock(pacer);
                    let before = pacer.rate.current;
                    let stuck = pacer.give_up_stuck();
                    pacer.rate.tick();
                    (stuck, before, pacer.rate.current)
                };
                if now != before {
                    control(Control::Bitrate(now));
                }
                if stuck {
                    control(Control::Keyframe);
                }
            }
        }
    }
}

fn sink_to(
    pacer: Arc<Mutex<Pacer>>,
    pointer: Arc<Pointer>,
    others: mpsc::UnboundedSender<Option<Vec<Display>>>,
) -> (Sink, mpsc::UnboundedReceiver<Result<Outgoing>>) {
    let (sender, receiver) = mpsc::unbounded_channel();
    let sink = move |output| {
        let _ = match output {
            Ok(Output::Frame(frame)) if frame.data.len() > MAX_FRAME => {
                sender.send(Err(anyhow::anyhow!("frame of {} bytes", frame.data.len())))
            }
            Ok(Output::Frame(frame)) => match lock(&pacer).admit(frame) {
                Some(frame) => sender.send(Ok(frame)),
                None => Ok(()),
            },
            Ok(Output::Cursor(cursor)) => {
                pointer.set(cursor);
                Ok(())
            }
            Ok(Output::Displays(displays)) => {
                let _ = others.send(Some(displays));
                Ok(())
            }
            Ok(Output::Resized) => {
                let _ = others.send(None);
                Ok(())
            }
            Err(error) => sender.send(Err(error)),
        };
    };
    (Box::new(sink), receiver)
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    Displays(Vec<Display>),
    /// Of the frames from here on.
    Resized {
        width: u16,
        height: u16,
    },
    Cursor(Cursor),
    /// Always the last one.
    Ended(End),
}

/// Averages since the last call of `Viewer::stats`.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Stats {
    /// Frames that went to the screen.
    pub fps: f32,
    pub bits_per_second: u32,
    /// From the first byte of a frame to its last. For the whole way through the network, add half
    /// of the round trip.
    pub transfer: Duration,
    pub decode: Duration,
    pub hevc: bool,
}

struct Counters {
    since: Instant,
    received: u32,
    bytes: u64,
    transfer: Duration,
    shown: u32,
    decode: Duration,
    hevc: bool,
}

impl Counters {
    fn new() -> Self {
        Self {
            since: Instant::now(),
            received: 0,
            bytes: 0,
            transfer: Duration::ZERO,
            shown: 0,
            decode: Duration::ZERO,
            hevc: false,
        }
    }
}

enum Command {
    Send(Request),
    NeedKeyframe,
    GotKeyframe,
    /// The decoder for it does not work.
    NoHevc,
}

struct Received {
    sequence: u64,
    transfer: Duration,
    frame: Frame,
}

/// One view of a peer's screen. Dropping it ends the view on both sides.
pub struct Viewer {
    commands: mpsc::UnboundedSender<Command>,
    replies: mpsc::UnboundedSender<RecvStream>,
    videos: mpsc::UnboundedSender<(RecvStream, Instant)>,
    pointers: mpsc::UnboundedSender<RecvStream>,
    counters: Arc<Mutex<Counters>>,
    task: JoinHandle<()>,
}

impl Drop for Viewer {
    fn drop(&mut self) {
        self.task.abort();
    }
}

impl Viewer {
    /// `requests` is a new stream to the sharer, opened with the first byte `REQUESTS` and
    /// `CONTROL_PRIORITY`. `decoder` makes what every frame is pushed to, on a thread of its own.
    /// `on_event` must not block. Has to be called inside a tokio runtime.
    pub fn new<D>(
        requests: SendStream,
        decoder: impl FnOnce(DecoderEvents) -> Result<D>,
        on_event: impl Fn(Event) + Send + Sync + 'static,
    ) -> Result<Self>
    where
        D: FnMut(Frame) -> Result<()> + Send + 'static,
    {
        let (commands, commanded) = mpsc::unbounded_channel();
        let (replies, replied) = mpsc::unbounded_channel();
        let (videos, video) = mpsc::unbounded_channel();
        let (pointers, pointed) = mpsc::unbounded_channel();
        let counters = Arc::new(Mutex::new(Counters::new()));
        let decoded = {
            let (commands, counters) = (commands.clone(), counters.clone());
            move |decoded| match decoded {
                Decoded::Shown(after) => {
                    let mut counters = lock(&counters);
                    counters.shown += 1;
                    counters.decode += after;
                }
                Decoded::NeedKeyframe => {
                    let _ = commands.send(Command::NeedKeyframe);
                }
            }
        };
        let decode = decoder(Arc::new(decoded))?;
        let on_event = Arc::new(on_event);
        // One frame being decoded, one waiting: with the sharer's limit nothing can pile up.
        let (frames, taken) = mpsc::channel(1);
        let (failed, failure) = oneshot::channel();
        let pump = {
            let (commands, counters) = (commands.clone(), counters.clone());
            let on_event = on_event.clone();
            move || {
                if let Err(error) = pump(taken, decode, &commands, &counters, &*on_event) {
                    let _ = failed.send(failed_with(&error));
                }
            }
        };
        std::thread::Builder::new()
            .name("decode".into())
            .spawn(pump)?;
        let view = requests.id().index();
        let task = {
            let commands = commands.clone();
            async move {
                let end = tokio::select! {
                    // First what tells why.
                    biased;
                    Ok(end) = failure => end,
                    end = read_replies(view, replied, &*on_event) => end,
                    error = read_frames(view, video, frames, commands) => failed_with(&error),
                    error = read_cursors(view, pointed, &*on_event) => failed_with(&error),
                    () = send_requests(requests, commanded) => End::LinkLost,
                };
                on_event(Event::Ended(end));
            }
        };
        Ok(Self {
            commands,
            replies,
            videos,
            pointers,
            counters,
            task: tokio::spawn(task),
        })
    }

    /// Takes a stream from the sharer whose first byte, already read, was `REPLIES`, `FRAME` or
    /// `CURSOR`.
    pub fn stream(&self, kind: u8, stream: RecvStream) {
        match kind {
            REPLIES => drop(self.replies.send(stream)),
            FRAME => drop(self.videos.send((stream, Instant::now()))),
            CURSOR => drop(self.pointers.send(stream)),
            _ => {}
        }
    }

    /// The answer is `Event::Displays`.
    pub fn list_displays(&self) {
        self.request(Request::Displays);
    }

    /// Also changes the display or the settings of a view that is running.
    pub fn start(&self, display: &str, settings: Settings) {
        let display = display.into();
        self.request(Request::Start { display, settings });
    }

    pub fn stats(&self) -> Stats {
        let c = std::mem::replace(&mut *lock(&self.counters), Counters::new());
        let seconds = c.since.elapsed().as_secs_f64().max(0.001);
        Stats {
            fps: (f64::from(c.shown) / seconds) as f32,
            bits_per_second: (c.bytes as f64 * 8.0 / seconds) as u32,
            transfer: c.transfer / c.received.max(1),
            decode: c.decode / c.shown.max(1),
            hevc: c.hevc,
        }
    }

    fn request(&self, request: Request) {
        let _ = self.commands.send(Command::Send(request));
    }
}

fn pump(
    mut frames: mpsc::Receiver<Received>,
    mut decode: impl FnMut(Frame) -> Result<()>,
    commands: &mpsc::UnboundedSender<Command>,
    counters: &Mutex<Counters>,
    on_event: &impl Fn(Event),
) -> Result<()> {
    let mut size = (0, 0);
    let mut no_hevc = false;
    while let Some(received) = frames.blocking_recv() {
        let frame = received.frame;
        let hevc = frame.hevc;
        if hevc && no_hevc {
            // Until the first H.264 one.
            let _ = commands.send(Command::Send(Request::Received(received.sequence)));
            continue;
        }
        if frame.keyframe {
            let _ = commands.send(Command::GotKeyframe);
        }
        {
            let mut counters = lock(counters);
            counters.received += 1;
            counters.bytes += frame.data.len() as u64;
            counters.transfer += received.transfer;
            counters.hevc = hevc;
        }
        if size != (frame.width, frame.height) {
            size = (frame.width, frame.height);
            let (width, height) = size;
            on_event(Event::Resized { width, height });
        }
        if let Err(error) = decode(frame) {
            if !hevc {
                return Err(error);
            }
            no_hevc = true;
            HEVC_FAILED.store(true, Relaxed);
            let _ = commands.send(Command::NoHevc);
        }
        let _ = commands.send(Command::Send(Request::Received(received.sequence)));
    }
    Ok(())
}

/// Ends when the sharer stopped listening.
async fn send_requests(mut stream: SendStream, mut commands: mpsc::UnboundedReceiver<Command>) {
    let stopped = stream.stopped();
    let send = async {
        let mut keyframe_wanted = false;
        let mut next_keyframe = tokio::time::Instant::now();
        let mut no_hevc = false;
        let mut started = None;
        loop {
            let request = tokio::select! {
                Some(command) = commands.recv() => match command {
                    Command::Send(Request::Start { display, mut settings }) => {
                        settings.hevc &= !no_hevc;
                        started = Some((display.clone(), settings));
                        Request::Start { display, settings }
                    }
                    Command::Send(request) => request,
                    Command::NoHevc => {
                        no_hevc = true;
                        let Some((display, mut settings)) = started.take() else {
                            continue;
                        };
                        settings.hevc = false;
                        started = Some((display.clone(), settings));
                        Request::Start { display, settings }
                    }
                    Command::NeedKeyframe => {
                        keyframe_wanted = true;
                        continue;
                    }
                    Command::GotKeyframe => {
                        keyframe_wanted = false;
                        continue;
                    }
                },
                () = sleep_until(next_keyframe), if keyframe_wanted => {
                    keyframe_wanted = false;
                    next_keyframe = tokio::time::Instant::now() + KEYFRAME_INTERVAL;
                    Request::Keyframe
                }
            };
            if write_message(&mut stream, &request).await.is_err() {
                return;
            }
        }
    };
    tokio::select! {
        _ = stopped => {}
        () = send => {}
    }
    // The reason may still be on its way.
    sleep(Duration::from_secs(1)).await;
}

/// The next stream of this view. One of the view before it may still arrive.
async fn next_of(view: u64, streams: &mut mpsc::UnboundedReceiver<RecvStream>) -> Messages {
    while let Some(mut stream) = streams.recv().await {
        if stream.read_u64().await.is_ok_and(|v| v == view) {
            return Messages::new(stream);
        }
    }
    std::future::pending().await
}

async fn read_replies(
    view: u64,
    mut streams: mpsc::UnboundedReceiver<RecvStream>,
    on_event: &impl Fn(Event),
) -> End {
    let mut replies = next_of(view, &mut streams).await;
    loop {
        match replies.next().await {
            Ok(Some(Reply::Displays(displays))) => on_event(Event::Displays(displays)),
            Ok(Some(Reply::End(end))) => return end,
            Ok(None) => return End::LinkLost,
            Err(error) if error.is::<std::io::Error>() => return End::LinkLost,
            Err(error) => return failed_with(&error),
        }
    }
}

async fn read_cursors(
    view: u64,
    mut streams: mpsc::UnboundedReceiver<RecvStream>,
    on_event: &impl Fn(Event),
) -> anyhow::Error {
    let mut cursors = next_of(view, &mut streams).await;
    loop {
        let cursor: Cursor = match cursors.next().await {
            Ok(Some(cursor)) => cursor,
            Err(error) if !error.is::<std::io::Error>() => return error,
            // The replies tell why it ended.
            _ => std::future::pending().await,
        };
        if let Some(shape) = &cursor.shape {
            let size = usize::from(shape.width) * usize::from(shape.height) * 4;
            if shape.rgba.len() != size {
                return anyhow::anyhow!("cursor of {} bytes, not {size}", shape.rgba.len());
            }
        }
        on_event(Event::Cursor(cursor));
    }
}

/// None if it was given up or belongs to another view.
async fn read_frame(view: u64, mut stream: RecvStream, since: Instant) -> Result<Option<Received>> {
    let mut header = [0; Header::SIZE];
    if stream.read_exact(&mut header).await.is_err() {
        return Ok(None);
    }
    let header = Header::decode(&header)?;
    if header.view != view {
        return Ok(None);
    }
    let size = header.size as usize;
    let data = match stream.read_to_end(size).await {
        Ok(data) if data.len() == size => data,
        Err(ReadToEndError::TooLong) => bail!("frame longer than its {size} bytes"),
        _ => return Ok(None),
    };
    Ok(Some(Received {
        sequence: header.sequence,
        transfer: since.elapsed(),
        frame: Frame {
            keyframe: header.keyframe,
            hevc: header.hevc,
            time: header.time,
            width: header.width,
            height: header.height,
            data: data.into(),
        },
    }))
}

/// Passes frames on in order. Where one is missing it asks for a keyframe and goes on from there.
async fn read_frames(
    view: u64,
    mut streams: mpsc::UnboundedReceiver<(RecvStream, Instant)>,
    frames: mpsc::Sender<Received>,
    commands: mpsc::UnboundedSender<Command>,
) -> anyhow::Error {
    let done = |sequence| {
        let _ = commands.send(Command::Send(Request::Received(sequence)));
    };
    let mut reads = JoinSet::new();
    let mut waiting = BTreeMap::new();
    // None until a keyframe. A frame may still overtake the keyframe it references.
    let mut expected: Option<u64> = None;
    let mut gap: Option<tokio::time::Instant> = None;
    loop {
        tokio::select! {
            Some((stream, since)) = streams.recv(), if reads.len() < MAX_READS => {
                reads.spawn(read_frame(view, stream, since));
            }
            Some(read) = reads.join_next() => match read {
                Ok(Ok(Some(received))) => {
                    if expected.is_none() && !received.frame.keyframe {
                        // The sharer must not wait for this one before it sends the keyframe.
                        done(received.sequence);
                    }
                    waiting.insert(received.sequence, received);
                }
                Ok(Ok(None)) => {}
                Ok(Err(error)) => return error,
                Err(error) => return error.into(),
            },
            () = async { sleep_until(gap.unwrap()).await }, if gap.is_some() => {
                expected = None;
                if let Some((last, _)) = waiting.pop_last() {
                    done(last);
                }
                waiting.clear();
                let _ = commands.send(Command::NeedKeyframe);
            }
            // The view closed, and whoever closed it stops this task too.
            else => std::future::pending().await,
        }
        let newest_keyframe = waiting
            .values()
            .rev()
            .find(|r: &&Received| r.frame.keyframe);
        if let Some(sequence) = newest_keyframe.map(|r| r.sequence)
            && expected.is_none_or(|e| e <= sequence)
        {
            expected = Some(sequence);
        }
        if let Some(expected) = &expected {
            waiting = waiting.split_off(expected);
        }
        while let Some(next) = expected
            && let Some(received) = waiting.remove(&next)
        {
            expected = Some(next.wrapping_add(1));
            if frames.send(received).await.is_err() {
                // The decoder failed, which is told elsewhere.
                std::future::pending::<()>().await;
            }
        }
        gap = match (waiting.is_empty(), gap) {
            (true, _) => None,
            (false, None) => Some(tokio::time::Instant::now() + GAP_PATIENCE),
            (false, gap) => gap,
        };
    }
}

#[cfg(test)]
pub(crate) mod tests;
