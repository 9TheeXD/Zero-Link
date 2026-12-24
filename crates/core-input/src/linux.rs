//! uinput, below the desktop, so it works on Wayland and X11 alike.
mod clipboard;
pub mod outputs;
pub mod pad;
mod touch;

use crate::{Button, Finger, Pen, inject::Press, keys::KEYS};
use anyhow::{Context, Result, bail};
use clipboard::Clipboard;
use evdev::{
    AbsInfo, AbsoluteAxisCode, AttributeSet, EventType, InputEvent, KeyCode, RelativeAxisCode,
    UinputAbsSetup, uinput::VirtualDevice,
};
use std::{
    io::ErrorKind,
    time::{Duration, Instant},
};

pub struct Os {
    /// Keyboard and mouse. The desktop applies its own pointer acceleration to its moves; uinput
    /// has no say in that.
    device: VirtualDevice,
    /// Its axes span the whole desktop, all displays together.
    pointer: VirtualDevice,
    /// In 1/120 of a notch, what has not made a whole one yet.
    notches: (i32, i32),
    /// When they were read, too.
    outputs: (Option<Instant>, Vec<outputs::Output>),
    /// Seen by whoever sends the input, and whether the pointer was brought there.
    shown: (String, bool),
    clipboard: Clipboard,
    touch: touch::Touch,
    pen: touch::Stylus,
}

/// How long a display that was moved or plugged in may go unnoticed.
const LAYOUT_AGE: Duration = Duration::from_secs(1);

impl Os {
    pub fn new() -> Result<Self> {
        let mut keys: AttributeSet<_> = KEYS.iter().map(|key| KeyCode(key.2)).collect();
        for button in [
            Button::Left,
            Button::Right,
            Button::Middle,
            Button::Back,
            Button::Forward,
        ] {
            keys.insert(button_code(button));
        }
        let device = builder()?
            .name("Zero Link keyboard and mouse")
            .with_keys(&keys)?
            .with_relative_axes(&AttributeSet::from_iter([
                RelativeAxisCode::REL_X,
                RelativeAxisCode::REL_Y,
                RelativeAxisCode::REL_WHEEL,
                RelativeAxisCode::REL_HWHEEL,
                RelativeAxisCode::REL_WHEEL_HI_RES,
                RelativeAxisCode::REL_HWHEEL_HI_RES,
            ]))?
            .build()?;
        let axis = |code| UinputAbsSetup::new(code, AbsInfo::new(0, 0, 65535, 0, 0, 0));
        let pointer = builder()?
            .name("Zero Link pointer")
            // Never pressed: udev only takes it for a mouse if it has a button.
            .with_keys(&AttributeSet::from_iter([KeyCode::BTN_LEFT]))?
            .with_absolute_axis(&axis(AbsoluteAxisCode::ABS_X))?
            .with_absolute_axis(&axis(AbsoluteAxisCode::ABS_Y))?
            .build()?;
        Ok(Self {
            device,
            pointer,
            notches: (0, 0),
            outputs: (None, Vec::new()),
            shown: (String::new(), true),
            clipboard: Clipboard::default(),
            touch: Default::default(),
            pen: Default::default(),
        })
    }

    pub fn show(&mut self, display: &str) {
        if self.shown.0 != display {
            self.shown = (display.into(), false);
        }
    }

    /// Once for each display, because Wayland does not tell where the pointer is.
    pub fn enter(&mut self) -> Result<()> {
        if !std::mem::replace(&mut self.shown.1, true) && self.read_outputs()?.len() > 1 {
            let display = self.shown.0.clone();
            self.move_to(&display, 32768, 32768)?;
        }
        Ok(())
    }

    pub fn move_by(&mut self, dx: i32, dy: i32) -> Result<()> {
        self.relative(&[(RelativeAxisCode::REL_X, dx), (RelativeAxisCode::REL_Y, dy)])
    }

