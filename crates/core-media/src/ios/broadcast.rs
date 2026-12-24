//! The screen of an iPhone or iPad. iOS gives it to an extension of the app only, and starts that
//! when the owner says so in its own dialog. `ios/Broadcast/SampleHandler.swift` encodes there and
//! talks to this file through a socket in the folder that both share.
//!
//! From the extension: a kind (u8), a size (u32), and so many bytes. To it: a kind and three
//! numbers (u32). Everything is big-endian but the samples of the sound.
use crate::nal::access_unit;
use crate::sound::Heard;
use crate::stream::{Control, End, Ready, Sink};
use crate::{Display, Frame, Output, Settings};
use anyhow::{Context, Error, Result, bail, ensure};
use bytes::Buf;
use std::io::{ErrorKind, Read, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::Path;
use std::sync::{Arc, Condvar, Mutex, MutexGuard, OnceLock, PoisonError};
use std::thread::sleep;
use std::time::{Duration, Instant};

/// A new picture waits there: its width and height (u16), and by how many quarter turns (u8) to
/// the right the panel's picture was turned to stand upright.
const WAITS: u8 = 1;
/// The answer to every `GO`: its time (u64), width and height (u16), then NAL units, each after its
/// size. Empty when the encoder made nothing of it.
const PICTURE: u8 = 2;
/// f32 at 48 kHz, stereo, interleaved, little-endian.
const SOUND: u8 = 3;

/// The longer side, the frames per second, the bits per second.
const START: u32 = 1;
const GO: u32 = 2;
const KEYFRAME: u32 = 3;
const BITRATE: u32 = 4;
/// 1 to hear what plays, 0 not to.
const LISTEN: u32 = 5;
const FINISH: u32 = 6;

const MAX_MESSAGE: usize = 16 << 20;
/// How long the owner has to answer, and how long a broadcast goes on without a viewer.
const PATIENCE: Duration = Duration::from_secs(60);
const POLL: Duration = Duration::from_millis(2);

/// Shows the system's dialog. False when the app is not in front.
pub type Pick = extern "C" fn() -> bool;

struct Running {
    id: u64,
    output: Sink,
    sets: Vec<Vec<u8>>,
}

#[derive(Default)]
struct State {
    /// Of the extension, while the system runs it.
    socket: Option<UnixStream>,
    running: Option<Running>,
    heard: Option<(u64, Heard)>,
    /// The newest capture or listener.
    last: u64,
    /// The extension has a picture that was not asked for yet.
    waits: bool,
    /// The extension still encodes.
    encodes: bool,
    size: (u16, u16),
    turns: u8,
}

impl State {
    fn tell(&mut self, message: [u32; 4]) {
        let Some(socket) = &mut self.socket else {
            return;
        };
        let mut data = [0; 13];
        data[0] = message[0] as u8;
        for (to, number) in data[1..].chunks_exact_mut(4).zip(&message[1..]) {
            to.copy_from_slice(&number.to_be_bytes());
        }
        // The thread that reads notices when it is gone.
        let _ = socket.write_all(&data);
    }

    fn is_running(&self, id: u64) -> bool {
        self.running.as_ref().is_some_and(|r| r.id == id)
    }

    fn take(&mut self, kind: u8, mut data: &[u8]) -> Result<()> {
        match kind {
            WAITS => {
                ensure!(data.len() == 5, "a picture without a size");
                let size = (data.get_u16(), data.get_u16());
                ensure!(size.0 > 0 && size.1 > 0, "a picture of no size");
                self.size = size;
                self.turns = data.get_u8() % 4;
                self.waits = true;
            }
            PICTURE => {
                self.encodes = false;
                if data.is_empty() {
                    return Ok(());
                }
                ensure!(data.len() > 12, "a picture without a header");
                let (time, width, height) = (data.get_u64(), data.get_u16(), data.get_u16());
                let Some(running) = &mut self.running else {
                    return Ok(());
                };
                let units = start_codes(data)?;
                if let Some((data, keyframe)) = access_unit(&units, &mut running.sets) {
                    (running.output)(Ok(Output::Frame(Frame {
                        keyframe,
                        time,
                        width,
                        height,
                        hevc: false,
                        data: data.into(),
                    })));
                }
            }
            SOUND => {
                if let Some((_, heard)) = &mut self.heard {
                    let samples = data.chunks_exact(4);
                    let samples: Vec<_> = samples
                        .map(|s| f32::from_le_bytes([s[0], s[1], s[2], s[3]]))
                        .collect();
                    heard(Ok(&samples));
                }
            }
            _ => bail!("message {kind}"),
        }
        Ok(())
    }

    /// The extension is gone: the owner or the system ended it.
    fn lose(&mut self) {
        self.socket = None;
        (self.waits, self.encodes) = (false, false);
        if let Some(mut running) = self.running.take() {
            (running.output)(Err(Error::msg(End::Stopped)));
        }
        if let Some((_, mut heard)) = self.heard.take() {
            heard(Err(Error::msg(End::Stopped)));
        }
    }
}

/// Puts a start code where the size of each NAL unit was.
fn start_codes(mut data: &[u8]) -> Result<Vec<u8>> {
    let mut units = Vec::with_capacity(data.len() + 16);
    while data.len() >= 4 {
        let size = data.get_u32() as usize;
        let unit = data.get(..size).context("a NAL unit that is cut off")?;
        units.extend([0, 0, 0, 1]);
        units.extend(unit);
        data.advance(size);
    }
    Ok(units)
}

struct Shared {
    state: Mutex<State>,
    changed: Condvar,
}

impl Shared {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// The system runs one broadcast at a time, so one after the other is enough.
    fn accept(&self, listener: &UnixListener) {
        for socket in listener.incoming() {
            let Ok(socket) = socket else {
                sleep(Duration::from_secs(1));
                continue;
            };
            let _ = self.read(socket);
            self.state().lose();
            self.changed.notify_all();
        }
    }

    fn read(&self, mut socket: UnixStream) -> Result<()> {
        self.state().socket = Some(socket.try_clone()?);
        self.changed.notify_all();
        let mut data = Vec::new();
        loop {
            let mut header = [0; 5];
            socket.read_exact(&mut header)?;
            let size = (&header[1..]).get_u32() as usize;
            ensure!(size <= MAX_MESSAGE, "message of {size} bytes");
            data.resize(size, 0);
            socket.read_exact(&mut data)?;
            self.state().take(header[0], &data)?;
            self.changed.notify_all();
        }
    }

    /// The state once it is as wanted, or None when `within` is over.
    fn wait(
        &self,
        within: Duration,
        until: impl Fn(&State) -> bool,
    ) -> Option<MutexGuard<'_, State>> {
        let waiting = self
            .changed
            .wait_timeout_while(self.state(), within, |state| !until(state));
        let (state, timeout) = waiting.unwrap_or_else(PoisonError::into_inner);
        (!timeout.timed_out()).then_some(state)
    }

    /// Asks for one picture after the other, when the link is ready for it.
    fn pace(&self, id: u64, settings: &Settings, ready: &Ready) {
        let interval = Duration::from_secs(1) / settings.fps.max(1);
        let mut next = Instant::now();
        loop {
            // Often enough to end soon after the capture did.
            let Some(state) = self.wait(Duration::from_secs(1), |s| {
                !s.is_running(id) || s.waits && !s.encodes
            }) else {
                continue;
            };
            if !state.is_running(id) {
                return;
            }
            drop(state);
            sleep(next.saturating_duration_since(Instant::now()));
            while !ready() {
                if !self.state().is_running(id) {
                    return;
                }
                sleep(POLL);
            }
            let mut state = self.state();
            if !state.is_running(id) {
                return;
            }
            (state.waits, state.encodes) = (false, true);
            state.tell([GO, 0, 0, 0]);
            // A picture that came late does not make the next one late too.
            next = (next + interval).max(Instant::now());
        }
    }
}

