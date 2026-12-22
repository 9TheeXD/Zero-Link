//! The desktop's screen sharing dialog, over D-Bus.
use crate::stream::End;
use anyhow::{Context, Error, Result, anyhow};
use ashpd::desktop::screencast::{
    CursorMode, Screencast, SelectSourcesOptions, SourceType, Stream as Granted,
};
use ashpd::desktop::{PersistMode, ResponseError};
use ashpd::zbus::Connection;
use core_input::Output as Monitor;
use futures_util::StreamExt;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::os::fd::OwnedFd;
use std::os::unix::fs::OpenOptionsExt;
use std::path::Path;

/// What the owner agreed to, so that the desktop asks only once. One line for each time, the newest
/// first: a token, then its displays, separated by tabs.
pub struct Memory(Vec<Vec<String>>);

impl Memory {
    pub fn read(path: &Path) -> Self {
        let text = fs::read_to_string(path).unwrap_or_default();
        let line = |line: &str| line.split('\t').map(str::to_owned).collect();
        Self(text.lines().map(line).collect())
    }

    pub fn newest(&self) -> Option<&str> {
        self.0.first()?.get(1).map(String::as_str)
    }

    pub fn token(&self, display: &str) -> Option<&str> {
        let has = |line: &&Vec<String>| line.iter().skip(1).any(|d| d == display);
        self.0.iter().find(has).map(|line| &line[0][..])
    }

    /// Failing only means that the desktop asks again.
    pub fn keep(path: &Path, token: &str, displays: &[&str]) {
        let mut memory = Self::read(path);
        memory.0.retain(|line| {
            line[0] != token && !line.iter().skip(1).any(|d| displays.contains(&&d[..]))
        });
        let line = [&[token], displays].concat();
        memory
            .0
            .insert(0, line.into_iter().map(str::to_owned).collect());
        let text: String = memory.0.iter().map(|l| l.join("\t") + "\n").collect();
        let mut options = OpenOptions::new();
        options.write(true).create(true).truncate(true).mode(0o600);
        let _ = options
            .open(path)
            .and_then(|mut f| f.write_all(text.as_bytes()));
    }
}

pub struct Stream {
    pub node: u32,
    /// None when the desktop does not tell which one it is.
    pub display: Option<String>,
}

/// The owner's consent. The desktop ends it when this is dropped, because its connection is.
pub struct Session {
    pub streams: Vec<Stream>,
    pub pipewire: OwnedFd,
    pub token: Option<String>,
    session: ashpd::desktop::Session<Screencast>,
}

impl Session {
    /// Waits for the owner, unless they agreed to `display` before.
    pub async fn open(memory: &Path, display: &str, monitors: &[Monitor]) -> Result<Self> {
        let connection = Connection::session().await.context("no D-Bus session")?;
        let portal = Screencast::with_connection(connection).await;
        let portal = portal.context("this desktop has no portal that shares screens")?;
        let session = portal.create_session(Default::default()).await?;
        let memory = Memory::read(memory);
        let options = SelectSourcesOptions::default()
            .set_sources(SourceType::MONITOR)
            .set_multiple(true)
            .set_cursor_mode(CursorMode::EMBEDDED)
            .set_persist_mode(PersistMode::ExplicitlyRevoked)
            .set_restore_token(memory.token(display));
        portal.select_sources(&session, options).await?;
        let answer = portal.start(&session, None, Default::default()).await?;
        let answer = answer.response().map_err(refused)?;
        let knows = !std::env::var("XDG_CURRENT_DESKTOP").is_ok_and(|d| d.contains("Hyprland"));
        let stream = |granted: &Granted| Stream {
            node: granted.pipe_wire_node_id(),
            // Hyprland says that every display is at 0, 0.
            display: name_of(granted.position().filter(|_| knows), monitors),
        };
        let pipewire = portal.open_pipe_wire_remote(&session, Default::default());
        Ok(Self {
            streams: answer.streams().iter().map(stream).collect(),
            pipewire: pipewire.await?,
            token: answer.restore_token().map(str::to_owned),
            session,
        })
    }

    /// Fails once the owner stops sharing in the desktop's own way.
    pub async fn closed(&self) -> Result<()> {
        let mut closed = std::pin::pin!(self.session.receive_closed().await?);
        closed.next().await;
        Err(Error::msg(End::Stopped))
    }
}

fn refused(error: ashpd::Error) -> Error {
    match error {
        ashpd::Error::Response(ResponseError::Cancelled) => Error::msg(End::Stopped),
        error => anyhow!(error).context("the desktop does not share the screen"),
    }
}

pub fn name_of(position: Option<(i32, i32)>, monitors: &[Monitor]) -> Option<String> {
    let monitor = match monitors {
        [only] => only,
        many => many.iter().find(|m| Some((m.x, m.y)) == position)?,
    };
    Some(monitor.name.clone())
}
