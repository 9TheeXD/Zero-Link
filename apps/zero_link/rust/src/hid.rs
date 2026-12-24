//! Taps and types on an iPhone or iPad, which lets no app do that but takes a Bluetooth mouse,
//! keyboard and touch screen: this device becomes one. This file makes the reports out of the input
//! that the link would carry elsewhere, and each system has its own way to send them.
#![cfg_attr(
    not(any(windows, target_os = "linux")),
    allow(dead_code, reason = "Android and iOS need less of it")
)]
use anyhow::Result;
use core_input::{Button, Coalescer, Input};
use std::sync::{mpsc, Arc, Mutex, MutexGuard, PoisonError};
use std::thread::sleep;
use std::time::{Duration, Instant};
use tokio::sync::oneshot;

#[cfg(target_os = "linux")]
mod linux;
#[cfg(test)]
mod tests;
#[cfg(windows)]
mod windows;

/// The numbers of the reports, all from here to the iPhone.
pub const TOUCH: u8 = 1;
pub const HOME: u8 = 2;
pub const KEYS: u8 = 3;
pub const TEXT: u8 = 4;
pub const POINTER: u8 = 5;
/// Their sizes in bytes.
pub const REPORTS: [(u8, usize); 5] = [(TOUCH, 31), (HOME, 2), (KEYS, 8), (TEXT, 2), (POINTER, 7)];

/// One finger of a touch screen: whether it touches, which one it is, and where, 0 to 10000.
const FINGER: &[u8] = &[
    0x05, 0x0d, 0x09, 0x22, 0xa1, 0x02, // Finger, logical collection
    0x09, 0x42, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x01, 0x81, 0x02, // tip switch
    0x75, 0x07, 0x81, 0x03, // padding
    0x09, 0x51, 0x26, 0xff, 0x00, 0x75, 0x08, 0x81, 0x02, // contact identifier
    0x05, 0x01, 0x26, 0x10, 0x27, 0x75, 0x10, // generic desktop, 16 bits
    0x09, 0x30, 0x81, 0x02, 0x09, 0x31, 0x81, 0x02, // X and Y
    0xc0,
];

/// What this device tells it is. iOS keeps it: pair again after a change.
pub fn report_map() -> Vec<u8> {
    let mut map = vec![0x05, 0x0d, 0x09, 0x04, 0xa1, 0x01, 0x85, TOUCH];
    for _ in 0..5 {
        map.extend(FINGER);
    }
    #[rustfmt::skip]
    map.extend([
        // Contact count.
        0x05, 0x0d, 0x09, 0x54, 0x25, 0x05, 0x75, 0x08, 0x95, 0x01, 0x81, 0x02, 0xc0,
        // Consumer control: one usage of 16 bits.
        0x05, 0x0c, 0x09, 0x01, 0xa1, 0x01, 0x85, HOME, 0x15, 0x00, 0x26, 0xff, 0x03, 0x19, 0x00,
        0x2a, 0xff, 0x03, 0x75, 0x10, 0x95, 0x01, 0x81, 0x00, 0xc0,
        // Keyboard: eight modifiers, an empty byte, six keys.
        0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0x85, KEYS, 0x05, 0x07, 0x19, 0xe0, 0x29, 0xe7,
        0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x08, 0x81, 0x02, 0x95, 0x01, 0x75, 0x08, 0x81, 0x01,
        0x95, 0x06, 0x75, 0x08, 0x26, 0xe7, 0x00, 0x19, 0x00, 0x29, 0xe7, 0x81, 0x00, 0xc0,
        // Keyboard of the Unicode page: one UTF-16 unit.
        0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0x85, TEXT, 0x05, 0x10, 0x15, 0x00,
        0x27, 0xff, 0xff, 0x00, 0x00, 0x19, 0x00, 0x2a, 0xff, 0xff, 0x75, 0x10, 0x95, 0x01, 0x81, 0x00, 0xc0,
        // Mouse: buttons, X and Y of 16 bits, wheel and sideways wheel of 8.
        0x05, 0x01, 0x09, 0x02, 0xa1, 0x01, 0x85, POINTER, 0x09, 0x01, 0xa1, 0x00,
        0x05, 0x09, 0x19, 0x01, 0x29, 0x03, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x03, 0x81, 0x02,
        0x75, 0x05, 0x95, 0x01, 0x81, 0x03,
        0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x16, 0x01, 0x80, 0x26, 0xff, 0x7f, 0x75, 0x10, 0x95, 0x02, 0x81, 0x06,
        0x09, 0x38, 0x15, 0x81, 0x25, 0x7f, 0x75, 0x08, 0x95, 0x01, 0x81, 0x06,
        0x05, 0x0c, 0x0a, 0x38, 0x02, 0x81, 0x06, 0xc0, 0xc0,
    ]);
    map
}

