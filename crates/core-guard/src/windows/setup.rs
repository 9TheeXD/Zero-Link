//! Puts the service on this PC for the devices that its owner names, and takes it away. Both need
//! administrator rights.
use super::displays::DISPLAYS;
use super::service::GUARD;
use super::{PROGRAM, Service, own_path};
use anyhow::{Context, Result, bail, ensure};
use core_media::windows::driver;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};
use windows::Win32::Foundation::{
    ERROR_SERVICE_ALREADY_RUNNING, ERROR_SERVICE_DOES_NOT_EXIST, ERROR_SERVICE_NOT_ACTIVE,
};
use windows::Win32::Globalization::GetUserDefaultUILanguage;
use windows::Win32::System::Com::CoTaskMemFree;
use windows::Win32::System::Services::*;
use windows::Win32::System::Threading::{GetExitCodeProcess, INFINITE, WaitForSingleObject};
use windows::Win32::UI::Shell::{
    FOLDERID_ProgramFiles, KF_FLAG_DEFAULT, SEE_MASK_NOCLOSEPROCESS, SHELLEXECUTEINFOW,
    SHGetKnownFolderPath, ShellExecuteExW,
};
use windows::Win32::UI::WindowsAndMessaging::*;
use windows::core::{HSTRING, Owned, PCWSTR, PWSTR, w};

/// Beside the program, where only administrators can write.
const LIST: &str = "zero_link_guard.txt";
const MOST: usize = 64;

/// Which devices may, as the owner agreed with administrator rights.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Allowed {
    /// The fingerprint of this computer.
    pub host: String,
    /// Fingerprints with names.
    pub devices: Vec<(String, String)>,
}

impl Allowed {
    /// The list beside this program.
    pub fn load() -> Result<Self> {
        Self::read(&std::fs::read_to_string(own_path()?.with_file_name(LIST))?)
    }

    pub fn has(&self, fingerprint: &str) -> bool {
        self.devices.iter().any(|(own, _)| own == fingerprint)
    }

    fn read(text: &str) -> Result<Self> {
        let mut lines = text.lines();
        let host = lines.next().context("an empty list")?.into();
        let devices = lines.filter_map(|line| line.split_once(' '));
        Ok(Self {
            host,
            devices: devices.map(|(a, b)| (a.into(), b.into())).collect(),
        })
    }

    fn write(&self) -> String {
        let devices = self.devices.iter().map(|(by, name)| format!("{by} {name}"));
        let lines: Vec<_> = std::iter::once(self.host.clone()).chain(devices).collect();
        lines.join("\n")
    }

    /// From the words of the command line, which any program can write: the fingerprint of this
    /// computer, then `<fingerprint>=<name, its UTF-8 in hex>` for every device.
    fn from_words(mut words: impl Iterator<Item = String>) -> Result<Self> {
        let host = words.next().context("no computer")?;
        let devices = words.map(|word| {
            let (by, name) = word.split_once('=').context("no name")?;
            ensure!(is_fingerprint(by), "not a device");
            let name = String::from_utf8_lossy(&unhex(name)?).into_owned();
            // It is shown to the owner, and must not look like more than a name there.
            let name: String = name.chars().filter(|c| !c.is_control()).take(40).collect();
            Ok((by.into(), name))
        });
        let devices: Vec<_> = devices.collect::<Result<_>>()?;
        ensure!(is_fingerprint(&host), "not a computer");
        ensure!((1..=MOST).contains(&devices.len()), "no devices");
        Ok(Self { host, devices })
    }
}

fn is_fingerprint(text: &str) -> bool {
    text.len() == 64 && text.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
}

fn unhex(text: &str) -> Result<Vec<u8>> {
    let byte = |pair: &[u8; 2]| {
        let pair = str::from_utf8(pair).ok();
        pair.and_then(|pair| u8::from_str_radix(pair, 16).ok())
    };
    let (pairs, rest) = text.as_bytes().as_chunks();
    ensure!(rest.is_empty(), "half a letter");
    pairs
        .iter()
        .map(byte)
        .collect::<Option<_>>()
        .context("not hex")
}

/// Whether the service can be on this PC. Any program could change the files of an app elsewhere, and
/// so what the service runs.
pub fn possible() -> bool {
    let own = own_path().unwrap_or_default();
    // Windows gives the path in the case that the app was started with.
    let small = |path: &Path| PathBuf::from(path.to_string_lossy().to_lowercase());
    program_files().is_some_and(|safe| small(&own).starts_with(small(&safe)))
        && own.with_file_name(PROGRAM).is_file()
}

