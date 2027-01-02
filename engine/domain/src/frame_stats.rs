//! Honest speed figures: only from frames that were really drawn.

const WINDOW: usize = 240;

/// The last 240 frame-to-frame times. Nothing is allocated after creation.
#[derive(Clone, Debug)]
pub struct FrameStats {
    intervals_ms: [f32; WINDOW],
    filled: usize,
    next: usize,
    last_ns: Option<u64>,
    drawn: u64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct FrameSummary {
    pub average_fps: f32,
    pub median_ms: f32,
    /// 95 of 100 frames were at least this fast.
    pub p95_ms: f32,
    pub worst_ms: f32,
}

impl Default for FrameStats {
    fn default() -> Self {
        Self { intervals_ms: [0.0; WINDOW], filled: 0, next: 0, last_ns: None, drawn: 0 }
    }
}

impl FrameStats {
    pub fn record(&mut self, now_ns: u64) {
        self.drawn += 1;
        if let Some(last) = self.last_ns {
            self.intervals_ms[self.next] = now_ns.saturating_sub(last) as f32 / 1_000_000.0;
            self.next = (self.next + 1) % WINDOW;
            self.filled = (self.filled + 1).min(WINDOW);
        }
        self.last_ns = Some(now_ns);
    }

    /// The view was hidden or paused: the gap is not a slow frame.
    pub fn interrupt(&mut self) {
        self.last_ns = None;
    }

    /// Forget everything measured, for example after a quality change.
    pub fn reset(&mut self) {
        *self = Self::default();
    }

    pub fn frames_drawn(&self) -> u64 {
        self.drawn
    }

    /// `None` until there is enough to measure.
    pub fn summary(&self) -> Option<FrameSummary> {
        if self.filled < 10 {
            return None;
        }
        let mut sorted = self.intervals_ms;
        let sorted = &mut sorted[..self.filled];
        sorted.sort_unstable_by(f32::total_cmp);
        let total: f32 = sorted.iter().sum();
        Some(FrameSummary {
            average_fps: if total > 0.0 { 1000.0 * self.filled as f32 / total } else { 0.0 },
            median_ms: sorted[self.filled / 2],
            p95_ms: sorted[(self.filled * 95 / 100).min(self.filled - 1)],
            worst_ms: sorted[self.filled - 1],
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_nothing_before_it_has_measured() {
        let mut s = FrameStats::default();
        for i in 0..10 {
            s.record(i * 16_000_000);
        }
        assert!(s.summary().is_none());
        s.record(160_000_000);
        assert!(s.summary().is_some());
    }

    #[test]
    fn steady_frames_and_one_slow_frame() {
        let mut s = FrameStats::default();
        let mut t = 0;
        for i in 0..100 {
            t += if i == 50 { 100_000_000 } else { 20_000_000 };
            s.record(t);
        }
        let r = s.summary().unwrap();
        assert_eq!(r.median_ms, 20.0);
        assert_eq!(r.p95_ms, 20.0);
        assert_eq!(r.worst_ms, 100.0);
        assert!(r.average_fps < 50.0 && r.average_fps > 47.0);
    }

    #[test]
    fn a_pause_is_not_a_slow_frame() {
        let mut s = FrameStats::default();
        for i in 0..20 {
            s.record(i * 10_000_000);
        }
        s.interrupt();
        for i in 0..20 {
            s.record(60_000_000_000 + i * 10_000_000);
        }
        assert_eq!(s.summary().unwrap().worst_ms, 10.0);
    }
}
