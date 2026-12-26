//! Puts the driver of the extra displays on this PC, and takes it away. Both need administrator
//! rights.
use super::desktop::{self, DRIVER};
use crate::mode::{Extra, Placed};
use anyhow::{Context, Result, ensure};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};
use windows::Win32::Devices::DeviceAndDriverInstallation::*;
use windows::Win32::Foundation::ERROR_SUCCESS;
use windows::Win32::System::Registry::*;
use windows::core::{GUID, HSTRING, PCWSTR, w};

/// Where the driver looks for the folder of its settings.
const SETTINGS: PCWSTR = w!(r"SOFTWARE\MikeTheTech\VirtualDisplayDriver");
/// How many it gets more when all are on.
const MORE: usize = 3;
/// With more than it can have, Windows would take them all away.
const MOST: usize = 16;
/// The same for sizes, each of which counts once for every rate.
const MOST_MODES: usize = 100;
/// The sizes that tablets need. Settings that others made for this driver often have only those of
/// monitors.
const TABLETS: [(u32, u32); 8] = [
    (2048, 1536),
    (1600, 1200),
    (2360, 1640),
    (1600, 1112),
    (2160, 1440),
    (1920, 1280),
    (1536, 2048),
    (1640, 2360),
];

/// Whether `install` would bring the sizes of tablets.
pub fn lacks_sizes() -> bool {
    let extra = desktop::extra();
    let mut modes = extra
        .on()
        .iter()
        .chain(extra.off())
        .map(|name| desktop::modes(name));
    // A driver can have outputs without a display.
    let modes = modes.find(|modes| !modes.is_empty());
    modes.is_some_and(|modes| !modes.iter().any(|m| (m.width, m.height) == TABLETS[0]))
}

/// `folder` has the driver and its settings, and has to stay. Windows asks the owner whether they
/// trust who made the driver. All displays are off afterwards. With the driver there already, also
/// one from elsewhere, it only makes sure that there is a display to turn on and that it has the sizes of
/// tablets. That can give all of them other names, but they come back as they were.
pub fn install(folder: &Path) -> Result<()> {
    match desktop::extra() {
        Extra::NotInstalled => {}
        extra if extra.off().is_empty() || lacks_sizes() => return grow(extra.on()),
        _ => return Ok(()),
    }
    let inf = HSTRING::from(folder.join("MttVDD.inf").as_path());
    let place = HSTRING::from(folder);
    let size = (place.len() as u32 + 1) * 2;
    let set = unsafe {
        RegSetKeyValueW(
            HKEY_LOCAL_MACHINE,
            SETTINGS,
            w!("VDDPATH"),
            REG_SZ.0,
            Some(place.as_ptr().cast()),
            size,
        )
    };
    ensure!(set == ERROR_SUCCESS, "cannot save where the settings are");
    let mut class = GUID::zeroed();
    let mut name = [0; 32];
    unsafe { SetupDiGetINFClassW(&inf, &mut class, &mut name, None) }
        .context("the driver is missing")?;
    let devices = Devices(unsafe { SetupDiCreateDeviceInfoList(Some(&class), None) }?);
    let mut device = blank();
    let id = format!("Root\\{DRIVER}\0\0");
    let id: Vec<u8> = id.encode_utf16().flat_map(u16::to_le_bytes).collect();
    unsafe {
        SetupDiCreateDeviceInfoW(
            devices.0,
            PCWSTR(name.as_ptr()),
            &class,
            PCWSTR::null(),
            None,
            DICD_GENERATE_ID,
            Some(&mut device),
        )?;
        SetupDiSetDeviceRegistryPropertyW(devices.0, &mut device, SPDRP_HARDWAREID, Some(&id))?;
        SetupDiCallClassInstaller(DIF_REGISTERDEVICE, devices.0, Some(&device))?;
        let id = HSTRING::from(format!("Root\\{DRIVER}"));
        let updated = UpdateDriverForPlugAndPlayDevicesW(None, &id, &inf, INSTALLFLAG_FORCE, None);
        if let Err(error) = updated {
            let _ = SetupDiCallClassInstaller(DIF_REMOVE, devices.0, Some(&device));
            return Err(error).context("Windows did not take the driver");
        }
    }
    settle(&[])
}