/// What this device shares, from now on until the app ends.
#[derive(Clone)]
pub struct Broadcast {
    shared: Arc<Shared>,
    pick: Pick,
}

impl Broadcast {
    pub fn open(path: &Path, size: (u16, u16), pick: Pick) -> Result<Self> {
        match std::fs::remove_file(path) {
            Err(error) if error.kind() != ErrorKind::NotFound => return Err(error.into()),
            _ => {}
        }
        let listener = UnixListener::bind(path)?;
        let shared = Arc::new(Shared {
            state: Mutex::new(State {
                size,
                ..State::default()
            }),
            changed: Condvar::new(),
        });
        let accepting = shared.clone();
        std::thread::Builder::new()
            .name("broadcast".into())
            .spawn(move || accepting.accept(&listener))?;
        Ok(Self { shared, pick })
    }

    /// The name ends with how the picture is turned, which a Bluetooth finger has to know.
    pub fn displays(&self) -> Vec<Display> {
        let state = self.shared.state();
        vec![Display {
            id: "screen".into(),
            name: format!("Screen {}", u16::from(state.turns) * 90),
            width: state.size.0.into(),
            height: state.size.1.into(),
            primary: true,
        }]
    }

    pub fn capture(&self, settings: Settings, ready: Ready, output: Sink) -> Result<Capture> {
        let mut state = self.shared.state();
        state.last += 1;
        let id = state.last;
        state.running = Some(Running {
            id,
            output,
            sets: Vec::new(),
        });
        let asks = state.socket.is_none();
        drop(state);
        let capture = Capture(self.clone(), id);
        let (shared, pick) = (self.shared.clone(), self.pick);
        let work = move || {
            let end = if asks && !pick() {
                End::NotInFront
            } else {
                let started = shared.wait(PATIENCE, |s| !s.is_running(id) || s.socket.is_some());
                if let Some(mut state) = started {
                    if state.is_running(id) {
                        let Settings {
                            max_size,
                            fps,
                            bits_per_second,
                            ..
                        } = settings;
                        state.tell([START, max_size, fps, bits_per_second]);
                    }
                    drop(state);
                    return shared.pace(id, &settings, &ready);
                }
                End::Stopped
            };
            if let Some(mut running) = shared.state().running.take_if(|r| r.id == id) {
                (running.output)(Err(Error::msg(end)));
            }
        };
        std::thread::Builder::new()
            .name("capture".into())
            .spawn(work)?;
        Ok(capture)
    }

