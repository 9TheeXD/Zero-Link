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
use windows::core::{GUID, HSTRING, PCWSTR, Param, w};

/// Where the driver looks for the folder of its settings.
const SETTINGS: PCWSTR = w!(r"SOFTWARE\MikeTheTech\VirtualDisplayDriver");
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

/// Whether `fit` would bring the sizes of tablets.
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

/// Makes the driver have the displays that are on and `spare` ones, which are off then, all with the
/// sizes of tablets. It gives Windows each display that it has at every start, whether anybody wants it
/// or not, so it must not have more. Without any it is disabled, as it cannot have none.
///
/// Installs it from `folder` when there is none, also not from elsewhere. That folder has its settings
/// too, and has to stay. Windows asks the owner whether they trust who made it. All displays can get
/// other names, but they come back as they were.
pub fn fit(folder: &Path, spare: usize) -> Result<()> {
    let (before, others) = (desktop::placed(), desktop::others());
    let extra = desktop::extra();
    let count = extra.on().len() + spare;
    ensure!(count <= MOST, "Windows takes no more displays");
    let new = extra == Extra::NotInstalled;
    let place = if new { None } else { place() };
    let place = match place {
        Some(place) => place,
        None if new => folder.into(),
        // The default of the driver.
        None => r"C:\VirtualDisplayDriver".into(),
    };
    let file = place.join("vdd_settings.xml");
    let old = std::fs::read_to_string(&file)
        .with_context(|| format!("cannot read {}", file.display()))?;
    let text = counted(&old, count.max(1)).context("the settings have no count")?;
    let text = with_pointer(&with_tablets(&text));
    let mut changed = text != old || (!new && lacks_sizes());
    std::fs::write(&file, text).with_context(|| format!("cannot write {}", file.display()))?;
    if new {
        install(folder)?;
    } else if count > 0 && ours(folder) && version() != version_in(folder) {
        // Goes on with the old one when its owner says no to the new one.
        let new = update(folder);
        println!("MEASURED update {new:?}");
        changed |= new.is_ok();
    }
    let had = desktop::extra();
    if had.on().len() + had.off().len() == count && !changed {
        return settle(&before, &others);
    }
    // Windows does not stop a driver whose displays are in use. Fails when there are no others.
    let _ = desktop::remove_extras(had.on());
    let restart = turn(match count {
        0 => DICS_DISABLE,
        _ if had.on().is_empty() && had.off().is_empty() => DICS_ENABLE,
        _ => DICS_PROPCHANGE,
    })?;
    let there = |extra: &Extra| extra.on().len() + extra.off().len() == count;
    let fits = (0..5).any(|_| desktop::wait_for(there).is_some());
    let now = desktop::extra();
    settle(&before, &others)?;
    ensure!(
        fits,
        "{count} displays wanted, there are {now:?}, Windows has to start again: {restart}"
    );
    Ok(())
}

fn install(folder: &Path) -> Result<()> {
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
        if let Err(error) = update(folder) {
            let _ = SetupDiCallClassInstaller(DIF_REMOVE, devices.0, Some(&device));
            return Err(error).context("Windows did not take the driver");
        }
    }
    settle(&[], &[])
}

/// Gives the device the driver from `folder`.
fn update(folder: &Path) -> windows::core::Result<()> {
    let inf = HSTRING::from(folder.join("MttVDD.inf").as_path());
    let id = HSTRING::from(format!("Root\\{DRIVER}"));
    unsafe { UpdateDriverForPlugAndPlayDevicesW(None, &id, &inf, INSTALLFLAG_FORCE, None) }
}

/// The version of the driver that the device has.
fn version() -> Option<String> {
    let mut found = None;
    each_device(|devices, device| {
        let key = property(devices, device, SPDRP_DRIVER)?;
        let key = format!(r"SYSTEM\CurrentControlSet\Control\Class\{key}");
        found = registry(&HSTRING::from(key), w!("DriverVersion"));
        Ok(())
    })
    .ok()?;
    found
}

/// The version of the driver in `folder`.
fn version_in(folder: &Path) -> Option<String> {
    let inf = std::fs::read(folder.join("MttVDD.inf")).ok()?;
    // It can be in UTF-16.
    let text: Vec<_> = inf.into_iter().filter(|byte| *byte != 0).collect();
    let text = String::from_utf8_lossy(&text);
    let line = text.lines().find(|line| line.starts_with("DriverVer"))?;
    Some(line.split_once(',')?.1.trim().into())
}

