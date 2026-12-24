//! Locks this computer and turns it off. `media`, `volume` and `meter` do the rest.
use anyhow::{Result, bail, ensure};
use core_proto::{MediaAct, MediaState, SystemAct};
use std::time::Duration;
use windows::Win32::Foundation::{ERROR_NOT_ALL_ASSIGNED, GetLastError, HANDLE, LPARAM, WPARAM};
use windows::Win32::Security::*;
use windows::Win32::System::Com::CoIncrementMTAUsage;
use windows::Win32::System::Power::{
    GetPwrCapabilities, SYSTEM_POWER_CAPABILITIES, SetSuspendState,
};
use windows::Win32::System::Shutdown::*;
use windows::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
use windows::Win32::UI::WindowsAndMessaging::*;
use windows::core::{Error, Owned};

mod media;
mod meter;
mod volume;

pub use meter::{Meter, cards};

/// COM blocks, so it has threads of its own.
async fn with_com<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static) -> Result<T> {
    let run = || {
        // SAFETY: no thread here enters another apartment. It holds for as long as this runs.
        unsafe { CoIncrementMTAUsage() }?;
        anyhow::Ok(work())
    };
    tokio::task::spawn_blocking(run).await?
}

pub async fn media() -> MediaState {
    let read = || {
        let (main, programs) = volume::read().unwrap_or_default();
        MediaState {
            players: media::players().unwrap_or_default(),
            main,
            programs,
        }
    };
    with_com(read).await.unwrap_or_default()
}

pub async fn act(act: MediaAct) -> Result<()> {
    with_com(move || match act {
        MediaAct::Key(key) => media::press(key),
        MediaAct::Volume(to) => volume::set(to),
    })
    .await?
}

fn capabilities() -> SYSTEM_POWER_CAPABILITIES {
    let mut capabilities = SYSTEM_POWER_CAPABILITIES::default();
    // SAFETY: only writes to it.
    unsafe { GetPwrCapabilities(&mut capabilities) };
    capabilities
}

fn can() -> Vec<SystemAct> {
    let power = capabilities();
    let sleeps = [power.SystemS1, power.SystemS2, power.SystemS3, power.AoAc];
    let mut can = vec![SystemAct::Lock, SystemAct::Restart, SystemAct::ShutDown];
    if sleeps.contains(&1) {
        can.push(SystemAct::Sleep);
    }
    can
}

pub async fn power(act: SystemAct) -> Result<()> {
    // Programs can ask to save something first, and then its user decides.
    let end = |how| unsafe { ExitWindowsEx(how, SHTDN_REASON_FLAG_PLANNED) };
    let run = move || match act {
        // SAFETY: these take no memory of ours.
        SystemAct::Lock => Ok(unsafe { LockWorkStation() }?),
        SystemAct::Sleep => sleep(),
        SystemAct::Restart => allow_shutdown().and_then(|()| Ok(end(EWX_REBOOT)?)),
        // Off, not the half sleep of fast startup, which no network card wakes.
        SystemAct::ShutDown => allow_shutdown().and_then(|()| Ok(end(EWX_POWEROFF)?)),
        _ => bail!("not known here"),
    };
    tokio::task::spawn_blocking(run).await?
}

fn sleep() -> Result<()> {
    if capabilities().AoAc == 1 {
        // Modern standby has no call of its own: it begins when the display goes off.
        let off = LPARAM(2);
        let command = WPARAM(SC_MONITORPOWER as usize);
        // SAFETY: a message without pointers.
        return Ok(unsafe { PostMessageW(Some(HWND_BROADCAST), WM_SYSCOMMAND, command, off) }?);
    }
    allow_shutdown()?;
    let (failed, failure) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        // SAFETY: takes no memory. Returns when the computer is awake again.
        if unsafe { SetSuspendState(0, 0, 0) } == 0 {
            let _ = failed.send(Error::from_thread());
        }
    });
    match failure.recv_timeout(Duration::from_millis(500)) {
        Ok(error) => Err(error.into()),
        Err(_) => Ok(()),
    }
}

/// Every user has this right, but a program has to turn it on.
fn allow_shutdown() -> Result<()> {
    // SAFETY: every pointer is to something that outlives the call.
    unsafe {
        let mut token = Owned::<HANDLE>::default();
        OpenProcessToken(
            GetCurrentProcess(),
            TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY,
            &mut *token,
        )?;
        let mut wanted = TOKEN_PRIVILEGES {
            PrivilegeCount: 1,
            ..Default::default()
        };
        wanted.Privileges[0].Attributes = SE_PRIVILEGE_ENABLED;
        LookupPrivilegeValueW(None, SE_SHUTDOWN_NAME, &mut wanted.Privileges[0].Luid)?;
        AdjustTokenPrivileges(*token, false, Some(&wanted), 0, None, None)?;
        ensure!(
            GetLastError() != ERROR_NOT_ALL_ASSIGNED,
            "Windows does not let this user turn it off"
        );
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn this_computer() {
        let mut meter = Meter::new().await;
        std::thread::sleep(std::time::Duration::from_millis(300));
        let state = meter.read();
        println!("{state:?}\ncards {:?}\n{:?}", cards(), media().await);
        assert!(state.cpu.is_some() && state.memory_total > state.memory_used);
        assert!(state.net_down.is_some() && state.disk_read.is_some());
        assert!(!cards().is_empty());
        allow_shutdown().unwrap();
    }

    #[test]
    fn the_library_has_the_players() {
        // SAFETY: as in `with_com`.
        unsafe { CoIncrementMTAUsage() }.unwrap();
        println!("{:?}", media::players());
        println!("{:?}", volume::read());
    }
}
