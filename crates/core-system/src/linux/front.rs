//! Which program has the focus, by the id its windows carry, such as `firefox` or
//! `org.kde.dolphin`: of many programs the executable is only `python3` or `electron`. GNOME tells
//! no program under Wayland, so there it is not known.
use crate::Front;
use anyhow::Result;
use std::collections::HashMap;
use std::io::Write;
use std::sync::{Arc, Mutex, PoisonError};
use tempfile::NamedTempFile;
use tokio::runtime::Handle;
use tokio::time::{Duration, timeout};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::wl_registry::WlRegistry;
use wayland_client::{Connection, Dispatch, Proxy, QueueHandle};
use wayland_client::{backend::ObjectId, event_created_child};
use wayland_protocols_wlr::foreign_toplevel::v1::client::{
    zwlr_foreign_toplevel_handle_v1::{self as toplevel, ZwlrForeignToplevelHandleV1},
    zwlr_foreign_toplevel_manager_v1::{self as manager, ZwlrForeignToplevelManagerV1},
};
use x11rb::connection::Connection as _;
use x11rb::errors::ReplyError;
use x11rb::protocol::xproto::{Atom, AtomEnum, ConnectionExt, Window};
use x11rb::rust_connection::RustConnection;

/// None where the desktop does not tell.
pub async fn front() -> Option<Front> {
    if std::env::var_os("WAYLAND_DISPLAY").is_none() {
        return tokio::task::spawn_blocking(x11).await.ok()?.ok();
    }
    match tokio::task::spawn_blocking(wlroots).await.ok()? {
        Ok(front) => Some(front),
        Err(_) => timeout(Duration::from_secs(2), kwin()).await.ok()?.ok(),
    }
}

/// Windows by id: their program, and whether they have the focus.
#[derive(Default)]
struct Windows(HashMap<ObjectId, (String, bool)>);

/// Sway, Hyprland, labwc, Wayfire, niri and others.
fn wlroots() -> Result<Front> {
    let connection = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<Windows>(&connection)?;
    let _: ZwlrForeignToplevelManagerV1 = globals.bind(&queue.handle(), 1..=3, ())?;
    let mut windows = Windows::default();
    Ok(Box::new(move || {
        queue.roundtrip(&mut windows).ok()?;
        let front = windows.0.values().find(|(_, focused)| *focused);
        Some(
            front
                .map(|(program, _)| program.clone())
                .unwrap_or_default(),
        )
    }))
}

impl Dispatch<ZwlrForeignToplevelManagerV1, ()> for Windows {
    fn event(
        state: &mut Self,
        _: &ZwlrForeignToplevelManagerV1,
        event: manager::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let manager::Event::Toplevel { toplevel } = event {
            state.0.insert(toplevel.id(), Default::default());
        }
    }

    event_created_child!(Self, ZwlrForeignToplevelManagerV1, [
        manager::EVT_TOPLEVEL_OPCODE => (ZwlrForeignToplevelHandleV1, ()),
    ]);
}

impl Dispatch<ZwlrForeignToplevelHandleV1, ()> for Windows {
    fn event(
        state: &mut Self,
        window: &ZwlrForeignToplevelHandleV1,
        event: toplevel::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let Some((program, focused)) = state.0.get_mut(&window.id()) else {
            return;
        };
        match event {
            toplevel::Event::AppId { app_id } => *program = app_id,
            toplevel::Event::State { state } => {
                let activated = (toplevel::State::Activated as u32).to_ne_bytes();
                *focused = state.chunks_exact(4).any(|one| one == activated);
            }
            toplevel::Event::Closed => {
                state.0.remove(&window.id());
                window.destroy();
            }
            _ => {}
        }
    }
}

