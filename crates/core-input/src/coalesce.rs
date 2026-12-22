use crate::Input;
use std::time::{Duration, Instant};

/// Motion is sent at most this often.
const INTERVAL: Duration = Duration::from_millis(2);

/// Merges motion for the sending side. The first motion after a pause goes at once.
#[derive(Default)]
pub struct Coalescer {
    pending: Vec<Input>,
    next: Option<Instant>,
}

impl Coalescer {
    /// What to send now, in order.
    pub fn push(&mut self, input: Input, now: Instant) -> Vec<Input> {
        if !matches!(
            input,
            Input::Move { .. } | Input::MoveTo { .. } | Input::Scroll { .. }
        ) {
            self.pending.push(input);
            return std::mem::take(&mut self.pending);
        }
        self.merge(input);
        self.take_due(now)
    }

    /// Call `take_due` then, unless a `push` comes first. `None`: nothing waits.
    pub fn deadline(&self) -> Option<Instant> {
        self.next.filter(|_| !self.pending.is_empty())
    }

    pub fn take_due(&mut self, now: Instant) -> Vec<Input> {
        if self.pending.is_empty() || self.next.is_some_and(|next| now < next) {
            return Vec::new();
        }
        self.next = Some(now + INTERVAL);
        std::mem::take(&mut self.pending)
    }

    fn merge(&mut self, input: Input) {
        match &input {
            Input::Move { dx, dy } => {
                // Not across a MoveTo: that would undo the part made before it.
                for earlier in self.pending.iter_mut().rev() {
                    match earlier {
                        Input::Move { dx: x, dy: y } => {
                            *x += dx;
                            *y += dy;
                            return;
                        }
                        Input::MoveTo { .. } => break,
                        _ => {}
                    }
                }
            }
            Input::Scroll { dx, dy } => {
                for earlier in &mut self.pending {
                    if let Input::Scroll { dx: x, dy: y } = earlier {
                        *x += dx;
                        *y += dy;
                        return;
                    }
                }
            }
            Input::MoveTo { display, .. } => self.pending.retain(
                |earlier| !matches!(earlier, Input::MoveTo { display: d, .. } if d == display),
            ),
            _ => {}
        }
        self.pending.push(input);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Button;

    fn mv(dx: f32, dy: f32) -> Input {
        Input::Move { dx, dy }
    }
    fn to(display: &str, x: u16) -> Input {
        let display = display.into();
        Input::MoveTo { display, x, y: 0 }
    }
    fn click(down: bool) -> Input {
        let button = Button::Left;
        Input::Button { button, down }
    }

    #[test]
    fn fast_mice_lose_no_distance() {
        for hz in [1000, 2000, 4000, 8000] {
            let start = Instant::now();
            let mut coalescer = Coalescer::default();
            let mut sent = Vec::new();
            for i in 0..hz {
                let now = start + Duration::from_secs(1) * i / hz;
                // Exact in f32, so any loss shows.
                sent.extend(coalescer.push(mv(0.25, -1.0), now));
                sent.extend(coalescer.push(Input::Scroll { dx: 0.0, dy: 0.125 }, now));
                if let Some(deadline) = coalescer.deadline() {
                    assert!(deadline > now && deadline <= now + INTERVAL);
                }
            }
            sent.extend(coalescer.take_due(coalescer.deadline().unwrap_or(start)));
            assert_eq!(coalescer.deadline(), None);
            assert!(sent.len() <= 2 * 502, "{} events at {hz} Hz", sent.len());
            let (mut x, mut y, mut wheel) = (0.0, 0.0, 0.0);
            for input in sent {
                match input {
                    Input::Move { dx, dy } => (x, y) = (x + dx, y + dy),
                    Input::Scroll { dy, .. } => wheel += dy,
                    other => panic!("{other:?}"),
                }
            }
            let n = hz as f32;
            assert_eq!((x, y, wheel), (0.25 * n, -n, 0.125 * n));
        }
    }

    #[test]
    fn slow_motion_is_not_delayed() {
        let start = Instant::now();
        let mut coalescer = Coalescer::default();
        for i in 0..5 {
            let now = start + i * Duration::from_millis(8);
            assert_eq!(coalescer.push(mv(1.0, 0.0), now), [mv(1.0, 0.0)]);
        }
    }

    #[test]
    fn clicks_flush_in_order() {
        let now = Instant::now();
        let mut coalescer = Coalescer::default();
        assert_eq!(coalescer.push(mv(1.0, 0.0), now), [mv(1.0, 0.0)]);
        assert_eq!(coalescer.push(mv(1.0, 0.0), now), []);
        assert_eq!(coalescer.push(mv(2.0, 0.0), now), []);
        assert_eq!(
            coalescer.push(click(true), now),
            [mv(3.0, 0.0), click(true)]
        );
        assert_eq!(coalescer.push(click(false), now), [click(false)]);
        assert_eq!(coalescer.deadline(), None);
    }

    #[test]
    fn last_position_per_display_wins() {
        let now = Instant::now();
        let mut coalescer = Coalescer::default();
        coalescer.push(mv(0.0, 0.0), now);
        for input in [
            to("a", 1),
            mv(1.0, 0.0),
            to("b", 1),
            to("a", 2),
            mv(5.0, 0.0),
            mv(1.0, 0.0),
        ] {
            assert_eq!(coalescer.push(input, now), []);
        }
        assert_eq!(
            coalescer.take_due(now + INTERVAL),
            [mv(1.0, 0.0), to("b", 1), to("a", 2), mv(6.0, 0.0)]
        );
    }
}
