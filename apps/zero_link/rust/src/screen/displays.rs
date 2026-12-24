//! Lets a viewer that may control this device change its displays, for as long as it views.
use super::*;
use core_media::mode::{Extra, Mode};
use core_net::DisplayMode;
use std::collections::HashMap;

/// What the OS can do to displays. All of it blocks.
pub(crate) trait Arranger: Send + Sync {
    /// The largest first.
    fn modes(&self, display: &str) -> Vec<Mode>;
    fn current(&self, display: &str) -> Option<Mode>;
    /// To the nearest mode it has. False when nothing changed.
    fn change(&self, display: &str, wanted: Mode) -> Result<bool>;
    fn restore(&self, display: &str) -> Result<()>;
    fn extra(&self) -> Extra;
    /// Turns on one that is off. Returns its id, which some systems choose only then.
    fn add_extra(&self, display: &str, wanted: Mode) -> Result<String>;
    fn remove_extras(&self, displays: &[String]) -> Result<()>;
    /// The extra displays that are only there for a viewer. If this app is ended meanwhile, the next
    /// start takes them away.
    fn lend_extras(&self, lent: &[String]);
}

/// What views changed, by display, with the `over` of the view.
#[derive(Default)]
pub(super) struct Changed {
    modes: HashMap<String, Arc<AtomicBool>>,
    extras: HashMap<String, Arc<AtomicBool>>,
}

/// Puts everything back that a view changed when it is dropped, however the view ends.
pub(super) struct Restoring(pub Arc<Screen>, pub Arc<AtomicBool>);

impl Drop for Restoring {
    fn drop(&mut self) {
        let screen = self.0.clone();
        self.1.store(true, Relaxed);
        std::thread::spawn(move || {
            let Some(arranger) = screen.arranger() else {
                return;
            };
            // Waits for a change that is still being made.
            let mut changed = lock(&screen.changed);
            for (display, _) in changed.modes.extract_if(|_, over| over.load(Relaxed)) {
                let _ = arranger.restore(&display);
            }
            let over = changed.extras.iter().filter(|(_, over)| over.load(Relaxed));
            let extras: Vec<_> = over.map(|(display, _)| display.clone()).collect();
            if !extras.is_empty() && arranger.remove_extras(&extras).is_ok() {
                changed
                    .extras
                    .retain(|display, _| !extras.contains(display));
                changed.lend(arranger);
            }
        });
    }
}

impl Screen {
    fn arranger(&self) -> Option<&dyn Arranger> {
        self.machine.as_ref()?.arranger.as_deref()
    }

    /// For streams of the kind `DISPLAYS`. Dropping one refuses it.
    pub async fn take_ask(
        self: Arc<Self>,
        peer: String,
        mut send: SendStream,
        mut recv: RecvStream,
    ) -> Result<()> {
        let ask: DisplayAsk =
            timeout(Duration::from_secs(5), read_message(&mut recv, MAX_ASK)).await??;
        // Not before there is a picture, as with input.
        let (shown, over) = match lock(&self.sharing).get(&peer) {
            Some(sharing) if sharing.seen.load(Relaxed) => {
                (sharing.shown.clone(), sharing.over.clone())
            }
            _ => return Ok(()),
        };
        if !may_control(&self.node.grants(&peer)) {
            return Ok(());
        }
        let answering = move || self.arrange(&shown, &over, &ask);
        let answer = tokio::task::spawn_blocking(answering).await?;
        write_message(&mut send, &answer).await?;
        send.finish()?;
        Ok(())
    }

    fn arrange(&self, shown: &Shown, over: &Arc<AtomicBool>, ask: &DisplayAsk) -> DisplayAnswer {
        let Some(arranger) = self.arranger() else {
            return DisplayAnswer::default();
        };
        if ask.extra == Some(false) {
            // The viewer looks at another one first, which arrives on another stream.
            let extra = arranger.extra();
            let since = Instant::now();
            while extra.on().contains(&lock(shown)) && since.elapsed() < Duration::from_secs(3) {
                std::thread::sleep(Duration::from_millis(20));
            }
        }
        let mut changed = lock(&self.changed);
        let mut display = ask.display.clone();
        let done = if over.load(Relaxed) {
            Err(anyhow::anyhow!("the view ended"))
        } else {
            changed.make(arranger, ask, over, &mut display)
        };
        let extra = arranger.extra();
        DisplayAnswer {
            modes: arranger.modes(&display).into_iter().map(told).collect(),
            current: arranger.current(&display).map(told),
            extra: match &extra {
                Extra::Unsupported => ExtraDisplay::Unsupported,
                Extra::NotInstalled => ExtraDisplay::NotInstalled,
                Extra::Installed { on, .. } if on.is_empty() => ExtraDisplay::Off,
                Extra::Installed { .. } => ExtraDisplay::On,
            }
            .into(),
            extras: extra.on().into(),
            more: !extra.off().is_empty(),
            error: done.err().map(|e| format!("{e:#}")).unwrap_or_default(),
            display,
        }
    }

