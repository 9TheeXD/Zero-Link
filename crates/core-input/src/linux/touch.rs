//! Fingers and a pen, each on its own device, made when it is first used.
//!
//! shortcut: with several displays the desktop decides which one a touch screen or a pen belongs
//! to, and these span all of them. Change it when a desktop gets that wrong for someone.
use super::builder;
use crate::{MAX_FINGERS, MAX_PRESSURE, Pen};
use anyhow::Result;
use evdev::{
    AbsInfo, AbsoluteAxisCode as Axis, AttributeSet, EventType, InputEvent, KeyCode, PropType,
    UinputAbsSetup, uinput::VirtualDevice,
};
use std::time::Duration;

/// The desktop needs a moment to see a new device, and the first stroke must not be lost.
const NOTICED: Duration = Duration::from_millis(300);

#[derive(Default)]
pub struct Touch {
    device: Option<VirtualDevice>,
    down: [bool; MAX_FINGERS],
    next: u16,
}

impl Touch {
    /// Every finger there is, by id.
    pub fn set(&mut self, fingers: &[(u8, (i32, i32))]) -> Result<()> {
        if fingers.is_empty() && !self.down.contains(&true) {
            return Ok(());
        }
        let events = self.events(fingers);
        if self.device.is_none() {
            let device = builder()?
                .name("Zero Link touch")
                .with_properties(&AttributeSet::from_iter([PropType::DIRECT]))?
                .with_keys(&AttributeSet::from_iter([KeyCode::BTN_TOUCH]))?
                .with_absolute_axis(&axis(Axis::ABS_X, 0, 65535, 0))?
                .with_absolute_axis(&axis(Axis::ABS_Y, 0, 65535, 0))?
                .with_absolute_axis(&axis(Axis::ABS_MT_SLOT, 0, MAX_FINGERS as i32 - 1, 0))?
                .with_absolute_axis(&axis(Axis::ABS_MT_TRACKING_ID, 0, 65535, 0))?
                .with_absolute_axis(&axis(Axis::ABS_MT_POSITION_X, 0, 65535, 0))?
                .with_absolute_axis(&axis(Axis::ABS_MT_POSITION_Y, 0, 65535, 0))?
                .build()?;
            self.device = Some(device);
            std::thread::sleep(NOTICED);
        }
        if let Some(device) = &mut self.device {
            device.emit(&events)?;
        }
        Ok(())
    }

    fn events(&mut self, fingers: &[(u8, (i32, i32))]) -> Vec<InputEvent> {
        let mut events = Vec::new();
        for (slot, down) in self.down.iter_mut().enumerate() {
            let finger = fingers.iter().find(|(id, _)| usize::from(*id) == slot);
            if finger.is_none() && !*down {
                continue;
            }
            events.push(abs(Axis::ABS_MT_SLOT, slot as i32));
            if finger.is_none() {
                events.push(abs(Axis::ABS_MT_TRACKING_ID, -1));
            } else if !*down {
                self.next = self.next.wrapping_add(1);
                events.push(abs(Axis::ABS_MT_TRACKING_ID, self.next.into()));
            }
            if let Some((_, (x, y))) = finger {
                events.push(abs(Axis::ABS_MT_POSITION_X, *x));
                events.push(abs(Axis::ABS_MT_POSITION_Y, *y));
            }
            *down = finger.is_some();
        }
        events.push(key(KeyCode::BTN_TOUCH, !fingers.is_empty()));
        if let Some((_, (x, y))) = fingers.first() {
            events.push(abs(Axis::ABS_X, *x));
            events.push(abs(Axis::ABS_Y, *y));
        }
        events
    }
}

#[derive(Default)]
pub struct Stylus {
    device: Option<VirtualDevice>,
    /// Which end is near.
    near: Option<KeyCode>,
}

