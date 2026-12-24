//! Runs with the rights of the system on the desktop of whoever is signed in, for one connection of the
//! app. Everything it gets comes from a program that is not trusted.
use super::pipe::Pipe;
use super::setup::Allowed;
use super::{Ask, Tell};
use crate::seal::{MAX, Offer, Opener, Order};
use anyhow::{Context, Result, bail};
use core_input::{Blocked, Injector, Input};
use core_media::windows::elsewhere;
use std::cell::RefCell;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::SeqCst};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::{Duration, Instant};
use windows::Win32::Foundation::*;
use windows::Win32::System::Pipes::GetNamedPipeClientProcessId;
use windows::Win32::System::RemoteDesktop::{ProcessIdToSessionId, WTSGetActiveConsoleSessionId};
use windows::Win32::System::StationsAndDesktops::*;
use windows::Win32::System::Threading::*;
use windows::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowThreadProcessId};
use windows::core::Owned;

/// How long the device may take to say who it is.
const HELLO: Duration = Duration::from_secs(15);
const LOOK: Duration = Duration::from_millis(50);

/// For the program that `service` started: its own handles, in the words of the command line.
pub fn main(mut words: impl Iterator<Item = String>) -> Result<()> {
    let mut number =
        || -> Result<usize> { Ok(words.next().context("a word is missing")?.parse()?) };
    let service = number()? as u32;
    let service = unsafe {
        Owned::new(OpenProcess(
            PROCESS_DUP_HANDLE | PROCESS_SYNCHRONIZE,
            false,
            service,
        )?)
    };
    let take = |handle: usize| unsafe {
        let mut own = HANDLE::default();
        DuplicateHandle(
            *service,
            HANDLE(handle as _),
            GetCurrentProcess(),
            &mut own,
            0,
            false,
            DUPLICATE_SAME_ACCESS,
        )?;
        anyhow::Ok(Owned::new(own))
    };
    let (pipe, attention) = (Pipe(take(number()?)?), take(number()?)?);
    let mut own_session = 0;
    unsafe { ProcessIdToSessionId(GetCurrentProcessId(), &mut own_session) }?;
    let service = Pipe(service);
    let go_on = move || unsafe {
        let service: &Pipe = &service;
        WaitForSingleObject(*service.0, 0) == WAIT_TIMEOUT
            && WTSGetActiveConsoleSessionId() == own_session
    };
    let attend = || drop(unsafe { SetEvent(*attention) });
    run(&pipe, &Allowed::load()?, go_on, attend)
}

#[derive(Default)]
struct State {
    accepted: AtomicBool,
    over: AtomicBool,
    /// The number of the protected screen that is on, or 0.
    protected: AtomicU32,
    /// The process in front on it. Two questions can follow each other without a look at the desktop
    /// between them, but each has a process of its own.
    front: AtomicU32,
    /// What the app cannot see.
    wanted: Mutex<Option<(String, u32)>>,
}

impl State {
    fn wanted(&self) -> Option<(String, u32)> {
        self.wanted
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .clone()
    }
}

/// Until the app or the device is gone, or `go_on` says no. `attend` is for Ctrl+Alt+Del, which only
/// Windows itself can press.
pub fn run(
    pipe: &Pipe,
    allowed: &Allowed,
    go_on: impl Fn() -> bool + Send,
    attend: impl Fn(),
) -> Result<()> {
    let state = State::default();
    let offer = Offer::new()?;
    pipe.send(&Tell::Offer(offer.bytes()))?;
    std::thread::scope(|threads| {
        // Apart, because the app can hold up all that waits for the pipe, and with it would hold on to
        // a number that somebody agreed to.
        threads.spawn(|| {
            watch(&state, go_on);
            state.over.store(true, SeqCst);
            pipe.end();
        });
        threads.spawn(|| tell(pipe, &state));
        let result = obey(pipe, &state, allowed, offer, attend);
        state.over.store(true, SeqCst);
        result
    })
}

fn obey(
    pipe: &Pipe,
    state: &State,
    allowed: &Allowed,
    offer: Offer,
    attend: impl Fn(),
) -> Result<()> {
    let mut device = Err(offer);
    let mut hands = Hands {
        injector: Injector::new(Arc::new(|_, _, _| {}))?,
        held: Vec::new(),
    };
    loop {
        match pipe.receive(MAX)? {
            Ask::Hello(hello) => {
                let Err(offer) = device else {
                    bail!("a second device");
                };
                device = Ok(offer.accept(&hello, &allowed.host, |by| allowed.has(by))?);
                state.accepted.store(true, SeqCst);
            }
            Ask::Order(sealed) => {
                let Ok(device): &mut Result<Opener, _> = &mut device else {
                    bail!("nobody said who it is");
                };
                let order = device.open(&sealed)?;
                if !hands.use_for(order, state, &attend) {
                    pipe.send(&Tell::Blocked)?;
                }
            }
            Ask::Show(display) => {
                *state.wanted.lock().unwrap_or_else(PoisonError::into_inner) = display;
            }
            Ask::End => return Ok(()),
        }
    }
}

struct Hands {
    injector: Injector,
    /// Of Ctrl, Alt and what goes with them.
    held: Vec<u16>,
}

