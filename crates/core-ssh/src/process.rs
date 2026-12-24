//! Programs started for a peer: their pipes or terminal, and their certain end.
use anyhow::{Context, Result};
use portable_pty::{Child, CommandBuilder, MasterPty, PtySize, native_pty_system};
use std::io::{Read, Write};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::thread;
use std::time::Duration;
use tokio::sync::{mpsc, oneshot};
use tokio::time::sleep;

/// What a program still prints after its end is waited for as long as it keeps coming.
const DRAIN: Duration = Duration::from_millis(250);

pub struct Terminal {
    pub term: String,
    pub cols: u16,
    pub rows: u16,
}

impl Terminal {
    fn size(cols: u16, rows: u16) -> PtySize {
        PtySize {
            rows: rows.max(1),
            cols: cols.max(1),
            ..Default::default()
        }
    }
}

/// Dropping it ends the program and everything the program started.
pub struct Control {
    input: Option<mpsc::Sender<Vec<u8>>>,
    /// `Mutex` only because the type is not `Sync`.
    pty: Mutex<Option<Box<dyn MasterPty + Send>>>,
    tree: Option<tree::Tree>,
}

pub struct Output {
    chunks: mpsc::Receiver<(Stream, Vec<u8>)>,
    exit: oneshot::Receiver<u32>,
    code: Option<u32>,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Stream {
    Out,
    Error,
}

/// Starts `command`, or the default shell of the user. Blocks for a moment.
pub fn start(command: Option<&str>, terminal: Option<&Terminal>) -> Result<(Control, Output)> {
    match terminal {
        Some(terminal) => in_terminal(command, terminal),
        None => with_pipes(command.unwrap_or_default()),
    }
}

fn in_terminal(command: Option<&str>, terminal: &Terminal) -> Result<(Control, Output)> {
    let pair = native_pty_system().openpty(Terminal::size(terminal.cols, terminal.rows))?;
    let listed = command.and_then(|c| shells().into_iter().find(|s| s.join(" ") == c));
    let mut builder = match (listed, command) {
        (Some(shell), _) => CommandBuilder::from_argv(shell.into_iter().map(Into::into).collect()),
        (None, Some(command)) => {
            let mut builder = CommandBuilder::new(interpreter());
            builder.args([RUN, command]);
            builder
        }
        (None, None) => default_shell(),
    };
    builder.env_remove("SHELL"); // the one from passwd, not the one that started this app
    #[cfg(target_os = "linux")]
    APPIMAGE.iter().for_each(|name| builder.env_remove(name));
    builder.env("TERM", &terminal.term);
    if let Some(home) = home() {
        builder.cwd(home);
    }
    let child = pair.slave.spawn_command(builder)?;
    let output = pair.master.try_clone_reader()?;
    // portable-pty's writer presses Enter when it is dropped, which would run a half-typed line.
    #[cfg(unix)]
    let input = {
        use std::os::fd::{BorrowedFd, OwnedFd};
        let fd = pair
            .master
            .as_raw_fd()
            .context("the terminal has no descriptor")?;
        // SAFETY: `pair.master` keeps the descriptor open.
        let fd: OwnedFd = unsafe { BorrowedFd::borrow_raw(fd) }.try_clone_to_owned()?;
        Box::new(std::fs::File::from(fd))
    };
    #[cfg(windows)]
    let input = pair.master.take_writer()?;
    attach(child, Some(pair.master), input, vec![(Stream::Out, output)])
}

fn with_pipes(command: &str) -> Result<(Control, Output)> {
    let mut builder = Command::new(interpreter());
    #[cfg(unix)]
    {
        use std::os::unix::process::CommandExt;
        builder.arg(RUN).arg(command);
        #[cfg(target_os = "linux")]
        for name in APPIMAGE {
            builder.env_remove(name);
        }
        // SAFETY: setsid is async-signal-safe.
        unsafe { builder.pre_exec(|| Ok(rustix::process::setsid().map(drop)?)) };
    }
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        // cmd has its own quoting: with /s it only strips the outer pair.
        builder
            .raw_arg(format!("/d /s /c \"{command}\""))
            .creation_flags(CREATE_NO_WINDOW);
    }
    if let Some(home) = home() {
        builder.current_dir(home);
    }
    builder
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut child = builder.spawn()?;
    let input = Box::new(child.stdin.take().context("no stdin")?);
    let output: Box<dyn Read + Send> = Box::new(child.stdout.take().context("no stdout")?);
    let error: Box<dyn Read + Send> = Box::new(child.stderr.take().context("no stderr")?);
    attach(
        Box::new(child),
        None,
        input,
        vec![(Stream::Out, output), (Stream::Error, error)],
    )
}