/// The least time that iOS takes for a touch, for a long one, and for a button.
const TAP: Duration = Duration::from_millis(45);
const LONG: Duration = Duration::from_millis(600);
const PRESS: Duration = Duration::from_millis(100);
/// Reports closer to each other than this get lost.
const PACE: Duration = Duration::from_millis(10);
/// A finger that scrolls lifts when the wheel stood still for so long.
const STILL: Duration = Duration::from_millis(100);
/// How far one notch of a wheel scrolls, and how far a finger moves before iOS believes it. Points.
const NOTCH: f32 = 60.0;
const SLOP: f32 = 12.0;
/// The home button, as consumer usage.
const MENU: u16 = 0x40;
const LEFT_GUI: u8 = 0xe3;

/// What the other device shows, and how it takes a click.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    /// Quarter turns to the right that its picture was turned to stand upright.
    pub turns: u8,
    /// Of its display, in pixels.
    pub width: u32,
    pub height: u32,
    /// As a finger on its screen, else as a mouse.
    pub touch: bool,
}

impl Place {
    /// The size in points. An iPhone has three pixels in one, an iPad two.
    fn points(&self) -> (f32, f32) {
        let (width, height) = (self.width.max(1) as f32, self.height.max(1) as f32);
        let phone = width.min(height) / width.max(height) < 0.6;
        let scale = if phone { 3.0 } else { 2.0 };
        (width / scale, height / scale)
    }
}

/// One report, and how long the one before it stays.
#[derive(Clone, Debug, PartialEq)]
pub struct Report {
    pub after: Duration,
    pub id: u8,
    pub data: Vec<u8>,
}

fn report(after: Duration, id: u8, data: Vec<u8>) -> Report {
    Report { after, id, data }
}

/// What is held and where, from one input to the next.
#[derive(Default)]
struct Hands {
    /// 0 to 1, across and down the upright picture.
    at: (f32, f32),
    /// Since when a finger touches, and how long it has to.
    finger: Option<(Instant, Duration)>,
    /// Where a finger scrolls, and since when it is still.
    scroll: Option<((f32, f32), Instant)>,
    turns: u8,
    modifiers: u8,
    keys: Vec<u8>,
    /// The Windows key is down and nothing else was pressed since.
    alone: bool,
    buttons: u8,
    /// Parts of a step that a report cannot carry: across, down, wheel, sideways wheel.
    left: [f32; 4],
}

impl Hands {
    fn take(&mut self, input: Input, place: &Place, now: Instant) -> Vec<Report> {
        let mut out = Vec::new();
        self.turns = place.turns;
        if !matches!(input, Input::Scroll { .. }) {
            self.end_scroll(&mut out);
        }
        match input {
            Input::Move { dx, dy } => {
                let size = (place.width.max(1) as f32, place.height.max(1) as f32);
                let points = place.points();
                let to = (self.at.0 + dx / size.0, self.at.1 + dy / size.1);
                self.at = (to.0.clamp(0.0, 1.0), to.1.clamp(0.0, 1.0));
                if place.touch {
                    self.drag(&mut out);
                } else {
                    let step = (dx * points.0 / size.0, dy * points.1 / size.1);
                    self.point(&mut out, [step.0, step.1, 0.0, 0.0]);
                }
            }
            Input::MoveTo { x, y, .. } => {
                let to = (f32::from(x) / 65535.0, f32::from(y) / 65535.0);
                let from = std::mem::replace(&mut self.at, to);
                if place.touch {
                    self.drag(&mut out);
                } else {
                    // iOS moves its pointer by more or less than told, so the two drift apart until
                    // both are pushed against the same edge.
                    let step = |from: f32, to: f32, size: f32| match to {
                        0.0 => -size,
                        1.0 => size,
                        to => (to - from) * size,
                    };
                    let points = place.points();
                    let across = step(from.0, to.0, points.0);
                    let down = step(from.1, to.1, points.1);
                    self.point(&mut out, [across, down, 0.0, 0.0]);
                }
            }
            Input::Button { button, down } if place.touch => match (button, down) {
                (Button::Left | Button::Right, true) if self.finger.is_none() => {
                    let hold = if button == Button::Right { LONG } else { TAP };
                    self.finger = Some((now, hold));
                    out.push(self.contact(self.at, true));
                }
                (Button::Left | Button::Right, false) => self.lift(&mut out, now),
                _ => {}
            },
            Input::Button { button, down } => {
                let bit = match button {
                    Button::Left => 1,
                    Button::Right => 2,
                    Button::Middle => 4,
                    Button::Back | Button::Forward => return out,
                };
                self.buttons = self.buttons & !bit | if down { bit } else { 0 };
                self.point(&mut out, [0.0; 4]);
            }
            Input::Scroll { dx, dy } if place.touch => self.scroll(&mut out, dx, dy, place, now),
            Input::Scroll { dx, dy } => self.point(&mut out, [0.0, 0.0, -dy, dx]),
            Input::Key { usage, down } => self.key(&mut out, usage, down),
            Input::Text(text) => {
                for unit in text.chars().filter(|c| !c.is_control()).flat_map(utf16) {
                    out.push(report(PACE, TEXT, unit.to_le_bytes().into()));
                    // Or two of the same would be one.
                    out.push(report(PACE, TEXT, vec![0; 2]));
                }
            }
            Input::ReleaseAll => {
                self.lift(&mut out, now);
                self.alone = false;
                if self.modifiers != 0 || !self.keys.is_empty() {
                    self.modifiers = 0;
                    self.keys.clear();
                    out.push(self.keyboard());
                }
                if self.buttons != 0 {
                    self.buttons = 0;
                    self.point(&mut out, [0.0; 4]);
                }
            }
            // Never offered for an iPhone.
            Input::Touch { .. } | Input::Pen { .. } | Input::Pad { .. } => {}
        }
        out
    }

