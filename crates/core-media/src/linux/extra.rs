//! Displays more than are plugged in, which the desktop makes without a driver. They are there for
//! viewers and go with this app, however it ends.
//!
//! KDE and GNOME give the pictures of one to who makes it, so nobody is asked and it is there as
//! long as those are taken. In sway and Hyprland it is a display like any other, whose owner has to
//! agree to show it.
use super::Source;
use crate::mode::{Extra, Mode};
use anyhow::{Context, Result, anyhow, bail, ensure};
use ashpd::zbus::{Connection, OwnedObjectPath, Proxy, Variant};
use futures_util::StreamExt;
use kde::zkde_screencast_stream_unstable_v1::{Event, ZkdeScreencastStreamUnstableV1 as KdeStream};
use kde::zkde_screencast_unstable_v1::ZkdeScreencastUnstableV1 as KdeScreencast;
use std::collections::{BTreeMap, HashMap};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};
use tokio::runtime::Runtime;
use tokio::sync::watch;
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::wl_registry::WlRegistry;
use wayland_client::{Dispatch, QueueHandle, delegate_noop};

/// Viewers ask for them, so there is an end.
const MOST: usize = 8;
/// What a viewer can choose. It gets any other size too, when it asks for that of its own screen.
const SIZES: [(u32, u32); 8] = [
    (3840, 2160),
    (2560, 1600),
    (2560, 1440),
    (1920, 1200),
    (1920, 1080),
    (1600, 1200),
    (1600, 900),
    (1280, 720),
];

struct Made {
    mode: Mode,
    /// Its pictures, where the desktop gives them without asking.
    pictures: Option<watch::Sender<Arc<Source>>>,
    /// Takes it away when dropped.
    keep: Keep,
}

enum Keep {
    Command {
        _undo: Undo,
    },
    Kde {
        name: String,
        connection: Option<wayland_client::Connection>,
    },
    Gnome {
        node: u32,
        _runtime: Runtime,
        _connection: Connection,
    },
}

/// By their ids.
static MADE: Mutex<BTreeMap<String, Made>> = Mutex::new(BTreeMap::new());

fn made() -> MutexGuard<'static, BTreeMap<String, Made>> {
    MADE.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Without those that their owner took away.
fn there() -> MutexGuard<'static, BTreeMap<String, Made>> {
    let mut made = made();
    if !made.is_empty()
        && let Ok(names) = names()
    {
        made.retain(|name, _| names.contains(name));
    }
    made
}

#[derive(Clone, Copy, PartialEq)]
enum Desktop {
    Sway,
    Hyprland,
    Kde,
    Gnome,
}

/// The one that can make displays, when it answers.
fn desktop() -> Option<Desktop> {
    let set = |name| std::env::var_os(name).is_some();
    if set("SWAYSOCK") && run("swaymsg", &["-t", "get_version"]).is_ok() {
        return Some(Desktop::Sway);
    }
    if set("HYPRLAND_INSTANCE_SIGNATURE") && run("hyprctl", &["version"]).is_ok() {
        return Some(Desktop::Hyprland);
    }
    if Kde::connect().is_ok() {
        return Some(Desktop::Kde);
    }
    gnome_can().then_some(Desktop::Gnome)
}

pub fn extra() -> Extra {
    let made = there();
    if made.is_empty() && desktop().is_none() {
        return Extra::Unsupported;
    }
    Extra::Installed {
        on: made.keys().cloned().collect(),
        // The desktop names it once it is there.
        off: vec!["new".into(); usize::from(made.len() < MOST)],
    }
}

/// The largest first. None for a display that is plugged in, which keeps its size.
pub fn modes(display: &str) -> Vec<Mode> {
    let Some(now) = current(display) else {
        return Vec::new();
    };
    let mode = |(width, height)| Mode {
        width,
        height,
        hz: now.hz,
    };
    let mut modes: Vec<_> = SIZES.map(mode).into();
    if !modes.contains(&now) {
        modes.push(now);
    }
    modes.sort_by_key(|m| std::cmp::Reverse((m.width * m.height, m.width)));
    modes
}

pub fn current(display: &str) -> Option<Mode> {
    there().get(display).map(|made| made.mode)
}

