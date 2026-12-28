//! Windows starts the driver of the extra displays long before the app, and turns on all that it has. So
//! this service has it run only while the app does.
//!
//! It learns nothing from the app but that it is there, and does nothing for it but that. Any program may
//! pretend to be the app: each of them can turn displays on and off anyway.
use super::{Service, service};
use anyhow::Result;
use core_media::windows::driver;
use std::fs::{File, OpenOptions};
use std::io::Read;
use std::os::windows::fs::OpenOptionsExt;
use std::os::windows::io::FromRawHandle;
use std::sync::mpsc::channel;
use std::time::Duration;
use windows::Win32::Foundation::HANDLE;
use windows::Win32::Storage::FileSystem::{FILE_FLAG_FIRST_PIPE_INSTANCE, SECURITY_ANONYMOUS};
use windows::Win32::System::Pipes::{ConnectNamedPipe, DisconnectNamedPipe};
use windows::Win32::System::Threading::{INFINITE, WaitForSingleObject};
use windows::core::{HSTRING, PCWSTR, w};

const PIPE: &str = r"\\.\pipe\ZeroLinkDisplays";
const PATIENCE: Duration = Duration::from_secs(15);

pub(super) const DISPLAYS: Service = Service {
    name: w!("ZeroLinkDisplays"),
    title: w!("Zero Link: extra displays"),
    about: "Turns the extra displays off while Zero Link is not open, so that they do not slow this PC down.",
    word: "displays",
    rights: &["SeLoadDriverPrivilege"],
    listen,
};

fn listen(stop: HANDLE) -> Result<()> {
    let name = HSTRING::from(PIPE);
    let pipe = service::open_pipe(PCWSTR(name.as_ptr()), FILE_FLAG_FIRST_PIPE_INSTANCE)?;
    // Whether the app is there, or none when this has to end.
    let (tell, told) = channel();
    let (over, stop) = (tell.clone(), stop.0 as usize);
    std::thread::spawn(move || {
        unsafe { WaitForSingleObject(HANDLE(stop as _), INFINITE) };
        let _ = over.send(None);
    });
    // Until this program ends.
    let handle = std::mem::ManuallyDrop::new(pipe).0 as usize;
    std::thread::spawn(move || {
        let handle = HANDLE(handle as _);
        let mut pipe = unsafe { File::from_raw_handle(handle.0) };
        loop {
            // Fails when it came before this asked.
            let _ = unsafe { ConnectNamedPipe(handle, None) };
            let _ = tell.send(Some(true));
            // The app says nothing, so this ends with it, however it ends.
            let _ = std::io::copy(&mut pipe, &mut std::io::sink());
            let _ = tell.send(Some(false));
            let _ = unsafe { DisconnectNamedPipe(handle) };
        }
    });
    // The app may be there already, and needs a moment to see this.
    let mut there = told.recv_timeout(PATIENCE).unwrap_or(Some(false));
    while let Some(app) = there {
        // Another try comes with the next change.
        let _ = driver::run(app);
        there = told.recv()?;
    }
    // Also when Windows ends, so that its next start finds the driver off.
    driver::run(false)
}

/// For the app: the service has the driver run as long as this does, which never returns. Without the
/// service it waits for one.
pub fn hold() -> ! {
    loop {
        let mut open = OpenOptions::new();
        // The service learns nothing about this program that it could act as.
        open.read(true).security_qos_flags(SECURITY_ANONYMOUS.0);
        if let Ok(mut pipe) = open.open(PIPE) {
            // Ends with the service.
            let _ = pipe.read(&mut [0]);
        }
        std::thread::sleep(Duration::from_secs(1));
    }
}
