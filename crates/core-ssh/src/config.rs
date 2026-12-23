//! Reads an ssh_config file, to take over its hosts. It is only read: nothing it names is run, and
//! nothing is opened but what it includes.
use crate::dial::Address;
use crate::messages::*;
use crate::vault::{Host, Settings};
use anyhow::{Result, anyhow, ensure};
use std::collections::VecDeque;
use std::env::home_dir;
use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::rc::Rc;

/// Of one file, and of all that a file includes. It can include itself.
const MAX_BYTES: usize = 1 << 20;
const MAX_HOSTS: usize = 2_000;
const MAX_DEPTH: usize = 16;

/// What is neither taken over nor missed: it changes nothing here, or not how to get to a host.
const IGNORED: [&str; 26] = [
    "addkeystoagent",
    "batchmode",
    "checkhostip",
    "compression",
    "connectionattempts",
    "connecttimeout",
    "controlmaster",
    "controlpath",
    "controlpersist",
    "forwardagent",
    "forwardx11",
    "forwardx11trusted",
    "hashknownhosts",
    "identitiesonly",
    "ignoreunknown",
    "loglevel",
    "passwordauthentication",
    "preferredauthentications",
    "pubkeyauthentication",
    "requesttty",
    "serveralivecountmax",
    "serveraliveinterval",
    "tcpkeepalive",
    "updatehostkeys",
    "usekeychain",
    "visualhostkey",
];

/// A host in the file. Its id is its name there, and so are its jumps.
#[derive(Clone, Debug, PartialEq)]
pub struct Found {
    pub host: Host,
    pub key_files: Vec<String>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LeftOut {
    Match,
    Include,
    Unsupported,
}

/// A line that was not understood, so that what it asks for is missing.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LeftOutLine {
    pub file: String,
    pub line: u32,
    pub text: String,
    pub why: LeftOut,
}

#[derive(Debug)]
pub struct Config {
    pub path: String,
    pub hosts: Vec<Found>,
    pub left_out: Vec<LeftOutLine>,
}

/// Reads the user's own file without a `path`. Saves nothing.
pub fn read_config(path: Option<&Path>) -> Result<Config> {
    let own = || Some(home_dir()?.join(".ssh/config"));
    let path = path.map(PathBuf::from).or_else(own);
    let path = path.ok_or_else(|| anyhow!(NOT_FOUND))?;
    let mut reader = Reader::default();
    reader.read(&path, read_text(&path)?, &Scope::default(), 0);
    Ok(Config {
        path: path.display().to_string(),
        hosts: reader.hosts(),
        left_out: reader.left_out,
    })
}

/// A text file of ordinary size.
pub fn read_text(path: &Path) -> Result<String> {
    let failed = |e: std::io::Error| match e.kind() {
        std::io::ErrorKind::NotFound => detailed(NOT_FOUND, path.display()),
        std::io::ErrorKind::PermissionDenied => detailed(DENIED, path.display()),
        _ => detailed(LOCAL_FILES, format!("{}: {e}", path.display())),
    };
    // Opening a pipe would wait for ever.
    let is_file = fs::metadata(path).map_err(failed)?.is_file();
    ensure!(is_file, detailed(LOCAL_FILES, path.display()));
    let mut text = vec![];
    let file = File::open(path).map_err(failed)?;
    file.take(MAX_BYTES as u64 + 1)
        .read_to_end(&mut text)
        .map_err(failed)?;
    let fits = text.len() <= MAX_BYTES;
    ensure!(
        fits,
        detailed(LOCAL_FILES, format!("{} is too big", path.display()))
    );
    Ok(String::from_utf8_lossy(&text).into_owned())
}

/// A path as the file writes it, which can begin with the home folder.
pub fn expand(path: &str) -> PathBuf {
    let rest = path.strip_prefix("~/").or(path.strip_prefix("%d/"));
    match (rest, home_dir()) {
        (Some(rest), Some(home)) => home.join(rest),
        _ => path.into(),
    }
}

/// The patterns of a `Host` line, and of those around the `Include` that led to it. All must fit.
type Scope = Rc<Vec<Rc<Vec<String>>>>;

struct Line {
    scope: Scope,
    keyword: String,
    arguments: Vec<String>,
    from: LeftOutLine,
}

#[derive(Default)]
struct Reader {
    lines: Vec<Line>,
    /// Host names without wildcards, in order.
    names: Vec<String>,
    left_out: Vec<LeftOutLine>,
    bytes: usize,
}