    /// While nothing comes.
    fn rest(&mut self, now: Instant) -> Vec<Report> {
        let mut out = Vec::new();
        if self
            .scroll
            .is_some_and(|(_, since)| now.duration_since(since) >= STILL)
        {
            self.end_scroll(&mut out);
        }
        out
    }

    /// iOS counts across and down the panel, however the device is held.
    fn contact(&self, (x, y): (f32, f32), touches: bool) -> Report {
        let (x, y) = match self.turns {
            1 => (y, 1.0 - x),
            2 => (1.0 - x, 1.0 - y),
            3 => (1.0 - y, x),
            _ => (x, y),
        };
        let mut data = vec![0; 31];
        data[0] = touches.into();
        for (at, part) in [(2, x), (4, y)] {
            let part = (part * 10000.0).round() as u16;
            data[at..at + 2].copy_from_slice(&part.to_le_bytes());
        }
        data[30] = 1;
        report(PACE, TOUCH, data)
    }

    fn drag(&self, out: &mut Vec<Report>) {
        if self.finger.is_some() {
            out.push(self.contact(self.at, true));
        }
    }

    fn lift(&mut self, out: &mut Vec<Report>, now: Instant) {
        if let Some((since, hold)) = self.finger.take() {
            let left = hold.saturating_sub(now.duration_since(since));
            self.leave(out, self.at, left);
        }
    }

    /// Where it touched last, or iOS takes it for a jump to the corner.
    fn leave(&self, out: &mut Vec<Report>, at: (f32, f32), after: Duration) {
        let mut lifted = self.contact(at, false);
        lifted.after = after.max(PACE);
        out.push(lifted);
        out.push(report(PACE, TOUCH, vec![0; 31]));
    }

    /// A finger takes what is under it along, which goes the other way than a wheel.
    fn scroll(&mut self, out: &mut Vec<Report>, dx: f32, dy: f32, place: &Place, now: Instant) {
        if self.finger.is_some() || dx == 0.0 && dy == 0.0 {
            return;
        }
        let points = place.points();
        let mut far = (-dx * NOTCH / points.0, -dy * NOTCH / points.1);
        let (mut x, mut y) = match self.scroll {
            Some((at, _)) => at,
            None => {
                // Away from the edges, where a swipe goes home or opens the notifications.
                let start = (self.at.0.clamp(0.15, 0.85), self.at.1.clamp(0.15, 0.85));
                out.push(self.contact(start, true));
                // One that hardly moves would be a tap.
                far.0 += sign(dx) * -SLOP / points.0;
                far.1 += sign(dy) * -SLOP / points.1;
                start
            }
        };
        (x, y) = (x + far.0, y + far.1);
        let at = (x.clamp(0.05, 0.95), y.clamp(0.05, 0.95));
        out.push(self.contact(at, true));
        self.scroll = Some((at, now));
        // No more room. The next notch starts a new swipe.
        if at != (x, y) {
            self.end_scroll(out);
        }
    }

