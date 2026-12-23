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
pub use self::windows::Blocked;
pub use coalesce::Coalescer;
#[cfg(any(windows, target_os = "linux"))]
pub use inject::Injector;
#[cfg(target_os = "linux")]
pub use linux::outputs::{Output, list as outputs};

use anyhow::{Result, ensure};
use serde::{Deserialize, Serialize};

/// Longest `Text`, in bytes. Longer text goes as several events.
pub const MAX_TEXT: usize = 4096;
/// `MAX_TEXT` after its variant index and its two-byte length.
const MAX_BODY: usize = MAX_TEXT + 3;
const PREFIX: usize = 2;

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
        ]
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
        assert!(Input::decode(&[0, 1, 7]).is_err(), "unknown event");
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
            bytes[2] %= 8;
            let _ = Input::decode(&bytes);
        }
    }
}