    /// Hears what plays while a broadcast runs.
    pub fn listen(&self, heard: Heard) -> Listener {
        let mut state = self.shared.state();
        state.last += 1;
        let id = state.last;
        state.heard = Some((id, heard));
        state.tell([LISTEN, 1, 0, 0]);
        Listener(self.clone(), id)
    }

    fn finish_unless_used(&self, id: u64) {
        sleep(PATIENCE);
        let mut state = self.shared.state();
        if state.running.is_none() && state.last == id {
            state.tell([FINISH, 0, 0, 0]);
        }
    }
}

/// Ends when dropped. The broadcast stays a while, or every change of the picture's size would ask
/// the owner again.
pub struct Capture(Broadcast, u64);

impl Capture {
    pub fn control(&self, control: Control) {
        let mut state = self.0.shared.state();
        if state.is_running(self.1) {
            state.tell(match control {
                Control::Keyframe => [KEYFRAME, 0, 0, 0],
                Control::Bitrate(bits) => [BITRATE, bits, 0, 0],
            });
        }
    }
}

impl Drop for Capture {
    fn drop(&mut self) {
        let mut state = self.0.shared.state();
        state.running.take_if(|r| r.id == self.1);
        self.0.shared.changed.notify_all();
        if state.socket.is_some() {
            state.last += 1;
            let (broadcast, id) = (self.0.clone(), state.last);
            let work = move || broadcast.finish_unless_used(id);
            let _ = std::thread::Builder::new().name("rest".into()).spawn(work);
        }
    }
}

pub struct Listener(Broadcast, u64);

impl Drop for Listener {
    fn drop(&mut self) {
        let mut state = self.0.shared.state();
        if state.heard.take_if(|(id, _)| *id == self.1).is_some() {
            state.tell([LISTEN, 0, 0, 0]);
        }
    }
}

static BROADCAST: OnceLock<Broadcast> = OnceLock::new();

/// Fails when the tool that installed the app left the extension out.
pub fn broadcast() -> Result<&'static Broadcast> {
    BROADCAST.get().context(
        "The app was installed there without its app extension. Install it again and keep the app extensions. \
         แอปบนเครื่องนั้นถูกติดตั้งโดยไม่มีส่วนขยาย ให้ติดตั้งใหม่แล้วเลือกเก็บส่วนขยาย (App Extensions) ไว้",
    )
}

/// From the app when it starts. `path` is where the extension looks for the socket, the size is that
/// of the screen until there is a picture. False when it cannot listen there.
///
/// # Safety
/// `path` ends with a zero.
#[cfg(target_os = "ios")]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zl_broadcast_open(
    path: *const std::ffi::c_char,
    width: u16,
    height: u16,
    pick: Pick,
) -> bool {
    use std::os::unix::ffi::OsStrExt;
    if BROADCAST.get().is_some() {
        return true;
    }
    // SAFETY: the caller promises it.
    let path = unsafe { std::ffi::CStr::from_ptr(path) };
    let path = Path::new(std::ffi::OsStr::from_bytes(path.to_bytes()));
    let opened = Broadcast::open(path, (width, height), pick);
    opened.is_ok_and(|broadcast| BROADCAST.set(broadcast).is_ok())
}

#[cfg(test)]
#[path = "broadcast_tests.rs"]
mod tests;