fn attach(
    child: Box<dyn Child + Send + Sync>,
    pty: Option<Box<dyn MasterPty + Send>>,
    mut input: Box<dyn Write + Send>,
    outputs: Vec<(Stream, Box<dyn Read + Send>)>,
) -> Result<(Control, Output)> {
    let tree = tree::Tree::new(&*child)?;
    let (input_tx, mut input_rx) = mpsc::channel::<Vec<u8>>(64);
    let (chunk_tx, chunks) = mpsc::channel(8);
    let (exit_tx, exit) = oneshot::channel();
    for (stream, mut output) in outputs {
        let chunks = chunk_tx.clone();
        thread::spawn(move || {
            let mut buffer = vec![0; 32 << 10];
            let mut wanted = true;
            // Reads on when nobody listens: Windows cannot close a terminal with output in it.
            while let Ok(n @ 1..) = output.read(&mut buffer) {
                wanted = wanted && chunks.blocking_send((stream, buffer[..n].to_vec())).is_ok();
            }
        });
    }
    thread::spawn(move || {
        while let Some(data) = input_rx.blocking_recv() {
            if input.write_all(&data).and_then(|()| input.flush()).is_err() {
                break;
            }
        }
    });
    let watched = tree.clone();
    thread::spawn(move || {
        let _ = exit_tx.send(watched.wait(child));
    });
    let control = Control {
        input: Some(input_tx),
        pty: Mutex::new(pty),
        tree: Some(tree),
    };
    Ok((
        control,
        Output {
            chunks,
            exit,
            code: None,
        },
    ))
}

impl Control {
    /// Where to send what the program reads, until [`end_input`](Self::end_input).
    pub fn input(&self) -> Option<&mpsc::Sender<Vec<u8>>> {
        self.input.as_ref()
    }

    pub fn end_input(&mut self) {
        self.input = None;
    }

    pub fn resize(&self, cols: u16, rows: u16) {
        if let Some(pty) = &*self.pty.lock().unwrap() {
            let _ = pty.resize(Terminal::size(cols, rows));
        }
    }
}

impl Drop for Control {
    fn drop(&mut self) {
        let (tree, pty) = (self.tree.take(), self.pty.lock().unwrap().take());
        if let Some(tree) = tree {
            tree.hang_up();
            thread::spawn(move || {
                tree.end();
                drop(pty); // Windows: waits until the reader above has emptied the terminal
            });
        }
    }
}

impl Output {
    /// The next output, or `None` when the program and its output have ended.
    pub async fn next(&mut self) -> Option<(Stream, Vec<u8>)> {
        loop {
            tokio::select! {
                biased;
                chunk = self.chunks.recv() => return chunk,
                code = &mut self.exit, if self.code.is_none() => self.code = Some(code.unwrap_or(1)),
                () = sleep(DRAIN), if self.code.is_some() => return None,
            }
        }
    }

    /// The exit code, once [`next`](Self::next) has returned `None`.
    pub async fn code(&mut self) -> u32 {
        match self.code {
            Some(code) => code,
            None => (&mut self.exit).await.unwrap_or(1),
        }
    }
}

pub fn home() -> Option<PathBuf> {
    std::env::home_dir().filter(|home| home.is_absolute())
}

/// What an AppImage sets for this app (`packaging/linux/AppRun`), not for the programs of its owner.
#[cfg(target_os = "linux")]
const APPIMAGE: [&str; 7] = [
    "APPDIR",
    "APPIMAGE",
    "ARGV0",
    "OWD",
    "GST_PLUGIN_SCANNER_1_0",
    "GST_PLUGIN_SYSTEM_PATH_1_0",
    "GST_REGISTRY_1_0",
];

#[cfg(unix)]
const RUN: &str = "-c";
#[cfg(windows)]
const RUN: &str = "/c";

