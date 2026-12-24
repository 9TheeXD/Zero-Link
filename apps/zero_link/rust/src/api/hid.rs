//! Tapping and typing on an iPhone or iPad over Bluetooth. Logic lives in `crate::hid`.
use super::screen::ViewInput;
use crate::frb_generated::StreamSink;
use crate::hid::{Hid, Place, Status, Trouble, SUPPORTED};
use anyhow::Result;
use flutter_rust_bridge::frb;
use std::sync::{Mutex, MutexGuard, PoisonError};

static HID: Mutex<Option<Hid>> = Mutex::new(None);

fn hid() -> MutexGuard<'static, Option<Hid>> {
    HID.lock().unwrap_or_else(PoisonError::into_inner)
}

pub enum HidEvent {
    /// The other device can find this one in its Bluetooth settings, under this name.
    Waiting { name: String },
    /// It wants to pair and shows this number, if any. `answer_hid` says whether it may.
    Asks { code: Option<String> },
    /// With the device of this name, if it told one.
    Connected { name: String },
    /// The last one, with what the system says about it.
    Failed { why: HidTrouble, detail: String },
}

pub enum HidTrouble {
    /// Bluetooth is.
    Off,
    /// The owner did not allow it.
    Refused,
    /// This device can't do it.
    Unsupported,
    Other,
}

/// What the other device shows, and how it takes a click.
pub struct HidPlace {
    /// Quarter turns to the right that its picture was turned to stand upright.
    pub turns: u8,
    /// Of its display, in pixels.
    pub width: u32,
    pub height: u32,
    /// As a finger on its screen, else as a mouse.
    pub touch: bool,
}

/// Whether this system lets an app be a Bluetooth mouse and keyboard.
#[frb(sync)]
pub fn hid_supported() -> bool {
    SUPPORTED
}

/// Makes this device a Bluetooth mouse, keyboard and touch screen until `stop_hid`.
pub async fn start_hid(sink: StreamSink<HidEvent>) -> Result<()> {
    // The old one first, as there is one Bluetooth.
    *hid() = None;
    let new = Hid::start(move |status| {
        let _ = sink.add(match status {
            Status::Waiting(name) => HidEvent::Waiting { name },
            Status::Asks(code) => HidEvent::Asks { code },
            Status::Connected(name) => HidEvent::Connected { name },
            Status::Failed(why, detail) => HidEvent::Failed {
                why: match why {
                    Trouble::Off => HidTrouble::Off,
                    Trouble::Refused => HidTrouble::Refused,
                    Trouble::Unsupported => HidTrouble::Unsupported,
                    Trouble::Other => HidTrouble::Other,
                },
                detail,
            },
        });
    })?;
    *hid() = Some(new);
    Ok(())
}

#[frb(sync)]
pub fn stop_hid() {
    *hid() = None;
}

#[frb(sync)]
pub fn answer_hid(yes: bool) {
    if let Some(hid) = hid().as_ref() {
        hid.answer(yes);
    }
}

/// Ignored while no device is connected.
#[frb(sync)]
pub fn send_hid_input(input: ViewInput, place: HidPlace) {
    if let Some(hid) = hid().as_ref() {
        let HidPlace {
            turns,
            width,
            height,
            touch,
        } = place;
        let place = Place {
            turns,
            width,
            height,
            touch,
        };
        hid.input(input.into(), place);
    }
}
