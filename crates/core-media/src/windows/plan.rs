//! Arithmetic of the capture loop, free of Windows types.
use std::time::Duration;

/// Encoded size: the longer side is at most `max`, never scaled up, both sides even for NV12.
pub fn fit(width: u32, height: u32, max: u32) -> (u32, u32) {
    let long = width.max(height).max(1);
    let target = long.min(max);
    let scale =
        |side: u32| ((u64::from(side) * u64::from(target) / u64::from(long)) as u32).max(2) & !1;
    (scale(width), scale(height))
}

/// Caps the frame rate without adding delay when the display already runs near that rate.
pub struct Pacer {
    interval: Duration,
    next: Duration,
}

impl Pacer {
    pub fn new(fps: u32) -> Self {
        Self {
            interval: Duration::from_secs(1) / fps.max(1),
            next: Duration::ZERO,
        }
    }

    pub fn interval(&self) -> Duration {
        self.interval
    }

    /// Zero when a frame may go now. Half an interval of slack absorbs vsync jitter.
    pub fn wait(&self, now: Duration) -> Duration {
        self.next.saturating_sub(now + self.interval / 2)
    }

    pub fn sent(&mut self, now: Duration) {
        self.next = self.next.max(now.saturating_sub(self.interval / 2)) + self.interval;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sizes_are_even_and_never_grow() {
        assert_eq!(fit(1920, 1080, 1920), (1920, 1080));
        assert_eq!(fit(1280, 720, 1920), (1280, 720));
        assert_eq!(fit(2560, 1600, 1920), (1920, 1200));
        assert_eq!(fit(1366, 767, 4096), (1366, 766));
        assert_eq!(fit(1080, 1920, 1280), (720, 1280));
        assert_eq!(fit(5000, 3, 1000), (1000, 2));
    }

    fn frames_sent(display_hz: u32, fps: u32) -> u32 {
        let mut pacer = Pacer::new(fps);
        let mut sent = 0;
        for frame in 0..display_hz * 10 {
            // A millisecond of jitter, alternating.
            let now = Duration::from_secs(5)
                + Duration::from_secs(1) * frame / display_hz
                + Duration::from_millis(u64::from(frame % 2));
            if pacer.wait(now).is_zero() {
                pacer.sent(now);
                sent += 1;
            }
        }
        sent
    }

    #[test]
    fn pacer_caps_fast_displays_and_leaves_matching_ones_alone() {
        assert_eq!(frames_sent(60, 60), 600);
        assert_eq!(frames_sent(30, 60), 300);
        assert_eq!(Pacer::new(50).interval(), Duration::from_millis(20));
        let capped = frames_sent(144, 60);
        assert!((595..=602).contains(&capped), "{capped}");
    }
}