/// What came from a viewer, as a display can be.
fn sane(mode: Mode) -> Mode {
    let side = |pixels: u32| pixels.clamp(320, 7680) / 2 * 2;
    Mode {
        width: side(mode.width),
        height: side(mode.height),
        hz: mode.hz.clamp(30, 240),
    }
}

/// Returns its id.
pub fn add(wanted: Mode) -> Result<String> {
    let mut made = made();
    ensure!(made.len() < MOST, "there are {MOST} already");
    let desktop = desktop().context("this desktop makes no displays")?;
    let mode = sane(wanted);
    let before = names()?;
    let name = (1..)
        .map(|i| format!("zero-link-{i}"))
        .find(|name| !before.iter().any(|b| b.ends_with(name)))
        .context("no name")?;
    let (id, new) = match desktop {
        Desktop::Sway => {
            run("swaymsg", &["create_output"])?;
            let id = new_name(&before)?;
            let keep = Keep::Command {
                _undo: Undo::new("swaymsg", &["output", &id, "unplug"])?,
            };
            resize(desktop, &id, mode)?;
            let pictures = None;
            (
                id,
                Made {
                    mode,
                    pictures,
                    keep,
                },
            )
        }
        Desktop::Hyprland => {
            run("hyprctl", &["output", "create", "headless", &name])?;
            let keep = Keep::Command {
                _undo: Undo::new("hyprctl", &["output", "remove", &name])?,
            };
            let id = new_name(&before)?;
            resize(desktop, &id, mode)?;
            let pictures = None;
            (
                id,
                Made {
                    mode,
                    pictures,
                    keep,
                },
            )
        }
        Desktop::Kde => {
            let new = Made::kde(name, mode)?;
            (new_name(&before)?, new)
        }
        Desktop::Gnome => {
            let new = Made::gnome(mode)?;
            let id = new_name(&before)?;
            wait_for_size(&id, mode)?;
            (id, new)
        }
    };
    made.insert(id.clone(), new);
    Ok(id)
}

/// False when it has this size already.
pub fn change(display: &str, wanted: Mode) -> Result<bool> {
    let mut made = made();
    let Some(this) = made.get_mut(display) else {
        bail!("only extra displays change their size here");
    };
    let mode = Mode {
        // KDE has one rate for them.
        hz: if matches!(this.keep, Keep::Kde { .. }) {
            this.mode.hz
        } else {
            wanted.hz
        },
        ..wanted
    };
    let mode = sane(mode);
    if mode == this.mode {
        return Ok(false);
    }
    match &mut this.keep {
        Keep::Command { .. } => resize(desktop().context("the desktop is gone")?, display, mode)?,
        // It cannot change, so another one takes its name and place.
        Keep::Kde { name, connection } => {
            connection.take();
            wait(|| names().is_ok_and(|names| !names.iter().any(|name| name == display)));
            let new = match Made::kde(name.clone(), mode) {
                Ok(new) => new,
                Err(error) => {
                    made.remove(display);
                    return Err(error);
                }
            };
            this.keep = new.keep;
            if let (Some(pictures), Some(new)) = (&this.pictures, new.pictures) {
                pictures.send_replace(new.borrow().clone());
            }
        }
        // It takes the size that is asked for when somebody starts to take its pictures.
        Keep::Gnome { node, .. } => {
            if let Some(pictures) = &this.pictures {
                pictures.borrow().stop();
                pictures.send_replace(Arc::new(Source::of_node(*node, Some(mode))?));
                wait_for_size(display, mode)?;
            }
        }
    }
    this.mode = mode;
    Ok(true)
}

pub fn remove(displays: &[String]) {
    let mut made = made();
    for display in displays {
        made.remove(display);
    }
}

/// Changes when the display gets another size. None when the owner has to agree first.
pub fn pictures(display: &str) -> Option<watch::Receiver<Arc<Source>>> {
    Some(made().get(display)?.pictures.as_ref()?.subscribe())
}

fn names() -> Result<Vec<String>> {
    Ok(core_input::outputs()?.into_iter().map(|o| o.name).collect())
}

