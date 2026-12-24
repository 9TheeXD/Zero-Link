//! Players through MPRIS, and volumes through `pactl`, which PipeWire and PulseAudio both have.
use crate::{changed, player};
use anyhow::{Context, Result, bail, ensure};
use core_proto::{MediaAct, MediaState, Player, Press, Volume, VolumeChange, VolumeSet};
use serde_json::Value as Json;
use std::collections::{BTreeMap, HashMap};
use std::time::Duration;
use tokio::process::Command;
use zbus::{Array, Connection, Dict, ObjectPath, OwnedVariant, Str, Variant};

const TIMEOUT: Duration = Duration::from_secs(1);
const PREFIX: &str = "org.mpris.MediaPlayer2.";
const PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER: &str = "org.mpris.MediaPlayer2.Player";
const PROPERTIES: Option<&str> = Some("org.freedesktop.DBus.Properties");
/// What `pactl` calls 100 percent.
const FULL: f64 = 65536.0;

pub async fn media() -> MediaState {
    let (sinks, inputs) = sound().await.unwrap_or_default();
    MediaState {
        players: match bus().await {
            Ok(bus) => players(&bus).await.unwrap_or_default(),
            Err(_) => vec![],
        },
        main: sinks.as_ref().map(|sink| volume(sink, "", "")),
        programs: programs(&inputs).into_values().map(|p| p.0).collect(),
    }
}

pub async fn act(act: MediaAct) -> Result<()> {
    match act {
        MediaAct::Key(key) => {
            let bus = bus().await?;
            let state = MediaState {
                players: players(&bus).await?,
                ..MediaState::default()
            };
            press(&bus, player(&state, &key.player)?, key.press).await
        }
        MediaAct::Volume(VolumeSet { id, change }) => {
            set(&id, change.context("nothing to change")?).await
        }
    }
}

async fn bus() -> zbus::Result<Connection> {
    let bus = zbus::connection::Builder::session().method_timeout(TIMEOUT);
    bus.build().await
}

async fn players(bus: &Connection) -> zbus::Result<Vec<Player>> {
    const BUS: Option<&str> = Some("org.freedesktop.DBus");
    let names = bus.call_method(BUS, "/org/freedesktop/DBus", BUS, "ListNames", &());
    let names = names.await?;
    let mut players = vec![];
    for name in names.body().deserialize::<Vec<&str>>()? {
        // It repeats another one.
        if name.starts_with(PREFIX) && !name.ends_with(".playerctld") {
            players.extend(describe(bus, name).await);
        }
    }
    Ok(players)
}

type Properties = HashMap<String, OwnedVariant>;

async fn describe(bus: &Connection, id: &str) -> Option<Player> {
    let all = |interface: &'static str| async move {
        let all = bus.call_method(Some(id), PATH, PROPERTIES, "GetAll", &interface);
        all.await.ok()?.body().deserialize::<Properties>().ok()
    };
    let now = all(PLAYER).await?;
    let about = all("org.mpris.MediaPlayer2").await.unwrap_or_default();
    let known: BTreeMap<&str, &Variant> = match now.get("Metadata").map(|m| &**m) {
        Some(Variant::Dict(known)) => entries(known),
        _ => BTreeMap::new(),
    };
    let is = |name: &str| now.get(name).is_some_and(|v| **v == Variant::Bool(true));
    let millis = |value: Option<&Variant>| value.and_then(number).unwrap_or(0) / 1000;
    let length = millis(known.get("mpris:length").copied());
    Some(Player {
        id: id.into(),
        name: match about.get("Identity").and_then(|name| text(name)) {
            Some(name) => name,
            None => id[PREFIX.len()..].into(),
        },
        title: known
            .get("xesam:title")
            .and_then(|t| text(t))
            .unwrap_or_default(),
        artist: known
            .get("xesam:artist")
            .and_then(|a| text(a))
            .unwrap_or_default(),
        playing: now.get("PlaybackStatus").and_then(|s| text(s)).as_deref() == Some("Playing"),
        position: millis(now.get("Position").map(|p| &**p)),
        length,
        can_seek: is("CanSeek") && length > 0,
        can_next: is("CanGoNext"),
        can_previous: is("CanGoPrevious"),
    })
}

fn entries<'a>(dict: &'a Dict) -> BTreeMap<&'a str, &'a Variant<'a>> {
    let entries = dict.iter().filter_map(|(key, value)| match (key, value) {
        (Variant::Str(key), Variant::Variant(value)) => Some((key.as_str(), &**value)),
        _ => None,
    });
    entries.collect()
}

/// Artists are a list.
fn text(value: &Variant) -> Option<String> {
    match value {
        Variant::Str(text) => Some(text.to_string()),
        Variant::Array(list) => Some(joined(list)),
        _ => None,
    }
}

fn joined(list: &Array) -> String {
    let list = list
        .iter()
        .filter_map(|item| item.downcast_ref::<Str>().ok());
    let list: Vec<_> = list.map(|item| item.to_string()).collect();
    list.join(", ")
}

/// Players do not agree on the type.
fn number(value: &Variant) -> Option<u64> {
    match value {
        Variant::I64(n) => u64::try_from(*n).ok(),
        Variant::U64(n) => Some(*n),
        Variant::I32(n) => u64::try_from(*n).ok(),
        Variant::U32(n) => Some((*n).into()),
        Variant::F64(n) => Some(*n as u64),
        _ => None,
    }
}

