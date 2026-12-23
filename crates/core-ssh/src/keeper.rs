//! Programs on an ordinary server that keep a shell alive without us, if the server has them.
//! Nothing is installed or written there, and the user's own tmux and screen stay as they are.

const PATH: &str =
    "PATH=$PATH:/usr/local/bin:/opt/homebrew/bin SYSSCREENRC=/dev/null; export SYSSCREENRC";
/// A server of its own, no settings of the user, UTF-8 whatever the locale says.
const TMUX: &str = "tmux -u -L zero-link -f /dev/null";
const SCREEN: &str = "screen -c /dev/null -U";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Tool {
    Tmux,
    Screen,
}

/// What a server was found to have.
#[derive(Debug, Default, PartialEq, Eq)]
pub struct Found {
    pub tmux: bool,
    pub screen: bool,
    /// Whether the session asked for still runs.
    pub alive: bool,
    /// The `ID` of its /etc/os-release, `macos`, or what `uname` says.
    pub os: Option<String>,
}

/// Any shell passes this on unchanged to a shell of the POSIX kind.
fn sh(script: &str) -> String {
    format!("sh -c {}", quote(script))
}

pub fn quote(text: &str) -> String {
    format!("'{}'", text.replace('\'', r"'\''"))
}

/// The lines carry a mark, because some servers greet every command.
pub fn probe(session: Option<(Tool, &str)>) -> String {
    let alive = match session {
        Some((Tool::Tmux, name)) => format!("{TMUX} has-session -t {name}"),
        Some((Tool::Screen, name)) => format!("screen -ls {name} | grep -v Dead | grep [.]{name}"),
        None => "false".into(),
    };
    sh(&format!(
        "{PATH}; for t in tmux screen; do command -v $t >/dev/null 2>&1 && echo zero-link $t; done; \
         {{ {alive}; }} >/dev/null 2>&1 && echo zero-link alive; \
         ID=; . /etc/os-release 2>/dev/null; echo zero-link os \"${{ID:-$(uname -s)}}\""
    ))
}

/// `None` if the server did not understand the question.
pub fn found(output: &str) -> Option<Found> {
    let mut found = Found::default();
    for line in output
        .lines()
        .filter_map(|line| line.trim().strip_prefix("zero-link "))
    {
        match line.split_once(' ').unwrap_or((line, "")) {
            ("tmux", _) => found.tmux = true,
            ("screen", _) => found.screen = true,
            ("alive", _) => found.alive = true,
            ("os", "Darwin") => found.os = Some("macos".into()),
            ("os", name) => found.os = Some(name.to_lowercase()),
            _ => {}
        }
    }
    found.os.is_some().then_some(found)
}

/// Starts the login shell of the user in `folder`, with `variables`.
pub fn plain(folder: Option<&str>, variables: &[(String, String)]) -> String {
    sh(&shell(folder, variables))
}

fn shell(folder: Option<&str>, variables: &[(String, String)]) -> String {
    let mut script = String::from("unset TMUX TMUX_PANE STY; ");
    for (name, value) in variables {
        script += &format!("export {name}={}; ", quote(value));
    }
    if let Some(folder) = folder {
        script += &format!("cd {} 2>/dev/null; ", quote(folder));
    }
    script + "exec \"${SHELL:-/bin/sh}\" -l"
}

/// Starts a shell in a new session called `name` and shows it.
pub fn start(tool: Tool, name: &str, folder: Option<&str>, vars: &[(String, String)]) -> String {
    let shell = quote(&shell(folder, vars));
    match tool {
        // No status line and no key of its own. The last one lets lines scroll into the history
        // of the terminal that shows it, instead of using its alternate screen.
        Tool::Tmux => sh(&format!(
            "{PATH}; exec {TMUX} start-server \\; set -g status off \\; set -g prefix None \\; \
             set -g prefix2 None \\; set -s escape-time 10 \\; set -g history-limit 50000 \\; \
             set -g default-terminal screen-256color \\; \
             set -g terminal-overrides ',*:Tc:smcup@:rmcup@' \\; \
             new-session -s {name} {}",
            quote(&format!("exec sh -c {shell}"))
        )),
        // Byte 0377 is in no UTF-8 text, so it cannot be typed as the command key.
        // shortcut: lines do not reach the history of the terminal that shows it, because screen
        // ignores termcapinfo when it has no file to read it from.
        Tool::Screen => sh(&format!(
            "{PATH}; {SCREEN} -ln -T screen-256color -h 50000 -d -m -S {name} \
             sh -c {shell} || exit 1; for i in 1 2 3 4 5 6 7 8 9; do \
             screen -S {name} -X escape '\\377\\377' >/dev/null 2>&1 && break; sleep 0.2; done; \
             exec {SCREEN} -d -r {name}"
        )),
    }
}

