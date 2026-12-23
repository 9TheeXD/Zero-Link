//! Lets a viewer that may control this device change its displays, for as long as it views.
use super::*;
use core_media::mode::{Extra, Mode};
use core_net::DisplayMode;
use std::collections::BTreeSet;

/// What the OS can do to displays. All of it blocks.
pub(crate) trait Arranger: Send + Sync {
    /// The largest first.
    fn modes(&self, display: &str) -> Vec<Mode>;
    fn current(&self, display: &str) -> Option<Mode>;
    /// To the nearest mode it has. False when nothing changed.
    fn change(&self, display: &str, wanted: Mode) -> Result<bool>;
    fn restore(&self, display: &str) -> Result<()>;
    fn extra(&self) -> Extra;
    /// Its id, also when it is there already.
    fn add_extra(&self, wanted: Mode) -> Result<String>;
    fn remove_extra(&self) -> Result<()>;
    /// Whether the extra display is only there for a viewer. If this app is ended meanwhile, the
    /// next start takes it away.
    fn lend_extra(&self, lent: bool);
}

/// What the view changed.
#[derive(Default)]
pub(super) struct Changed {
    modes: BTreeSet<String>,
    extra: bool,
}

/// Puts everything back when it is dropped, however the view ends.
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
            let mut held = lock(&screen.changed);
            let changed = std::mem::take(&mut *held);
            for display in &changed.modes {
                let _ = arranger.restore(display);
            }
            if changed.extra && arranger.remove_extra().is_ok() {
                arranger.lend_extra(false);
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
        let views = self.viewer.borrow().as_ref() == Some(&peer);
        let (shown, over) = match &*lock(&self.sharing) {
            Some(sharing) if views && sharing.peer == peer => {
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

    fn arrange(&self, shown: &Shown, over: &AtomicBool, ask: &DisplayAsk) -> DisplayAnswer {
        let Some(arranger) = self.arranger() else {
            return DisplayAnswer::default();
        };
        if let (Some(false), Extra::On(extra)) = (ask.extra, arranger.extra()) {
            // The viewer looks at another one first, which arrives on another stream.
            let since = Instant::now();
            while *lock(shown) == extra && since.elapsed() < Duration::from_secs(3) {
                std::thread::sleep(Duration::from_millis(20));
            }
        }
        let mut changed = lock(&self.changed);
        let mut display = ask.display.clone();
        let done = if over.load(Relaxed) {
            Err(anyhow::anyhow!("the view ended"))
        } else {
            changed.make(arranger, ask, &mut display)
        };
        DisplayAnswer {
            modes: arranger.modes(&display).into_iter().map(told).collect(),
            current: arranger.current(&display).map(told),
            extra: match arranger.extra() {
                Extra::Unsupported => ExtraDisplay::Unsupported,
                Extra::NotInstalled => ExtraDisplay::NotInstalled,
                Extra::Off => ExtraDisplay::Off,
                Extra::On(_) => ExtraDisplay::On,
            }
            .into(),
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

    /// The extra display of this device, for its owner, who can turn it on or off.
    pub fn own_extra(&self, on: Option<bool>) -> Result<Extra> {
        let Some(arranger) = self.arranger() else {
            return Ok(Extra::Unsupported);
        };
        // Not while a viewer changes them.
        let mut changed = lock(&self.changed);
        match on {
            Some(true) => drop(arranger.add_extra(USUAL)?),
            Some(false) => arranger.remove_extra()?,
            None => {}
        }
        if on.is_some() {
            // From now on it is the owner's.
            changed.extra = false;
            arranger.lend_extra(false);
        }
        Ok(arranger.extra())
    }
}

const USUAL: Mode = Mode {
    width: 1920,
    height: 1080,
    hz: 60,
};

impl Changed {
    /// `display` becomes the extra one when it is turned on.
    fn make(
        &mut self,
        arranger: &dyn Arranger,
        ask: &DisplayAsk,
        display: &mut String,
    ) -> Result<()> {
        let mode = ask.mode.map(|m| Mode {
            width: m.width,
            height: m.height,
            hz: m.hz,
        });
        match ask.extra {
            Some(true) if !matches!(arranger.extra(), Extra::On(_)) => {
                // First, in case this app ends before it is done.
                arranger.lend_extra(true);
                self.extra = true;
                *display = arranger.add_extra(mode.unwrap_or(USUAL))?;
                return Ok(());
            }
            Some(true) => *display = arranger.add_extra(USUAL)?,
            Some(false) => {
                arranger.remove_extra()?;
                arranger.lend_extra(false);
                self.extra = false;
                return Ok(());
            }
            None => {}
        }
        if let Some(mode) = mode {
            if arranger.change(display, mode)? {
                self.modes.insert(display.clone());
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

/// For `main.cpp`, which was started with administrator rights for it. 0 when it is done.
#[cfg(windows)]
#[no_mangle]
pub extern "C" fn zl_extra_display(install: bool) -> i32 {
    use core_media::windows::driver;
    let done = std::env::current_exe().context("no path").and_then(|exe| {
        let folder = exe.with_file_name("extra-display");
        match install {
            true => driver::install(&folder),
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
    /// Exists while the extra display is lent.
    lent: std::path::PathBuf,
}

#[cfg(windows)]
impl Windows {
    pub fn new(data_dir: &Path) -> Self {
        let lent = data_dir.join("extra-display-lent");
        if lent.exists() {
            let lent = lent.clone();
            std::thread::spawn(move || {
                if core_media::windows::desktop::remove_extra().is_ok() {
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

    fn add_extra(&self, wanted: Mode) -> Result<String> {
        core_media::windows::desktop::add_extra(wanted)
    }

    fn remove_extra(&self) -> Result<()> {
        core_media::windows::desktop::remove_extra()
    }

    fn lend_extra(&self, lent: bool) {
        let _ = if lent {
            std::fs::write(&self.lent, "")
        } else {
            std::fs::remove_file(&self.lent)
        };
    }
}