    fn end_scroll(&mut self, out: &mut Vec<Report>) {
        if let Some((at, _)) = self.scroll.take() {
            // Resting before it lifts, so that nothing glides on.
            self.leave(out, at, TAP);
        }
    }

    /// As many reports as a step this long needs.
    fn point(&mut self, out: &mut Vec<Report>, step: [f32; 4]) {
        for (left, step) in self.left.iter_mut().zip(step) {
            *left = (*left + step).clamp(-9999.0, 9999.0);
        }
        loop {
            let [x, y, wheel, pan] = self.left;
            let (x, y) = (x.round(), y.round());
            let (wheel, pan) = (
                wheel.trunc().clamp(-127.0, 127.0),
                pan.trunc().clamp(-127.0, 127.0),
            );
            for (left, gone) in self.left.iter_mut().zip([x, y, wheel, pan]) {
                *left -= gone;
            }
            let still = [x, y, wheel, pan] == [0.0; 4];
            if still && step != [0.0; 4] {
                return;
            }
            let ([x0, x1], [y0, y1]) = ((x as i16).to_le_bytes(), (y as i16).to_le_bytes());
            let data = vec![
                self.buttons,
                x0,
                x1,
                y0,
                y1,
                wheel as i8 as u8,
                pan as i8 as u8,
            ];
            out.push(report(PACE, POINTER, data));
            if still {
                return;
            }
        }
    }

    fn keyboard(&self) -> Report {
        let mut data = vec![self.modifiers, 0];
        data.extend(&self.keys);
        data.resize(8, 0);
        report(PACE, KEYS, data)
    }

    fn key(&mut self, out: &mut Vec<Report>, usage: u16, down: bool) {
        let Ok(usage @ 0x04..=0xe7) = u8::try_from(usage) else {
            return;
        };
        let home = !down && usage == LEFT_GUI && self.alone;
        self.alone = down && usage == LEFT_GUI && self.modifiers == 0 && self.keys.is_empty();
        if usage >= 0xe0 {
            let bit = 1 << (usage - 0xe0);
            self.modifiers = self.modifiers & !bit | if down { bit } else { 0 };
        } else if !down {
            self.keys.retain(|key| *key != usage);
        } else if !self.keys.contains(&usage) && self.keys.len() < 6 {
            self.keys.push(usage);
        }
        out.push(self.keyboard());
        // As on Android, where it is the home button too.
        if home {
            out.push(report(PACE, HOME, MENU.to_le_bytes().into()));
            out.push(report(PRESS, HOME, vec![0; 2]));
        }
    }
}

fn sign(number: f32) -> f32 {
    if number == 0.0 {
        0.0
    } else {
        number.signum()
    }
}

fn utf16(letter: char) -> impl Iterator<Item = u16> {
    let mut units = [0; 2];
    let count = letter.encode_utf16(&mut units).len();
    units.into_iter().take(count)
}

#[derive(Clone, Debug, PartialEq)]
pub enum Status {
    /// The other device can find this one in its settings, under this name.
    Waiting(String),
    /// It wants to pair and shows this number, if any. `answer` says whether it may.
    #[cfg_attr(windows, allow(dead_code))] // Windows asks by itself
    Asks(Option<String>),
    /// With the device of this name.
    Connected(String),
    /// The last one, with what the system says about it.
    Failed(Trouble, String),
}

impl Status {
    fn failed(error: &anyhow::Error) -> Self {
        let trouble = error.downcast_ref::<Trouble>().copied();
        Self::Failed(trouble.unwrap_or(Trouble::Other), format!("{error:#}"))
    }
}

/// As context of an error it tells the app what to say.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Trouble {
    /// Bluetooth is.
    Off,
    /// The owner did not allow it.
    #[cfg_attr(
        not(target_os = "android"),
        allow(dead_code, reason = "a computer does not ask")
    )]
    Refused,
    /// This device can't do it.
    Unsupported,
    Other,
}

impl std::fmt::Display for Trouble {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        f.write_str(match self {
            Self::Off => "Bluetooth is off",
            Self::Refused => "not allowed",
            Self::Unsupported => "not possible on this device",
            Self::Other => "it failed",
        })
    }
}

/// Sends one report to the connected device.
type Write = Box<dyn FnMut(u8, &[u8]) + Send>;

