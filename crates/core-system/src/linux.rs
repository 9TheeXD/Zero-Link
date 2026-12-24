//! logind locks this computer and turns it off. The modules do the rest.
use anyhow::{Result, bail};
use core_proto::SystemAct;
use zbus::{Connection, OwnedVariant};

mod front;
mod media;
mod meter;
mod nvidia;
mod open;

pub use front::front;
pub use media::{act, media};
pub use meter::{Meter, cards};
pub use open::open;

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

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::{Arc, Mutex};

    #[derive(Clone)]
    struct Logind(Arc<Mutex<Vec<String>>>);

    #[zbus::interface(name = "org.freedesktop.login1.Manager")]
    impl Logind {
        fn can_suspend(&self) -> &str {
            "yes"
        }

        fn can_reboot(&self) -> &str {
            "challenge"
        }

        fn can_power_off(&self) -> &str {
            "yes"
        }

        fn power_off(&self, asks: bool) {
            self.0.lock().unwrap().push(format!("off {asks}"));
        }
    }

    struct Session(Logind);

    #[zbus::interface(name = "org.freedesktop.login1.Session")]
    impl Session {
        #[zbus(property, name = "Type")]
        fn kind(&self) -> &str {
            "wayland"
        }

        fn lock(&self) {
            self.0.0.lock().unwrap().push("lock".into());
        }
    }

    #[tokio::test(flavor = "multi_thread")]
    #[ignore = "needs a bus of its own as DBUS_SYSTEM_BUS_ADDRESS"]
    async fn power_as_logind_lets() {
        let logind = Logind(Arc::default());
        let _served = zbus::connection::Builder::system()
            .name("org.freedesktop.login1")
            .serve_at(MANAGER, logind.clone())
            .serve_at(SESSION, Session(logind.clone()))
            .build()
            .await
            .unwrap();
        let able = [SystemAct::Lock, SystemAct::Sleep, SystemAct::ShutDown];
        assert_eq!(can().await.unwrap(), able);
        power(SystemAct::Lock).await.unwrap();
        power(SystemAct::ShutDown).await.unwrap();
        assert!(power(SystemAct::Watch).await.is_err());
        assert_eq!(*logind.0.lock().unwrap(), ["lock", "off false"]);
    }
}
