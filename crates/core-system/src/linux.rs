//! logind locks this computer and turns it off. `media` and `meter` do the rest.
use anyhow::{Result, bail};
use core_proto::SystemAct;
use zbus::{Connection, OwnedVariant};

mod media;
mod meter;
mod nvidia;

pub use media::{act, media};
pub use meter::{Meter, cards};

const LOGIND: Option<&str> = Some("org.freedesktop.login1");
const MANAGER: &str = "/org/freedesktop/login1";
const MANAGES: Option<&str> = Some("org.freedesktop.login1.Manager");
/// Of the caller, or else the one on this user's screen.
const SESSION: &str = "/org/freedesktop/login1/session/auto";
const IN_SESSION: &str = "org.freedesktop.login1.Session";

const POWER: [(SystemAct, &str, &str); 3] = [
    (SystemAct::Sleep, "CanSuspend", "Suspend"),
    (SystemAct::Restart, "CanReboot", "Reboot"),
    (SystemAct::ShutDown, "CanPowerOff", "PowerOff"),
];

/// What works now without a password.
async fn can() -> zbus::Result<Vec<SystemAct>> {
    let bus = Connection::system().await?;
    let mut can = vec![];
    let properties = Some("org.freedesktop.DBus.Properties");
    let kind = (IN_SESSION, "Type");
    let kind = bus.call_method(LOGIND, SESSION, properties, "Get", &kind);
    if let Ok(kind) = kind.await {
        let kind: OwnedVariant = kind.body().deserialize()?;
        if kind.downcast_ref::<&str>().is_ok_and(|kind| kind != "tty") {
            can.push(SystemAct::Lock);
        }
    }
    for (act, asks, _) in POWER {
        let answer = bus.call_method(LOGIND, MANAGER, MANAGES, asks, &());
        if answer.await?.body().deserialize::<&str>()? == "yes" {
            can.push(act);
        }
    }
    Ok(can)
}

pub async fn power(act: SystemAct) -> Result<()> {
    let bus = Connection::system().await?;
    if act == SystemAct::Lock {
        // shortcut: a desktop whose screen locker does not listen to logind stays open, ask it another way when somebody has one.
        bus.call_method(LOGIND, SESSION, Some(IN_SESSION), "Lock", &())
            .await?;
        return Ok(());
    }
    let Some((_, _, does)) = POWER.iter().find(|p| p.0 == act) else {
        bail!("not known here");
    };
    // Nobody is there to type a password.
    bus.call_method(LOGIND, MANAGER, MANAGES, *does, &false)
        .await?;
    Ok(())
}