    pub fn move_to(&mut self, display: &str, x: u16, y: u16) -> Result<()> {
        let (x, y) = outputs::position(self.read_outputs()?, display, x, y)?;
        self.shown.1 |= self.shown.0 == display;
        self.point(x, y)
    }

    pub fn touch(&mut self, display: &str, fingers: &[Finger]) -> Result<()> {
        let mut at = Vec::with_capacity(fingers.len());
        for finger in fingers {
            let place = outputs::position(self.read_outputs()?, display, finger.x, finger.y)?;
            at.push((finger.id, place));
        }
        self.touch.set(&at)
    }

    pub fn pen(&mut self, display: &str, pen: Option<Pen>) -> Result<()> {
        let at = match pen {
            Some(pen) => Some((
                pen,
                outputs::position(self.read_outputs()?, display, pen.x, pen.y)?,
            )),
            None => None,
        };
        self.pen.set(at)
    }

    fn read_outputs(&mut self) -> Result<&[outputs::Output]> {
        if self
            .outputs
            .0
            .is_none_or(|read| read.elapsed() > LAYOUT_AGE)
        {
            self.outputs = (Some(Instant::now()), outputs::list()?);
        }
        Ok(&self.outputs.1)
    }

    fn point(&mut self, x: i32, y: i32) -> Result<()> {
        let axis = |code: AbsoluteAxisCode, at| InputEvent::new(EventType::ABSOLUTE.0, code.0, at);
        self.pointer.emit(&[
            axis(AbsoluteAxisCode::ABS_X, x),
            axis(AbsoluteAxisCode::ABS_Y, y),
        ])?;
        Ok(())
    }

    pub fn scroll(&mut self, dx: i32, dy: i32) -> Result<()> {
        let dy = -dy;
        let (x, y) = (self.notches.0 + dx % 120, self.notches.1 + dy % 120);
        self.notches = (x % 120, y % 120);
        self.relative(&[
            (RelativeAxisCode::REL_HWHEEL_HI_RES, dx),
            (RelativeAxisCode::REL_WHEEL_HI_RES, dy),
            (RelativeAxisCode::REL_HWHEEL, dx / 120 + x / 120),
            (RelativeAxisCode::REL_WHEEL, dy / 120 + y / 120),
        ])
    }

    fn relative(&mut self, moves: &[(RelativeAxisCode, i32)]) -> Result<()> {
        let moves = moves.iter().filter(|(_, by)| *by != 0);
        let events: Vec<_> = moves
            .map(|(code, by)| InputEvent::new(EventType::RELATIVE.0, code.0, *by))
            .collect();
        Ok(self.device.emit(&events)?)
    }

    pub fn press(&mut self, press: Press, down: bool) -> Result<()> {
        self.clipboard.settle();
        let code = match press {
            Press::Button(button) => button_code(button),
            Press::Key(key) => KeyCode(key.evdev),
        };
        key(&mut self.device, code, down)
    }

    pub fn text(&mut self, text: &str) -> Result<()> {
        // Not Ctrl+V: this one pastes in terminals too, and no layout moves these keys.
        self.clipboard.paste(text, || {
            for (code, down) in [
                (KeyCode::KEY_LEFTSHIFT, true),
                (KeyCode::KEY_INSERT, true),
                (KeyCode::KEY_INSERT, false),
                (KeyCode::KEY_LEFTSHIFT, false),
            ] {
                key(&mut self.device, code, down)?;
            }
            Ok(())
        })
    }
}

fn key(device: &mut VirtualDevice, code: KeyCode, down: bool) -> Result<()> {
    let event = InputEvent::new(EventType::KEY.0, code.0, down.into());
    Ok(device.emit(&[event])?)
}

fn button_code(button: Button) -> KeyCode {
    match button {
        Button::Left => KeyCode::BTN_LEFT,
        Button::Right => KeyCode::BTN_RIGHT,
        Button::Middle => KeyCode::BTN_MIDDLE,
        Button::Back => KeyCode::BTN_SIDE,
        Button::Forward => KeyCode::BTN_EXTRA,
    }
}

