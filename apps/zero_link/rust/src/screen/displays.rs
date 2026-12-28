//! Changes the displays of this device: the size of one for a viewer that may control it, and the extra
//! ones for the owner of this device, who alone adds them and takes them away.
use super::*;
use core_media::mode::{Extra, Mode, Placed};
use core_net::DisplayMode;
use std::collections::HashMap;
use std::path::PathBuf;

/// What the OS can do to displays. All of it blocks.
pub(crate) trait Arranger: Send + Sync {
    /// The largest first.
    fn modes(&self, display: &str) -> Vec<Mode>;
    fn current(&self, display: &str) -> Option<Mode>;
    /// To the nearest mode it has. Unless it is `lasting`, until `restore`. False when nothing changed.
    fn change(&self, display: &str, wanted: Mode, lasting: bool) -> Result<bool>;
    fn restore(&self, display: &str) -> Result<()>;
    fn extra(&self) -> Extra;
    /// The extra ones that are on.
    fn placed(&self) -> Vec<Placed>;
    /// Turns on `display`, one that is off, as `wanted`. Some systems name it only then.
    fn add_extra(&self, display: &str, wanted: &Placed) -> Result<()>;
    fn remove_extra(&self, display: &str) -> Result<()>;
    /// Where the extra displays are remembered.
    fn memory(&self) -> &Path;
}

/// How often this device looks whether its owner moved an extra display.
pub(super) const LOOK: Duration = Duration::from_secs(if cfg!(test) { 1 } else { 5 });
/// How often it tries to bring them back. Right after a start the system may not have all of its own.
const TRIES: u32 = 12;

#[derive(Default)]
pub(super) struct Changed {
    /// The displays that a view changed until it ends, with its `over`.
    modes: HashMap<String, Arc<AtomicBool>>,
    /// The extra displays, as their owner left them.
    kept: Vec<Placed>,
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
        });
    }
}

impl Screen {
    fn arranger(&self) -> Option<&dyn Arranger> {
        self.machine.as_ref()?.arranger.as_deref()
    }

    /// Brings the extra displays back as they were, then remembers what their owner does to them.
    pub(super) fn keep_extras(self: &Arc<Self>) {
        let Some(arranger) = self.arranger() else {
            return;
        };
        let kept = std::fs::read(arranger.memory()).ok();
        let kept = kept.and_then(|kept| serde_json::from_slice(&kept).ok());
        // Where this app never had any, all belong to somebody else.
        let known = kept.is_some();
        lock(&self.changed).kept = kept.unwrap_or_default();
        let screen = Arc::downgrade(self);
        std::thread::spawn(move || {
            let mut tries = if known { TRIES } else { 0 };
            while let Some(screen) = screen.upgrade() {
                let Some(arranger) = screen.arranger() else {
                    return;
                };
                let mut changed = lock(&screen.changed);
                if tries == 0 {
                    changed.look(arranger);
                } else if changed.bring_back(arranger) {
                    tries = 0;
                } else {
                    tries -= 1;
                }
                drop(changed);
                drop(screen);
                std::thread::sleep(LOOK);
            }
        });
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
        let over = match lock(&self.sharing).get(&peer) {
            Some(sharing) if sharing.seen.load(Relaxed) => sharing.over.clone(),
            _ => return Ok(()),
        };
        if !may_control(&self.node.grants(&peer)) {
            return Ok(());
        }
        let answering = move || self.arrange(&over, ask);
        let answer = tokio::task::spawn_blocking(answering).await?;
        write_message(&mut send, &answer).await?;
        send.finish()?;
        Ok(())
    }