/// What runs a command line: the user's shell, or cmd as in OpenSSH for Windows.
fn interpreter() -> String {
    let mut builder = CommandBuilder::new_default_prog();
    builder.env_remove("SHELL");
    builder.get_shell()
}

#[cfg(unix)]
fn default_shell() -> CommandBuilder {
    CommandBuilder::new_default_prog() // as a login shell
}

#[cfg(windows)]
fn default_shell() -> CommandBuilder {
    CommandBuilder::new("powershell.exe")
}

/// The shells a peer can choose from, as arguments, the default first.
#[cfg(unix)]
pub fn shells() -> Vec<Vec<String>> {
    let mut shells = vec![interpreter()];
    let listed = std::fs::read_to_string("/etc/shells").unwrap_or_default();
    for shell in listed
        .lines()
        .map(str::trim)
        .filter(|line| line.starts_with('/'))
    {
        let same = |known: &String| known.rsplit('/').next() == shell.rsplit('/').next();
        if !shells.iter().any(same) && std::path::Path::new(shell).exists() {
            shells.push(shell.into());
        }
    }
    shells.into_iter().map(|shell| vec![shell]).collect()
}

#[cfg(windows)]
pub fn shells() -> Vec<Vec<String>> {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    let mut shells = vec![vec!["powershell.exe".into()]];
    let path = std::env::var_os("PATH").unwrap_or_default();
    if std::env::split_paths(&path).any(|folder| folder.join("pwsh.exe").exists()) {
        shells.push(vec!["pwsh.exe".into()]);
    }
    shells.push(vec!["cmd.exe".into()]);
    let mut list = Command::new("wsl.exe");
    list.args(["--list", "--quiet"])
        .stdin(Stdio::null())
        .creation_flags(CREATE_NO_WINDOW);
    if let Ok(output) = list.output()
        && output.status.success()
    {
        for name in distributions(&output.stdout) {
            shells.push(vec!["wsl.exe".into(), "-d".into(), name]);
        }
    }
    shells
}

/// `wsl --list` prints UTF-16, unlike any other program.
#[cfg(any(windows, test))]
fn distributions(utf16: &[u8]) -> Vec<String> {
    let units = utf16.as_chunks().0.iter().copied();
    let text = String::from_utf16_lossy(&units.map(u16::from_le_bytes).collect::<Vec<_>>());
    let names = text
        .lines()
        .map(|line| line.trim_matches(['\u{feff}', '\0', ' ', '\r']));
    names
        .filter(|name| !name.is_empty())
        .map(Into::into)
        .collect()
}

/// A program is the leader of its own Unix session, so its descendants are found by that, unless
/// they made a session of their own.
// shortcut: a daemon that calls setsid survives, use a cgroup when that matters.
#[cfg(unix)]
mod tree {
    use portable_pty::Child;
    use rustix::process::{Pid, Signal, WaitId, WaitIdOptions, kill_process, waitid};
    use std::sync::{Arc, Mutex};
    use std::time::Duration;

    /// `None` once the leader is reaped: from then on its number may belong to someone else.
    #[derive(Clone)]
    pub struct Tree(Arc<Mutex<Option<Pid>>>);

    impl Tree {
        pub fn new(child: &dyn Child) -> anyhow::Result<Self> {
            let leader = child.process_id().and_then(|id| Pid::from_raw(id as i32));
            Ok(Self(Arc::new(Mutex::new(leader))))
        }

        pub fn wait(&self, mut child: Box<dyn Child + Send + Sync>) -> u32 {
            let leader = *self.0.lock().unwrap();
            if let Some(leader) = leader {
                let ended = WaitIdOptions::EXITED | WaitIdOptions::NOWAIT;
                while let Err(rustix::io::Errno::INTR) = waitid(WaitId::Pid(leader), ended) {}
            }
            self.kill();
            let mut leader = self.0.lock().unwrap();
            *leader = None;
            child.wait().map_or(1, |status| status.exit_code())
        }

        pub fn hang_up(&self) {
            self.signal(Signal::HUP);
            self.signal(Signal::CONT); // a stopped program could not end
        }

        /// Kills what has not ended a second after [`hang_up`](Self::hang_up).
        pub fn end(self) {
            for _ in 0..20 {
                if self.0.lock().unwrap().is_none() {
                    return;
                }
                std::thread::sleep(Duration::from_millis(50));
            }
            self.kill();
        }

