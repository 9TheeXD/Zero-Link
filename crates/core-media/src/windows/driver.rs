//! Puts the driver of the extra display on this PC, and takes it away. Both need administrator
//! rights.
use super::desktop::{self, DRIVER};
use crate::mode::Extra;
use anyhow::{Context, Result, ensure};
use std::path::Path;
use windows::Win32::Devices::DeviceAndDriverInstallation::*;
use windows::Win32::Foundation::ERROR_SUCCESS;
use windows::Win32::System::Registry::*;
use windows::core::{GUID, HSTRING, PCWSTR, w};

/// Where the driver looks for the folder of its settings.
const SETTINGS: PCWSTR = w!(r"SOFTWARE\MikeTheTech\VirtualDisplayDriver");

/// `folder` has the driver and its settings, and has to stay. Windows asks the owner whether they
/// trust who made the driver. The display is off afterwards.
pub fn install(folder: &Path) -> Result<()> {
    if desktop::extra() != Extra::NotInstalled {
        return Ok(());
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
    // Windows turns a new display on by itself.
    if desktop::wait_for(|extra| matches!(extra, Extra::On(_)).then_some(())).is_some() {
        desktop::remove_extra()?;
    }
    Ok(())
}

/// Only what `install` brought from this `folder`.
pub fn uninstall(folder: &Path) -> Result<()> {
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
    let same = super::text(&place).eq_ignore_ascii_case(&folder.to_string_lossy());
    if found != ERROR_SUCCESS || !same {
        return Ok(());
    }
    let _ = desktop::remove_extra();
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
            unsafe { SetupDiCallClassInstaller(DIF_REMOVE, devices.0, Some(&device)) }?;
        }
    }
    let inf = HSTRING::from(folder.join("MttVDD.inf").as_path());
    unsafe {
        let _ = DiUninstallDriverW(None, &inf, DIUNINSTALLDRIVER_FLAGS(0), None);
        let _ = RegDeleteKeyValueW(HKEY_LOCAL_MACHINE, SETTINGS, w!("VDDPATH"));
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
