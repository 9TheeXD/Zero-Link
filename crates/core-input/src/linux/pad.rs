//! An Xbox 360 controller, as the kernel's own driver for it shows one.
use super::builder;
use crate::Pad;
use anyhow::Result;
use evdev::{
    AbsInfo, AbsoluteAxisCode as Axis, AttributeSet, BusType, EventType, FFEffectCode,
    FFEffectKind, InputEvent, InputId, KeyCode, UInputCode, UinputAbsSetup, uinput::VirtualDevice,
};
use rustix::{
    event::{PollFd, PollFlags, Timespec, poll},
    io::Errno,
};
use std::{
    collections::HashMap,
    os::fd::AsFd,
    sync::{Arc, Mutex, PoisonError, Weak},
    time::{Duration, Instant},
};

/// By their bit in XInput. The d-pad is an axis.
const BUTTONS: [(u16, KeyCode); 11] = [
    (0x0010, KeyCode::BTN_START),
    (0x0020, KeyCode::BTN_SELECT),
    (0x0040, KeyCode::BTN_THUMBL),
    (0x0080, KeyCode::BTN_THUMBR),
    (0x0100, KeyCode::BTN_TL),
    (0x0200, KeyCode::BTN_TR),
    (0x0400, KeyCode::BTN_MODE),
    (0x1000, KeyCode::BTN_SOUTH),
    (0x2000, KeyCode::BTN_EAST),
    // X and Y, which the kernel names after the letter and not after the place.
    (0x4000, KeyCode::BTN_NORTH),
    (0x8000, KeyCode::BTN_WEST),
];

pub struct Controller(Arc<Mutex<VirtualDevice>>);

impl Controller {
    pub fn new(rumble: impl Fn(u8, u8) + Send + 'static) -> Result<Self> {
        let mut new = builder()?
            // Games know it by the ids; the name tells this app not to send it back.
            .name("Zero Link controller")
            .input_id(InputId::new(BusType::BUS_USB, 0x045e, 0x028e, 0x110))
            .with_keys(
                &BUTTONS
                    .iter()
                    .map(|(_, key)| *key)
                    .collect::<AttributeSet<_>>(),
            )?
            .with_ff(&AttributeSet::from_iter([FFEffectCode::FF_RUMBLE]))?
            .with_ff_effects_max(16);
        for (axis, min, max, fuzz, flat) in [
            (Axis::ABS_X, -32768, 32767, 16, 128),
            (Axis::ABS_Y, -32768, 32767, 16, 128),
            (Axis::ABS_RX, -32768, 32767, 16, 128),
            (Axis::ABS_RY, -32768, 32767, 16, 128),
            (Axis::ABS_Z, 0, 255, 0, 0),
            (Axis::ABS_RZ, 0, 255, 0, 0),
            (Axis::ABS_HAT0X, -1, 1, 0, 0),
            (Axis::ABS_HAT0Y, -1, 1, 0, 0),
        ] {
            let info = AbsInfo::new(0, min, max, fuzz, flat, 0);
            new = new.with_absolute_axis(&UinputAbsSetup::new(axis, info))?;
        }
        let device = new.build()?;
        let ready = device.as_fd().try_clone_to_owned()?;
        let device = Arc::new(Mutex::new(device));
        let weak = Arc::downgrade(&device);
        std::thread::Builder::new()
            .name("controller".into())
            .spawn(move || listen(&weak, ready.as_fd(), rumble))?;
        Ok(Self(device))
    }

    pub fn update(&mut self, pad: Pad) -> Result<()> {
        // The kernel passes on only what is new.
        let mut device = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        Ok(device.emit(&events(pad))?)
    }
}

