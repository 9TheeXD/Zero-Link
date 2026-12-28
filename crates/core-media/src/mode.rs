use serde::{Deserialize, Serialize};

/// What a display can show.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Mode {
    pub width: u32,
    pub height: u32,
    pub hz: u32,
}

/// A display that is on, and how.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Placed {
    pub name: String,
    pub mode: Mode,
    /// Its upper left corner on the desktop. None for beside all others.
    pub at: Option<(i32, i32)>,
}

/// The displays as their owner left them.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Kept {
    pub extras: Vec<Placed>,
    /// All others, which move when an extra one between them goes.
    pub others: Vec<Placed>,
}

/// Displays more than are plugged in, which a driver makes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Extra {
    Unsupported,
    NotInstalled,
    /// By their ids.
    Installed {
        on: Vec<String>,
        off: Vec<String>,
    },
}

impl Extra {
    pub fn on(&self) -> &[String] {
        match self {
            Self::Installed { on, .. } => on,
            _ => &[],
        }
    }

    pub fn off(&self) -> &[String] {
        match self {
            Self::Installed { off, .. } => off,
            _ => &[],
        }
    }
}

/// The one of `modes` that fits a screen like `wanted` best: first its shape, then its size.
pub fn nearest(modes: &[Mode], wanted: Mode) -> Option<Mode> {
    let ratio = |a: u32, b: u32| (f64::from(a.max(1)) / f64::from(b.max(1))).ln();
    let far = |mode: &Mode| {
        let shape = ratio(mode.width, mode.height) - ratio(wanted.width, wanted.height);
        let size = ratio(mode.width, wanted.width) + ratio(mode.height, wanted.height);
        // A rate that is too low shows, one that is too high costs nothing here.
        let hz = ratio(wanted.hz, mode.hz);
        let hz = if hz > 0.0 { hz } else { -hz / 10.0 };
        shape.abs() * 8.0 + size.abs() + hz / 10.0
    };
    let mut modes = modes.to_vec();
    modes.sort_by(|a, b| far(a).total_cmp(&far(b)));
    modes.first().copied()
}

#[cfg(test)]
mod tests {
    use super::*;

    const fn mode(width: u32, height: u32, hz: u32) -> Mode {
        Mode { width, height, hz }
    }

    #[test]
    fn the_nearest_has_the_shape_first() {
        let modes = [
            mode(3840, 2160, 60),
            mode(1920, 1080, 60),
            mode(1920, 1080, 144),
            mode(1600, 1200, 60),
            mode(1600, 720, 60),
            mode(720, 1600, 60),
        ];
        let nearest = |width, height, hz| super::nearest(&modes, mode(width, height, hz));
        for exact in modes {
            assert_eq!(nearest(exact.width, exact.height, exact.hz), Some(exact));
        }
        // An iPad, then a phone held both ways.
        assert_eq!(nearest(1888, 1416, 60), Some(modes[3]));
        assert_eq!(nearest(1440, 640, 60), Some(modes[4]));
        assert_eq!(nearest(640, 1440, 60), Some(modes[5]));
        assert_eq!(nearest(1920, 1080, 120), Some(modes[2]));
        assert_eq!(nearest(1920, 1080, 75), Some(modes[2]));
        assert_eq!(nearest(0, 0, 0).map(|m| m.width > 0), Some(true));
        assert_eq!(super::nearest(&[], modes[0]), None);
    }
}