    /// Asks the device that the view `id` shows.
    pub async fn ask(&self, id: i64, ask: DisplayAsk) -> Result<DisplayAnswer> {
        let peer = lock(&self.views).get(&id).map(|view| view.peer.clone());
        let link = peer.and_then(|peer| self.node.link(&peer));
        let link = link.context("not linked")?;
        let asking = async {
            let (mut send, mut recv) = link.open_bi(DISPLAYS, CONTROL_PRIORITY).await?;
            write_message(&mut send, &ask).await?;
            send.finish()?;
            read_message(&mut recv, MAX_ANSWER).await
        };
        timeout(Duration::from_secs(20), asking).await?
    }

    /// The extra displays of this device, for its owner, who can add one or take the last one away.
    /// Then those of them that are lent to a viewer.
    pub fn own_extras(&self, add: Option<bool>) -> Result<(Extra, Vec<String>)> {
        let Some(arranger) = self.arranger() else {
            return Ok((Extra::Unsupported, Vec::new()));
        };
        // Not while a viewer changes them.
        let mut changed = lock(&self.changed);
        match add {
            Some(true) => drop(changed.add(arranger, USUAL, None)?),
            Some(false) => {
                let extra = arranger.extra();
                // Rather one that no viewer has.
                let own = extra
                    .on()
                    .iter()
                    .rfind(|on| !changed.extras.contains_key(*on));
                if let Some(display) = own.or(extra.on().last()) {
                    changed.remove(arranger, display)?;
                }
            }
            None => {}
        }
        Ok((arranger.extra(), changed.extras.keys().cloned().collect()))
    }
}

const USUAL: Mode = Mode {
    width: 1920,
    height: 1080,
    hz: 60,
};

impl Changed {
    /// Tells what is only there for a viewer.
    fn lend(&self, arranger: &dyn Arranger) {
        let lent: Vec<_> = self.extras.keys().cloned().collect();
        arranger.lend_extras(&lent);
    }

    /// The id of the new one. Without a view it is for the owner, and stays.
    fn add(
        &mut self,
        arranger: &dyn Arranger,
        mode: Mode,
        view: Option<&Arc<AtomicBool>>,
    ) -> Result<String> {
        let extra = arranger.extra();
        let mut result = Err(anyhow::anyhow!("there is no extra display left to add"));
        // A driver can have outputs without a display.
        for display in extra.off() {
            if let Some(over) = view {
                // First, in case this app ends before it is done.
                self.extras.insert(display.clone(), over.clone());
                self.lend(arranger);
            }
            result = arranger.add_extra(display, mode);
            let there = result.as_ref().ok();
            if there == Some(display) {
                break;
            }
            self.extras.remove(display);
            if let (Some(there), Some(over)) = (there, view) {
                self.extras.insert(there.clone(), over.clone());
            }
            self.lend(arranger);
            if there.is_some() {
                break;
            }
        }
        result
    }

    fn remove(&mut self, arranger: &dyn Arranger, display: &str) -> Result<()> {
        arranger.remove_extras(&[display.into()])?;
        self.extras.remove(display);
        self.lend(arranger);
        Ok(())
    }

    /// `display` becomes the extra one that is added.
    fn make(
        &mut self,
        arranger: &dyn Arranger,
        ask: &DisplayAsk,
        view: &Arc<AtomicBool>,
        display: &mut String,
    ) -> Result<()> {
        let mode = ask.mode.map(|m| Mode {
            width: m.width,
            height: m.height,
            hz: m.hz,
        });
        match ask.extra {
            Some(true) => {
                *display = self.add(arranger, mode.unwrap_or(USUAL), Some(view))?;
                return Ok(());
            }
            Some(false) => {
                let extra = arranger.extra();
                let mine = |on: &&String| {
                    let by = self.extras.get(*on);
                    by.is_some_and(|by| Arc::ptr_eq(by, view))
                };
                // Devices before 0.2.1 do not say which.
                let named = extra.on().iter().find(|on| *on == display);
                let which = named.or_else(|| extra.on().iter().rfind(mine));
                if let Some(which) = which.or(extra.on().last()) {
                    self.remove(arranger, which)?;
                }
                return Ok(());
            }
            None => {}
        }
        if let Some(mode) = mode {
            if arranger.change(display, mode)? {
                self.modes.insert(display.clone(), view.clone());
            }
        }
        Ok(())
    }
}

