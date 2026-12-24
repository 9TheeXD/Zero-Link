//! Input events on the wire and how each OS replays them, and the clipboard.
pub mod clipboard;
mod coalesce;
#[cfg(any(windows, target_os = "linux"))]
mod inject;
#[cfg(any(windows, target_os = "linux"))]
mod keys;
#[cfg(target_os = "linux")]
mod linux;
#[cfg(windows)]
mod windows;

#[cfg(windows)]
pub use self::windows::{Blocked, pad::installed as controller_driver};
pub use coalesce::Coalescer;
#[cfg(any(windows, target_os = "linux"))]
pub use inject::{Injector, NoController, Rumble};
#[cfg(target_os = "linux")]
pub use linux::outputs::{Output, list as outputs};

use anyhow::{Result, ensure};
use serde::{Deserialize, Serialize};

/// Longest `Text`, in bytes. Longer text goes as several events.
pub const MAX_TEXT: usize = 4096;
/// `MAX_TEXT` after its variant index and its two-byte length.
const MAX_BODY: usize = MAX_TEXT + 3;
const PREFIX: usize = 2;
/// Fingers on the screen at once. Their ids are below it.
pub const MAX_FINGERS: usize = 10;
/// Of a pen.
pub const MAX_PRESSURE: u16 = 1024;
/// Controllers at once, as many as a game on Windows sees.
pub const MAX_PADS: usize = 4;