impl Stylus {
    pub fn set(&mut self, pen: Option<(Pen, (i32, i32))>) -> Result<()> {
        let tool = pen.map(|(pen, _)| match pen.eraser {
            true => KeyCode::BTN_TOOL_RUBBER,
            false => KeyCode::BTN_TOOL_PEN,
        });
        if self.near != tool
            && let (Some(near), Some(device)) = (self.near.take(), &mut self.device)
        {
            device.emit(&[
                abs(Axis::ABS_PRESSURE, 0),
                key(KeyCode::BTN_TOUCH, false),
                key(KeyCode::BTN_STYLUS, false),
                key(near, false),
            ])?;
        }
        let (Some((pen, (x, y))), Some(tool)) = (pen, tool) else {
            return Ok(());
        };
        if self.device.is_none() {
            // Desktops ignore a pen whose axes have no size in the real world, here 200 to a
            // millimetre. The tilt's is per radian.
            let device = builder()?
                .name("Zero Link pen")
                .with_properties(&AttributeSet::from_iter([PropType::DIRECT]))?
                .with_keys(&AttributeSet::from_iter([
                    KeyCode::BTN_TOOL_PEN,
                    KeyCode::BTN_TOOL_RUBBER,
                    KeyCode::BTN_TOUCH,
                    KeyCode::BTN_STYLUS,
                ]))?
                .with_absolute_axis(&axis(Axis::ABS_X, 0, 65535, 200))?
                .with_absolute_axis(&axis(Axis::ABS_Y, 0, 65535, 200))?
                .with_absolute_axis(&axis(Axis::ABS_PRESSURE, 0, MAX_PRESSURE.into(), 0))?
                .with_absolute_axis(&axis(Axis::ABS_TILT_X, -90, 90, 57))?
                .with_absolute_axis(&axis(Axis::ABS_TILT_Y, -90, 90, 57))?
                .build()?;
            self.device = Some(device);
            std::thread::sleep(NOTICED);
        }
        if let Some(device) = &mut self.device {
            self.near = Some(tool);
            device.emit(&[
                key(tool, true),
                abs(Axis::ABS_X, x),
                abs(Axis::ABS_Y, y),
                abs(Axis::ABS_TILT_X, pen.tilt_x.into()),
                abs(Axis::ABS_TILT_Y, pen.tilt_y.into()),
                abs(Axis::ABS_PRESSURE, pen.pressure.into()),
                key(KeyCode::BTN_TOUCH, pen.pressure > 0),
                key(KeyCode::BTN_STYLUS, pen.button),
            ])?;
        }
        Ok(())
    }
}

fn axis(axis: Axis, min: i32, max: i32, resolution: i32) -> UinputAbsSetup {
    UinputAbsSetup::new(axis, AbsInfo::new(0, min, max, 0, 0, resolution))
}

fn abs(axis: Axis, at: i32) -> InputEvent {
    InputEvent::new(EventType::ABSOLUTE.0, axis.0, at)
}

fn key(key: KeyCode, down: bool) -> InputEvent {
    InputEvent::new(EventType::KEY.0, key.0, down.into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::linux::tests::{open, read};

    fn told(events: &[InputEvent]) -> Vec<(u16, i32)> {
        events.iter().map(|e| (e.code(), e.value())).collect()
    }

    const SLOT: u16 = Axis::ABS_MT_SLOT.0;
    const ID: u16 = Axis::ABS_MT_TRACKING_ID.0;
    const X: u16 = Axis::ABS_MT_POSITION_X.0;
    const Y: u16 = Axis::ABS_MT_POSITION_Y.0;
    const TOUCH: u16 = KeyCode::BTN_TOUCH.0;

    #[test]
    fn fingers_keep_their_slots() {
        let mut touch = Touch::default();
        let both = told(&touch.events(&[(4, (1, 2)), (0, (3, 4))]));
        assert_eq!(
            both,
            [
                (SLOT, 0),
                (ID, 1),
                (X, 3),
                (Y, 4),
                (SLOT, 4),
                (ID, 2),
                (X, 1),
                (Y, 2),
                (TOUCH, 1),
                (0, 1),
                (1, 2)
            ]
        );
        let one = told(&touch.events(&[(4, (5, 6))]));
        assert_eq!(
            one[..5],
            [(SLOT, 0), (ID, -1), (SLOT, 4), (X, 5), (Y, 6)],
            "the first is lifted, the other goes on"
        );
        assert_eq!(told(&touch.events(&[])), [(SLOT, 4), (ID, -1), (TOUCH, 0)]);
    }

    #[test]
    #[ignore = "needs /dev/uinput and /dev/input"]
    fn uinput_touch_and_pen() -> Result<()> {
        let mut touch = Touch::default();
        touch.set(&[(0, (10, 20))])?;
        let mut screen = open(touch.device.as_mut().unwrap())?;
        touch.set(&[(0, (30, 20)), (1, (40, 50))])?;
        let events = read(&mut screen, 6)?;
        let found = |code, value| events.contains(&(EventType::ABSOLUTE, code, value));
        assert!(found(X, 30) && found(SLOT, 1) && found(X, 40) && found(Y, 50));
        touch.set(&[])?;
        let up = (EventType::KEY, TOUCH, 0);
        assert!(read(&mut screen, 5)?.contains(&up));

        let mut stylus = Stylus::default();
        let pen = Pen {
            tilt_x: -30,
            ..Pen::default()
        };
        stylus.set(Some((pen, (100, 200))))?;
        let mut tablet = open(stylus.device.as_mut().unwrap())?;
        let pen = Pen {
            pressure: 512,
            ..pen
        };
        stylus.set(Some((pen, (100, 201))))?;
        let expected = [
            (EventType::ABSOLUTE, Axis::ABS_Y.0, 201),
            (EventType::ABSOLUTE, Axis::ABS_PRESSURE.0, 512),
            (EventType::KEY, TOUCH, 1),
        ];
        assert_eq!(read(&mut tablet, 3)?, expected);
        stylus.set(None)?;
        let gone = [
            (EventType::ABSOLUTE, Axis::ABS_PRESSURE.0, 0),
            up,
            (EventType::KEY, KeyCode::BTN_TOOL_PEN.0, 0),
        ];
        assert_eq!(read(&mut tablet, 3)?, gone);
        Ok(())
    }
}
