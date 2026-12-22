use anyhow::{Context, Result};

/// The same physical key in three numberings.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct Key {
    /// USB HID, keyboard page. First, so that modifiers sort last and are released last.
    pub usage: u16,
    /// PS/2 set 1, as Windows wants it, with 0xE000 for extended keys.
    #[cfg_attr(not(windows), allow(dead_code))]
    pub scan: u16,
    /// Linux `KEY_*`.
    #[cfg_attr(not(target_os = "linux"), allow(dead_code))]
    pub evdev: u16,
}

pub fn find(usage: u16) -> Result<Key> {
    KEYS.iter()
        .find(|key| key.0 == usage)
        .map(|&(usage, scan, evdev)| Key { usage, scan, evdev })
        .with_context(|| format!("no key for HID usage {usage:#04x}"))
}

/// Power is left out on purpose: it would switch the machine off.
#[rustfmt::skip]
pub const KEYS: &[(u16, u16, u16)] = &[
    // A to Z
    (0x04, 0x1e, 30), (0x05, 0x30, 48), (0x06, 0x2e, 46), (0x07, 0x20, 32), (0x08, 0x12, 18),
    (0x09, 0x21, 33), (0x0a, 0x22, 34), (0x0b, 0x23, 35), (0x0c, 0x17, 23), (0x0d, 0x24, 36),
    (0x0e, 0x25, 37), (0x0f, 0x26, 38), (0x10, 0x32, 50), (0x11, 0x31, 49), (0x12, 0x18, 24),
    (0x13, 0x19, 25), (0x14, 0x10, 16), (0x15, 0x13, 19), (0x16, 0x1f, 31), (0x17, 0x14, 20),
    (0x18, 0x16, 22), (0x19, 0x2f, 47), (0x1a, 0x11, 17), (0x1b, 0x2d, 45), (0x1c, 0x15, 21),
    (0x1d, 0x2c, 44),
    // 1 to 9, 0
    (0x1e, 0x02, 2), (0x1f, 0x03, 3), (0x20, 0x04, 4), (0x21, 0x05, 5), (0x22, 0x06, 6),
    (0x23, 0x07, 7), (0x24, 0x08, 8), (0x25, 0x09, 9), (0x26, 0x0a, 10), (0x27, 0x0b, 11),
    // Enter, Escape, Backspace, Tab, Space
    (0x28, 0x1c, 28), (0x29, 0x01, 1), (0x2a, 0x0e, 14), (0x2b, 0x0f, 15), (0x2c, 0x39, 57),
    // - = [ ] \ ISO# ; ' ` , . /
    (0x2d, 0x0c, 12), (0x2e, 0x0d, 13), (0x2f, 0x1a, 26), (0x30, 0x1b, 27), (0x31, 0x2b, 43),
    (0x32, 0x2b, 43), (0x33, 0x27, 39), (0x34, 0x28, 40), (0x35, 0x29, 41), (0x36, 0x33, 51),
    (0x37, 0x34, 52), (0x38, 0x35, 53),
    // Caps Lock, F1 to F12
    (0x39, 0x3a, 58), (0x3a, 0x3b, 59), (0x3b, 0x3c, 60), (0x3c, 0x3d, 61), (0x3d, 0x3e, 62),
    (0x3e, 0x3f, 63), (0x3f, 0x40, 64), (0x40, 0x41, 65), (0x41, 0x42, 66), (0x42, 0x43, 67),
    (0x43, 0x44, 68), (0x44, 0x57, 87), (0x45, 0x58, 88),
    // Print Screen, Scroll Lock, Pause (which has no single scancode, see windows.rs)
    (0x46, 0xe037, 99), (0x47, 0x46, 70), (0x48, 0xe11d, 119),
    // Insert, Home, Page Up, Delete, End, Page Down, Right, Left, Down, Up
    (0x49, 0xe052, 110), (0x4a, 0xe047, 102), (0x4b, 0xe049, 104), (0x4c, 0xe053, 111),
    (0x4d, 0xe04f, 107), (0x4e, 0xe051, 109), (0x4f, 0xe04d, 106), (0x50, 0xe04b, 105),
    (0x51, 0xe050, 108), (0x52, 0xe048, 103),
    // Numpad: Num Lock / * - + Enter 1 to 9, 0 .
    (0x53, 0x45, 69), (0x54, 0xe035, 98), (0x55, 0x37, 55), (0x56, 0x4a, 74), (0x57, 0x4e, 78),
    (0x58, 0xe01c, 96), (0x59, 0x4f, 79), (0x5a, 0x50, 80), (0x5b, 0x51, 81), (0x5c, 0x4b, 75),
    (0x5d, 0x4c, 76), (0x5e, 0x4d, 77), (0x5f, 0x47, 71), (0x60, 0x48, 72), (0x61, 0x49, 73),
    (0x62, 0x52, 82), (0x63, 0x53, 83),
    // ISO key beside left Shift, Menu, numpad =
    (0x64, 0x56, 86), (0x65, 0xe05d, 127), (0x67, 0x59, 117),
    // F13 to F24
    (0x68, 0x64, 183), (0x69, 0x65, 184), (0x6a, 0x66, 185), (0x6b, 0x67, 186), (0x6c, 0x68, 187),
    (0x6d, 0x69, 188), (0x6e, 0x6a, 189), (0x6f, 0x6b, 190), (0x70, 0x6c, 191), (0x71, 0x6d, 192),
    (0x72, 0x6e, 193), (0x73, 0x76, 194),
    // Mute, Volume Up, Volume Down, Brazilian numpad .
    (0x7f, 0xe020, 113), (0x80, 0xe030, 115), (0x81, 0xe02e, 114), (0x85, 0x7e, 121),
    // Japanese Ro, Katakana/Hiragana, Yen, Henkan, Muhenkan, then Korean Hangul and Hanja
    (0x87, 0x73, 89), (0x88, 0x70, 93), (0x89, 0x7d, 124), (0x8a, 0x79, 92), (0x8b, 0x7b, 94),
    (0x90, 0x72, 122), (0x91, 0x71, 123),
    // Ctrl, Shift, Alt, Meta: left, then right
    (0xe0, 0x1d, 29), (0xe1, 0x2a, 42), (0xe2, 0x38, 56), (0xe3, 0xe05b, 125),
    (0xe4, 0xe01d, 97), (0xe5, 0x36, 54), (0xe6, 0xe038, 100), (0xe7, 0xe05c, 126),
];

