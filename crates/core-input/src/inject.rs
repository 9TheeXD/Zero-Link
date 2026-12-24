#[cfg(target_os = "linux")]
use crate::linux::{Os, pad::Controller};
#[cfg(windows)]
use crate::windows::{Os, pad::Controller};
use crate::{
    Button, Input, MAX_PADS, Pad,
    keys::{self, Key},
};
use anyhow::Result;
use std::{collections::BTreeSet, sync::Arc};

/// What a game asks the motors of a controller for: its id, the heavy one and the light one.
pub type Rumble = Arc<dyn Fn(u8, u8, u8) + Send + Sync>;

/// This computer cannot have a controller. Find it with `error.is::<NoController>()`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct NoController;

impl std::fmt::Display for NoController {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        f.write_str("a controller is not possible on this computer yet")
    }
}

impl std::error::Error for NoController {}

/// Replays input on this machine. Use it from one dedicated thread: typing text can block briefly.
/// An error is about that one event; the next one may work.
pub struct Injector {
    pub(crate) os: Os,
    held: Held,
    moved: Rest,
    /// In 1/120 of a notch.
    scrolled: Rest,
    rumble: Rumble,
    pub(crate) pads: [Slot; MAX_PADS],
}

#[derive(Default)]
pub enum Slot {
    #[default]
    Empty,
    Plugged(Controller),
    /// Asked for once, not with every move of a stick.
    Failed,
}

impl Injector {
    pub fn new(rumble: Rumble) -> Result<Self> {
        Ok(Self {
            rumble,
            pads: Default::default(),
            os: Os::new()?,
            held: Held::default(),
            moved: Rest::default(),
            scrolled: Rest::default(),
        })
    }

    /// The display that whoever sends the input sees. The pointer may be on another one, where a
    /// touchpad would move and click unseen, so what goes to the pointer brings it here first.
    pub fn show(&mut self, display: &str) {
        self.os.show(display);
    }

    pub fn apply(&mut self, input: Input) -> Result<()> {
        input.check()?;
        let os = &mut self.os;
        if matches!(
            input,
            Input::Move { .. } | Input::Scroll { .. } | Input::Button { down: true, .. }
        ) {
            // Better in the wrong place than lost.
            let _ = os.enter();
        }
        match input {
            Input::Move { dx, dy } => match self.moved.add(dx.into(), dy.into()) {
                (0, 0) => Ok(()),
                (dx, dy) => os.move_by(dx, dy),
            },
            Input::MoveTo { display, x, y } => os.move_to(&display, x, y),
            Input::Scroll { dx, dy } => {
                match self
                    .scrolled
                    .add(f64::from(dx) * 120.0, f64::from(dy) * 120.0)
                {
                    (0, 0) => Ok(()),
                    (dx, dy) => os.scroll(dx, dy),
                }
            }
            Input::Button { button, down } => self
                .held
                .set(Press::Button(button), down, |p, d| os.press(p, d)),
            Input::Key { usage, down } => {
                let key = keys::find(usage)?;
                self.held.set(Press::Key(key), down, |p, d| os.press(p, d))
            }
            Input::Text(text) if text.is_empty() => Ok(()),
            Input::Text(text) => os.text(&text),
            Input::Touch { display, fingers } => os.touch(&display, &fingers),
            Input::Pen { display, pen } => os.pen(&display, pen),
            Input::Pad { id, pad } => self.pad(id, pad),
            Input::ReleaseAll => {
                let mut result = self.held.release(|p, d| os.press(p, d));
                result = result.and(os.touch("", &[])).and(os.pen("", None));
                for slot in &mut self.pads {
                    if let Slot::Plugged(controller) = slot {
                        result = result.and(controller.update(Pad::default()));
                    }
                }
                result
            }
        }
    }

