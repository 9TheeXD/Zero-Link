//! What a Linux desktop has of what the features need.
use crate::api::checks::LinuxNeed;

#[cfg(target_os = "linux")]
pub async fn has(need: LinuxNeed) -> bool {
    use core_media::linux::{has_codecs, has_source};
    use tokio::task::spawn_blocking;
    match need {
        LinuxNeed::Screen => {
            let source = spawn_blocking(has_source).await;
            source.unwrap_or(false) && answers(shares_screens()).await
        }
        LinuxNeed::Input => {
            let device = std::fs::OpenOptions::new().write(true).open("/dev/uinput");
            device.is_ok()
        }
        // Looks through all plugins of GStreamer again.
        LinuxNeed::Codecs => spawn_blocking(has_codecs).await.unwrap_or(false),
        LinuxNeed::Secrets => {
            let session = zbus::Connection::session();
            answers(offers(session, "org.freedesktop.secrets")).await
        }
        LinuxNeed::Bluetooth => answers(offers(zbus::Connection::system(), "org.bluez")).await,
        LinuxNeed::Volumes => finds("pactl"),
        LinuxNeed::Open => finds("xdg-open"),
    }
}

#[cfg(target_os = "linux")]
fn finds(program: &str) -> bool {
    let path = std::env::var_os("PATH").unwrap_or_default();
    std::env::split_paths(&path).any(|folder| folder.join(program).is_file())
}

/// A service that hangs is as good as none.
#[cfg(target_os = "linux")]
async fn answers(asked: impl std::future::Future<Output = zbus::Result<bool>>) -> bool {
    let answer = tokio::time::timeout(std::time::Duration::from_secs(5), asked).await;
    matches!(answer, Ok(Ok(true)))
}

/// The portal has this part only when something of this desktop does the work.
#[cfg(target_os = "linux")]
async fn shares_screens() -> zbus::Result<bool> {
    let session = zbus::Connection::session().await?;
    let version = session
        .call_method(
            Some("org.freedesktop.portal.Desktop"),
            "/org/freedesktop/portal/desktop",
            Some("org.freedesktop.DBus.Properties"),
            "Get",
            &("org.freedesktop.portal.ScreenCast", "version"),
        )
        .await;
    Ok(version.is_ok())
}

/// Runs, or would be started when it is needed. Asking it could make it ask for a password.
#[cfg(target_os = "linux")]
async fn offers(
    bus: impl std::future::Future<Output = zbus::Result<zbus::Connection>>,
    service: &str,
) -> zbus::Result<bool> {
    let connection = bus.await?;
    for list in ["ListNames", "ListActivatableNames"] {
        let bus = Some("org.freedesktop.DBus");
        let path = "/org/freedesktop/DBus";
        let names = connection.call_method(bus, path, bus, list, &()).await?;
        let names: Vec<String> = names.body().deserialize()?;
        if names.iter().any(|name| name == service) {
            return Ok(true);
        }
    }
    Ok(false)
}

#[cfg(not(target_os = "linux"))]
pub async fn has(_: LinuxNeed) -> bool {
    false
}

#[cfg(windows)]
pub async fn has_hevc_extension() -> bool {
    let has = core_media::windows::has_hevc_extension;
    tokio::task::spawn_blocking(has).await.unwrap_or(false)
}

#[cfg(not(windows))]
pub async fn has_hevc_extension() -> bool {
    false
}