fn program_files() -> Option<PathBuf> {
    unsafe {
        let path = SHGetKnownFolderPath(&FOLDERID_ProgramFiles, KF_FLAG_DEFAULT, None).ok()?;
        let text = path.to_string().ok();
        CoTaskMemFree(Some(path.0.cast()));
        text.map(PathBuf::from)
    }
}

/// `zero_link_guard.exe allow`: shows the owner who asks, then makes these all that may.
pub fn ask_and_allow(words: impl Iterator<Item = String>) -> Result<()> {
    ensure!(possible(), "Zero Link is not in Program Files");
    let allowed = Allowed::from_words(words)?;
    ensure!(ask(&allowed.devices), "the owner said no");
    allow(&allowed)
}

/// Has Windows ask for administrator rights, then this program. With devices it allows these and no
/// others, without any it removes everything. Waits until that is done, and tells whether it was.
pub fn launch(allowed: Option<&Allowed>) -> Result<bool> {
    let words = match allowed {
        Some(allowed) => {
            let hex = |name: &str| -> String { name.bytes().map(|b| format!("{b:02x}")).collect() };
            let devices = allowed.devices.iter();
            let devices: Vec<_> = devices
                .map(|(by, name)| format!("{by}={}", hex(name)))
                .collect();
            format!("allow {} {}", allowed.host, devices.join(" "))
        }
        None => "remove".into(),
    };
    let (program, words) = (
        HSTRING::from(own_path()?.with_file_name(PROGRAM).as_path()),
        HSTRING::from(words),
    );
    let mut run = SHELLEXECUTEINFOW {
        cbSize: size_of::<SHELLEXECUTEINFOW>() as u32,
        fMask: SEE_MASK_NOCLOSEPROCESS,
        lpVerb: w!("runas"),
        lpFile: PCWSTR(program.as_ptr()),
        lpParameters: PCWSTR(words.as_ptr()),
        nShow: SW_SHOWNORMAL.0,
        ..Default::default()
    };
    unsafe {
        // Fails when the owner said no to Windows.
        if ShellExecuteExW(&mut run).is_err() {
            return Ok(false);
        }
        let process = Owned::new(run.hProcess);
        WaitForSingleObject(*process, INFINITE);
        let mut code = 1;
        GetExitCodeProcess(*process, &mut code)?;
        Ok(code == 0)
    }
}

/// The words before came from the app, which is not trusted. No other program without administrator
/// rights can press a button of this window.
fn ask(devices: &[(String, String)]) -> bool {
    const THAI: u16 = 0x1e;
    let thai = unsafe { GetUserDefaultUILanguage() } & 0x3ff == THAI;
    let names: Vec<_> = devices
        .iter()
        .map(|(by, name)| format!("•  {name}  ({})", &by[..8]))
        .collect();
    let names = names.join("\n");
    let text = if thai {
        format!(
            "ให้อุปกรณ์เหล่านี้กดยืนยันคำถามขอสิทธิ์ผู้ดูแลระบบ ใช้โปรแกรมที่เปิดด้วยสิทธิ์ผู้ดูแลระบบ และใช้หน้าจอลงชื่อเข้าใช้ของเครื่องนี้ได้ไหม\n\n{names}\n\nใครก็ตามที่ถืออุปกรณ์เหล่านี้จะทำได้ทุกอย่างเหมือนผู้ดูแลเครื่องนี้ ถ้าคุณไม่ได้เพิ่งเปิดสวิตช์นี้ใน Zero Link ให้ตอบ “ไม่”"
        )
    } else {
        format!(
            "Let these devices answer Windows' questions for administrator rights, use programs that run as administrator, and use the sign-in screen of this PC?\n\n{names}\n\nWhoever holds one of them can then do everything on this PC that an administrator can. Answer No if you did not just turn this on in Zero Link."
        )
    };
    // Enter is No.
    let style = MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2 | MB_SETFOREGROUND | MB_TOPMOST;
    unsafe { MessageBoxW(None, &HSTRING::from(text), w!("Zero Link"), style) == IDYES }
}

