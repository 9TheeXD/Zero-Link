//! Listens for the app and starts a `helper` for it. The connection itself is not read here.
use super::{APP, PIPE, SERVICES, Service, own_path};
use anyhow::{Context, Result, ensure};
use std::path::Path;
use std::sync::atomic::{AtomicPtr, Ordering::SeqCst};
use windows::Win32::Foundation::*;
use windows::Win32::Security::Authorization::{
    ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
};
use windows::Win32::Security::*;
use windows::Win32::Storage::FileSystem::*;
use windows::Win32::System::IO::OVERLAPPED;
use windows::Win32::System::LibraryLoader::{
    GetProcAddress, LOAD_LIBRARY_SEARCH_SYSTEM32, LoadLibraryExW,
};
use windows::Win32::System::Pipes::*;
use windows::Win32::System::Registry::*;
use windows::Win32::System::RemoteDesktop::{ProcessIdToSessionId, WTSGetActiveConsoleSessionId};
use windows::Win32::System::Services::*;
use windows::Win32::System::Threading::*;
use windows::core::{BOOL, HSTRING, Owned, PCWSTR, PWSTR, s, w};

pub(super) const GUARD: Service = Service {
    name: w!("ZeroLinkGuard"),
    title: w!("Zero Link: administrator questions and sign-in screen"),
    about: "Lets the devices that you chose in Zero Link answer questions for administrator rights and use the sign-in screen while they control this PC.",
    word: "service",
    // To give a program the rights of the system in the session of a person.
    rights: &[
        "SeTcbPrivilege",
        "SeAssignPrimaryTokenPrivilege",
        "SeIncreaseQuotaPrivilege",
    ],
    listen,
};
/// The system may do everything. Whoever is signed in at this PC may read and write, but not make a pipe
/// of this name. Nobody gets in from the network.
const WHO: PCWSTR = w!("D:P(D;;GA;;;NU)(A;;GA;;;SY)(A;;0x12019b;;;IU)");
/// More than displays that one looks at.
const MOST: usize = 8;

static STOP: AtomicPtr<std::ffi::c_void> = AtomicPtr::new(std::ptr::null_mut());

/// `zero_link_guard.exe` with the word of `service`, which only Windows starts. Returns when it is
/// stopped.
pub fn main(word: &str) -> Result<()> {
    let service = SERVICES.into_iter().find(|service| service.word == word);
    let service = service.context("no such service")?;
    let mut name = unsafe { service.name.as_wide() }.to_vec();
    name.push(0);
    let table = [
        SERVICE_TABLE_ENTRYW {
            lpServiceName: PWSTR(name.as_mut_ptr()),
            lpServiceProc: Some(started),
        },
        SERVICE_TABLE_ENTRYW::default(),
    ];
    Ok(unsafe { StartServiceCtrlDispatcherW(table.as_ptr()) }?)
}

/// The first of its words is the name of the service.
unsafe extern "system" fn started(_: u32, words: *mut PWSTR) {
    let name = unsafe { (*words).as_wide() };
    let is_it = |service: &Service| unsafe { service.name.as_wide() } == name;
    let Some(service) = SERVICES.into_iter().find(is_it) else {
        return;
    };
    let Ok(stop) = (unsafe { CreateEventW(None, true, false, None) }) else {
        return;
    };
    STOP.store(stop.0, SeqCst);
    let Ok(status) = (unsafe { RegisterServiceCtrlHandlerW(service.name, Some(control)) }) else {
        return;
    };
    let tell = |state, code: u32| {
        let status_now = SERVICE_STATUS {
            dwServiceType: SERVICE_WIN32_OWN_PROCESS,
            dwCurrentState: state,
            dwControlsAccepted: SERVICE_ACCEPT_STOP | SERVICE_ACCEPT_PRESHUTDOWN,
            dwWin32ExitCode: code,
            ..Default::default()
        };
        let _ = unsafe { SetServiceStatus(status, &status_now) };
    };
    tell(SERVICE_RUNNING, 0);
    let done = (service.listen)(stop);
    let code = u32::from(done.is_err()) * ERROR_PROCESS_ABORTED.0;
    tell(SERVICE_STOPPED, code);
}