/// Between this file and what a system has for it.
pub struct Port {
    tell: Box<dyn Fn(Status) + Send + Sync>,
    write: Mutex<Option<Write>>,
    asked: Mutex<Option<oneshot::Sender<bool>>>,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Port {
    pub fn tell(&self, status: Status) {
        (self.tell)(status);
    }

    pub fn connect(&self, name: String, write: Write) {
        *lock(&self.write) = Some(write);
        self.tell(Status::Connected(name));
    }

    pub fn disconnect(&self) {
        *lock(&self.write) = None;
    }

    /// Whether the owner of this device lets another one pair.
    #[cfg(any(target_os = "linux", test))]
    async fn ask(&self, code: Option<String>) -> bool {
        let (sender, answer) = oneshot::channel();
        *lock(&self.asked) = Some(sender);
        self.tell(Status::Asks(code));
        answer.await.unwrap_or(false)
    }
}

/// While it lives, an iPhone can pair with this device and be used from here. One at a time.
pub struct Hid {
    port: Arc<Port>,
    queue: mpsc::Sender<(Input, Place)>,
    /// Dropped to end it.
    _stop: oneshot::Sender<()>,
}

/// Whether this system lets an app be a mouse and keyboard.
pub const SUPPORTED: bool = cfg!(any(windows, target_os = "linux", target_os = "android"));

impl Hid {
    pub fn start(tell: impl Fn(Status) + Send + Sync + 'static) -> Result<Self> {
        let port = Arc::new(Port {
            tell: Box::new(tell),
            write: Mutex::default(),
            asked: Mutex::default(),
        });
        let (queue, inputs) = mpsc::channel();
        let (stop, stopped) = oneshot::channel();
        let writes = port.clone();
        std::thread::Builder::new()
            .name("hid".into())
            .spawn(move || work(&inputs, |report| write(&writes, report)))?;
        #[cfg(target_os = "linux")]
        tokio::spawn(linux::run(port.clone(), stopped));
        #[cfg(windows)]
        tokio::spawn(windows::run(port.clone(), stopped));
        #[cfg(target_os = "android")]
        tokio::spawn(crate::android::run_hid(port.clone(), stopped));
        #[cfg(not(any(windows, target_os = "linux", target_os = "android")))]
        {
            drop(stopped);
            port.tell(Status::Failed(Trouble::Unsupported, String::new()));
        }
        Ok(Self {
            port,
            queue,
            _stop: stop,
        })
    }

    pub fn input(&self, input: Input, place: Place) {
        let _ = self.queue.send((input, place));
    }

    pub fn answer(&self, yes: bool) {
        if let Some(asked) = lock(&self.port.asked).take() {
            let _ = asked.send(yes);
        }
    }
}

fn write(port: &Port, report: &Report) {
    // Outside of the lock, or a system that says goodbye would wait.
    sleep(report.after);
    if let Some(write) = lock(&port.write).as_mut() {
        write(report.id, &report.data);
    }
}

/// Until the queue ends.
fn work(inputs: &mpsc::Receiver<(Input, Place)>, mut write: impl FnMut(&Report)) {
    let mut hands = Hands::default();
    let mut last = None;
    loop {
        // Only a finger that scrolls has something to do when nothing comes.
        let patience = hands.scroll.map_or(Duration::from_secs(3600), |_| STILL);
        let first = match inputs.recv_timeout(patience) {
            Ok(first) => Some(first),
            Err(mpsc::RecvTimeoutError::Timeout) => None,
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
        };
        let Some(first) = first else {
            hands.rest(Instant::now()).iter().for_each(&mut write);
            continue;
        };
        // A mouse is faster than Bluetooth, so what came meanwhile goes as one.
        let mut merged = Coalescer::default();
        // Never due by itself, so that it only merges.
        let epoch = Instant::now();
        merged.push(Input::Move { dx: 0.0, dy: 0.0 }, epoch);
        for (input, place) in std::iter::once(first).chain(inputs.try_iter()) {
            let ready = merged.push(input, epoch);
            for input in ready {
                let reports = hands.take(input, &place, Instant::now());
                reports.iter().for_each(&mut write);
            }
            last = Some(place);
        }
        if let Some(place) = &last {
            let later = epoch + Duration::from_secs(1);
            for input in merged.take_due(later) {
                let reports = hands.take(input, place, Instant::now());
                reports.iter().for_each(&mut write);
            }
        }
    }
    if let Some(place) = &last {
        let reports = hands.take(Input::ReleaseAll, place, Instant::now());
        reports.iter().for_each(&mut write);
    }
}