    fn pad(&mut self, id: u8, pad: Option<Pad>) -> Result<()> {
        let slot = &mut self.pads[usize::from(id)];
        let Some(pad) = pad else {
            *slot = Slot::Empty;
            return Ok(());
        };
        if matches!(slot, Slot::Empty) {
            *slot = Slot::Failed;
            let rumble = self.rumble.clone();
            *slot = Slot::Plugged(Controller::new(move |low, high| rumble(id, low, high))?);
        }
        match slot {
            Slot::Plugged(controller) => controller.update(pad),
            _ => Ok(()),
        }
    }
}

impl Drop for Injector {
    fn drop(&mut self) {
        let _ = self.apply(Input::ReleaseAll);
    }
}

/// Buttons sort first, so a drag ends before its modifier does.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Press {
    Button(Button),
    Key(Key),
}

#[derive(Default)]
struct Held(BTreeSet<Press>);

impl Held {
    fn set(
        &mut self,
        press: Press,
        down: bool,
        mut send: impl FnMut(Press, bool) -> Result<()>,
    ) -> Result<()> {
        if down {
            // Kept even if sending fails: one release too many is harmless, a stuck key is not.
            let new = self.0.insert(press);
            // A key that goes down again is auto-repeat; a button does not repeat.
            if new || matches!(press, Press::Key(_)) {
                send(press, true)?;
            }
        } else if self.0.contains(&press) {
            send(press, false)?;
            self.0.remove(&press);
        }
        Ok(())
    }

    /// Tries everything, keeps what failed for the next try, and returns the first error.
    fn release(&mut self, mut send: impl FnMut(Press, bool) -> Result<()>) -> Result<()> {
        let mut result = Ok(());
        for press in self.0.clone() {
            result = result.and(self.set(press, false, &mut send));
        }
        result
    }
}

/// Carries the fraction that an integer event cannot hold.
#[derive(Default)]
struct Rest(f64, f64);

impl Rest {
    fn add(&mut self, dx: f64, dy: f64) -> (i32, i32) {
        let (x, y) = (self.0 + dx, self.1 + dy);
        *self = Self(x.fract(), y.fract());
        (x as i32, y as i32)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use anyhow::bail;

    fn key(usage: u16) -> Press {
        Press::Key(keys::find(usage).unwrap())
    }

    #[test]
    fn held_state() {
        const LEFT: Press = Press::Button(Button::Left);
        let (ctrl, a) = (key(0xe0), key(0x04));
        let mut held = Held::default();
        let mut sent = Vec::new();
        let mut set = |held: &mut Held, press, down| {
            held.set(press, down, |p, d| {
                sent.push((p, d));
                Ok(())
            })
            .unwrap();
        };
        // The person at the PC may hold this one.
        set(&mut held, a, false);
        for press in [ctrl, a, a, LEFT, LEFT] {
            set(&mut held, press, true);
        }
        set(&mut held, a, false);
        set(&mut held, a, true);
        assert_eq!(
            sent,
            [
                (ctrl, true),
                (a, true),
                (a, true),
                (LEFT, true),
                (a, false),
                (a, true)
            ]
        );

        let mut tried = Vec::new();
        let blocked = held.release(|p, _| {
            tried.push(p);
            if p == a { bail!("blocked") } else { Ok(()) }
        });
        assert!(blocked.is_err());
        assert_eq!(tried, [LEFT, a, ctrl]);
        let mut tried = Vec::new();
        held.release(|p, _| {
            tried.push(p);
            Ok(())
        })
        .unwrap();
        assert_eq!(tried, [a]);
        assert!(held.0.is_empty());
    }

    #[test]
    fn fractions_add_up() {
        let mut rest = Rest::default();
        let (mut x, mut y) = (0, 0);
        for _ in 0..1000 {
            let (dx, dy) = rest.add(0.3, -0.7);
            (x, y) = (x + dx, y + dy);
        }
        assert!(
            (299..=300).contains(&x) && (-700..=-699).contains(&y),
            "{x} {y}"
        );
        rest.add(f32::MAX.into(), f32::MIN.into());
        assert_eq!(rest.add(2.0, 2.0), (2, 2));
    }
}