async fn press(bus: &Connection, player: &Player, press: Option<Press>) -> Result<()> {
    let id = Some(player.id.as_str());
    let method = match press.context("no key")? {
        Press::PlayPause(()) => "PlayPause",
        Press::Next(()) => "Next",
        Press::Previous(()) => "Previous",
        Press::Seek(millis) => {
            let get = (PLAYER, "Metadata");
            let known = bus.call_method(id, PATH, PROPERTIES, "Get", &get).await?;
            let known: OwnedVariant = known.body().deserialize()?;
            let Variant::Dict(known) = &*known else {
                bail!("nothing to seek in");
            };
            // It says which one is meant, in case the next one has begun.
            let track = match entries(known).get("mpris:trackid") {
                Some(Variant::ObjectPath(track)) => track.to_string(),
                Some(Variant::Str(track)) => track.to_string(),
                _ => bail!("nothing to seek in"),
            };
            let track = ObjectPath::try_from(track)?;
            let to = i64::try_from(millis.saturating_mul(1000))?;
            bus.call_method(id, PATH, Some(PLAYER), "SetPosition", &(track, to))
                .await?;
            return Ok(());
        }
    };
    bus.call_method(id, PATH, Some(PLAYER), method, &()).await?;
    Ok(())
}

async fn pactl(arguments: &[&str]) -> Result<Vec<u8>> {
    let mut command = Command::new("pactl");
    // Else its numbers can have a comma, which is not JSON.
    command.env("LC_ALL", "C.UTF-8").args(arguments);
    command
        .kill_on_drop(true)
        .stdin(std::process::Stdio::null());
    let done = tokio::time::timeout(TIMEOUT, command.output()).await??;
    let error = String::from_utf8_lossy(&done.stderr);
    ensure!(done.status.success(), "pactl: {}", error.trim());
    Ok(done.stdout)
}

async fn list(what: &str) -> Result<Vec<Json>> {
    Ok(serde_json::from_slice(
        &pactl(&["-f", "json", "list", what]).await?,
    )?)
}

/// The default output, and what plays on any.
async fn sound() -> Result<(Option<Json>, Vec<Json>)> {
    let default = pactl(&["get-default-sink"]).await?;
    let default = String::from_utf8(default)?;
    let sinks = list("sinks").await?.into_iter();
    let main = sinks.into_iter().find(|s| s["name"] == default.trim());
    Ok((main, list("sink-inputs").await?))
}

/// Of each channel, in their order.
fn channels(of: &Json) -> Vec<f64> {
    let map = of["channel_map"].as_str().unwrap_or_default().split(',');
    map.filter_map(|channel| of["volume"][channel]["value"].as_f64())
        .collect()
}

fn loudest(of: &Json) -> f64 {
    channels(of).into_iter().fold(0.0, f64::max)
}

fn volume(of: &Json, id: &str, name: &str) -> Volume {
    Volume {
        id: id.into(),
        name: name.into(),
        percent: (loudest(of) / FULL * 100.0).round() as u32,
        muted: of["mute"] == true,
    }
}

/// By id. A program can play several sounds, and they get the volume together.
fn programs(inputs: &[Json]) -> BTreeMap<String, (Volume, Vec<&Json>)> {
    let mut programs = BTreeMap::<_, (Volume, Vec<_>)>::new();
    for input in inputs {
        let about = |key: &str| input["properties"][key].as_str().filter(|t| !t.is_empty());
        let name = about("application.name").or(about("node.name"));
        let name = name.or(about("media.name")).unwrap_or("?");
        let id = about("application.process.binary").unwrap_or(name);
        let program = programs.entry(id.into());
        let program = program.or_insert_with(|| (volume(input, id, name), vec![]));
        program.1.push(input);
    }
    programs
}

async fn set(id: &str, change: VolumeChange) -> Result<()> {
    let (main, inputs) = sound().await?;
    if id.is_empty() {
        let main = main.context("There is no sound output")?;
        let name = main["name"].as_str().context("no name")?;
        return set_one("sink", name, &main, changed(&volume(&main, "", ""), change)).await;
    }
    let mut programs = programs(&inputs);
    let (now, inputs) = programs.remove(id).context("It plays nothing now")?;
    for input in inputs {
        let index = input["index"].to_string();
        set_one("sink-input", &index, input, changed(&now, change)).await?;
    }
    Ok(())
}

async fn set_one(kind: &str, name: &str, now: &Json, to: (u32, bool)) -> Result<()> {
    let (percent, muted) = to;
    if percent != volume(now, "", "").percent {
        let loudest = loudest(now);
        // One louder on the left stays so.
        let share = |channel| {
            if loudest > 0.0 {
                channel / loudest
            } else {
                1.0
            }
        };
        let full = f64::from(percent) / 100.0 * FULL;
        let volumes: Vec<_> = channels(now)
            .into_iter()
            .map(|channel| ((full * share(channel)).round() as u32).to_string())
            .collect();
        let command = format!("set-{kind}-volume");
        let mut arguments = vec![command.as_str(), name];
        arguments.extend(volumes.iter().map(String::as_str));
        pactl(&arguments).await?;
    }
    if muted != (now["mute"] == true) {
        let command = format!("set-{kind}-mute");
        pactl(&[&command, name, if muted { "1" } else { "0" }]).await?;
    }
    Ok(())
}

#[cfg(test)]
mod tests;