#[cfg(any(windows, test))]
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Stroke {
    Unit(u16),
    /// HID usage.
    Key(u16),
}

/// Text as Windows key events, `true` for down.
#[cfg(any(windows, test))]
pub fn strokes(text: &str) -> Vec<(Stroke, bool)> {
    let mut strokes = Vec::with_capacity(text.len() * 2);
    for c in text.replace("\r\n", "\n").chars() {
        let mut units = [0; 2];
        let parts: Vec<_> = match c {
            '\n' | '\r' => vec![Stroke::Key(0x28)],
            '\t' => vec![Stroke::Key(0x2b)],
            _ => c
                .encode_utf16(&mut units)
                .iter()
                .map(|&u| Stroke::Unit(u))
                .collect(),
        };
        // Both halves of a pair go down before either comes up: some apps drop a split pair.
        strokes.extend(parts.iter().map(|&part| (part, true)));
        strokes.extend(parts.iter().map(|&part| (part, false)));
    }
    strokes
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    #[test]
    fn table_is_sane() {
        let unique = |of: fn(&(u16, u16, u16)) -> u16| {
            // The ISO # key and the ANSI \ key are one key.
            let keys = KEYS.iter().filter(|key| key.0 != 0x32);
            keys.map(of).collect::<HashSet<_>>().len() == KEYS.len() - 1
        };
        assert!(unique(|key| key.0) && unique(|key| key.1) && unique(|key| key.2));
        for &(usage, scan, evdev) in KEYS {
            // Linux took its first 88 codes from the same PS/2 set.
            if scan <= 0x58 {
                assert_eq!(scan, evdev, "usage {usage:#x}");
            } else {
                assert!(evdev > 0x58, "usage {usage:#x}");
            }
        }
        // Every key of a full-size keyboard, modifiers included.
        for usage in (0x04..=0x65).chain(0xe0..=0xe7) {
            assert!(find(usage).is_ok(), "usage {usage:#x}");
        }
        assert!(find(0).is_err() && find(0x66).is_err() && find(u16::MAX).is_err());
    }

    #[test]
    fn text_order() {
        use Stroke::*;
        // ก่ is two characters, each its own key press.
        assert_eq!(
            strokes("ก่"),
            [
                (Unit(0x0e01), true),
                (Unit(0x0e01), false),
                (Unit(0x0e48), true),
                (Unit(0x0e48), false),
            ]
        );
        assert_eq!(
            strokes("😀"),
            [
                (Unit(0xd83d), true),
                (Unit(0xde00), true),
                (Unit(0xd83d), false),
                (Unit(0xde00), false),
            ]
        );
        let enter = [(Key(0x28), true), (Key(0x28), false)];
        assert_eq!(strokes("\r\n"), enter);
        assert_eq!(strokes("\n"), enter);
        assert_eq!(strokes("\t"), [(Key(0x2b), true), (Key(0x2b), false)]);
    }
}