unsafe extern "system" fn control(what: u32) {
    if [SERVICE_CONTROL_STOP, SERVICE_CONTROL_PRESHUTDOWN].contains(&what) {
        let _ = unsafe { SetEvent(HANDLE(STOP.load(SeqCst))) };
    }
}

struct Helper {
    process: Owned<HANDLE>,
    /// The helper has a handle of its own to it. This one goes when that ends, however it does.
    _pipe: Owned<HANDLE>,
}

fn listen(stop: HANDLE) -> Result<()> {
    let program = own_path()?;
    let app = program.with_file_name(APP);
    let event = |manual| unsafe { CreateEventW(None, manual, false, None).map(|e| Owned::new(e)) };
    let (attention, called) = (event(false)?, event(true)?);
    let mut helpers: Vec<Helper> = Vec::new();
    // Fails when a program was here first to take the name, and then nothing works.
    let mut pipe = open_pipe(PIPE, FILE_FLAG_OVERLAPPED | FILE_FLAG_FIRST_PIPE_INSTANCE)?;
    let result = loop {
        let mut state = OVERLAPPED {
            hEvent: *called,
            ..Default::default()
        };
        match unsafe { ConnectNamedPipe(*pipe, Some(&mut state)) } {
            Err(e) if e.code() == ERROR_IO_PENDING.to_hresult() => {}
            // It came before this asked, or left again.
            _ => unsafe { SetEvent(*called) }?,
        }
        let caller = loop {
            let mut waits = vec![stop, *called, *attention];
            waits.extend(helpers.iter().map(|helper| *helper.process));
            match unsafe { WaitForMultipleObjects(&waits, false, INFINITE) }.0 as usize {
                0 => break None,
                1 => break Some(()),
                2 => press_attention(),
                n if n < waits.len() => drop(helpers.remove(n - 3)),
                _ => break None,
            }
        };
        if caller.is_none() {
            // What it writes into must not be used any more when it goes.
            unsafe {
                let _ = windows::Win32::System::IO::CancelIoEx(*pipe, None);
                WaitForSingleObject(*called, INFINITE);
            }
            break Ok(());
        }
        // The next one before anything else, so that the name is never free.
        let next = match open_pipe(PIPE, FILE_FLAG_OVERLAPPED) {
            Ok(next) => next,
            Err(e) => break Err(e),
        };
        let called = std::mem::replace(&mut pipe, next);
        if helpers.len() < MOST
            && let Ok(session) = check(*called, &app)
            && let Ok(process) = start(&program, session, *called, *attention)
        {
            helpers.push(Helper {
                process,
                _pipe: called,
            });
        }
    };
    for helper in helpers {
        unsafe {
            let _ = TerminateProcess(*helper.process, 1);
            WaitForSingleObject(*helper.process, 5000);
        }
    }
    result
}

pub(super) fn open_pipe(name: PCWSTR, flags: FILE_FLAGS_AND_ATTRIBUTES) -> Result<Owned<HANDLE>> {
    unsafe {
        let mut who = PSECURITY_DESCRIPTOR::default();
        ConvertStringSecurityDescriptorToSecurityDescriptorW(WHO, SDDL_REVISION_1, &mut who, None)?;
        let who = Owned::new(HLOCAL(who.0));
        let who = SECURITY_ATTRIBUTES {
            nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
            lpSecurityDescriptor: who.0,
            bInheritHandle: BOOL(0),
        };
        let pipe = CreateNamedPipeW(
            name,
            PIPE_ACCESS_DUPLEX | flags,
            PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
            PIPE_UNLIMITED_INSTANCES,
            64 << 10,
            64 << 10,
            0,
            Some(&who),
        );
        if pipe.is_invalid() {
            return Err(windows::core::Error::from_thread()).context("the pipe");
        }
        Ok(Owned::new(pipe))
    }
}