/// Starts, stops or restarts the driver. True when Windows does it only at its next start.
fn turn(state: SETUP_DI_STATE_CHANGE) -> Result<bool> {
    let mut restart = false;
    each_device(|devices, device| {
        let change = SP_PROPCHANGE_PARAMS {
            ClassInstallHeader: SP_CLASSINSTALL_HEADER {
                cbSize: size_of::<SP_CLASSINSTALL_HEADER>() as u32,
                InstallFunction: DIF_PROPERTYCHANGE,
            },
            StateChange: state,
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
    Ok(restart)
}

/// Whether the driver is there, also while it is disabled and has no displays.
pub(super) fn installed() -> bool {
    let mut found = false;
    let _ = each_device(|_, _| {
        found = true;
        Ok(())
    });
    found
}

/// Whether it is on.
pub fn running() -> bool {
    let mut running = false;
    let _ = each_device(|_, device| {
        let (mut status, mut problem) = Default::default();
        let read = unsafe { CM_Get_DevNode_Status(&mut status, &mut problem, device.DevInst, 0) };
        running |= read == CR_SUCCESS && problem != CM_PROB_DISABLED;
        Ok(())
    });
    running
}

/// Turns the driver on or off, also for the next start of Windows.
pub fn run(on: bool) -> Result<()> {
    if running() == on {
        return Ok(());
    }
    turn(if on { DICS_ENABLE } else { DICS_DISABLE }).map(drop)
}

/// Whether `fit` brought the driver from this `folder`, and it was not there before.
pub fn ours(folder: &Path) -> bool {
    place().is_some_and(|place| place.as_os_str().eq_ignore_ascii_case(folder))
}

/// The settings for `count` displays.
fn counted(settings: &str, count: usize) -> Option<String> {
    let (before, rest) = settings.split_once("<count>")?;
    let (_, after) = rest.split_once("</count>")?;
    Some(format!("{before}<count>{count}</count>{after}"))
}

/// Has Windows draw the pointer by itself. Without all of these it draws the whole display again each time
/// that the pointer moves.
fn with_pointer(settings: &str) -> String {
    const ON: &str = "<HardwareCursor>true</HardwareCursor>";
    const FULL: &str = "<AlphaCursorSupport>true</AlphaCursorSupport><CursorMaxX>128</CursorMaxX>\
        <CursorMaxY>128</CursorMaxY><XorCursorSupportLevel>2</XorCursorSupportLevel>";
    if settings.contains("<AlphaCursorSupport>") {
        return settings.into();
    }
    settings.replacen(ON, &format!("{ON}{FULL}"), 1)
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

/// For a driver that has only just started, or that turned on what it has: leaves on as many displays as
/// `wanted` has, each as it was, and puts `others` back.
pub fn bring_back(wanted: &[Placed], others: &[Placed]) -> Result<()> {
    let what = |p: &Placed| (p.mode, p.at);
    let there = desktop::placed();
    // None at all may be too early.
    if !wanted.is_empty() && there.iter().map(what).eq(wanted.iter().map(what)) {
        return Ok(());
    }
    desktop::wait_for(|extra| extra.on().len() + extra.off().len() >= wanted.len())
        .context("the driver does not have the displays")?;
    settle(wanted, others)
}

/// Windows turns new displays on by itself, one after the other. Leaves on what `wanted` has.
fn settle(wanted: &[Placed], others: &[Placed]) -> Result<()> {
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
    desktop::place(&places, others)
}

/// The folder of the settings, unless it is the default one.
fn place() -> Option<PathBuf> {
    registry(SETTINGS, w!("VDDPATH")).map(PathBuf::from)
}

fn registry(key: impl Param<PCWSTR>, name: PCWSTR) -> Option<String> {
    let mut value = [0u16; 1024];
    let mut size = size_of_val(&value) as u32;
    let found = unsafe {
        RegGetValueW(
            HKEY_LOCAL_MACHINE,
            key,
            name,
            RRF_RT_REG_SZ,
            None,
            Some(value.as_mut_ptr().cast()),
            Some(&mut size),
        )
    };
    (found == ERROR_SUCCESS).then(|| super::text(&value))
}

/// Only what `install` brought from this `folder`.
pub fn uninstall(folder: &Path) -> Result<()> {
    if !ours(folder) {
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
        let id = property(devices.0, &device, SPDRP_HARDWAREID);
        if id.is_ok_and(|id| id.eq_ignore_ascii_case(&format!("Root\\{DRIVER}"))) {
            run(devices.0, &device)?;
        }
    }
    Ok(())
}

/// The first text of it.
fn property(
    devices: HDEVINFO,
    device: &SP_DEVINFO_DATA,
    what: SETUP_DI_REGISTRY_PROPERTY,
) -> windows::core::Result<String> {
    let mut text = [0; 512];
    let into = Some(&mut text[..]);
    unsafe { SetupDiGetDeviceRegistryPropertyW(devices, device, what, None, into, None) }?;
    let text = text.as_chunks().0.iter().map(|b| u16::from_le_bytes(*b));
    Ok(super::text(&text.collect::<Vec<_>>()))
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
    use super::{counted, with_pointer, with_tablets};

    #[test]
    fn settings_get_as_many_displays_as_wanted() {
        let ours = include_str!("../../../../packaging/windows/extra-display/vdd_settings.xml");
        assert_eq!(counted(ours, 1).as_deref(), Some(ours));
        let three = ours.replace("<count>1<", "<count>3<");
        assert_eq!(counted(ours, 3), Some(three));
        assert_eq!(counted("<a/>", 1), None);
    }

    #[test]
    fn settings_get_the_whole_pointer() {
        let ours = include_str!("../../../../packaging/windows/extra-display/vdd_settings.xml");
        assert_eq!(with_pointer(ours), ours);
        let old = "<options><HardwareCursor>true</HardwareCursor></options>";
        let new = with_pointer(old);
        assert!(new.contains("<CursorMaxX>128</CursorMaxX>") && new.ends_with("</options>"));
        assert_eq!(with_pointer(&new), new);
        assert_eq!(with_pointer("<a/>"), "<a/>");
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