fn events(pad: Pad) -> Vec<InputEvent> {
    let axis = |axis: Axis, at| InputEvent::new(EventType::ABSOLUTE.0, axis.0, at);
    let pressed = |bit: u16| i32::from(pad.buttons & bit != 0);
    // Down is positive here.
    let up = |y: i16| i32::from(!y);
    let mut events = vec![
        axis(Axis::ABS_X, pad.left.0.into()),
        axis(Axis::ABS_Y, up(pad.left.1)),
        axis(Axis::ABS_RX, pad.right.0.into()),
        axis(Axis::ABS_RY, up(pad.right.1)),
        axis(Axis::ABS_Z, pad.left_trigger.into()),
        axis(Axis::ABS_RZ, pad.right_trigger.into()),
        axis(Axis::ABS_HAT0Y, pressed(0x2) - pressed(0x1)),
        axis(Axis::ABS_HAT0X, pressed(0x8) - pressed(0x4)),
    ];
    events.extend(
        BUTTONS
            .iter()
            .map(|(bit, key)| InputEvent::new(EventType::KEY.0, key.0, pressed(*bit))),
    );
    events
}

/// Until the controller is gone.
fn listen(
    device: &Weak<Mutex<VirtualDevice>>,
    ready: std::os::fd::BorrowedFd,
    rumble: impl Fn(u8, u8),
) {
    let mut motors = Motors::default();
    let mut last = (0, 0);
    loop {
        let timeout = Timespec {
            tv_sec: 0,
            tv_nsec: 50_000_000,
        };
        match poll(&mut [PollFd::new(&ready, PollFlags::IN)], Some(&timeout)) {
            Ok(_) | Err(Errno::INTR) => {}
            Err(_) => return,
        }
        let Some(device) = device.upgrade() else {
            return;
        };
        let readable = poll(
            &mut [PollFd::new(&ready, PollFlags::IN)],
            Some(&Timespec::default()),
        );
        if readable.is_ok_and(|count| count > 0) {
            let mut device = device.lock().unwrap_or_else(PoisonError::into_inner);
            if motors.read(&mut device).is_err() {
                return;
            }
        }
        let now = motors.now(Instant::now());
        if now != last {
            rumble(now.0, now.1);
            last = now;
        }
    }
}

/// What the games uploaded and what of it runs until when.
#[derive(Default)]
struct Motors {
    /// Heavy, light, and for how long. No time means until it is stopped.
    effects: HashMap<u16, (u16, u16, Duration)>,
    running: HashMap<u16, Option<Instant>>,
}

impl Motors {
    fn read(&mut self, device: &mut VirtualDevice) -> std::io::Result<()> {
        let events: Vec<_> = device.fetch_events()?.collect();
        for event in events {
            match event.destructure() {
                evdev::EventSummary::UInput(event, UInputCode::UI_FF_UPLOAD, _) => {
                    let mut upload = device.process_ff_upload(event)?;
                    let effect = upload.effect();
                    let (heavy, light) = match effect.kind {
                        FFEffectKind::Rumble {
                            strong_magnitude,
                            weak_magnitude,
                        } => (strong_magnitude, weak_magnitude),
                        _ => (0, 0),
                    };
                    let length = Duration::from_millis(effect.replay.length.into());
                    let id = upload.effect_id() as u16;
                    self.effects.insert(id, (heavy, light, length));
                    upload.set_retval(0);
                }
                evdev::EventSummary::UInput(event, UInputCode::UI_FF_ERASE, _) => {
                    let mut erase = device.process_ff_erase(event)?;
                    let id = erase.effect_id() as u16;
                    self.effects.remove(&id);
                    self.running.remove(&id);
                    erase.set_retval(0);
                }
                evdev::EventSummary::ForceFeedback(_, effect, times) => {
                    self.play(effect.0, times, Instant::now());
                }
                _ => {}
            }
        }
        Ok(())
    }

    fn play(&mut self, id: u16, times: i32, now: Instant) {
        match self.effects.get(&id) {
            Some((_, _, length)) if times > 0 => {
                let end = (!length.is_zero()).then(|| now + *length * times as u32);
                self.running.insert(id, end);
            }
            _ => {
                self.running.remove(&id);
            }
        }
    }