impl Reader {
    fn read(&mut self, path: &Path, text: String, outer: &Scope, depth: usize) {
        self.bytes += text.len() + 1000; // of work, for an empty one
        let mut scope = outer.clone();
        // Whether the lines belong to a `Match`, which was left out as a whole.
        let mut skipped = false;
        for (i, text) in text.lines().enumerate() {
            let Some((keyword, arguments)) = words(text) else {
                continue;
            };
            let from = |why| LeftOutLine {
                file: path.display().to_string(),
                line: i as u32 + 1,
                text: text.trim().chars().take(200).collect(),
                why,
            };
            match &*keyword {
                "host" => {
                    skipped = false;
                    let fixed = |name: &&String| !name.contains(['*', '?', '!']);
                    for name in arguments.iter().filter(fixed) {
                        if !self.names.contains(name) && self.names.len() < MAX_HOSTS {
                            self.names.push(name.clone());
                        }
                    }
                    let mut all = outer.to_vec();
                    all.push(arguments.into());
                    scope = all.into();
                }
                "match" => {
                    skipped = true;
                    self.left_out.push(from(LeftOut::Match));
                }
                _ if skipped => {}
                "include" => {
                    let mut all = depth < MAX_DEPTH;
                    for pattern in arguments.iter().filter(|_| depth < MAX_DEPTH) {
                        let Some(included) = files(pattern) else {
                            all = false;
                            continue;
                        };
                        for file in included {
                            if self.bytes > MAX_BYTES {
                                all = false;
                                break;
                            }
                            match read_text(&file) {
                                Ok(text) => self.read(&file, text, &scope, depth + 1),
                                Err(_) => all = false,
                            }
                        }
                    }
                    if !all {
                        self.left_out.push(from(LeftOut::Include));
                    }
                }
                keyword if IGNORED.contains(&keyword) => {}
                _ => self.lines.push(Line {
                    scope: scope.clone(),
                    from: from(LeftOut::Unsupported),
                    keyword,
                    arguments,
                }),
            }
        }
    }

    fn hosts(&mut self) -> Vec<Found> {
        let lines = std::mem::take(&mut self.lines);
        let mut left = vec![false; lines.len()];
        let names = std::mem::take(&mut self.names).into_iter();
        let mut open: VecDeque<_> = names
            .map(|name| Jump {
                id: name.clone(),
                name,
                user: None,
                port: None,
            })
            .collect();
        let mut hosts: Vec<Found> = vec![];
        while let Some(next) = open.pop_front() {
            if hosts.len() >= MAX_HOSTS || hosts.iter().any(|found| found.host.id == next.id) {
                continue;
            }
            // Those of the file come first, so a jump that has lines of its own is not made up.
            open.extend(take(next, &lines, &mut left, &mut hosts));
        }
        let left = lines.into_iter().zip(left).filter(|(_, left)| *left);
        self.left_out.extend(left.map(|(line, _)| line.from));
        hosts
    }
}

/// Adds what the lines say of a host, and returns its jumps.
fn take(host: Jump, lines: &[Line], left: &mut [bool], hosts: &mut Vec<Found>) -> Vec<Jump> {
    let Jump {
        id,
        name,
        user,
        port,
    } = host;
    let mut settings = Settings {
        user,
        ..Settings::default()
    };
    let (mut address, mut port, mut key_files) = (None, port, vec![]);
    let mut jumps: Option<Vec<Jump>> = None;
    let mut last: Option<(&Scope, bool)> = None;
    for (i, line) in lines.iter().enumerate() {
        // Mostly the same as for the line before.
        if last.is_none_or(|(scope, _)| !Rc::ptr_eq(scope, &line.scope)) {
            let fits = line.scope.iter().all(|patterns| matches(patterns, &name));
            last = Some((&line.scope, fits));
        }
        if last.is_some_and(|(_, fits)| !fits) {
            continue;
        }
        let value = line.arguments.first().cloned().unwrap_or_default();
        // The first line that fits decides, as for ssh.
        let understood = match &*line.keyword {
            "hostname" => {
                let value = value.replace("%h", &name);
                let good = is_host(&value);
                address = address.or(good.then_some(value));
                good
            }
            "port" => {
                let value = value.parse().ok().filter(|port| *port > 0);
                port = port.or(value);
                value.is_some()
            }
            "user" => {
                settings.user.get_or_insert(value);
                true
            }
            "identityfile" => {
                let unknown = value.strip_prefix("%d/").unwrap_or(&value).contains('%');
                if value != "none" && !unknown && !key_files.contains(&value) {
                    key_files.push(value);
                }
                !unknown
            }
            "proxyjump" => {
                let way = match &*value {
                    "none" => Some(vec![]),
                    way => way.split(',').map(jump).collect(),
                };
                let understood = way.is_some();
                jumps = jumps.or(way);
                understood
            }
            "setenv" => {
                let variables = settings.variables.get_or_insert_default();
                let pairs = line.arguments.iter().map(|pair| pair.split_once('='));
                for (name, value) in pairs.clone().flatten() {
                    if !variables.iter().any(|(known, _)| known == name) {
                        variables.push((name.into(), value.into()));
                    }
                }
                pairs.clone().all(|pair| pair.is_some())
            }
            "proxycommand" => value == "none",
            _ => false,
        };
        left[i] |= !understood;
    }
    let address = address.unwrap_or(name);
    if !is_host(&address) {
        return vec![];
    }
    let jumps = jumps.unwrap_or_default();
    if !jumps.is_empty() {
        settings.jumps = Some(jumps.iter().map(|jump| jump.id.clone()).collect());
    }
    hosts.push(Found {
        host: Host {
            name: id.clone(),
            id,
            addresses: vec![Address {
                host: address,
                port: port.unwrap_or(22),
            }],
            group: None,
            tags: vec![],
            os: None,
            settings,
        },
        key_files,
    });
    jumps
}