/// Sent as postcard. Append variants only: the index is the wire format.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum Input {
    /// Relative, in pixels, like a touchpad.
    Move {
        dx: f32,
        dy: f32,
    },
    /// Absolute on the shared display, 0..=65535 across and down.
    MoveTo {
        display: String,
        x: u16,
        y: u16,
    },
    Button {
        button: Button,
        down: bool,
    },
    /// In wheel notches; fractions for smooth scrolling. Positive is right and down.
    Scroll {
        dx: f32,
        dy: f32,
    },
    /// USB HID usage, keyboard page. For shortcuts and games: position, not letter.
    Key {
        usage: u16,
        down: bool,
    },
    /// Finished text in any script, whatever layout the other side has.
    Text(String),
    /// Lets go of everything held. Also done when the link ends.
    ReleaseAll,
    /// Every finger on the display. One that is not in it any more was lifted.
    Touch {
        display: String,
        fingers: Vec<Finger>,
    },
    /// None once it is away from the display.
    Pen {
        display: String,
        pen: Option<Pen>,
    },
    /// All of a controller, every time. None once it is unplugged.
    Pad {
        id: u8,
        pad: Option<Pad>,
    },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Finger {
    /// Its own until it is lifted.
    pub id: u8,
    /// As in `MoveTo`.
    pub x: u16,
    pub y: u16,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Pen {
    /// As in `MoveTo`.
    pub x: u16,
    pub y: u16,
    /// 0 while it hovers, up to `MAX_PRESSURE`.
    pub pressure: u16,
    /// Degrees from upright, to the right and towards the user.
    pub tilt_x: i8,
    pub tilt_y: i8,
    pub eraser: bool,
    /// The one on its side.
    pub button: bool,
}

/// Laid out as XInput does, so up is positive.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Pad {
    pub buttons: u16,
    pub left_trigger: u8,
    pub right_trigger: u8,
    pub left: (i16, i16),
    pub right: (i16, i16),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Button {
    Left,
    Right,
    Middle,
    Back,
    Forward,
}

impl Input {
    /// The first protocol minor whose devices can read it. An older one ends the stream.
    pub fn minor(&self) -> u32 {
        match self {
            Self::Touch { .. } | Self::Pen { .. } | Self::Pad { .. } => 3,
            _ => 0,
        }
    }

    /// One length-prefixed (u16, big endian) message for a stream.
    pub fn encode(&self) -> Result<Vec<u8>> {
        self.check()?;
        let mut bytes = postcard::to_extend(self, vec![0; PREFIX])?;
        let len = bytes.len() - PREFIX;
        ensure!(len <= MAX_BODY, "input of {len} bytes is too large");
        bytes[..PREFIX].copy_from_slice(&u16::try_from(len)?.to_be_bytes());
        Ok(bytes)
    }

    /// The first message in `bytes` and how many bytes it took. `None` until all of it is there.
    /// After an error the stream is unusable.
    pub fn decode(bytes: &[u8]) -> Result<Option<(Self, usize)>> {
        let Some((prefix, rest)) = bytes.split_first_chunk::<PREFIX>() else {
            return Ok(None);
        };
        let len = u16::from_be_bytes(*prefix) as usize;
        ensure!(len <= MAX_BODY, "input of {len} bytes is too large");
        let Some(body) = rest.get(..len) else {
            return Ok(None);
        };
        let (input, left) = postcard::take_from_bytes::<Self>(body)?;
        ensure!(left.is_empty(), "{} bytes after the input", left.len());
        input.check()?;
        Ok(Some((input, PREFIX + len)))
    }

    fn check(&self) -> Result<()> {
        match self {
            Self::Move { dx, dy } | Self::Scroll { dx, dy } => {
                ensure!(dx.is_finite() && dy.is_finite(), "distance is not finite");
            }
            Self::Text(text) => ensure!(
                text.len() <= MAX_TEXT,
                "text of {} bytes is too long",
                text.len()
            ),
            Self::Touch { fingers, .. } => {
                let mut ids = [false; MAX_FINGERS];
                for finger in fingers {
                    let id = ids.get_mut(usize::from(finger.id));
                    let seen = id.is_none_or(|id| std::mem::replace(id, true));
                    ensure!(!seen, "finger {} is not possible", finger.id);
                }
            }
            Self::Pen { pen: Some(pen), .. } => ensure!(
                pen.pressure <= MAX_PRESSURE
                    && pen.tilt_x.unsigned_abs() <= 90
                    && pen.tilt_y.unsigned_abs() <= 90,
                "a pen that is not possible"
            ),
            Self::Pad { id, .. } => ensure!(usize::from(*id) < MAX_PADS, "no controller {id}"),
            _ => {}
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn samples() -> Vec<Input> {
        vec![
            Input::Move { dx: -0.25, dy: 3.5 },
            Input::MoveTo {
                display: r"\\.\DISPLAY1".into(),
                x: 0,
                y: u16::MAX,
            },
            Input::Button {
                button: Button::Forward,
                down: true,
            },
            Input::Scroll { dx: 0.1, dy: -1.0 },
            Input::Key {
                usage: 0xe7,
                down: false,
            },
            Input::Text("สวัสดี 👋".into()),
            Input::Text("a".repeat(MAX_TEXT)),
            Input::ReleaseAll,
            touch(&[0, 9, 3]),
            touch(&[]),
            pen(MAX_PRESSURE, -90),
            Input::Pen {
                display: String::new(),
                pen: None,
            },
            Input::Pad {
                id: 3,
                pad: Some(Pad {
                    buttons: 0x9001,
                    left_trigger: 255,
                    right_trigger: 1,
                    left: (i16::MIN, i16::MAX),
                    right: (0, -1),
                }),
            },
            Input::Pad { id: 0, pad: None },
        ]
    }

    fn touch(ids: &[u8]) -> Input {
        let finger = |&id| Finger { id, x: 1, y: 65535 };
        Input::Touch {
            display: "a".into(),
            fingers: ids.iter().map(finger).collect(),
        }
    }

    fn pen(pressure: u16, tilt_x: i8) -> Input {
        Input::Pen {
            display: "a".into(),
            pen: Some(Pen {
                pressure,
                tilt_x,
                eraser: true,
                ..Pen::default()
            }),
        }
    }

    #[test]
    fn round_trip() {
        let mut stream = Vec::new();
        for input in samples() {
            stream.extend(input.encode().unwrap());
        }
        let mut rest = &stream[..];
        for input in samples() {
            let (got, used) = Input::decode(rest).unwrap().unwrap();
            assert_eq!(got, input);
            rest = &rest[used..];
        }
        assert_eq!(Input::decode(rest).unwrap(), None);
    }

    /// The phone's release is not the PC's: these bytes may never change.
    #[test]
    fn wire_bytes() {
        let key = Input::Key {
            usage: 0x04,
            down: true,
        };
        assert_eq!(key.encode().unwrap(), [0, 3, 4, 4, 1]);
        assert_eq!(Input::ReleaseAll.encode().unwrap(), [0, 1, 6]);
        let one = [0, 9, 7, 1, b'a', 1, 2, 1, 0xff, 0xff, 3];
        assert_eq!(touch(&[2]).encode().unwrap(), one);
        let hover = [0, 11, 8, 1, b'a', 1, 0, 0, 0, 0xfb, 0, 1, 0];
        assert_eq!(pen(0, -5).encode().unwrap(), hover);
        let pad = Input::Pad {
            id: 1,
            pad: Some(Pad {
                buttons: 1,
                left: (-1, 1),
                ..Pad::default()
            }),
        };
        assert_eq!(pad.encode().unwrap(), [0, 10, 9, 1, 1, 1, 0, 0, 1, 2, 0, 0]);
    }

    #[test]
    fn hostile_bytes_are_errors() {
        for input in samples() {
            let whole = input.encode().unwrap();
            for cut in 0..whole.len().min(64) {
                assert_eq!(Input::decode(&whole[..cut]).unwrap(), None);
                // The same cut, but with a length that claims it is complete.
                if cut >= PREFIX {
                    let mut lying = whole[..cut].to_vec();
                    lying[..2].copy_from_slice(&((cut - PREFIX) as u16).to_be_bytes());
                    assert!(Input::decode(&lying).is_err());
                }
            }
        }
        let too_large = ((MAX_BODY + 1) as u16).to_be_bytes();
        assert!(Input::decode(&too_large).is_err());
        assert!(Input::decode(&[0, 2, 6, 0]).is_err(), "trailing byte");
        assert!(Input::decode(&[0, 1, 10]).is_err(), "unknown event");
        assert!(Input::decode(&[0, 3, 5, 1, 0xff]).is_err(), "not UTF-8");
        let huge_text = [0, 6, 5, 0xff, 0xff, 0xff, 0xff, 0x0f];
        assert!(Input::decode(&huge_text).is_err());
        let mut nan = vec![0, 9, 0];
        nan.extend(f32::NAN.to_le_bytes());
        nan.extend(1f32.to_le_bytes());
        assert!(Input::decode(&nan).is_err());

        assert!(Input::Text("a".repeat(MAX_TEXT + 1)).encode().is_err());
        let scroll = Input::Scroll {
            dx: 0.0,
            dy: f32::INFINITY,
        };
        assert!(scroll.encode().is_err());
        let long_name = Input::MoveTo {
            display: "a".repeat(MAX_BODY),
            x: 0,
            y: 0,
        };
        assert!(long_name.encode().is_err());

        for input in [
            touch(&[10]),
            touch(&[1, 1]),
            pen(MAX_PRESSURE + 1, 0),
            pen(0, i8::MIN),
            Input::Pad { id: 4, pad: None },
        ] {
            assert!(input.encode().is_err(), "{input:?}");
        }
    }

    #[test]
    fn random_bytes_never_panic() {
        let mut state = 1u64;
        for _ in 0..200_000 {
            let mut bytes = [0; 24];
            for byte in &mut bytes[1..] {
                state = state.wrapping_mul(6364136223846793005).wrapping_add(1);
                *byte = (state >> 56) as u8;
            }
            bytes[1] %= 22;
            bytes[2] %= 11;
            let _ = Input::decode(&bytes);
        }
    }
}
