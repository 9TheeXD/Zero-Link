//! The size and rate of displays, and the extra ones that a driver makes.
use super::text;
use crate::mode::{Extra, Mode, nearest};
use anyhow::{Context, Result, ensure};
use std::time::{Duration, Instant};
use windows::Win32::Graphics::Gdi::*;
use windows::core::{HSTRING, PCWSTR};

/// The extra displays are named after their driver.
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

pub fn extra() -> Extra {
    let ours: Vec<_> = adapters().into_iter().filter(|a| a.extra).collect();
    if ours.is_empty() {
        return Extra::NotInstalled;
    }
    let (on, off): (Vec<_>, Vec<_>) = ours.into_iter().partition(|a| a.on);
    let names = |adapters: Vec<Adapter>| adapters.into_iter().map(|a| a.name).collect();
    Extra::Installed {
        on: names(on),
        off: names(off),
    }
}

/// Turns on one that is off, right of all others.
pub fn add_extra(name: &str, wanted: Mode) -> Result<()> {
    let right = adapters()
        .iter()
        .filter(|a| a.on)
        .filter_map(|a| settings(&a.name, ENUM_CURRENT_SETTINGS))
        .map(|m| unsafe { m.Anonymous1.Anonymous2.dmPosition }.x + m.dmPelsWidth as i32)
        .max()
        .unwrap_or(0);
    let mode = nearest(&modes(name), wanted).unwrap_or(Mode {
        width: 1920,
        height: 1080,
        hz: 60,
    });
    let mut settings = devmode(mode);
    settings.dmFields |= DM_POSITION;
    settings.Anonymous1.Anonymous2.dmPosition.x = right;
    keep(&[name], &settings)?;
    wait_for(|extra| extra.on().iter().any(|on| on == name))
        .context("Windows did not turn the extra display on")
}

/// As `change`, but it stays.
pub(super) fn set(display: &str, wanted: Mode) -> Result<()> {
    let mode = nearest(&modes(display), wanted).context("this display has no modes")?;
    keep(&[display], &devmode(mode))
}

/// Turns off those of `names` that are on.
pub fn remove_extras(names: &[String]) -> Result<()> {
    let extra = extra();
    let names: Vec<&str> = extra
        .on()
        .iter()
        .filter(|on| names.contains(on))
        .map(String::as_str)
        .collect();
    if names.is_empty() {
        return Ok(());
    }
    let left = adapters().iter().filter(|a| a.on).count() - names.len();
    ensure!(left > 0, "there is no other display");
    // Without a size they leave the desktop.
    let mut settings = devmode(Mode {
        width: 0,
        height: 0,
        hz: 0,
    });
    settings.dmFields = DM_POSITION | DM_PELSWIDTH | DM_PELSHEIGHT;
    keep(&names, &settings)?;
    wait_for(|extra| !extra.on().iter().any(|on| names.contains(&on.as_str())))
        .context("Windows did not turn the extra display off")
}

/// Changes to the desktop take a moment. None when it did not happen.
pub(super) fn wait_for(done: impl Fn(&Extra) -> bool) -> Option<()> {
    let since = Instant::now();
    while since.elapsed() < Duration::from_secs(3) {
        if done(&extra()) {
            return Some(());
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
fn keep(displays: &[&str], settings: &DEVMODEW) -> Result<()> {
    let flags = CDS_UPDATEREGISTRY | CDS_NORESET;
    for display in displays {
        let name = HSTRING::from(*display);
        done(unsafe { ChangeDisplaySettingsExW(&name, Some(settings), None, flags, None) })?;
    }
    let all = PCWSTR::null();
    done(unsafe { ChangeDisplaySettingsExW(all, None, None, CDS_TYPE(0), None) })
}

fn done(result: DISP_CHANGE) -> Result<()> {
    ensure!(
        result == DISP_CHANGE_SUCCESSFUL,
        "Windows did not change the display ({})",
        result.0
    );
    Ok(())
}