    fn arrange(&self, over: &Arc<AtomicBool>, ask: DisplayAsk) -> DisplayAnswer {
        let Some(arranger) = self.arranger() else {
            return DisplayAnswer::default();
        };
        let mut changed = lock(&self.changed);
        let done = if over.load(Relaxed) {
            Err(anyhow::anyhow!("the view ended"))
        } else {
            changed.make(arranger, &ask, over)
        };
        DisplayAnswer {
            modes: arranger.modes(&ask.display).into_iter().map(told).collect(),
            current: arranger.current(&ask.display).map(told),
            extras: arranger.extra().on().into(),
            error: done.err().map(|e| format!("{e:#}")).unwrap_or_default(),
            display: ask.display,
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

    /// For the owner of this device: adds an extra display, or takes the one with this name away. Then
    /// what there is.
    pub fn own_extras(&self, add: bool, remove: Option<&str>) -> Result<(Extra, Vec<Placed>)> {
        let Some(arranger) = self.arranger() else {
            return Ok((Extra::Unsupported, Vec::new()));
        };
        // Not while a viewer changes them.
        let mut changed = lock(&self.changed);
        if add {
            let new = Placed {
                name: String::new(),
                mode: USUAL,
                at: None,
            };
            add_extra(arranger, &new)?;
        }
        if let Some(display) = remove {
            let viewer = lock(&self.captured).get(display).cloned();
            if let Some(viewer) = viewer {
                self.stop_viewer(&viewer);
            }
            arranger.remove_extra(display)?;
        }
        let placed = arranger.placed();
        if add || remove.is_some() {
            changed.keep(arranger, placed.clone())?;
        }
        Ok((arranger.extra(), placed))
    }
}

const USUAL: Mode = Mode {
    width: 1920,
    height: 1080,
    hz: 60,
};

fn add_extra(arranger: &dyn Arranger, wanted: &Placed) -> Result<()> {
    let extra = arranger.extra();
    let (own, others): (Vec<_>, Vec<_>) = extra.off().iter().partition(|off| **off == wanted.name);
    let mut result = Err(anyhow::anyhow!("there is no extra display left to add"));
    // A driver can have outputs without a display.
    for display in own.into_iter().chain(others) {
        result = arranger.add_extra(display, wanted);
        if result.is_ok() {
            break;
        }
    }
    result
}

impl Changed {
    fn keep(&mut self, arranger: &dyn Arranger, placed: Vec<Placed>) -> Result<()> {
        if self.kept != placed {
            std::fs::write(arranger.memory(), serde_json::to_vec(&placed)?)?;
            self.kept = placed;
        }
        Ok(())
    }

    /// Also turns off what Windows turned on by itself. False when it is not all done.
    fn bring_back(&self, arranger: &dyn Arranger) -> bool {
        let there = arranger.placed();
        let surplus = there.len().saturating_sub(self.kept.len());
        let others = there
            .iter()
            .filter(|there| !self.kept.iter().any(|kept| kept.at == there.at));
        for other in others.take(surplus) {
            if arranger.remove_extra(&other.name).is_err() {
                return false;
            }
        }
        // Windows turns them on again by itself, and may name them anew.
        let missing = self.kept.len().saturating_sub(there.len());
        let gone = self
            .kept
            .iter()
            .filter(|kept| !there.iter().any(|t| t.at == kept.at));
        // All of them are tried.
        let failed = gone
            .take(missing)
            .filter(|kept| add_extra(arranger, kept).is_err());
        failed.count() == 0
    }

    /// Remembers where the extra displays are now. One that is missing went without its owner taking it
    /// away here: its driver starts again, or the desktop ends.
    fn look(&mut self, arranger: &dyn Arranger) {
        if self.kept.is_empty() {
            return;
        }
        let there = arranger.placed();
        let mut now = self.kept.clone();
        if there.len() == now.len() {
            now = there;
        } else {
            for kept in &mut now {
                if let Some(there) = there.iter().find(|t| t.name == kept.name) {
                    kept.clone_from(there);
                }
            }
        }
        let _ = self.keep(arranger, now);
    }

    fn make(
        &mut self,
        arranger: &dyn Arranger,
        ask: &DisplayAsk,
        view: &Arc<AtomicBool>,
    ) -> Result<()> {
        let Some(mode) = ask.mode else {
            return Ok(());
        };
        let mode = Mode {
            width: mode.width,
            height: mode.height,
            hz: mode.hz,
        };
        // An extra one is there for viewers, so it stays as they make it.
        let lasting = arranger.extra().on().contains(&ask.display);
        if arranger.change(&ask.display, mode, lasting)? && !lasting {
            self.modes.insert(ask.display.clone(), view.clone());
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

/// For `main.cpp`, which was started with administrator rights for it. Leaves `spare` displays to turn on
/// beside those that are, or takes the driver away when it is negative. 0 when it is done.
#[cfg(windows)]
#[no_mangle]
pub extern "C" fn zl_extra_display(spare: i32) -> i32 {
    use core_media::windows::driver;
    let done = std::env::current_exe().context("no path").and_then(|exe| {
        let folder = exe.with_file_name("extra-display");
        match usize::try_from(spare) {
            Ok(spare) => driver::fit(&folder, spare),
            Err(_) => driver::uninstall(&folder),
        }
    });
    if let Err(error) = &done {
        eprintln!("{error:#}");
    }
    done.is_err().into()
}

/// With the file that remembers the extra displays.
#[cfg(any(windows, target_os = "linux"))]
pub(super) struct System(pub PathBuf);

#[cfg(windows)]
use core_media::windows::desktop;

#[cfg(windows)]
impl Arranger for System {
    fn modes(&self, display: &str) -> Vec<Mode> {
        desktop::modes(display)
    }

    fn current(&self, display: &str) -> Option<Mode> {
        desktop::current(display)
    }

    fn change(&self, display: &str, wanted: Mode, lasting: bool) -> Result<bool> {
        desktop::change(display, wanted, lasting)
    }

    fn restore(&self, display: &str) -> Result<()> {
        desktop::restore(display)
    }

    fn extra(&self) -> Extra {
        desktop::extra()
    }

    fn placed(&self) -> Vec<Placed> {
        desktop::placed()
    }

    fn add_extra(&self, display: &str, wanted: &Placed) -> Result<()> {
        desktop::place(&[(&display.into(), wanted)])
    }

    fn remove_extra(&self, display: &str) -> Result<()> {
        desktop::remove_extras(&[display.into()])
    }

    fn memory(&self) -> &Path {
        &self.0
    }
}

#[cfg(target_os = "linux")]
use core_media::linux::extra;

#[cfg(target_os = "linux")]
impl Arranger for System {
    fn modes(&self, display: &str) -> Vec<Mode> {
        extra::modes(display)
    }

    fn current(&self, display: &str) -> Option<Mode> {
        extra::current(display)
    }

    /// Only extra displays change, and those stay so.
    fn change(&self, display: &str, wanted: Mode, _: bool) -> Result<bool> {
        extra::change(display, wanted)
    }

    fn restore(&self, _: &str) -> Result<()> {
        Ok(())
    }

    fn extra(&self) -> Extra {
        extra::extra()
    }

    fn placed(&self) -> Vec<Placed> {
        extra::placed()
    }

    fn add_extra(&self, _: &str, wanted: &Placed) -> Result<()> {
        extra::add(wanted).map(drop)
    }

    fn remove_extra(&self, display: &str) -> Result<()> {
        extra::remove(display);
        Ok(())
    }

    fn memory(&self) -> &Path {
        &self.0
    }
}