fn builder() -> Result<evdev::uinput::VirtualDeviceBuilder<'static>> {
    match VirtualDevice::builder() {
        Err(error) if error.kind() == ErrorKind::PermissionDenied => bail!(
            "no permission for /dev/uinput: install the udev rule 70-zero-link-uinput.rules (KERNEL==\"uinput\", TAG+=\"uaccess\"), then log in again"
        ),
        Err(error) if error.kind() == ErrorKind::NotFound => {
            bail!("no /dev/uinput: load the kernel module with `modprobe uinput`")
        }
        result => result.context("open /dev/uinput"),
    }
}

#[cfg(test)]
pub mod tests {
    use crate::{Button, Injector, Input};
    use anyhow::Result;
    use evdev::{Device, EventType, KeyCode, RelativeAxisCode, uinput::VirtualDevice};
    use std::{sync::Arc, time::Duration};

    #[test]
    #[ignore = "needs /dev/uinput and /dev/input"]
    fn uinput() -> Result<()> {
        let mut injector = Injector::new(Arc::new(|_, _, _| {}))?;
        let mut device = open(&mut injector.os.device)?;
        let mut pointer = open(&mut injector.os.pointer)?;
        assert_eq!(pointer.name(), Some("Zero Link pointer"));

        let button = |down| Input::Button {
            button: Button::Back,
            down,
        };
        let ctrl = Input::Key {
            usage: 0xe4,
            down: true,
        };
        for input in [
            Input::Move { dx: 1.5, dy: -0.5 },
            Input::Move { dx: 1.5, dy: -0.5 },
            Input::Scroll { dx: 0.0, dy: 0.75 },
            Input::Scroll { dx: 0.0, dy: 0.75 },
            button(true),
            button(false),
            ctrl,
        ] {
            injector.apply(input)?;
        }
        let rel = |code: RelativeAxisCode, by| (EventType::RELATIVE, code.0, by);
        let key = |code: KeyCode, down| (EventType::KEY, code.0, down);
        let expected = [
            rel(RelativeAxisCode::REL_X, 1),
            rel(RelativeAxisCode::REL_X, 2),
            rel(RelativeAxisCode::REL_Y, -1),
            rel(RelativeAxisCode::REL_WHEEL_HI_RES, -90),
            rel(RelativeAxisCode::REL_WHEEL_HI_RES, -90),
            rel(RelativeAxisCode::REL_WHEEL, -1),
            key(KeyCode::BTN_SIDE, 1),
            key(KeyCode::BTN_SIDE, 0),
            key(KeyCode::KEY_RIGHTCTRL, 1),
        ];
        assert_eq!(read(&mut device, expected.len())?, expected);

        injector.os.point(0, 65535)?;
        assert_eq!(read(&mut pointer, 1)?, [(EventType::ABSOLUTE, 1, 65535)]);

        injector.apply(Input::ReleaseAll)?;
        assert_eq!(read(&mut device, 1)?, [key(KeyCode::KEY_RIGHTCTRL, 0)]);
        Ok(())
    }

    pub fn open(device: &mut VirtualDevice) -> Result<Device> {
        let node = device.enumerate_dev_nodes_blocking()?.next().unwrap()?;
        // udev sets the permissions a moment after the node appears.
        std::thread::sleep(Duration::from_millis(500));
        Ok(Device::open(node)?)
    }

    pub fn read(device: &mut Device, count: usize) -> Result<Vec<(EventType, u16, i32)>> {
        let mut events = Vec::new();
        while events.len() < count {
            let new = device.fetch_events()?;
            events.extend(
                new.filter(|event| event.event_type() != EventType::SYNCHRONIZATION)
                    .map(|event| (event.event_type(), event.code(), event.value())),
            );
        }
        Ok(events)
    }
}