/// Starts the driver again with more displays or sizes, and with those on that were.
fn grow(on: &[String]) -> Result<()> {
    let before = desktop::placed();
    // The default of the driver.
    let place = place().unwrap_or_else(|| r"C:\VirtualDisplayDriver".into());
    let file = place.join("vdd_settings.xml");
    let text = std::fs::read_to_string(&file)
        .with_context(|| format!("cannot read {}", file.display()))?;
    let (text, count) = more(&text, on.len()).context("Windows takes no more displays")?;
    std::fs::write(&file, with_tablets(&text))
        .with_context(|| format!("cannot write {}", file.display()))?;
    // Windows does not stop a driver whose displays are in use. Fails when there are no others.
    let _ = desktop::remove_extras(on);
    let mut restart = false;
    each_device(|devices, device| {
        let change = SP_PROPCHANGE_PARAMS {
            ClassInstallHeader: SP_CLASSINSTALL_HEADER {
                cbSize: size_of::<SP_CLASSINSTALL_HEADER>() as u32,
                InstallFunction: DIF_PROPERTYCHANGE,
            },
            StateChange: DICS_PROPCHANGE,
            Scope: DICS_FLAG_GLOBAL,
            HwProfile: 0,
        };
        let size = size_of_val(&change) as u32;
        let header = Some(&raw const change.ClassInstallHeader);
        unsafe {
            SetupDiSetClassInstallParamsW(devices, Some(device), header, size)?;
            SetupDiCallClassInstaller(DIF_PROPERTYCHANGE, devices, Some(device))?;
            let mut done = SP_DEVINSTALL_PARAMS_W {
                cbSize: size_of::<SP_DEVINSTALL_PARAMS_W>() as u32,
                ..Default::default()
            };
            SetupDiGetDeviceInstallParamsW(devices, Some(device), &mut done)?;
            restart |= done.Flags.contains(DI_NEEDREBOOT) || done.Flags.contains(DI_NEEDRESTART);
        }
        Ok(())
    })?;
    let there = |extra: &Extra| extra.on().len() + extra.off().len() >= count;
    let grown = (0..5).any(|_| desktop::wait_for(there).is_some());
    let now = desktop::extra();
    settle(&before)?;
    ensure!(
        grown,
        "{count} displays wanted, there are {now:?}, Windows has to start again: {restart}"
    );
    Ok(())
}

/// The settings with a display to spare when `on` are in use, and how many they have then.
fn more(settings: &str, on: usize) -> Option<(String, usize)> {
    let (before, rest) = settings.split_once("<count>")?;
    let (count, after) = rest.split_once("</count>")?;
    // It can be more than there are: the driver only looks when it starts.
    let count = match count.trim().parse().ok()? {
        count if count > on => count,
        _ => (on + MORE).min(MOST),
    };
    (count > on).then(|| (format!("{before}<count>{count}</count>{after}"), count))
}

/// Adds the sizes of tablets that the settings do not have, as far as Windows takes them.
fn with_tablets(settings: &str) -> String {
    let number = |text: &str, tag: &str| -> Option<u32> {
        let (_, rest) = text.split_once(&format!("<{tag}>"))?;
        rest.split_once('<')?.0.trim().parse().ok()
    };
    let there: Vec<_> = settings
        .split("<resolution>")
        .skip(1)
        .map(|size| (number(size, "width"), number(size, "height")))
        .collect();
    // Each has a rate of its own and those for all.
    let rates = 1 + settings.matches("<g_refresh_rate>").count();
    let room = (MOST_MODES / rates).saturating_sub(there.len());
    let new: String = TABLETS
        .iter()
        .filter(|(width, height)| !there.contains(&(Some(*width), Some(*height))))
        .take(room)
        .map(|(width, height)| {
            format!(
                "<resolution><width>{width}</width><height>{height}</height>\
                 <refresh_rate>60</refresh_rate></resolution>\n"
            )
        })
        .collect();
    settings.replacen("</resolutions>", &format!("{new}</resolutions>"), 1)
}