/// The keyword in small letters, and what follows. `None` for an empty line or a comment.
fn words(line: &str) -> Option<(String, Vec<String>)> {
    let line = line.trim();
    if line.starts_with('#') {
        return None;
    }
    let end = line
        .find(|c: char| c.is_whitespace() || c == '=')
        .unwrap_or(line.len());
    let (keyword, rest) = line.split_at(end);
    let rest = rest.trim_start();
    let mut rest = rest.strip_prefix('=').unwrap_or(rest).trim_start();
    let mut words = vec![];
    while !rest.is_empty() && !rest.starts_with('#') {
        let mut word = String::new();
        let mut quoted = false;
        let mut end = rest.len();
        for (i, c) in rest.char_indices() {
            match c {
                '"' => quoted = !quoted,
                c if c.is_whitespace() && !quoted => {
                    end = i;
                    break;
                }
                c => word.push(c),
            }
        }
        words.push(word);
        rest = rest[end..].trim_start();
    }
    (!keyword.is_empty()).then(|| (keyword.to_ascii_lowercase(), words))
}

/// A host to look up in the file, with what its place in a `ProxyJump` says of it.
struct Jump {
    /// The whole text.
    id: String,
    name: String,
    user: Option<String>,
    port: Option<u16>,
}

/// Reads `user@host:port`.
fn jump(text: &str) -> Option<Jump> {
    let text = text.trim();
    let id = text.strip_prefix("ssh://").unwrap_or(text);
    let (user, at) = match id.rsplit_once('@') {
        Some((user, at)) => (Some(user.to_owned()), at),
        None => (None, id),
    };
    let (name, port) = match at.strip_prefix('[').and_then(|at| at.split_once(']')) {
        Some((name, rest)) => (name, rest.strip_prefix(':')),
        None => match at.split_once(':') {
            Some((name, port)) if !port.contains(':') => (name, Some(port)),
            _ => (at, None),
        },
    };
    let port = port.map(|port| port.parse().ok().filter(|port| *port > 0));
    let (id, name) = (id.to_owned(), name.to_owned());
    let good = is_host(&name) && port != Some(None);
    good.then_some(Jump {
        id,
        name,
        user,
        port: port.flatten(),
    })
}

fn is_host(host: &str) -> bool {
    let fits = |c: char| c.is_alphanumeric() || "._-:".contains(c);
    !host.is_empty() && !host.starts_with('-') && host.chars().all(fits)
}

/// Whether one of the patterns fits, and none that begins with `!`.
fn matches(patterns: &[String], name: &str) -> bool {
    let mut any = false;
    for pattern in patterns {
        match pattern.strip_prefix('!') {
            Some(pattern) if fits(pattern.as_bytes(), name.as_bytes()) => return false,
            Some(_) => {}
            None => any |= fits(pattern.as_bytes(), name.as_bytes()),
        }
    }
    any
}

/// `*` and `?` as in a shell. Never goes back further than to the last `*`, so it stays fast.
fn fits(pattern: &[u8], name: &[u8]) -> bool {
    let (mut p, mut n) = (0, 0);
    let mut star = None;
    while n < name.len() {
        match pattern.get(p) {
            Some(b'*') => {
                star = Some((p, n));
                p += 1;
            }
            Some(c) if *c == b'?' || *c == name[n] => {
                p += 1;
                n += 1;
            }
            _ => {
                let Some((at, taken)) = &mut star else {
                    return false;
                };
                *taken += 1;
                (p, n) = (*at + 1, *taken);
            }
        }
    }
    pattern[p..].iter().all(|c| *c == b'*')
}