        fn kill(&self) {
            for _ in 0..3 {
                self.signal(Signal::KILL); // again for what was started meanwhile
            }
        }

        fn signal(&self, signal: Signal) {
            let guard = self.0.lock().unwrap(); // held, so that nobody reaps the leader meanwhile
            let Some(leader) = *guard else { return };
            let _ = kill_process(leader, signal);
            for entry in std::fs::read_dir("/proc").into_iter().flatten().flatten() {
                let id = entry
                    .file_name()
                    .to_str()
                    .and_then(|name| name.parse().ok());
                if let Some(pid) = id.and_then(Pid::from_raw)
                    && session(pid) == Some(leader.as_raw_pid())
                {
                    let _ = kill_process(pid, signal);
                }
            }
        }
    }

    /// From /proc, because rustix panics on the 0 that getsid gives for some kernel threads.
    fn session(pid: Pid) -> Option<i32> {
        let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
        // The name before it can hold anything, brackets too.
        stat.rsplit_once(')')?
            .1
            .split_whitespace()
            .nth(3)?
            .parse()
            .ok()
    }
}

/// A program and its descendants share a job object, which also ends them if this app crashes.
#[cfg(windows)]
mod tree {
    use portable_pty::Child;
    use std::os::windows::io::{AsRawHandle, FromRawHandle, OwnedHandle};
    use std::sync::Arc;
    use windows::Win32::Foundation::HANDLE;
    use windows::Win32::System::JobObjects::*;

    #[derive(Clone)]
    pub struct Tree(Arc<OwnedHandle>);

    impl Tree {
        pub fn new(child: &dyn Child) -> anyhow::Result<Self> {
            let mut limits = JOBOBJECT_EXTENDED_LIMIT_INFORMATION::default();
            limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            // SAFETY: plain calls with valid handles and a structure of the size given.
            unsafe {
                let job = CreateJobObjectW(None, None)?;
                let owned = OwnedHandle::from_raw_handle(job.0);
                SetInformationJobObject(
                    job,
                    JobObjectExtendedLimitInformation,
                    (&raw const limits).cast(),
                    size_of_val(&limits) as u32,
                )?;
                if let Some(process) = child.as_raw_handle() {
                    AssignProcessToJobObject(job, HANDLE(process))?;
                }
                Ok(Self(Arc::new(owned)))
            }
        }

        pub fn wait(&self, mut child: Box<dyn Child + Send + Sync>) -> u32 {
            let code = child.wait().map_or(1, |status| status.exit_code());
            self.kill();
            code
        }

        pub fn hang_up(&self) {}

        pub fn end(self) {
            self.kill();
        }

        fn kill(&self) {
            // SAFETY: the handle is open.
            let _ = unsafe { TerminateJobObject(HANDLE(self.0.as_raw_handle()), 1) };
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wsl_distributions_are_read() {
        let utf16: Vec<u8> = "Ubuntu\r\n\r\nDebian 12\r\n"
            .encode_utf16()
            .flat_map(u16::to_le_bytes)
            .collect();
        assert_eq!(distributions(&utf16), ["Ubuntu", "Debian 12"]);
        assert!(distributions(b"").is_empty());
    }

    #[cfg(target_os = "linux")]
    #[tokio::test]
    async fn programs_do_not_see_what_an_appimage_sets() {
        if std::env::var_os("APPDIR").is_none() {
            let name = "process::tests::programs_do_not_see_what_an_appimage_sets";
            let mut again = Command::new(std::env::current_exe().unwrap());
            again.args(["--exact", name]).env("APPDIR", "/app");
            return assert!(again.status().unwrap().success());
        }
        let terminal = Terminal {
            term: "xterm".into(),
            cols: 80,
            rows: 24,
        };
        for terminal in [None, Some(&terminal)] {
            let (_control, mut output) = start(Some("echo =${APPDIR-none}="), terminal).unwrap();
            let mut said = Vec::new();
            while let Some((_, bytes)) = output.next().await {
                said.extend(bytes);
            }
            assert_eq!(String::from_utf8(said).unwrap().trim(), "=none=");
        }
    }
}