/// Windows turns new displays on by itself, one after the other. Leaves on what `wanted` has.
fn settle(wanted: &[Placed]) -> Result<()> {
    let mut since = Instant::now();
    while since.elapsed() < Duration::from_secs(3) {
        let extra = desktop::extra();
        if extra.on().len() > wanted.len() {
            desktop::remove_extras(&extra.on()[wanted.len()..])?;
            since = Instant::now();
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    let extra = desktop::extra();
    let names = extra.on().iter().chain(extra.off());
    let places: Vec<_> = names.zip(wanted).collect();
    if places.is_empty() {
        return Ok(());
    }
    desktop::place(&places)
}

/// The folder of the settings, unless it is the default one.
fn place() -> Option<PathBuf> {
    let mut place = [0u16; 1024];
    let mut size = size_of_val(&place) as u32;
    let found = unsafe {
        RegGetValueW(
            HKEY_LOCAL_MACHINE,
            SETTINGS,
            w!("VDDPATH"),
            RRF_RT_REG_SZ,
            None,
            Some(place.as_mut_ptr().cast()),
            Some(&mut size),
        )
    };
    (found == ERROR_SUCCESS).then(|| super::text(&place).into())
}

/// Only what `install` brought from this `folder`.
pub fn uninstall(folder: &Path) -> Result<()> {
    let same = |place: PathBuf| place.as_os_str().eq_ignore_ascii_case(folder);
    if !place().is_some_and(same) {
        return Ok(());
    }
    let _ = desktop::remove_extras(desktop::extra().on());
    each_device(|devices, device| unsafe {
        SetupDiCallClassInstaller(DIF_REMOVE, devices, Some(device))
    })?;
    let inf = HSTRING::from(folder.join("MttVDD.inf").as_path());
    unsafe {
        let _ = DiUninstallDriverW(None, &inf, DIUNINSTALLDRIVER_FLAGS(0), None);
        let _ = RegDeleteKeyValueW(HKEY_LOCAL_MACHINE, SETTINGS, w!("VDDPATH"));
    }
    Ok(())
}

/// All that this driver runs.
fn each_device(
    mut run: impl FnMut(HDEVINFO, &SP_DEVINFO_DATA) -> windows::core::Result<()>,
) -> Result<()> {
    let devices =
        Devices(unsafe { SetupDiGetClassDevsW(None, w!("ROOT"), None, DIGCF_ALLCLASSES) }?);
    for i in 0.. {
        let mut device = blank();
        if unsafe { SetupDiEnumDeviceInfo(devices.0, i, &mut device) }.is_err() {
            break;
        }
        let mut id = [0; 512];
        let read = unsafe {
            SetupDiGetDeviceRegistryPropertyW(
                devices.0,
                &device,
                SPDRP_HARDWAREID,
                None,
                Some(&mut id),
                None,
            )
        };
        let id: Vec<_> = id
            .as_chunks()
            .0
            .iter()
            .map(|b| u16::from_le_bytes(*b))
            .collect();
        if read.is_ok() && super::text(&id).eq_ignore_ascii_case(&format!("Root\\{DRIVER}")) {
            run(devices.0, &device)?;
        }
    }
    Ok(())
}

struct Devices(HDEVINFO);

impl Drop for Devices {
    fn drop(&mut self) {
        let _ = unsafe { SetupDiDestroyDeviceInfoList(self.0) };
    }
}

fn blank() -> SP_DEVINFO_DATA {
    SP_DEVINFO_DATA {
        cbSize: size_of::<SP_DEVINFO_DATA>() as u32,
        ..Default::default()
    }
}

#[cfg(test)]
mod tests {
    use super::{more, with_tablets};

    #[test]
    fn settings_get_room_for_more_displays() {
        let ours = include_str!("../../../../packaging/windows/extra-display/vdd_settings.xml");
        assert_eq!(more(ours, 1), Some((ours.into(), 4)));
        let grown = ours.replace("<count>4<", "<count>7<");
        assert_eq!(more(ours, 4), Some((grown, 7)));
        let text = |count| format!("<a><count>{count}</count></a>");
        assert_eq!(more(&text(1), 1), Some((text(4), 4)));
        assert_eq!(more(&text(15), 15), Some((text(16), 16)));
        assert_eq!(more(&text(16), 16), None);
        assert_eq!(more("<a/>", 1), None);
    }

    #[test]
    fn settings_get_the_sizes_of_tablets() {
        let ours = include_str!("../../../../packaging/windows/extra-display/vdd_settings.xml");
        assert_eq!(with_tablets(ours), ours);
        let size =
            |w, h| format!("<resolution><width>{w}</width><height>{h}</height></resolution>");
        let text = |rates, sizes| {
            let rates = "<g_refresh_rate>90</g_refresh_rate>".repeat(rates);
            format!("{rates}<resolutions>{sizes}</resolutions>")
        };
        let monitors = size(1920, 1080) + &size(2048, 1536);
        let full = with_tablets(&text(4, monitors.clone()));
        assert_eq!(full.matches("<resolution>").count(), 9);
        assert!(full.contains("<width>1536</width><height>2048</height>"));
        assert_eq!(with_tablets(&full), full);
        // Windows would take none of them if it were too many.
        let tight = with_tablets(&text(24, monitors));
        assert_eq!(tight.matches("<resolution>").count(), 4);
        assert_eq!(with_tablets("<a/>"), "<a/>");
    }
}