/// False when it takes too long.
fn wait(mut done: impl FnMut() -> bool) -> bool {
    let since = Instant::now();
    while !done() {
        if since.elapsed() > Duration::from_secs(5) {
            return false;
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    true
}

fn wait_for_size(display: &str, mode: Mode) -> Result<()> {
    let pixels = (mode.width as i32, mode.height as i32);
    let has =
        |all: Vec<core_input::Output>| all.iter().any(|o| o.name == display && o.pixels == pixels);
    ensure!(
        wait(|| core_input::outputs().is_ok_and(has)),
        "the display does not take the size {}x{}",
        mode.width,
        mode.height
    );
    Ok(())
}

/// Waits for a display that was not there before.
fn new_name(before: &[String]) -> Result<String> {
    let mut new = None;
    wait(|| {
        let names = names().unwrap_or_default();
        new = names.into_iter().find(|name| !before.contains(name));
        new.is_some()
    });
    new.context("the new display does not come")
}

fn run(program: &str, arguments: &[&str]) -> Result<()> {
    let done = Command::new(program)
        .args(arguments)
        .stdin(Stdio::null())
        .output();
    let done = done.with_context(|| format!("{program} does not start"))?;
    let said = String::from_utf8_lossy(&done.stdout).to_lowercase();
    // hyprctl tells of a failure only in words.
    let failed = !done.status.success()
        || ["error", "invalid", "unknown"]
            .iter()
            .any(|w| said.starts_with(w));
    ensure!(
        !failed,
        "{program} {}: {}",
        arguments.join(" "),
        said.trim()
    );
    Ok(())
}

fn resize(desktop: Desktop, display: &str, mode: Mode) -> Result<()> {
    let size = format!("{}x{}@{}", mode.width, mode.height, mode.hz);
    if desktop == Desktop::Sway {
        let size = format!("{size}Hz");
        run(
            "swaymsg",
            &["--", "output", display, "mode", "--custom", &size],
        )?;
    } else {
        let line = format!("{display},{size},auto,1");
        if run("hyprctl", &["keyword", "monitor", &line]).is_err() {
            // What a configuration in Lua takes, since Hyprland 0.55.
            let code = format!(
                "hl.monitor({{ output = \"{display}\", mode = \"{size}\", position = \"auto\", scale = 1 }})"
            );
            run("hyprctl", &["eval", &code])?;
        }
    }
    wait_for_size(display, mode)
}

/// Runs a command when it is dropped, and also when this app ends in any other way: then the pipe
/// that a shell waits on closes.
struct Undo(Child);

impl Undo {
    fn new(program: &str, arguments: &[&str]) -> Result<Self> {
        let shell = Command::new("sh")
            .args(["-c", "read -r _; exec \"$@\"", "sh", program])
            .args(arguments)
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
        Ok(Self(shell.context("sh does not start")?))
    }
}

impl Drop for Undo {
    fn drop(&mut self) {
        self.0.stdin.take();
        let _ = self.0.wait();
    }
}

#[allow(clippy::all, dead_code, unused, missing_docs)]
mod kde {
    use wayland_client::{self, protocol::wl_output};
    mod interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("src/linux/kde-screencast.xml");
    }
    use interfaces::*;
    wayland_scanner::generate_client_code!("src/linux/kde-screencast.xml");
}

/// KWin's own protocol for streams, which `krfb-virtualmonitor` uses too.
#[derive(Default)]
struct Kde {
    answer: Option<Result<u32, String>>,
}

type KdeParts = (
    wayland_client::Connection,
    wayland_client::EventQueue<Kde>,
    KdeScreencast,
);

impl Kde {
    /// Fails where KWin does not offer it. Up to Plasma 6.7 it only did to apps whose desktop file
    /// asks for it.
    fn connect() -> Result<KdeParts> {
        let connection = wayland_client::Connection::connect_to_env()?;
        let (globals, queue) = registry_queue_init::<Self>(&connection)?;
        let screencast = globals.bind(&queue.handle(), 2..=2, ())?;
        Ok((connection, queue, screencast))
    }
}

impl Made {
    fn kde(name: String, mode: Mode) -> Result<Self> {
        let (connection, mut queue, screencast) = Kde::connect()?;
        let (width, height) = (mode.width as i32, mode.height as i32);
        // In the picture.
        let pointer = 2;
        let handle = queue.handle();
        screencast.stream_virtual_output(name.clone(), width, height, 1.0, pointer, &handle, ());
        let mut kde = Kde::default();
        let node = loop {
            queue.blocking_dispatch(&mut kde)?;
            if let Some(answer) = kde.answer.take() {
                break answer.map_err(|error| anyhow!("KWin: {error}"))?;
            }
        };
        let source = Source::of_node(node, None)?;
        Ok(Self {
            mode: Mode { hz: 60, ..mode },
            pictures: Some(watch::Sender::new(Arc::new(source))),
            keep: Keep::Kde {
                name,
                connection: Some(connection),
            },
        })
    }

    fn gnome(mode: Mode) -> Result<Self> {
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(1)
            .enable_all()
            .build()?;
        let (connection, node) = runtime.block_on(async {
            tokio::time::timeout(Duration::from_secs(5), gnome_stream()).await?
        })?;
        // GNOME makes the display once somebody takes its pictures, in the size they ask for.
        let source = Source::of_node(node, Some(mode))?;
        Ok(Self {
            mode,
            pictures: Some(watch::Sender::new(Arc::new(source))),
            keep: Keep::Gnome {
                node,
                _runtime: runtime,
                _connection: connection,
            },
        })
    }
}

const MUTTER: &str = "org.gnome.Mutter.ScreenCast";

async fn mutter<'a>(
    connection: &Connection,
    path: String,
    interface: &'a str,
) -> Result<Proxy<'a>> {
    Ok(Proxy::new(connection, MUTTER, path, interface).await?)
}