/// Without a question. Only for a program that has the rights already.
pub fn allow(allowed: &Allowed) -> Result<()> {
    let program = own_path()?.with_file_name(PROGRAM);
    std::fs::write(program.with_file_name(LIST), allowed.write())?;
    install(&GUARD, &program)
}

/// Has the driver of the extra displays run only while the app does, or no longer. That needs
/// administrator rights. Outside of Program Files Windows goes on to start it before the app.
pub fn keep_displays(wanted: bool) -> Result<()> {
    if wanted && possible() {
        install(&DISPLAYS, &own_path()?.with_file_name(PROGRAM))
    } else {
        remove_service(&DISPLAYS)
    }
}

/// `zero_link_guard.exe update`: for setup, which has put this program there and may have stopped its
/// service. Displays from before there was one get it too.
pub fn update() -> Result<()> {
    let folder = own_path()?.with_file_name("extra-display");
    let there = open(
        &manager(SC_MANAGER_CONNECT)?,
        &DISPLAYS,
        SERVICE_QUERY_CONFIG,
    )?
    .is_some();
    keep_displays(driver::ours(&folder) && (there || driver::running()))
}

fn command(service: &Service, program: &Path) -> String {
    // Quoted, or Windows would also try a program that is named like the first word of the path.
    format!("\"{}\" {}", program.display(), service.word)
}

fn install(service: &Service, program: &Path) -> Result<()> {
    let command = HSTRING::from(command(service, program));
    let manager = manager(SC_MANAGER_CONNECT | SC_MANAGER_CREATE_SERVICE)?;
    let own = unsafe {
        CreateServiceW(
            manager.0,
            service.name,
            service.title,
            SERVICE_ALL_ACCESS,
            SERVICE_WIN32_OWN_PROCESS,
            SERVICE_AUTO_START,
            SERVICE_ERROR_NORMAL,
            &command,
            PCWSTR::null(),
            None,
            PCWSTR::null(),
            PCWSTR::null(), // LocalSystem
            PCWSTR::null(),
        )
    };
    let own = match own {
        Ok(own) => Handle(own),
        Err(_) => {
            // It is there already, maybe for a copy of the app in another folder.
            let own = open(&manager, service, SERVICE_ALL_ACCESS)?.context("no service")?;
            unsafe {
                ChangeServiceConfigW(
                    own.0,
                    SERVICE_WIN32_OWN_PROCESS,
                    SERVICE_AUTO_START,
                    SERVICE_ERROR_NORMAL,
                    &command,
                    PCWSTR::null(),
                    None,
                    PCWSTR::null(),
                    PCWSTR::null(),
                    PCWSTR::null(),
                    PCWSTR::null(),
                )
            }?;
            own
        }
    };
    let text = |text: String| -> Vec<u16> { text.encode_utf16().chain([0]).collect() };
    let mut about = text(service.about.into());
    let about = SERVICE_DESCRIPTIONW {
        lpDescription: PWSTR(about.as_mut_ptr()),
    };
    let rights = service.rights.iter().map(|right| format!("{right}\0"));
    let mut rights = text(rights.collect());
    let rights = SERVICE_REQUIRED_PRIVILEGES_INFOW {
        pmszRequiredPrivileges: PWSTR(rights.as_mut_ptr()),
    };
    unsafe {
        ChangeServiceConfig2W(
            own.0,
            SERVICE_CONFIG_DESCRIPTION,
            Some((&raw const about).cast()),
        )?;
        ChangeServiceConfig2W(
            own.0,
            SERVICE_CONFIG_REQUIRED_PRIVILEGES_INFO,
            Some((&raw const rights).cast()),
        )?;
        match StartServiceW(own.0, None) {
            Err(e) if e.code() != ERROR_SERVICE_ALREADY_RUNNING.to_hresult() => Err(e.into()),
            _ => Ok(()),
        }
    }
}

/// `zero_link_guard.exe remove`: leaves nothing but the program itself. Fine when there is nothing.
pub fn remove() -> Result<()> {
    remove_service(&GUARD)?;
    match std::fs::remove_file(own_path()?.with_file_name(LIST)) {
        Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e.into()),
        _ => Ok(()),
    }
}

