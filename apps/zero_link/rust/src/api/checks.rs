//! Whether this device has what a feature needs. Logic lives in `crate::checks`.

/// What a Linux desktop has to have.
pub enum LinuxNeed {
    /// To share this screen.
    Screen,
    /// To be controlled.
    Input,
    Codecs,
    /// To keep the secrets of SSH.
    Secrets,
    /// `pactl`, for the volumes that other devices set.
    Volumes,
    /// BlueZ, to control an iPhone or iPad.
    Bluetooth,
    /// `xdg-open`, for the files and addresses that other devices open here.
    Open,
}

/// Whether this Windows can decode HEVC, which is an extension from its store. False on other systems.
pub async fn has_hevc_extension() -> bool {
    crate::checks::has_hevc_extension().await
}

/// Asks nobody anything. False on other systems.
pub async fn linux_has(need: LinuxNeed) -> bool {
    crate::checks::has(need).await
}