/// Since GNOME 42 it can.
fn gnome_can() -> bool {
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build();
    let asked = async {
        let connection = Connection::session().await?;
        let proxy = mutter(&connection, "/org/gnome/Mutter/ScreenCast".into(), MUTTER).await?;
        anyhow::Ok(proxy.get_property::<i32>("Version").await?)
    };
    let limited = async { tokio::time::timeout(Duration::from_secs(2), asked).await };
    runtime.is_ok_and(|r| matches!(r.block_on(limited), Ok(Ok(version)) if version >= 4))
}

/// The PipeWire node of a new display, which lasts as long as the connection.
async fn gnome_stream() -> Result<(Connection, u32)> {
    let connection = Connection::session().await?;
    let none = HashMap::<&str, Variant>::new();
    let proxy = mutter(&connection, "/org/gnome/Mutter/ScreenCast".into(), MUTTER).await?;
    let session: OwnedObjectPath = proxy.call("CreateSession", &(none,)).await?;
    let session = mutter(
        &connection,
        session.to_string(),
        "org.gnome.Mutter.ScreenCast.Session",
    );
    let session = session.await?;
    // With the pointer in the picture.
    let options = HashMap::from([("cursor-mode", Variant::from(1u32))]);
    let stream: OwnedObjectPath = session.call("RecordVirtual", &(options,)).await?;
    let stream = mutter(
        &connection,
        stream.to_string(),
        "org.gnome.Mutter.ScreenCast.Stream",
    );
    let mut added = stream.await?.receive_signal("PipeWireStreamAdded").await?;
    let _: () = session.call("Start", &()).await?;
    let node = added.next().await.context("GNOME gives no pictures")?;
    let node = node.body().deserialize()?;
    Ok((connection, node))
}

impl Dispatch<KdeStream, ()> for Kde {
    fn event(
        this: &mut Self,
        _: &KdeStream,
        event: Event,
        (): &(),
        _: &wayland_client::Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            Event::Created { node } => this.answer = Some(Ok(node)),
            Event::Failed { error } => this.answer = Some(Err(error)),
            Event::Closed => this.answer = Some(Err("closed".into())),
        }
    }
}

impl Dispatch<WlRegistry, GlobalListContents> for Kde {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: <WlRegistry as wayland_client::Proxy>::Event,
        _: &GlobalListContents,
        _: &wayland_client::Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

delegate_noop!(Kde: KdeScreencast);