fn remove_service(service: &Service) -> Result<()> {
    let program = own_path()?.with_file_name(PROGRAM);
    let manager = manager(SC_MANAGER_CONNECT)?;
    if let Some(own) = open(&manager, service, SERVICE_ALL_ACCESS)? {
        // One of another copy of the app stays.
        if !runs(service, &own, &program)? {
            return Ok(());
        }
        let mut status = SERVICE_STATUS::default();
        match unsafe { ControlService(own.0, SERVICE_CONTROL_STOP, &mut status) } {
            Err(e) if e.code() != ERROR_SERVICE_NOT_ACTIVE.to_hresult() => return Err(e.into()),
            _ => {}
        }
        let since = Instant::now();
        while status_of(&own)?.dwCurrentState != SERVICE_STOPPED {
            if since.elapsed() > Duration::from_secs(20) {
                bail!("the service does not end");
            }
            std::thread::sleep(Duration::from_millis(100));
        }
        unsafe { DeleteService(own.0) }?;
    }
    Ok(())
}

/// The devices that may, if the service is here for this copy of the app.
pub fn state() -> Result<Option<Allowed>> {
    let manager = manager(SC_MANAGER_CONNECT)?;
    let Some(own) = open(&manager, &GUARD, SERVICE_QUERY_CONFIG)? else {
        return Ok(None);
    };
    match runs(&GUARD, &own, &own_path()?.with_file_name(PROGRAM))? {
        true => Allowed::load().map(Some),
        false => Ok(None),
    }
}

/// The process of the service, so that the app talks to no other.
pub(super) fn process() -> Result<u32> {
    let own = open(&manager(SC_MANAGER_CONNECT)?, &GUARD, SERVICE_QUERY_STATUS)?;
    Ok(status_of(&own.context("no service")?)?.dwProcessId)
}

fn runs(service: &Service, own: &Handle, program: &Path) -> Result<bool> {
    let mut size = 0;
    // Aligned for the pointers in it. Windows allows 8 KiB at most.
    let mut config = [0u64; 1024];
    let config = config.as_mut_ptr().cast::<QUERY_SERVICE_CONFIGW>();
    let own = unsafe {
        QueryServiceConfigW(own.0, Some(config), 8 << 10, &mut size)?;
        (*config).lpBinaryPathName.to_string()?
    };
    Ok(own.eq_ignore_ascii_case(&command(service, program)))
}

fn status_of(own: &Handle) -> Result<SERVICE_STATUS_PROCESS> {
    let mut status = SERVICE_STATUS_PROCESS::default();
    let mut size = 0;
    let bytes = unsafe {
        std::slice::from_raw_parts_mut(
            (&raw mut status).cast(),
            size_of::<SERVICE_STATUS_PROCESS>(),
        )
    };
    unsafe { QueryServiceStatusEx(own.0, SC_STATUS_PROCESS_INFO, Some(bytes), &mut size) }?;
    Ok(status)
}

struct Handle(SC_HANDLE);

impl Drop for Handle {
    fn drop(&mut self) {
        let _ = unsafe { CloseServiceHandle(self.0) };
    }
}

fn manager(access: u32) -> Result<Handle> {
    let manager = unsafe { OpenSCManagerW(PCWSTR::null(), PCWSTR::null(), access) };
    Ok(Handle(manager.context("no service manager")?))
}

fn open(manager: &Handle, service: &Service, access: u32) -> Result<Option<Handle>> {
    match unsafe { OpenServiceW(manager.0, service.name, access) } {
        Ok(own) => Ok(Some(Handle(own))),
        Err(e) if e.code() == ERROR_SERVICE_DOES_NOT_EXIST.to_hresult() => Ok(None),
        Err(e) => Err(e).context("the service"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_list_takes_only_devices() {
        let (host, phone) = ("a".repeat(64), "0f".repeat(32));
        let read = |words: &[&str]| Allowed::from_words(words.iter().map(|w| w.to_string()));
        let word = format!("{phone}=e0b8810a42");
        let allowed = read(&[&host, &word]).unwrap();
        assert_eq!(allowed.devices, [(phone.clone(), "กB".to_string())]);
        assert_eq!(Allowed::read(&allowed.write()).unwrap(), allowed);
        assert!(allowed.has(&phone) && !allowed.has(&host));
        assert!(!allowed.has(""));
        for wrong in [
            vec![],
            vec![host.as_str()],
            vec!["b", &word],
            vec![&host, &phone],
            vec![&host, "0f=41"],
            vec![&host, &word[..word.len() - 1]],
        ] {
            assert!(read(&wrong).is_err(), "{wrong:?}");
        }
    }
}
