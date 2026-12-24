//! Fingers and a pen, each on its own synthetic device (Windows 10 1809), made when first used.
use super::{Blocked, physical_pixels};
use crate::{MAX_FINGERS, Pen};
use anyhow::{Context, Result};
use std::{
    sync::{Arc, Mutex, PoisonError},
    time::Duration,
};
use windows::Win32::{
    Foundation::{E_ACCESSDENIED, POINT},
    UI::{
        Controls::{
            CreateSyntheticPointerDevice, DestroySyntheticPointerDevice, HSYNTHETICPOINTERDEVICE,
            POINTER_FEEDBACK_DEFAULT, POINTER_TYPE_INFO, POINTER_TYPE_INFO_0,
        },
        Input::Pointer::{
            InjectSyntheticPointerInput, POINTER_FLAG_DOWN, POINTER_FLAG_INCONTACT,
            POINTER_FLAG_INRANGE, POINTER_FLAG_UP, POINTER_FLAG_UPDATE, POINTER_FLAGS,
            POINTER_INFO, POINTER_PEN_INFO, POINTER_TOUCH_INFO,
        },
        WindowsAndMessaging::{
            GetSystemMetrics, PEN_FLAG_BARREL, PEN_FLAG_ERASER, PEN_FLAG_INVERTED,
            PEN_MASK_PRESSURE, PEN_MASK_TILT_X, PEN_MASK_TILT_Y, POINTER_INPUT_TYPE, PT_PEN,
            PT_TOUCH, SM_XVIRTUALSCREEN, SM_YVIRTUALSCREEN,
        },
    },
};

/// Windows lifts what it has not heard of for about 100 ms.
const REPEAT: Duration = Duration::from_millis(40);

/// A device and what is on or over the screen, which a thread repeats while it stays still.
struct Device {
    handle: HSYNTHETICPOINTERDEVICE,
    present: Vec<POINTER_TYPE_INFO>,
}

// SAFETY: the handle belongs to the process, and the pointers in the infos stay null.
unsafe impl Send for Device {}

impl Device {
    fn new(kind: POINTER_INPUT_TYPE, count: usize) -> Result<Arc<Mutex<Self>>> {
        let handle =
            unsafe { CreateSyntheticPointerDevice(kind, count as u32, POINTER_FEEDBACK_DEFAULT) }
                .context("touch and pen need Windows 10 1809 or newer")?;
        let device = Arc::new(Mutex::new(Self {
            handle,
            present: Vec::new(),
        }));
        let weak = Arc::downgrade(&device);
        std::thread::Builder::new()
            .name("touch".into())
            .spawn(move || {
                physical_pixels();
                while let Some(device) = weak.upgrade() {
                    let mut device = device.lock().unwrap_or_else(PoisonError::into_inner);
                    let same = device.present.clone();
                    let _ = device.inject(&same, same.clone());
                    drop(device);
                    std::thread::sleep(REPEAT);
                }
            })?;
        Ok(device)
    }

    /// `next` is what stays there after `now`.
    fn inject(&mut self, now: &[POINTER_TYPE_INFO], next: Vec<POINTER_TYPE_INFO>) -> Result<()> {
        // What failed is not there, so the next one starts anew.
        self.present.clear();
        if !now.is_empty() {
            match unsafe { InjectSyntheticPointerInput(self.handle, now) } {
                Err(error) if error.code() == E_ACCESSDENIED => return Err(Blocked.into()),
                result => result?,
            }
        }
        self.present = next;
        Ok(())
    }
}

impl Drop for Device {
    fn drop(&mut self) {
        unsafe { DestroySyntheticPointerDevice(self.handle) };
    }
}

fn get(
    device: &mut Option<Arc<Mutex<Device>>>,
    kind: POINTER_INPUT_TYPE,
    count: usize,
) -> Result<&Mutex<Device>> {
    if device.is_none() {
        *device = Some(Device::new(kind, count)?);
    }
    device.as_deref().context("no device")
}

fn info(
    kind: POINTER_INPUT_TYPE,
    id: u32,
    (x, y): (i32, i32),
    flags: POINTER_FLAGS,
) -> POINTER_INFO {
    // Unlike everywhere else, counted from the corner of all displays together.
    let corner = |index| unsafe { GetSystemMetrics(index) };
    POINTER_INFO {
        pointerType: kind,
        pointerId: id,
        pointerFlags: flags,
        ptPixelLocation: POINT {
            x: x - corner(SM_XVIRTUALSCREEN),
            y: y - corner(SM_YVIRTUALSCREEN),
        },
        ..Default::default()
    }
}

