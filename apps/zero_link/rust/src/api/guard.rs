//! The Windows service for questions for administrator rights and the lock screen. Logic lives in
//! `core-guard`.
#[cfg(windows)]
use super::link::node;
use anyhow::Result;

#[derive(Clone, Debug, PartialEq)]
pub struct GuardState {
    /// False on other systems, and when the app is not in Program Files.
    pub possible: bool,
    pub installed: bool,
    /// The fingerprints of the devices that may, as the owner agreed with administrator rights.
    pub devices: Vec<String>,
}

pub fn guard_state() -> Result<GuardState> {
    #[cfg(windows)]
    {
        let allowed = core_guard::setup::state()?;
        Ok(GuardState {
            possible: core_guard::setup::possible(),
            installed: allowed.is_some(),
            devices: allowed
                .into_iter()
                .flat_map(|allowed| allowed.devices)
                .map(|(fingerprint, _)| fingerprint)
                .collect(),
        })
    }
    #[cfg(not(windows))]
    Ok(GuardState {
        possible: false,
        installed: false,
        devices: Vec::new(),
    })
}

/// Lets all devices that may see and control this one, and no others, or takes the service away. Windows
/// asks for administrator rights first. False when the owner said no, or it did not work.
pub fn set_guard(wanted: bool) -> Result<bool> {
    #[cfg(windows)]
    {
        if !wanted {
            return core_guard::setup::launch(None);
        }
        let node = node()?;
        let peers = node.peers().into_iter();
        let devices = peers
            .filter(|peer| crate::screen::may_control(&peer.granted))
            .map(|peer| (peer.fingerprint, peer.name));
        core_guard::setup::launch(Some(&core_guard::setup::Allowed {
            host: node.fingerprint().into(),
            devices: devices.collect(),
        }))
    }
    #[cfg(not(windows))]
    {
        let _ = wanted;
        anyhow::bail!("only on Windows")
    }
}
