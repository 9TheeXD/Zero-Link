//! The size and rate of displays, and the extra one that a driver makes.
use super::text;
use crate::mode::{Mode, nearest};
use anyhow::{Context, Result, ensure};
use std::time::{Duration, Instant};
use windows::Win32::Graphics::Gdi::*;
use windows::core::{HSTRING, PCWSTR};

/// The extra display is named after its driver.
pub(super) const DRIVER: &str = "MttVDD";

/// All that `display` can show, the largest first.
pub fn modes(display: &str) -> Vec<Mode> {
    let mut modes: Vec<_> = (0..)
        .map_while(|i| settings(display, ENUM_DISPLAY_SETTINGS_MODE(i)))
        .filter(|mode| mode.dmBitsPerPel == 32)
        .map(|mode| shown(&mode))
        .filter(|mode| mode.width.min(mode.height) >= 480)
        .collect();
    modes.sort_by_key(|m| std::cmp::Reverse((m.width * m.height, m.width, m.hz)));
    modes.dedup();
    modes
}

pub fn current(display: &str) -> Option<Mode> {
    settings(display, ENUM_CURRENT_SETTINGS)
        .map(|mode| shown(&mode))
        .filter(|mode| mode.width > 0)
}

/// Changes to the mode nearest to `wanted`, until `restore` or the end of this process. False when
/// it is there already.
pub fn change(display: &str, wanted: Mode) -> Result<bool> {
    let mode = nearest(&modes(display), wanted).context("this display has no modes")?;
    if current(display) == Some(mode) {
        return Ok(false);
    }
    let settings = devmode(mode);
    let name = HSTRING::from(display);
    done(unsafe { ChangeDisplaySettingsExW(&name, Some(&settings), None, CDS_FULLSCREEN, None) })?;
    Ok(true)
}

/// Back to what the owner chose.
pub fn restore(display: &str) -> Result<()> {
    let name = HSTRING::from(display);
    done(unsafe { ChangeDisplaySettingsExW(&name, None, None, CDS_TYPE(0), None) })
}

#[derive(Clone, Debug, PartialEq)]
pub enum Extra {
    NotInstalled,
    Off,
    On(String),
}

pub fn extra() -> Extra {
    let ours: Vec<_> = adapters().into_iter().filter(|a| a.extra).collect();
    match ours.iter().find(|a| a.on) {
        Some(on) => Extra::On(on.name.clone()),
        None if ours.is_empty() => Extra::NotInstalled,
        None => Extra::Off,
    }
}

/// Puts the extra display right of all others, and gives its name.
pub fn add_extra(wanted: Mode) -> Result<String> {
    if let Extra::On(name) = extra() {
        return Ok(name);
    }
    let all = adapters();
    let right = all
        .iter()
        .filter(|a| a.on)
        .filter_map(|a| settings(&a.name, ENUM_CURRENT_SETTINGS))
        .map(|m| unsafe { m.Anonymous1.Anonymous2.dmPosition }.x + m.dmPelsWidth as i32)
        .max()
        .unwrap_or(0);
    let mut result = Err(anyhow::anyhow!(
        "the driver of the extra display is missing"
    ));
    // One driver can have several outputs, of which not all have a display.
    for adapter in all.iter().filter(|a| a.extra) {
        let mode = nearest(&modes(&adapter.name), wanted).unwrap_or(Mode {
            width: 1920,
            height: 1080,
            hz: 60,
        });
        let mut settings = devmode(mode);
        settings.dmFields |= DM_POSITION;
        settings.Anonymous1.Anonymous2.dmPosition.x = right;
        result = keep(&adapter.name, &settings);
        if result.is_ok()
            && let Some(name) = wait_for(|extra| match extra {
                Extra::On(name) => Some(name),
                _ => None,
            })
        {
            return Ok(name);
        }
    }
    result?;
    anyhow::bail!("Windows did not turn the extra display on")
}

pub fn remove_extra() -> Result<()> {
    let Extra::On(name) = extra() else {
        return Ok(());
    };
    let others = adapters().iter().filter(|a| a.on && !a.extra).count();
    ensure!(others > 0, "the extra display is the only one");
    // Without a size it leaves the desktop.
    let mut settings = devmode(Mode {
        width: 0,
        height: 0,
        hz: 0,
    });
    settings.dmFields = DM_POSITION | DM_PELSWIDTH | DM_PELSHEIGHT;
    keep(&name, &settings)?;
    wait_for(|extra| (extra == Extra::Off).then_some(()))
        .context("Windows did not turn the extra display off")
}

/// Changes to the desktop take a moment.
pub(super) fn wait_for<T>(found: impl Fn(Extra) -> Option<T>) -> Option<T> {
    let since = Instant::now();
    while since.elapsed() < Duration::from_secs(3) {
        if let Some(found) = found(extra()) {
            return Some(found);
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    None
}

struct Adapter {
    name: String,
    on: bool,
    extra: bool,
}

fn adapters() -> Vec<Adapter> {
    let next = |i| {
        let mut device = DISPLAY_DEVICEW {
            cb: size_of::<DISPLAY_DEVICEW>() as u32,
            ..Default::default()
        };
        unsafe { EnumDisplayDevicesW(PCWSTR::null(), i, &mut device, 0) }
            .as_bool()
            .then_some(device)
    };
    (0..)
        .map_while(next)
        .map(|device| Adapter {
            name: text(&device.DeviceName),
            on: device
                .StateFlags
                .contains(DISPLAY_DEVICE_ATTACHED_TO_DESKTOP),
            extra: text(&device.DeviceID).contains(DRIVER)
                || text(&device.DeviceString) == "Virtual Display Driver",
        })
        .collect()
}

fn settings(display: &str, which: ENUM_DISPLAY_SETTINGS_MODE) -> Option<DEVMODEW> {
    let mut mode = devmode(Mode {
        width: 0,
        height: 0,
        hz: 0,
    });
    let name = HSTRING::from(display);
    unsafe { EnumDisplaySettingsW(&name, which, &mut mode) }
        .as_bool()
        .then_some(mode)
}

fn shown(mode: &DEVMODEW) -> Mode {
    Mode {
        width: mode.dmPelsWidth,
        height: mode.dmPelsHeight,
        hz: mode.dmDisplayFrequency,
    }
}

fn devmode(mode: Mode) -> DEVMODEW {
    DEVMODEW {
        dmSize: size_of::<DEVMODEW>() as u16,
        dmPelsWidth: mode.width,
        dmPelsHeight: mode.height,
        dmDisplayFrequency: mode.hz,
        dmFields: DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY,
        ..Default::default()
    }
}

/// Also after a restart. Only this way can a display join or leave the desktop.
fn keep(display: &str, settings: &DEVMODEW) -> Result<()> {
    let name = HSTRING::from(display);
    let flags = CDS_UPDATEREGISTRY | CDS_NORESET;
    unsafe {
        done(ChangeDisplaySettingsExW(
            &name,
            Some(settings),
            None,
            flags,
            None,
        ))?;
        done(ChangeDisplaySettingsExW(
            PCWSTR::null(),
            None,
            None,
            CDS_TYPE(0),
            None,
        ))
    }
}

fn done(result: DISP_CHANGE) -> Result<()> {
    ensure!(
        result == DISP_CHANGE_SUCCESSFUL,
        "Windows did not change the display ({})",
        result.0
    );
    Ok(())
}