const NEW: POINTER_FLAGS =
    POINTER_FLAGS(POINTER_FLAG_DOWN.0 | POINTER_FLAG_INRANGE.0 | POINTER_FLAG_INCONTACT.0);
const STAYS: POINTER_FLAGS =
    POINTER_FLAGS(POINTER_FLAG_UPDATE.0 | POINTER_FLAG_INRANGE.0 | POINTER_FLAG_INCONTACT.0);
const HOVERS: POINTER_FLAGS = POINTER_FLAGS(POINTER_FLAG_UPDATE.0 | POINTER_FLAG_INRANGE.0);

type Place = (i32, i32);

#[derive(Default)]
pub struct Touch {
    device: Option<Arc<Mutex<Device>>>,
    down: Vec<(u8, Place)>,
}

impl Touch {
    /// Every finger there is, by id.
    pub fn set(&mut self, fingers: &[(u8, Place)]) -> Result<()> {
        if fingers.is_empty() && self.down.is_empty() {
            return Ok(());
        }
        let touch = |id: u8, at, flags| POINTER_TYPE_INFO {
            r#type: PT_TOUCH,
            Anonymous: POINTER_TYPE_INFO_0 {
                touchInfo: POINTER_TOUCH_INFO {
                    pointerInfo: info(PT_TOUCH, id.into(), at, flags),
                    ..Default::default()
                },
            },
        };
        let before = std::mem::take(&mut self.down);
        let mut now: Vec<_> = before
            .iter()
            .filter(|(id, _)| fingers.iter().all(|(other, _)| other != id))
            .map(|(id, at)| touch(*id, *at, POINTER_FLAG_UP))
            .collect();
        for (id, at) in fingers {
            let known = before.iter().any(|(other, _)| other == id);
            now.push(touch(*id, *at, if known { STAYS } else { NEW }));
        }
        let next = fingers.iter().map(|(id, at)| touch(*id, *at, STAYS));
        get(&mut self.device, PT_TOUCH, MAX_FINGERS)?
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .inject(&now, next.collect())?;
        self.down = fingers.into();
        Ok(())
    }
}

#[derive(Default)]
pub struct Stylus {
    device: Option<Arc<Mutex<Device>>>,
    near: Option<(Pen, Place)>,
}

impl Stylus {
    pub fn set(&mut self, pen: Option<(Pen, Place)>) -> Result<()> {
        let before = self.near.take();
        let touched = before.is_some_and(|(pen, _)| pen.pressure > 0);
        let Some((new, at)) = pen else {
            let Some((last, at)) = before else {
                return Ok(());
            };
            let flags = if touched {
                POINTER_FLAG_UP
            } else {
                POINTER_FLAG_UPDATE
            };
            return self.inject(last, at, flags, None);
        };
        // The other end of the pen comes from out of range.
        if before.is_some_and(|(last, _)| last.eraser != new.eraser) {
            self.near = before;
            self.set(None)?;
            return self.set(pen);
        }
        let flags = match (touched, new.pressure > 0) {
            (false, true) => NEW,
            (true, true) => STAYS,
            (true, false) => POINTER_FLAGS(POINTER_FLAG_UP.0 | POINTER_FLAG_INRANGE.0),
            (false, false) => HOVERS,
        };
        let stays = if new.pressure > 0 { STAYS } else { HOVERS };
        self.inject(new, at, flags, Some(stays))?;
        self.near = pen;
        Ok(())
    }

    fn inject(
        &mut self,
        pen: Pen,
        at: Place,
        flags: POINTER_FLAGS,
        next: Option<POINTER_FLAGS>,
    ) -> Result<()> {
        let mut look = 0;
        if pen.button {
            look |= PEN_FLAG_BARREL;
        }
        if pen.eraser {
            look |= PEN_FLAG_INVERTED;
            if pen.pressure > 0 {
                look |= PEN_FLAG_ERASER;
            }
        }
        let pen = |flags| POINTER_TYPE_INFO {
            r#type: PT_PEN,
            Anonymous: POINTER_TYPE_INFO_0 {
                penInfo: POINTER_PEN_INFO {
                    pointerInfo: info(PT_PEN, 0, at, flags),
                    penFlags: look,
                    penMask: PEN_MASK_PRESSURE | PEN_MASK_TILT_X | PEN_MASK_TILT_Y,
                    pressure: pen.pressure.into(),
                    rotation: 0,
                    tiltX: pen.tilt_x.into(),
                    tiltY: pen.tilt_y.into(),
                },
            },
        };
        get(&mut self.device, PT_PEN, 1)?
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .inject(&[pen(flags)], next.map(pen).into_iter().collect())
    }
}
