//! Film time as exact fractions, so an hour at 23.976 fps does not drift.

/// Frames per second as `numerator / denominator`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct FrameRate {
    numerator: u32,
    denominator: u32,
}

impl FrameRate {
    pub const FPS_24: Self = Self { numerator: 24, denominator: 1 };
    pub const FPS_30: Self = Self { numerator: 30, denominator: 1 };
    pub const FPS_23_976: Self = Self { numerator: 24_000, denominator: 1_001 };

    /// Between 1 and 240 frames a second, otherwise `None`.
    pub fn new(numerator: u32, denominator: u32) -> Option<Self> {
        if denominator == 0 {
            return None;
        }
        let (n, d) = (u64::from(numerator), u64::from(denominator));
        (n >= d && n <= 240 * d).then_some(Self { numerator, denominator })
    }

    pub fn numerator(self) -> u32 {
        self.numerator
    }

    pub fn denominator(self) -> u32 {
        self.denominator
    }

    pub fn frames_per_second(self) -> f64 {
        f64::from(self.numerator) / f64::from(self.denominator)
    }

    /// Start of a frame in nanoseconds, always calculated from frame zero.
    pub fn frame_start_ns(self, frame: u64) -> u64 {
        let ns = u128::from(frame) * 1_000_000_000 * u128::from(self.denominator)
            / u128::from(self.numerator);
        u64::try_from(ns).unwrap_or(u64::MAX)
    }

    /// Start of a frame in seconds. The fraction `within` (0 to 1) addresses a
    /// moment inside the frame, which the final render uses for motion blur.
    pub fn frame_seconds(self, frame: u64, within: f64) -> f64 {
        (frame as f64 + within) * f64::from(self.denominator) / f64::from(self.numerator)
    }

    /// Frames needed to cover a length of film.
    pub fn frames_in(self, seconds: f64) -> u64 {
        if !seconds.is_finite() || seconds <= 0.0 {
            return 0;
        }
        libm::round(seconds * f64::from(self.numerator) / f64::from(self.denominator)) as u64
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_hour_at_24_fps_is_exact() {
        let rate = FrameRate::FPS_24;
        assert_eq!(rate.frames_in(3600.0), 86_400);
        assert_eq!(rate.frame_start_ns(86_400), 3_600_000_000_000);
    }

    #[test]
    fn fractional_rate_never_accumulates_error() {
        // 24000 frames at 24000/1001 are exactly 1001 seconds.
        assert_eq!(FrameRate::FPS_23_976.frame_start_ns(24_000), 1_001_000_000_000);
    }

    #[test]
    fn nonsense_rates_are_refused() {
        assert!(FrameRate::new(24, 0).is_none());
        assert!(FrameRate::new(0, 1).is_none());
        assert!(FrameRate::new(1000, 1).is_none());
        assert!(FrameRate::new(30_000, 1_001).is_some());
    }

    #[test]
    fn bad_lengths_give_no_frames() {
        assert_eq!(FrameRate::FPS_24.frames_in(f64::NAN), 0);
        assert_eq!(FrameRate::FPS_24.frames_in(-2.0), 0);
    }
}
