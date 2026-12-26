//! Displays more than are plugged in, which the desktop makes without a driver. They go with this app,
//! however it ends.
//!
//! KDE and GNOME give the pictures of one to who makes it, so nobody is asked and it is there as
//! long as those are taken. In sway and Hyprland it is a display like any other, whose owner has to
//! agree to show it.
use super::Source;
use crate::mode::{Extra, Mode, Placed};
use anyhow::{Context, Result, anyhow, bail, ensure};

use ashpd::zbus::{Connection, OwnedObjectPath, OwnedVariant, Proxy, Variant};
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

/// How the names begin that this app chooses.
const NAME: &str = "zero-link-";
/// More than anybody can look at.
const MOST: usize = 8;
/// What a viewer can choose. It gets any other size too, when it asks for that of its own screen.
const SIZES: [(u32, u32); 12] = [
    (3840, 2160),
    (2560, 1600),
    (2560, 1440),
    (2360, 1640),
    (2048, 1536),
    (2160, 1440),
    (1920, 1200),
    (1920, 1080),
    (1600, 1200),
    (1600, 1112),
    (1600, 900),
    (1280, 720),
];

struct Made {
    mode: Mode,
    /// Where its owner has it, from `home`.
    at: Option<(i32, i32)>,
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
        off: vec!["new".into()],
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

/// Those that are on. The desktop knows them by the same names again where it lets this app choose.
pub fn placed() -> Vec<Placed> {
    let mut made = there();
    if made.is_empty() {
        return Vec::new();
    }
    look(&mut made);
    let placed = made.iter().map(|(name, made)| Placed {
        name: name.clone(),
        mode: made.mode,
        at: made.at,
    });
    placed.collect()
}

/// Remembers where they are now.
fn look(made: &mut BTreeMap<String, Made>) {
    let outputs = core_input::outputs().unwrap_or_default();
    let (x, y) = home(&outputs, made);
    for output in outputs {
        if let Some(made) = made.get_mut(&output.name) {
            made.at = Some((output.x - x, output.y - y));
        }
    }
}

/// Where the first display is that this app did not make. KDE and GNOME begin at 0 with whatever is the
/// furthest to the left, so an extra display there moves all others.
fn home(outputs: &[core_input::Output], made: &BTreeMap<String, Made>) -> (i32, i32) {
    let own = outputs.iter().find(|o| !made.contains_key(&o.name));
    own.map_or((0, 0), |own| (own.x, own.y))
}

/// Puts all of them where their owner had them, on a desktop that has its own idea of that. It refuses
/// while one is missing that others are beside.
fn settle(desktop: Desktop, made: &BTreeMap<String, Made>) -> Result<()> {
    let outputs = core_input::outputs()?;
    let home = home(&outputs, made);
    let place = |output: &core_input::Output| {
        let at = made.get(&output.name).and_then(|made| made.at);
        at.map_or((output.x, output.y), |(x, y)| (home.0 + x, home.1 + y))
    };
    let left = outputs.iter().map(|o| place(o).0).min().unwrap_or(0);
    let top = outputs.iter().map(|o| place(o).1).min().unwrap_or(0);
    let places: HashMap<_, _> = outputs
        .iter()
        .map(|o| (o.name.clone(), (place(o).0 - left, place(o).1 - top)))
        .collect();
    if outputs.iter().all(|o| places[&o.name] == (o.x, o.y)) {
        return Ok(());
    }
    if desktop == Desktop::Gnome {
        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()?;
        let placing = gnome_place(&places);
        runtime
            .block_on(async { tokio::time::timeout(Duration::from_secs(5), placing).await })??;
    } else {
        let words: Vec<_> = places
            .iter()
            .map(|(name, (x, y))| format!("output.{name}.position.{x},{y}"))
            .collect();
        let words: Vec<_> = words.iter().map(String::as_str).collect();
        run("kscreen-doctor", &words)?;
    }
    Ok(())
}

/// Returns its id.
pub fn add(wanted: &Placed) -> Result<String> {
    let mut made = made();
    ensure!(made.len() < MOST, "there are {MOST} already");
    let desktop = desktop().context("this desktop makes no displays")?;
    let mode = sane(wanted.mode);
    let before = names()?;
    // The name it had, by which KDE knows its place.
    let own = wanted
        .name
        .find(NAME)
        .map(|at| wanted.name[at..].to_owned());
    let name = own
        .into_iter()
        .chain((1..).map(|i| format!("{NAME}{i}")))
        .find(|name| !before.iter().any(|b| b.ends_with(name)))
        .context("no name")?;
    let from = home(&core_input::outputs()?, &made);
    let at = wanted.at.map(|(x, y)| (from.0 + x, from.1 + y));
    let (id, new) = match desktop {
        Desktop::Sway => {
            run("swaymsg", &["create_output"])?;
            let id = new_name(&before)?;
            let keep = Keep::Command {
                _undo: Undo::new("swaymsg", &["output", &id, "unplug"])?,
            };
            resize(desktop, &id, mode, at)?;
            let pictures = None;
            (
                id,
                Made {
                    mode,
                    at: None,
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
            resize(desktop, &id, mode, at)?;
            let pictures = None;
            (
                id,
                Made {
                    mode,
                    at: None,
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
    made.insert(
        id.clone(),
        Made {
            at: wanted.at,
            ..new
        },
    );
    if matches!(desktop, Desktop::Kde | Desktop::Gnome) {
        let _ = settle(desktop, &made);
    }
    Ok(id)
}

/// False when it has this size already.
pub fn change(display: &str, wanted: Mode) -> Result<bool> {
    let mut made = made();
    look(&mut made);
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
        Keep::Command { .. } => {
            let outputs = core_input::outputs()?;
            let output = outputs.iter().find(|output| output.name == display);
            let at = output.map(|output| (output.x, output.y));
            resize(desktop().context("the desktop is gone")?, display, mode, at)?;
        }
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
    let desktop = match this.keep {
        Keep::Command { .. } => return Ok(true),
        Keep::Kde { .. } => Desktop::Kde,
        Keep::Gnome { .. } => Desktop::Gnome,
    };
    wait(|| names().is_ok_and(|names| names.iter().any(|name| name == display)));
    let _ = settle(desktop, &made);
    Ok(true)
}

pub fn remove(display: &str) {
    made().remove(display);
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

fn resize(desktop: Desktop, display: &str, mode: Mode, at: Option<(i32, i32)>) -> Result<()> {
    let size = format!("{}x{}@{}", mode.width, mode.height, mode.hz);
    if desktop == Desktop::Sway {
        let size = format!("{size}Hz");
        run(
            "swaymsg",
            &["--", "output", display, "mode", "--custom", &size],
        )?;
        if let Some(at) = at {
            // Sway moves those without a place of their own out of the way, so they get theirs.
            let others = core_input::outputs()?.into_iter();
            let others = others.map(|o| (o.name, (o.x, o.y)));
            for (name, (x, y)) in others
                .filter(|(name, _)| name != display)
                .chain([(display.to_owned(), at)])
            {
                let place = [x.to_string(), y.to_string()];
                run(
                    "swaymsg",
                    &["--", "output", &name, "pos", &place[0], &place[1]],
                )?;
            }
        }
    } else {
        let place = at.map_or("auto".into(), |(x, y)| format!("{x}x{y}"));
        let line = format!("{display},{size},{place},1");
        if run("hyprctl", &["keyword", "monitor", &line]).is_err() {
            // What a configuration in Lua takes, since Hyprland 0.55.
            let code = format!(
                "hl.monitor({{ output = \"{display}\", mode = \"{size}\", position = \"{place}\", scale = 1 }})"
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
            at: None,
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
            at: None,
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

/// The connector, maker, product and serial number of a monitor.
type Monitor = (String, String, String, String);
type More = HashMap<String, OwnedVariant>;
type State = (
    u32,
    Vec<(
        Monitor,
        Vec<(String, i32, i32, f64, f64, Vec<f64>, More)>,
        More,
    )>,
    Vec<(i32, i32, f64, u32, bool, Vec<Monitor>, More)>,
    More,
);

/// Until the displays change again, so that nothing of it is saved and nobody is asked.
async fn gnome_place(places: &HashMap<String, (i32, i32)>) -> Result<()> {
    const NAME: &str = "org.gnome.Mutter.DisplayConfig";
    const FOR_NOW: u32 = 1;
    let connection = Connection::session().await?;
    let proxy = Proxy::new(&connection, NAME, "/org/gnome/Mutter/DisplayConfig", NAME).await?;
    let (serial, monitors, logical, _): State = proxy.call("GetCurrentState", &()).await?;
    let none = HashMap::<&str, Variant>::new;
    let mode = |connector: &str| {
        let (_, modes, _) = monitors.iter().find(|m| m.0.0 == connector)?;
        let now = modes.iter().find(|m| m.6.contains_key("is-current"))?;
        Some(now.0.as_str())
    };
    let mut wanted = Vec::new();
    for (x, y, scale, turned, primary, shown, _) in &logical {
        let at = shown.iter().find_map(|m| places.get(&m.0));
        let (x, y) = at.copied().unwrap_or((*x, *y));
        let shown: Option<Vec<_>> = shown
            .iter()
            .map(|m| Some((m.0.as_str(), mode(&m.0)?, none())))
            .collect();
        let shown = shown.context("a monitor without a mode")?;
        wanted.push((x, y, *scale, *turned, *primary, shown));
    }
    let _: () = proxy
        .call("ApplyMonitorsConfig", &(serial, FOR_NOW, wanted, none()))
        .await?;
    Ok(())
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