impl Dispatch<WlRegistry, GlobalListContents> for Windows {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: <WlRegistry as Proxy>::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

const KWIN: Option<&str> = Some("org.kde.KWin");
const SCRIPTING: &str = "/Scripting";
const SCRIPTS: Option<&str> = Some("org.kde.kwin.Scripting");
const PATH: &str = "/front";

struct Told(Arc<Mutex<String>>);

#[zbus::interface(name = "net.yumistack.zerolink.Front")]
impl Told {
    fn set(&self, program: String) {
        *self.0.lock().unwrap_or_else(PoisonError::into_inner) = program;
    }
}

/// Takes the script out of KWin again.
struct Loaded {
    bus: zbus::Connection,
    name: String,
    runtime: Handle,
    /// KWin reads it a moment after it was told to.
    _file: NamedTempFile,
}

impl Drop for Loaded {
    fn drop(&mut self) {
        let (bus, name) = (self.bus.clone(), std::mem::take(&mut self.name));
        self.runtime.spawn(async move {
            let _ = bus
                .call_method(KWIN, SCRIPTING, SCRIPTS, "unloadScript", &(name,))
                .await;
        });
    }
}

/// KDE keeps the list of windows from programs, but runs scripts for them, as `kdotool` does.
async fn kwin() -> Result<Front> {
    let front = Arc::<Mutex<String>>::default();
    let bus = zbus::connection::Builder::session()
        .serve_at(PATH, Told(front.clone()))
        .build()
        .await?;
    let own = bus
        .unique_name()
        .map(ToString::to_string)
        .unwrap_or_default();
    // Plasma 5 has other names for both.
    let script = format!(
        r#"function tell(window) {{
    callDBus("{own}", "{PATH}", "net.yumistack.zerolink.Front", "Set", window ? String(window.resourceClass) : "");
}}
(workspace.windowActivated || workspace.clientActivated).connect(tell);
tell(workspace.activeWindow || workspace.activeClient);
"#
    );
    let mut file = NamedTempFile::with_suffix(".js")?;
    file.write_all(script.as_bytes())?;
    let path = file.path().to_string_lossy().into_owned();
    let name = format!("zero-link{own}");
    let loaded = Loaded {
        bus: bus.clone(),
        name: name.clone(),
        runtime: Handle::current(),
        _file: file,
    };
    bus.call_method(KWIN, SCRIPTING, SCRIPTS, "loadScript", &(path, name))
        .await?;
    bus.call_method(KWIN, SCRIPTING, SCRIPTS, "start", &())
        .await?;
    Ok(Box::new(move || {
        let _loaded = &loaded;
        Some(front.lock().unwrap_or_else(PoisonError::into_inner).clone())
    }))
}

fn x11() -> Result<Front> {
    let (connection, screen) = x11rb::connect(None)?;
    let root = connection.setup().roots[screen].root;
    let active = connection.intern_atom(false, b"_NET_ACTIVE_WINDOW")?;
    let active = active.reply()?.atom;
    Ok(Box::new(move || {
        match active_class(&connection, root, active) {
            // It closed in between.
            Err(ReplyError::X11Error(_)) => Some(String::new()),
            class => class.ok(),
        }
    }))
}

fn active_class(
    connection: &RustConnection,
    root: Window,
    active: Atom,
) -> Result<String, ReplyError> {
    let property = |window, name, kind: AtomEnum, longs| {
        connection
            .get_property(false, window, name, kind, 0, longs)?
            .reply()
    };
    let window = property(root, active, AtomEnum::WINDOW, 1)?;
    let window = window.value32().and_then(|mut ids| ids.next()).unwrap_or(0);
    if window == 0 {
        return Ok(String::new());
    }
    let class = property(window, AtomEnum::WM_CLASS.into(), AtomEnum::STRING, 128)?;
    // Its instance, then its class.
    let class = class.value.split(|b| *b == 0).nth(1).unwrap_or_default();
    Ok(String::from_utf8_lossy(class).into_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Run it in Sway, KDE or X11 while a window of the program named by ZL_FRONT has the focus.
    #[tokio::test(flavor = "multi_thread")]
    #[ignore = "needs a desktop"]
    async fn this_desktop() {
        let wanted = std::env::var("ZL_FRONT").unwrap();
        let mut front = front().await.expect("this desktop does not tell");
        let mut seen = String::new();
        for _ in 0..50 {
            seen = front().unwrap();
            if seen == wanted {
                return;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        panic!("{seen:?}");
    }
}
