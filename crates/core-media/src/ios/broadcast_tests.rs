//! The extension is played by the test, at the other end of the socket.
use super::*;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::SeqCst};
use std::sync::mpsc::{Receiver, channel};

const SECOND: Duration = Duration::from_secs(1);
const SETTINGS: Settings = Settings {
    max_size: 1280,
    fps: 60,
    bits_per_second: 8_000_000,
    hevc: false,
};
const SPS: &[u8] = &[
    0x67, 0x42, 0xc0, 0x1f, 0xda, 0x01, 0x40, 0x16, 0xe8, 0x40, 0, 0, 3, 0, 0x40, 0, 0, 0x0f, 0x21,
];

extern "C" fn allowed() -> bool {
    true
}

extern "C" fn not_in_front() -> bool {
    false
}

struct Phone {
    broadcast: Broadcast,
    path: std::path::PathBuf,
}

impl Phone {
    fn new(name: &str, pick: Pick) -> Self {
        let file = format!("zl-{name}-{}", std::process::id());
        let path = std::env::temp_dir().join(file);
        let broadcast = Broadcast::open(&path, (1179, 2556), pick).unwrap();
        Self { broadcast, path }
    }

    fn extension(&self) -> UnixStream {
        let socket = UnixStream::connect(&self.path).unwrap();
        socket.set_read_timeout(Some(3 * SECOND)).unwrap();
        socket
    }

    fn capture(&self, ready: Arc<AtomicBool>) -> (Capture, Receiver<Result<Output>>) {
        let (sender, outputs) = channel();
        let ready = Box::new(move || ready.load(SeqCst));
        let output = Box::new(move |output| drop(sender.send(output)));
        let capture = self.broadcast.capture(SETTINGS, ready, output);
        (capture.unwrap(), outputs)
    }
}

impl Drop for Phone {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(&self.path);
    }
}

fn say(mut to: &UnixStream, kind: u8, data: &[u8]) {
    let size = (data.len() as u32).to_be_bytes();
    to.write_all(&[&[kind], size.as_slice(), data].concat())
        .unwrap();
}

fn waits(to: &UnixStream, width: u16, height: u16, turns: u8) {
    let (width, height) = (width.to_be_bytes(), height.to_be_bytes());
    say(to, WAITS, &[width.as_slice(), &height, &[turns]].concat());
}

fn hear(mut from: &UnixStream) -> [u32; 4] {
    let mut data = [0; 13];
    from.read_exact(&mut data).unwrap();
    let number = |i: usize| (&data[1 + 4 * i..]).get_u32();
    [data[0].into(), number(0), number(1), number(2)]
}

fn picture(units: &[&[u8]]) -> Vec<u8> {
    let mut data = 7u64.to_be_bytes().to_vec();
    data.extend([0x05, 0, 0x02, 0xd0]);
    for unit in units {
        data.extend((unit.len() as u32).to_be_bytes());
        data.extend(*unit);
    }
    data
}

fn end(outputs: &Receiver<Result<Output>>) -> End {
    let output = outputs.recv_timeout(3 * SECOND).unwrap();
    output.unwrap_err().downcast().unwrap()
}

#[test]
fn pictures_come_one_at_a_time_and_only_when_the_link_is_ready() {
    let phone = Phone::new("pictures", allowed);
    let ready = Arc::new(AtomicBool::new(false));
    let (_capture, outputs) = phone.capture(ready.clone());
    let extension = phone.extension();
    assert_eq!(hear(&extension), [START, 1280, 60, 8_000_000]);

    waits(&extension, 1280, 720, 1);
    sleep(SECOND / 10);
    extension.set_nonblocking(true).unwrap();
    assert!(
        (&extension).read(&mut [0]).is_err(),
        "the link is not ready"
    );
    extension.set_nonblocking(false).unwrap();
    ready.store(true, SeqCst);
    assert_eq!(hear(&extension)[0], GO);
    let displays = phone.broadcast.displays();
    assert_eq!((displays[0].width, displays[0].height), (1280, 720));
    assert_eq!(displays[0].name, "Screen 90");

    // The next one waits until this one is there.
    waits(&extension, 1280, 720, 1);
    sleep(SECOND / 10);
    extension.set_nonblocking(true).unwrap();
    assert!((&extension).read(&mut [0]).is_err(), "it still encodes");
    extension.set_nonblocking(false).unwrap();
    say(
        &extension,
        PICTURE,
        &picture(&[SPS, &[0x68, 1, 2], &[0x65, 3, 4]]),
    );
    let output = outputs.recv_timeout(SECOND).unwrap().unwrap();
    let Output::Frame(frame) = output else {
        panic!("{output:?}");
    };
    assert!(frame.keyframe);
    assert_eq!((frame.time, frame.width, frame.height), (7, 1280, 720));
    assert!(frame.data.starts_with(&[0, 0, 0, 1, 0x67]));
    assert!(frame.data.ends_with(&[0, 0, 0, 1, 0x65, 3, 4]));
    assert_eq!(hear(&extension)[0], GO);

    // Nothing came of that one, which must not stop the ones after it.
    say(&extension, PICTURE, &[]);
    waits(&extension, 1280, 720, 0);
    assert_eq!(hear(&extension)[0], GO);
}