/// The files an `Include` means, in order. `None` for what cannot be told.
fn files(pattern: &str) -> Option<Vec<PathBuf>> {
    let path = expand(pattern);
    let path = match path.is_absolute() {
        true => path,
        false => home_dir()?.join(".ssh").join(path),
    };
    let wild = |text: &str| text.contains(['*', '?', '[', '%', '$']);
    let (folder, name) = (path.parent()?.to_str()?, path.file_name()?.to_str()?);
    // shortcut: only the last part of a path can have wildcards, walk the folders when needed.
    if wild(folder) || name.contains(['[', '%', '$']) {
        return None;
    }
    if !wild(name) {
        return Some(vec![path]);
    }
    let mut found = vec![];
    for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
        let entry_name = entry.file_name();
        let entry_name = entry_name.as_encoded_bytes();
        let hidden = entry_name.starts_with(b".") && !name.starts_with('.');
        if fits(name.as_bytes(), entry_name) && !hidden && entry.path().is_file() {
            found.push(entry.path());
        }
    }
    found.sort();
    Some(found)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hosts_as_ssh_would_see_them() {
        let dir = tempfile::tempdir().unwrap();
        let path = |name: &str| dir.path().join(name);
        let write = |name: &str, text: &str| fs::write(path(name), text).unwrap();
        let include = path("part*").display().to_string();
        let config = format!(
            "# mine\nHost web *.lan !no.lan\n  HostName %h.example.com\n  Port=2222\nport 9\n\
             Host db\n\tUser \"the admin\" # not me\n  HostName 10.0.0.5\n  \
             ProxyJump web,me@gate:2200\n  LocalForward 1 a:2\n  SetEnv A=1 \"B=x y\"\n\
             Match user x\n  Port 1\n  \
             Host inner\nInclude {include}\nInclude /nowhere/x\nInclude ~/*/y\n\
             Host -bad\nHost gate\n Hostname gate.example.com\n ProxyCommand nc %h\n\
             Host *\n User me\n IdentityFile ~/.ssh/id\n IdentityFile ~/.ssh/%h\n\
             ServerAliveInterval 5\n"
        );
        write("config", &config);
        write("part1", "Port 7\nHost deep inner\n User deep\n");
        write("part2", &format!("Include {}\n", path("part2").display())); // for ever
        write(".part3", "User hidden\n");
        let config = read_config(Some(&path("config"))).unwrap();
        let shown: Vec<_> = config
            .hosts
            .iter()
            .map(|Found { host, key_files }| {
                assert_eq!(key_files, &["~/.ssh/id"]);
                let Address { host: at, port } = &host.addresses[0];
                let user = host.settings.user.as_deref().unwrap();
                let way = host.settings.jumps.clone().unwrap_or_default().join(",");
                format!("{}={user}@{at}:{port}<{way}", host.id)
            })
            .collect();
        assert_eq!(
            shown,
            [
                "web=me@web.example.com:2222<",
                "db=the admin@10.0.0.5:22<web,me@gate:2200",
                "inner=deep@inner:7<",
                // Its lines are for `inner` only.
                "deep=me@deep:22<",
                "gate=me@gate.example.com:22<",
                "me@gate:2200=me@gate.example.com:2200<",
            ]
        );
        let variables = config.hosts[1].host.settings.variables.clone().unwrap();
        assert_eq!(
            variables,
            [("A".into(), "1".into()), ("B".into(), "x y".into())]
        );
        let mut left: Vec<_> = config
            .left_out
            .iter()
            .map(|left| (left.why, left.text.split(' ').next().unwrap()))
            .collect();
        left.sort_by_key(|(why, word)| (*why as u8, *word));
        left.dedup();
        use LeftOut::*;
        assert_eq!(
            left,
            [
                (Match, "Match"),
                (Include, "Include"),
                (Unsupported, "IdentityFile"),
                (Unsupported, "LocalForward"),
                (Unsupported, "ProxyCommand"),
            ]
        );
        assert!(is(&read_config(Some(&path("no"))).unwrap_err(), NOT_FOUND));
        #[cfg(unix)]
        assert!(read_config(Some(Path::new("/dev/zero"))).is_err());
        // Many ways into the same file do not take for ever.
        let bomb = format!(
            "Include{}\n",
            format!(" {}", path("bomb").display()).repeat(5000)
        );
        write("bomb", &bomb);
        read_config(Some(&path("bomb"))).unwrap();
        assert!(!fits(b"*a*a*a*a*a*a*a*b", "a".repeat(5000).as_bytes()));
    }
}