impl Hands {
    /// False when Windows kept it from this process too.
    fn use_for(&mut self, order: Order, state: &State, attend: &impl Fn()) -> bool {
        let released = matches!(
            order.input,
            Input::ReleaseAll | Input::Key { down: false, .. } | Input::Button { down: false, .. }
        );
        let agreed = |front| {
            order.agreed != 0
                && order.agreed == state.protected.load(SeqCst)
                && front == state.front.load(SeqCst)
        };
        match enter_desktop() {
            Ok(open) if open || released || agreed(front()) => {}
            // Nobody at the device agreed to use this screen.
            Ok(_) => return true,
            Err(_) => return false,
        }
        if self.asks_attention(&order.input) {
            attend();
            return true;
        }
        self.injector.show(&order.display);
        let failed = self.injector.apply(order.input).err();
        !failed.is_some_and(|e| e.is::<Blocked>())
    }

    /// Ctrl+Alt+Del, by the usages of the keys.
    fn asks_attention(&mut self, input: &Input) -> bool {
        match *input {
            Input::Key { usage, down } => {
                self.held.retain(|held| *held != usage);
                if down && (0xe0..=0xe7).contains(&usage) {
                    self.held.push(usage);
                }
                let has = |left| self.held.iter().any(|held| [left, left + 4].contains(held));
                down && usage == 0x4c && has(0xe0) && has(0xe2)
            }
            Input::ReleaseAll => {
                self.held.clear();
                false
            }
            _ => false,
        }
    }
}

/// Until the helper has to end. Numbers the protected screens.
fn watch(state: &State, go_on: impl Fn() -> bool) {
    let since = Instant::now();
    let mut count = 0;
    // As on the screen where programs run.
    let mut before = None;
    loop {
        std::thread::sleep(LOOK);
        let late = !state.accepted.load(SeqCst) && since.elapsed() > HELLO;
        if state.over.load(SeqCst) || late || !go_on() {
            return;
        }
        // Not known is no reason to show or do more.
        let now = match enter_desktop() {
            Ok(true) => None,
            Ok(false) => Some(front()),
            Err(_) => Some(0),
        };
        // Nothing is in front for a moment at times.
        if now != before && !(now == Some(0) && before.is_some()) {
            before = now;
            count += u32::from(now.is_some());
            state.protected.store(0, SeqCst);
            state.front.store(now.unwrap_or_default(), SeqCst);
            let number = if now.is_some() { count } else { 0 };
            state.protected.store(number, SeqCst);
        }
    }
}

/// Tells which screen is on, and shows it while the app cannot see it.
fn tell(pipe: &Pipe, state: &State) {
    let mut told = 0;
    while !state.over.load(SeqCst) {
        std::thread::sleep(LOOK);
        if !state.accepted.load(SeqCst) {
            continue;
        }
        let number = state.protected.load(SeqCst);
        if number != told {
            told = number;
            if pipe.send(&Tell::Protected(number)).is_err() {
                return;
            }
        }
        if let Some(wanted) = state.wanted().filter(|_| number != 0) {
            // A thread of its own each time: Windows does not let one with a window change its desktop.
            let showing = || {
                enter_desktop()?;
                elsewhere::show(
                    &wanted.0,
                    |handle| give(pipe, handle),
                    |news| pipe.send(&Tell::News(news)),
                    || {
                        !state.over.load(SeqCst)
                            && state.protected.load(SeqCst) == number
                            && state.wanted().as_ref() == Some(&wanted)
                    },
                )
            };
            // It is tried again while this screen stays.
            let _ = std::thread::scope(|threads| threads.spawn(showing).join());
        }
    }
}

/// A handle that the app can use for what `handle` is here.
fn give(pipe: &Pipe, handle: HANDLE) -> Result<u64> {
    let mut app = 0;
    let mut given = HANDLE::default();
    unsafe {
        GetNamedPipeClientProcessId(*pipe.0, &mut app)?;
        let app = Owned::new(OpenProcess(PROCESS_DUP_HANDLE, false, app)?);
        DuplicateHandle(
            GetCurrentProcess(),
            handle,
            *app,
            &mut given,
            0,
            false,
            DUPLICATE_SAME_ACCESS,
        )?;
    }
    Ok(given.0 as u64)
}

/// The desktop that is on the screen now, and whether it is the one where programs run. The others are
/// Windows' own: questions for rights, the sign-in and lock screen, and a screen saver with a password.
fn screen() -> Result<(Desktop, bool)> {
    // Not the rights about its own access list.
    let access = DESKTOP_ACCESS_FLAGS(0x1ff);
    let mut name = [0u16; 32];
    unsafe {
        let desktop = Desktop(OpenInputDesktop(DESKTOP_CONTROL_FLAGS(0), false, access)?);
        let size = size_of_val(&name) as u32;
        let into = Some(name.as_mut_ptr().cast());
        GetUserObjectInformationW(HANDLE(desktop.0.0), UOI_NAME, into, size, None)?;
        let name = String::from_utf16_lossy(&name);
        Ok((
            desktop,
            name.trim_end_matches('\0').eq_ignore_ascii_case("Default"),
        ))
    }
}

/// The process in front on the desktop of this thread, or 0.
fn front() -> u32 {
    let mut process = 0;
    unsafe { GetWindowThreadProcessId(GetForegroundWindow(), Some(&mut process)) };
    process
}

struct Desktop(HDESK);

impl Drop for Desktop {
    fn drop(&mut self) {
        let _ = unsafe { CloseDesktop(self.0) };
    }
}

/// Moves this thread to the desktop on the screen, and tells whether programs run there.
pub(super) fn enter_desktop() -> Result<bool> {
    thread_local! {
        /// Stays open for as long as the thread is there.
        static ENTERED: RefCell<Option<Desktop>> = const { RefCell::new(None) };
    }
    let (desktop, open) = screen()?;
    unsafe { SetThreadDesktop(desktop.0) }?;
    ENTERED.set(Some(desktop));
    Ok(open)
}
