//! Names of files that come from another device.

/// Leaves room for a number within the 255 bytes that file systems allow.
const MAX_NAME: usize = 200;

/// A name that is one path component on every system, and shows as what it is.
pub fn clean(name: &str) -> String {
    let last = name.rsplit(['/', '\\']).next().unwrap_or_default();
    // Not control characters, but they let a name disguise its ending, or show nothing at all.
    let hidden = |c: char| {
        matches!(c, '\u{ad}' | '\u{61c}' | '\u{180e}' | '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}')
            || matches!(c, '\u{2060}'..='\u{206f}' | '\u{feff}' | '\u{fff9}'..='\u{fffb}')
            || matches!(c, '\u{e0000}'..='\u{e007f}')
    };
    let visible = last.chars().filter(|c| !c.is_control() && !hidden(*c));
    let safe = visible.map(|c| if r#"<>:"|?*"#.contains(c) { '_' } else { c });
    let safe: String = safe.collect();
    let (stem, ending) = split(trim(&safe));
    // One that long is no ending.
    let (stem, ending) = if ending.len() > 20 {
        (trim(&safe), "")
    } else {
        (stem, ending)
    };
    let stem = &stem[..stem.floor_char_boundary(MAX_NAME - ending.len())];
    let name = format!("{stem}{ending}");
    match trim(&name) {
        "" => "file".into(),
        // What is left are names of devices, like CON.
        name if core_ssh::check_name(name.as_bytes(), true).is_none() => format!("_{name}"),
        name => name.into(),
    }
}

/// `name`, or with a number when something else has it.
pub fn numbered(name: &str, number: u32) -> String {
    let (stem, ending) = split(name);
    match number {
        0 => name.into(),
        _ => format!("{stem} ({number}){ending}"),
    }
}

fn trim(name: &str) -> &str {
    name.trim_start().trim_end_matches([' ', '.'])
}

/// The ending has its dot. A name that only begins with one has none.
fn split(name: &str) -> (&str, &str) {
    name.split_at(name.rfind('.').filter(|at| *at > 0).unwrap_or(name.len()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hostile_names_become_harmless() {
        for (name, safe) in [
            ("a.txt", "a.txt"),
            ("รูป ก.jpg", "รูป ก.jpg"),
            (".bashrc", ".bashrc"),
            ("../../etc/passwd", "passwd"),
            (r"..\..\x.dll", "x.dll"),
            (r"C:\x", "x"),
            ("C:x", "C_x"),
            ("file::$DATA", "file__$DATA"),
            ("a\0b\nc\u{7f}.txt", "abc.txt"),
            ("photo\u{202e}gpj.exe", "photogpj.exe"),
            ("\u{200b}\u{feff}", "file"),
            ("a.txt. . .", "a.txt"),
            ("  a", "a"),
            ("CON", "_CON"),
            ("nul.txt", "_nul.txt"),
            ("com1 .log", "_com1 .log"),
            ("a?*|<>\".txt", "a______.txt"),
            ("..", "file"),
            ("a/", "file"),
            ("", "file"),
        ] {
            assert_eq!(clean(name), safe, "{name:?}");
        }
        for name in ["ก".repeat(500) + ".tar", "x.".to_owned() + &"y".repeat(500)] {
            let safe = clean(&name);
            assert!(safe.len() <= MAX_NAME, "{}", safe.len());
            assert_eq!(safe.ends_with(".tar"), name.ends_with(".tar"));
            assert_eq!(clean(&safe), safe);
        }
    }

    #[test]
    fn numbers_go_before_the_ending() {
        assert_eq!(numbered("a.txt", 0), "a.txt");
        assert_eq!(numbered("a.txt", 2), "a (2).txt");
        assert_eq!(numbered("a", 1), "a (1)");
        assert_eq!(numbered(".env", 1), ".env (1)");
    }
}
