//! Names that come from the other side, before they become local paths.

/// The name as a path component that stays in its folder and means only itself here, or `None`.
pub fn local(name: &[u8]) -> Option<String> {
    check(name, cfg!(windows))
}

/// `local` for Windows or for any other system.
pub fn check(name: &[u8], windows: bool) -> Option<String> {
    // shortcut: bytes that are not UTF-8 become U+FFFD in the local copy, use OsStr on Unix when
    // someone needs them back unchanged.
    let name = String::from_utf8_lossy(name).into_owned();
    if matches!(&*name, "" | "." | "..") || name.contains(['/', '\0']) {
        return None;
    }
    if windows {
        let forbidden = |c: char| c < ' ' || r#"\:*?"<>|"#.contains(c);
        let stem = name.split('.').next()?.trim_end().to_uppercase();
        let device = match stem.strip_prefix("COM").or(stem.strip_prefix("LPT")) {
            Some(number) => {
                number.chars().count() == 1 && number.contains(|c| "0123456789¹²³".contains(c))
            }
            None => matches!(&*stem, "CON" | "PRN" | "AUX" | "NUL" | "CONIN$" | "CONOUT$"),
        };
        if device || name.contains(forbidden) || name.ends_with(['.', ' ']) {
            return None;
        }
    }
    Some(name)
}

/// What follows the last separator of a remote path.
pub fn last(path: &[u8]) -> &[u8] {
    let path = path.strip_suffix(b"/").unwrap_or(path);
    path.rsplit(|b| *b == b'/').next().unwrap_or_default()
}

pub fn join(folder: &[u8], name: &[u8]) -> Vec<u8> {
    let separator: &[u8] = if folder.ends_with(b"/") { b"" } else { b"/" };
    [folder, separator, name].concat()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hostile_names_are_refused() {
        for name in ["", ".", "..", "../x", "/etc/passwd", "a/b", "a\0b"] {
            assert_eq!(check(name.as_bytes(), false), None, "{name:?}");
            assert_eq!(check(name.as_bytes(), true), None, "{name:?}");
        }
        for name in [
            r"..\x",
            r"C:\x",
            "C:x",
            "file:stream",
            "file::$DATA",
            "CON",
            "con.txt",
            "nul .txt",
            "COM1",
            "lpt9.log",
            "COM¹",
            "CONIN$",
            "a.",
            "a ",
            "a\nb",
            "a?",
            "a*",
            "a|b",
            "\"a\"",
        ] {
            assert_eq!(check(name.as_bytes(), true), None, "{name:?}");
        }
        for name in [
            "a.txt",
            ".bashrc",
            "...x",
            "COM",
            "COM10",
            "console",
            "ไทย.txt",
            "a b",
        ] {
            assert_eq!(check(name.as_bytes(), true).as_deref(), Some(name));
        }
        assert_eq!(check(b"a\xffb", true).as_deref(), Some("a\u{fffd}b"));
        assert_eq!(check(b"a:b", false).as_deref(), Some("a:b"));
    }

    #[test]
    fn the_last_part_of_a_path() {
        assert_eq!(last(b"/a/b"), b"b");
        assert_eq!(last(b"/a/b/"), b"b");
        assert_eq!(last(b"b"), b"b");
        assert_eq!(last(b"/"), b"");
        assert_eq!(join(b"/", b"a"), b"/a");
        assert_eq!(join(b"/a", b"b"), b"/a/b");
    }
}