#[test]
fn the_viewer_steers_the_encoder() {
    let phone = Phone::new("steers", allowed);
    let extension = phone.extension();
    let (capture, _outputs) = phone.capture(Arc::default());
    assert_eq!(hear(&extension)[0], START);
    capture.control(Control::Keyframe);
    capture.control(Control::Bitrate(5));
    assert_eq!(hear(&extension)[0], KEYFRAME);
    assert_eq!(hear(&extension), [BITRATE, 5, 0, 0]);
    // Another size starts anew without asking the owner.
    drop(capture);
    let (_capture, _outputs) = phone.capture(Arc::default());
    assert_eq!(hear(&extension)[0], START);
}

#[test]
fn ends_with_the_broadcast_and_starts_again_with_the_next() {
    let phone = Phone::new("ends", allowed);
    let extension = phone.extension();
    let (_capture, outputs) = phone.capture(Arc::default());
    assert_eq!(hear(&extension)[0], START);
    drop(extension);
    assert_eq!(end(&outputs), End::Stopped);

    let extension = phone.extension();
    let (_capture, _outputs) = phone.capture(Arc::default());
    assert_eq!(hear(&extension)[0], START);
}

#[test]
fn asks_the_owner_only_in_front_of_them() {
    let phone = Phone::new("front", not_in_front);
    let (_capture, outputs) = phone.capture(Arc::default());
    assert_eq!(end(&outputs), End::NotInFront);
    // Started by hand, nobody has to be asked.
    let extension = phone.extension();
    sleep(SECOND / 10);
    let (_capture, _outputs) = phone.capture(Arc::default());
    assert_eq!(hear(&extension)[0], START);
}

#[test]
fn sound_flows_while_somebody_listens() {
    let phone = Phone::new("sound", allowed);
    let extension = phone.extension();
    sleep(SECOND / 10);
    let heard = Arc::new(AtomicU32::new(0));
    let sum = heard.clone();
    let listener = phone.broadcast.listen(Box::new(move |samples| {
        sum.fetch_add(samples.unwrap().iter().sum::<f32>() as u32, SeqCst);
    }));
    assert_eq!(hear(&extension), [LISTEN, 1, 0, 0]);
    let samples = [1f32, 2.0].map(f32::to_le_bytes).concat();
    say(&extension, SOUND, &samples);
    sleep(SECOND / 10);
    drop(listener);
    assert_eq!(hear(&extension), [LISTEN, 0, 0, 0]);
    say(&extension, SOUND, &samples);
    sleep(SECOND / 10);
    assert_eq!(heard.load(SeqCst), 3);
}

#[test]
fn malformed_messages_end_it() {
    let short = picture(&[]);
    let mut cut = picture(&[&[0x65, 1, 2]]);
    cut.pop();
    let bad: [(u8, &[u8]); 5] = [
        (WAITS, &[0, 1]),
        (WAITS, &[0, 0, 0, 1, 0]),
        (PICTURE, &short),
        (PICTURE, &cut),
        (9, &[]),
    ];
    for (kind, data) in bad {
        let mut state = State {
            running: Some(Running {
                id: 1,
                output: Box::new(|_| panic!("not a picture")),
                sets: Vec::new(),
            }),
            ..State::default()
        };
        assert!(state.take(kind, data).is_err(), "{kind} {data:?}");
    }
}