/// The session of the caller, if it is the app, in the session of the person at this PC. Not what the
/// safety rests on, since a program can change the app while it runs: that is `seal`.
fn check(pipe: HANDLE, app: &Path) -> Result<u32> {
    let (mut process, mut session, mut size) = (0, 0, 1024);
    let mut path = [0; 1024];
    let path = unsafe {
        GetNamedPipeClientProcessId(pipe, &mut process)?;
        ProcessIdToSessionId(process, &mut session)?;
        let process = Owned::new(OpenProcess(
            PROCESS_QUERY_LIMITED_INFORMATION,
            false,
            process,
        )?);
        let into = PWSTR(path.as_mut_ptr());
        QueryFullProcessImageNameW(*process, PROCESS_NAME_WIN32, into, &mut size)?;
        String::from_utf16(&path[..size as usize])?
    };
    ensure!(
        path.eq_ignore_ascii_case(&app.to_string_lossy()),
        "another program"
    );
    ensure!(
        session == unsafe { WTSGetActiveConsoleSessionId() },
        "not at this PC"
    );
    Ok(session)
}

/// Runs this very program again, as the system but in `session`.
fn start(program: &Path, session: u32, pipe: HANDLE, attention: HANDLE) -> Result<Owned<HANDLE>> {
    unsafe {
        let (mut own, mut there) = (HANDLE::default(), HANDLE::default());
        OpenProcessToken(GetCurrentProcess(), TOKEN_DUPLICATE, &mut own)?;
        let own = Owned::new(own);
        DuplicateTokenEx(
            *own,
            TOKEN_ALL_ACCESS,
            None,
            SecurityImpersonation,
            TokenPrimary,
            &mut there,
        )?;
        let there = Owned::new(there);
        SetTokenInformation(*there, TokenSessionId, (&raw const session).cast(), 4)?;
        let command = format!(
            "\"{}\" helper {} {} {}",
            program.display(),
            GetCurrentProcessId(),
            pipe.0 as usize,
            attention.0 as usize
        );
        let mut command: Vec<u16> = command.encode_utf16().chain([0]).collect();
        let mut desktop: Vec<u16> = r"winsta0\default".encode_utf16().chain([0]).collect();
        let how = STARTUPINFOW {
            cb: size_of::<STARTUPINFOW>() as u32,
            lpDesktop: PWSTR(desktop.as_mut_ptr()),
            ..Default::default()
        };
        let mut started = PROCESS_INFORMATION::default();
        CreateProcessAsUserW(
            Some(*there),
            &HSTRING::from(program),
            Some(PWSTR(command.as_mut_ptr())),
            None,
            None,
            false,
            CREATE_NO_WINDOW,
            None,
            PCWSTR::null(),
            &how,
            &mut started,
        )?;
        let _ = CloseHandle(started.hThread);
        Ok(Owned::new(started.hProcess))
    }
}

/// Ctrl+Alt+Del. Only where the owner, or whoever manages this PC, lets services do it. It is off in
/// Windows as it comes, and that is not changed here.
fn press_attention() {
    let mut allowed = 0u32;
    let mut size = 4;
    let read = unsafe {
        RegGetValueW(
            HKEY_LOCAL_MACHINE,
            w!(r"SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"),
            w!("SoftwareSASGeneration"),
            RRF_RT_REG_DWORD,
            None,
            Some((&raw mut allowed).cast()),
            Some(&mut size),
        )
    };
    // 1: services, 3: also programs that help to use the PC.
    if read != ERROR_SUCCESS || ![1, 3].contains(&allowed) {
        return;
    }
    unsafe {
        // Not every edition of Windows has it.
        let Ok(library) = LoadLibraryExW(w!("sas.dll"), None, LOAD_LIBRARY_SEARCH_SYSTEM32) else {
            return;
        };
        if let Some(send) = GetProcAddress(library, s!("SendSAS")) {
            let send: unsafe extern "system" fn(BOOL) = std::mem::transmute(send);
            send(BOOL(0));
        }
    }
}
