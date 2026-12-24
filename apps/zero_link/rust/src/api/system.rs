//! Media, volumes, load and power of linked computers, and waking them. Logic lives in
//! `crate::system`. Each works only while the computer's owner lets this device do it.
use crate::frb_generated::StreamSink;
use crate::system;
use anyhow::Result;
use core_net::proto::{self, MediaAct, MediaKey, Part, SystemAct, VolumeSet};
use core_net::Event;
use std::sync::OnceLock;
use tokio::runtime::Handle;

static RUNTIME: OnceLock<Handle> = OnceLock::new();

pub(super) fn start() {
    RUNTIME.get_or_init(Handle::current);
}

/// Events come from threads outside of the runtime, too.
pub(super) fn learn(event: &Event) {
    let news = matches!(event, Event::Connected(_) | Event::Changed(_));
    if let (true, Some(runtime), Ok(node)) = (news, RUNTIME.get(), super::link::node()) {
        runtime.spawn(system::learn(node, event.clone()));
    }
}

/// What plays on a computer, and how loud.
pub struct MediaState {
    pub players: Vec<Player>,
    /// None without a sound output, or where the system does not tell.
    pub main: Option<Volume>,
    pub programs: Vec<Volume>,
}

pub struct Player {
    pub id: String,
    pub name: String,
    pub title: String,
    pub artist: String,
    pub playing: bool,
    /// Milliseconds. A `length` of 0 is not known.
    pub position: u32,
    pub length: u32,
    pub can_seek: bool,
    pub can_next: bool,
    pub can_previous: bool,
}

pub struct Volume {
    pub id: String,
    /// Empty for the main one, and for the sounds of the system itself.
    pub name: String,
    pub percent: u32,
    pub muted: bool,
}

pub enum PlayerKey {
    PlayPause,
    Next,
    Previous,
    /// Milliseconds from the beginning.
    Seek {
        to: u32,
    },
}

pub enum VolumeChange {
    To { percent: u32 },
    By { percent: i32 },
    Mute { muted: bool },
    ToggleMute,
}

/// What a system does not tell is null. Loads are in percent, sizes in bytes and rates in bytes per
/// second.
pub struct SystemState {
    pub cpu: Option<u32>,
    pub gpu: Option<u32>,
    pub memory_used: i64,
    pub memory_total: i64,
    pub net_down: Option<i64>,
    pub net_up: Option<i64>,
    pub disk_read: Option<i64>,
    pub disk_write: Option<i64>,
    /// In degrees Celsius.
    pub cpu_heat: Option<i32>,
    pub gpu_heat: Option<i32>,
    pub disk_heat: Option<i32>,
    /// Of the case or board.
    pub other_heat: Option<i32>,
    /// What it can do now.
    pub can: Vec<PowerAction>,
}

#[derive(Clone, Copy)]
pub enum PowerAction {
    Lock,
    Sleep,
    Restart,
    ShutDown,
}

impl From<PowerAction> for SystemAct {
    fn from(action: PowerAction) -> Self {
        match action {
            PowerAction::Lock => Self::Lock,
            PowerAction::Sleep => Self::Sleep,
            PowerAction::Restart => Self::Restart,
            PowerAction::ShutDown => Self::ShutDown,
        }
    }
}

/// About every second, until Dart stops listening, the link ends or the permission is taken back.
pub async fn watch_media(fingerprint: String, sink: StreamSink<MediaState>) -> Result<()> {
    let told = |state: proto::MediaState| {
        let programs = state.programs.into_iter().map(Volume::from);
        let state = MediaState {
            players: state.players.into_iter().map(Player::from).collect(),
            main: state.main.map(Volume::from),
            programs: programs.collect(),
        };
        sink.add(state).is_ok()
    };
    // The end of the stream says it all.
    let _ = system::watch_media(&super::link::node()?, &fingerprint, told).await;
    Ok(())
}

/// Like `watch_media`.
pub async fn watch_system(fingerprint: String, sink: StreamSink<SystemState>) -> Result<()> {
    let told = |state: proto::SystemState| sink.add(state.into()).is_ok();
    let _ = system::watch_system(&super::link::node()?, &fingerprint, told).await;
    Ok(())
}

/// An empty `player` is the first that plays, or else the first.
pub async fn press_player_key(fingerprint: String, player: String, key: PlayerKey) -> Result<()> {
    let press = match key {
        PlayerKey::PlayPause => proto::Press::PlayPause(()),
        PlayerKey::Next => proto::Press::Next(()),
        PlayerKey::Previous => proto::Press::Previous(()),
        PlayerKey::Seek { to } => proto::Press::Seek(to.into()),
    };
    let key = MediaKey {
        player,
        press: Some(press),
    };
    system::act(&super::link::node()?, &fingerprint, MediaAct::Key(key)).await
}

/// An empty `program` is the main volume, else it is `Volume::id`.
pub async fn change_volume(
    fingerprint: String,
    program: String,
    change: VolumeChange,
) -> Result<()> {
    let change = match change {
        VolumeChange::To { percent } => proto::VolumeChange::To(percent),
        VolumeChange::By { percent } => proto::VolumeChange::By(percent),
        VolumeChange::Mute { muted } => proto::VolumeChange::Mute(muted),
        VolumeChange::ToggleMute => proto::VolumeChange::ToggleMute(()),
    };
    let set = VolumeSet {
        id: program,
        change: Some(change),
    };
    system::act(&super::link::node()?, &fingerprint, MediaAct::Volume(set)).await
}

pub async fn set_power(fingerprint: String, action: PowerAction) -> Result<()> {
    system::power(&super::link::node()?, &fingerprint, action.into()).await
}

/// Sends the packet that wakes a computer to every network this device is on. Nothing tells whether
/// it worked, until the computer is back. iOS does not let apps send it.
pub async fn wake(fingerprint: String) -> Result<()> {
    super::link::node()?.wake(&fingerprint)
}

impl From<proto::Player> for Player {
    fn from(player: proto::Player) -> Self {
        let millis = |millis: u64| u32::try_from(millis).unwrap_or(u32::MAX);
        Self {
            position: millis(player.position),
            length: millis(player.length),
            id: player.id,
            name: player.name,
            title: player.title,
            artist: player.artist,
            playing: player.playing,
            can_seek: player.can_seek,
            can_next: player.can_next,
            can_previous: player.can_previous,
        }
    }
}

impl From<proto::Volume> for Volume {
    fn from(volume: proto::Volume) -> Self {
        Self {
            id: volume.id,
            name: volume.name,
            percent: volume.percent,
            muted: volume.muted,
        }
    }
}

impl From<proto::SystemState> for SystemState {
    fn from(state: proto::SystemState) -> Self {
        let size = |bytes: u64| i64::try_from(bytes).unwrap_or(i64::MAX);
        let heat = |part: Part| {
            let mut all = state.temperatures.iter();
            all.find(|t| t.part() == part).map(|t| t.celsius)
        };
        use PowerAction::*;
        let mut can = vec![Lock, Sleep, Restart, ShutDown];
        can.retain(|action| state.can().any(|act| act == (*action).into()));
        Self {
            cpu: state.cpu,
            gpu: state.gpu,
            memory_used: size(state.memory_used),
            memory_total: size(state.memory_total),
            net_down: state.net_down.map(size),
            net_up: state.net_up.map(size),
            disk_read: state.disk_read.map(size),
            disk_write: state.disk_write.map(size),
            cpu_heat: heat(Part::Cpu),
            gpu_heat: heat(Part::Gpu),
            disk_heat: heat(Part::Disk),
            other_heat: heat(Part::Other),
            can,
        }
    }
}