/// Shows a session that still runs, and only here.
pub fn attach(tool: Tool, name: &str) -> String {
    match tool {
        Tool::Tmux => sh(&format!("{PATH}; exec {TMUX} attach-session -d -t {name}")),
        Tool::Screen => sh(&format!("{PATH}; exec {SCREEN} -d -r {name}")),
    }
}

pub fn end(tool: Tool, name: &str) -> String {
    match tool {
        Tool::Tmux => sh(&format!("{PATH}; {TMUX} kill-session -t {name}")),
        Tool::Screen => sh(&format!("{PATH}; screen -S {name} -X quit")),
    }
}

/// Finds the folder a shell reports in its output (OSC 7, `ESC ] 7 ; file://host/path BEL`).
#[derive(Default)]
pub struct Folder {
    pub path: Option<String>,
    /// The beginning of a report whose end is still to come.
    held: Vec<u8>,
}

impl Folder {
    pub fn read(&mut self, output: &[u8]) {
        const START: &[u8] = b"\x1b]7;";
        for byte in output {
            self.held.push(*byte);
            let n = self.held.len().min(START.len());
            if self.held[..n] != START[..n] || self.held.len() > 8 << 10 {
                self.held.clear();
                if *byte == START[0] {
                    self.held.push(*byte);
                }
            } else if self.held.len() > START.len() && matches!(byte, 7 | 0x1b) {
                let report = &self.held[START.len()..self.held.len() - 1];
                self.path = folder(report).or(self.path.take());
                self.held.clear();
            }
        }
    }
}

fn folder(report: &[u8]) -> Option<String> {
    let rest = std::str::from_utf8(report).ok()?.strip_prefix("file://")?;
    let mut path = vec![];
    let mut bytes = rest[rest.find('/')?..].bytes();
    while let Some(byte) = bytes.next() {
        path.push(match byte {
            b'%' => {
                let digits = [bytes.next()?, bytes.next()?];
                u8::from_str_radix(std::str::from_utf8(&digits).ok()?, 16).ok()?
            }
            byte => byte,
        });
    }
    String::from_utf8(path)
        .ok()
        .filter(|path| !path.contains(char::is_control))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn folders_are_found_in_any_pieces() {
        let output =
            b"a\x1b]0;title\x07\x1b\x1b]7;file://host/home/a%20b\x07$ \x1b]7;file:///c'd\x1b\\";
        for size in 1..output.len() {
            let mut folder = Folder::default();
            output.chunks(size).for_each(|piece| folder.read(piece));
            assert_eq!(folder.path.as_deref(), Some("/c'd"));
        }
        let mut folder = Folder::default();
        folder.read(&output[..40]);
        assert_eq!(folder.path.as_deref(), Some("/home/a b"));
        folder.read(b"\x1b]7;file://h/a%0ab\x07\x1b]7;file://h/%zz\x07\x1b]7;nothing\x07");
        assert_eq!(folder.path.as_deref(), Some("/home/a b"));
    }

    #[test]
    fn answers_are_read_among_greetings() {
        let output = "Welcome!\nzero-link tmux\r\nzero-link alive\nzero-link os Darwin\n";
        let expected = Found {
            tmux: true,
            screen: false,
            alive: true,
            os: Some("macos".into()),
        };
        assert_eq!(found(output), Some(expected));
        assert_eq!(
            found("'sh' is not recognized as an internal or external command"),
            None
        );
    }
}