fn told(mode: Mode) -> DisplayMode {
    DisplayMode {
        width: mode.width,
        height: mode.height,
        hz: mode.hz,
    }
}

/// For `main.cpp`, which was started with administrator rights for it. The names of lent displays may
/// follow on the command line. 0 when it is done.
#[cfg(windows)]
#[no_mangle]
pub extern "C" fn zl_extra_display(install: bool) -> i32 {
    use core_media::windows::driver;
    let done = std::env::current_exe().context("no path").and_then(|exe| {
        let folder = exe.with_file_name("extra-display");
        match install {
            true => {
                let lent = std::env::args_os().skip(3);
                let lent: Vec<_> = lent.filter_map(|name| name.into_string().ok()).collect();
                driver::install(&folder, &lent)
            }
            false => driver::uninstall(&folder),
        }
    });
    if let Err(error) = &done {
        eprintln!("{error:#}");
    }
    done.is_err().into()
}

#[cfg(windows)]
pub(super) struct Windows {
    /// Exists while extra displays are lent, and names them.
    lent: std::path::PathBuf,
}

#[cfg(windows)]
impl Windows {
    pub fn new(data_dir: &Path) -> Self {
        let lent = data_dir.join("extra-display-lent");
        if lent.exists() {
            let lent = lent.clone();
            std::thread::spawn(move || {
                use core_media::windows::desktop::{extra, remove_extras};
                let names = std::fs::read_to_string(&lent).unwrap_or_default();
                let mut names: Vec<_> = names.lines().map(String::from).collect();
                // 0.2 had one, and did not name it.
                if names.is_empty() {
                    names = extra().on().into();
                }
                if remove_extras(&names).is_ok() {
                    let _ = std::fs::remove_file(lent);
                }
            });
        }
        Self { lent }
    }
}

#[cfg(windows)]
impl Arranger for Windows {
    fn modes(&self, display: &str) -> Vec<Mode> {
        core_media::windows::desktop::modes(display)
    }

    fn current(&self, display: &str) -> Option<Mode> {
        core_media::windows::desktop::current(display)
    }

    fn change(&self, display: &str, wanted: Mode) -> Result<bool> {
        core_media::windows::desktop::change(display, wanted)
    }

    fn restore(&self, display: &str) -> Result<()> {
        core_media::windows::desktop::restore(display)
    }

    fn extra(&self) -> Extra {
        core_media::windows::desktop::extra()
    }

    fn add_extra(&self, display: &str, wanted: Mode) -> Result<String> {
        core_media::windows::desktop::add_extra(display, wanted)?;
        Ok(display.into())
    }

    fn remove_extras(&self, displays: &[String]) -> Result<()> {
        core_media::windows::desktop::remove_extras(displays)
    }

    fn lend_extras(&self, lent: &[String]) {
        let _ = if lent.is_empty() {
            std::fs::remove_file(&self.lent)
        } else {
            std::fs::write(&self.lent, lent.join("\n"))
        };
    }
}

#[cfg(target_os = "linux")]
pub(super) struct Linux;

#[cfg(target_os = "linux")]
use core_media::linux::extra;

#[cfg(target_os = "linux")]
impl Arranger for Linux {
    fn modes(&self, display: &str) -> Vec<Mode> {
        extra::modes(display)
    }

    fn current(&self, display: &str) -> Option<Mode> {
        extra::current(display)
    }

    fn change(&self, display: &str, wanted: Mode) -> Result<bool> {
        extra::change(display, wanted)
    }

    /// Only extra displays change, and those go.
    fn restore(&self, _: &str) -> Result<()> {
        Ok(())
    }

    fn extra(&self) -> Extra {
        extra::extra()
    }

    fn add_extra(&self, _: &str, wanted: Mode) -> Result<String> {
        extra::add(wanted)
    }

    fn remove_extras(&self, displays: &[String]) -> Result<()> {
        extra::remove(displays);
        Ok(())
    }

    /// They go with this app by themselves.
    fn lend_extras(&self, _: &[String]) {}
}