    fn now(&mut self, now: Instant) -> (u8, u8) {
        self.running
            .retain(|_, end| end.is_none_or(|end| now < end));
        let running = self.running.keys().filter_map(|id| self.effects.get(id));
        let (heavy, light) = running.fold((0u16, 0u16), |sum, effect| {
            (sum.0.max(effect.0), sum.1.max(effect.1))
        });
        ((heavy >> 8) as u8, (light >> 8) as u8)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{
        Injector, Input,
        linux::tests::{open, read},
    };
    use evdev::{FFEffectData, FFReplay, FFTrigger};
    use std::sync::mpsc::channel;

    #[test]
    fn motors_stop_by_themselves() {
        let mut motors = Motors::default();
        let (start, ms) = (Instant::now(), Duration::from_millis);
        motors.effects.insert(1, (0xffff, 0x1234, ms(100)));
        motors.effects.insert(2, (0, 0x8000, ms(0)));
        assert_eq!(motors.now(start), (0, 0));
        motors.play(1, 2, start);
        motors.play(2, 1, start);
        motors.play(3, 1, start);
        assert_eq!(motors.now(start + ms(199)), (0xff, 0x80));
        assert_eq!(motors.now(start + ms(200)), (0, 0x80));
        motors.play(2, 0, start);
        assert_eq!(motors.now(start + ms(200)), (0, 0));
        motors.play(1, i32::MAX, start);
        assert_eq!(motors.now(start), (0xff, 0x12));
    }

    #[test]
    #[ignore = "needs /dev/uinput and /dev/input"]
    fn uinput_controller() -> Result<()> {
        let (felt, feel) = channel();
        let felt = Mutex::new(felt);
        let rumble = move |id, low, high| {
            let _ = felt.lock().unwrap().send((id, low, high));
        };
        let mut injector = Injector::new(Arc::new(rumble))?;
        let pad = |pad| Input::Pad { id: 1, pad };
        injector.apply(pad(Some(Pad::default())))?;
        let crate::inject::Slot::Plugged(controller) = &injector.pads[1] else {
            panic!("not plugged in");
        };
        let mut game = open(&mut controller.0.lock().unwrap())?;
        injector.apply(pad(Some(Pad {
            buttons: 0x1001,
            left_trigger: 200,
            left: (100, i16::MAX),
            ..Pad::default()
        })))?;
        let abs = |axis: Axis, at| (EventType::ABSOLUTE, axis.0, at);
        let expected = [
            abs(Axis::ABS_X, 100),
            abs(Axis::ABS_Y, -32768),
            abs(Axis::ABS_Z, 200),
            abs(Axis::ABS_HAT0Y, -1),
            (EventType::KEY, KeyCode::BTN_SOUTH.0, 1),
        ];
        assert_eq!(read(&mut game, expected.len())?, expected);

        let mut effect = game.upload_ff_effect(FFEffectData {
            direction: 0,
            trigger: FFTrigger::default(),
            replay: FFReplay {
                length: 200,
                delay: 0,
            },
            kind: FFEffectKind::Rumble {
                strong_magnitude: 0xffff,
                weak_magnitude: 0x4000,
            },
        })?;
        effect.play(1)?;
        let second = Duration::from_secs(1);
        assert_eq!(feel.recv_timeout(second)?, (1, 0xff, 0x40));
        assert_eq!(feel.recv_timeout(second)?, (1, 0, 0), "it is over");
        drop(effect);

        injector.apply(Input::ReleaseAll)?;
        assert!(read(&mut game, 5)?.contains(&(EventType::KEY, KeyCode::BTN_SOUTH.0, 0)));
        injector.apply(pad(None))?;
        std::thread::sleep(Duration::from_millis(300));
        assert!(game.fetch_events().is_err(), "still plugged in");
        Ok(())
    }
}
