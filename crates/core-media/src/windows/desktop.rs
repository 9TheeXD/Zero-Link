//! The size and rate of displays, and the extra ones that a driver makes.
use super::text;
use crate::mode::{Extra, Mode, Placed, nearest};
use anyhow::{Context, Result, ensure};
use std::time::{Duration, Instant};
use windows::Win32::Foundation::POINTL;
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

/// Changes to the mode nearest to `wanted`. Unless it is `lasting`, until `restore` or the end of this
/// process. False when it is there already.
pub fn change(display: &str, wanted: Mode, lasting: bool) -> Result<bool> {
    let mode = nearest(&modes(display), wanted).context("this display has no modes")?;
    if current(display) == Some(mode) {
        return Ok(false);
    }
    let settings = devmode(mode);
    let name = HSTRING::from(display);
    let flags = if lasting {
        CDS_UPDATEREGISTRY
    } else {
        CDS_FULLSCREEN
    };
    done(unsafe { ChangeDisplaySettingsExW(&name, Some(&settings), None, flags, None) })?;
    Ok(true)
}

/// Back to what the owner chose.
pub fn restore(display: &str) -> Result<()> {
    let name = HSTRING::from(display);
    done(unsafe { ChangeDisplaySettingsExW(&name, None, None, CDS_TYPE(0), None) })
}

pub fn extra() -> Extra {
    let ours: Vec<_> = adapters().into_iter().filter(|a| a.extra).collect();
    if ours.is_empty() && !super::driver::installed() {
        return Extra::NotInstalled;
    }
    let (on, off): (Vec<_>, Vec<_>) = ours.into_iter().partition(|a| a.on);
    let names = |adapters: Vec<Adapter>| adapters.into_iter().map(|a| a.name).collect();
    Extra::Installed {
        on: names(on),
        off: names(off),
    }
}

/// What people read for each extra display, by its id. The driver gives all of them one name, and
/// Windows counts its own names on each time that the driver starts.
pub fn labels() -> Vec<(String, String)> {
    let ours = adapters().into_iter().filter(|a| a.extra);
    ours.zip(1..)
        .map(|(ours, n)| (ours.name, format!("Zero Link {n}")))
        .collect()
}

/// The extra ones that are on.
pub fn placed() -> Vec<Placed> {
    are_on(true)
}

/// All others that are on, which move when an extra one between them goes.
pub fn others() -> Vec<Placed> {
    are_on(false)
}

fn are_on(extra: bool) -> Vec<Placed> {
    let on = adapters().into_iter().filter(|a| a.on && a.extra == extra);
    on.filter_map(|Adapter { name, .. }| {
        let now = settings(&name, ENUM_CURRENT_SETTINGS)?;
        let at = unsafe { now.Anonymous1.Anonymous2.dmPosition };
        Some(Placed {
            name,
            mode: shown(&now),
            at: Some((at.x, at.y)),
        })
    })
    .collect()
}

/// Turns on what is off and moves what is on, all at once, or Windows would make room for one where
/// the next one goes. The names inside of `Placed` do not matter. Also puts `others` back, unless
/// their owner changed them since.
pub fn place(displays: &[(&String, &Placed)], others: &[Placed]) -> Result<()> {
    let now = self::others();
    let right = now
        .iter()
        .chain(&placed())
        .filter_map(|p| Some(p.at?.0 + p.mode.width as i32))
        .max()
        .unwrap_or(0);
    let mut placed: Vec<_> = displays
        .iter()
        .map(|(name, wanted)| {
            let mode = nearest(&modes(name), wanted.mode).unwrap_or(Mode {
                width: 1920,
                height: 1080,
                hz: 60,
            });
            (
                name.as_str(),
                devmode_at(mode, wanted.at.unwrap_or((right, 0))),
            )
        })
        .collect();
    let what = |p: &Placed| (p.name.clone(), p.mode);
    if now.iter().map(what).eq(others.iter().map(what)) {
        let moved = others.iter().zip(&now).filter(|(was, now)| was != now);
        placed.extend(
            moved.filter_map(|(was, _)| Some((was.name.as_str(), devmode_at(was.mode, was.at?)))),
        );
    }
    keep(&placed)?;
    wait_for(|extra| displays.iter().all(|(name, _)| extra.on().contains(name)))
        .context("Windows did not turn the extra display on")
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
    let gone: Vec<_> = names.iter().map(|name| (*name, settings)).collect();
    keep(&gone)?;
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

fn devmode_at(mode: Mode, (x, y): (i32, i32)) -> DEVMODEW {
    let mut settings = devmode(mode);
    settings.dmFields |= DM_POSITION;
    settings.Anonymous1.Anonymous2.dmPosition = POINTL { x, y };
    settings
}

/// Also after a restart. Only this way can a display join or leave the desktop.
fn keep(displays: &[(&str, DEVMODEW)]) -> Result<()> {
    let flags = CDS_UPDATEREGISTRY | CDS_NORESET;
    for (display, settings) in displays {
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
