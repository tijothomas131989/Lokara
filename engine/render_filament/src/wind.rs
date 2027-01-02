//! Where the wind stands at one moment, in the form the materials need.

use crate::ffi::LkWind;
use core::f64::consts::TAU;
use glam::Vec3;
use lokara_domain::weather::{Clouds, Sway, Wind};

/// Angles are brought into one turn here, with 64 bits: after an hour of film
/// a phone's graphics chip could no longer tell two frames apart.
fn angle(turns: f64) -> f32 {
    ((turns - libm::floor(turns)) * TAU) as f32
}

pub fn at(wind: &Wind, sway: &Sway, seconds: f64) -> LkWind {
    let way = f64::from(wind.speed) * seconds;
    LkWind {
        wind: [
            wind.towards.x,
            wind.towards.y,
            wind.speed / 10.0,
            if sway.loose { 1.0 } else { 0.0 },
        ],
        // The two waves of gusts in sway.glsl are this many radians a metre.
        beat: [
            angle(way * 0.11 / TAU),
            angle(way * 0.37 / TAU),
            angle(seconds * f64::from(sway.swings_per_second)),
            angle(seconds * 2.3),
        ],
        sway: [sway.lean, sway.flutter_m],
    }
}

/// No part of a plant is carried further than this; for its bounding box.
pub fn farthest(wind: &Wind, sway: &Sway, height: f32) -> f32 {
    let strength = wind.speed / 10.0;
    (sway.lean * height * height * strength * 1.4).min(height * 0.8) + sway.flutter_m * strength
}

/// Sunlight on the ground while the clouds drift past the sun. Looked up in
/// steps along their way, so that the large cloud picture need not be kept.
pub struct Sunshine {
    shares: Vec<f32>,
}

const STEP_M: f32 = 4.0;

impl Sunshine {
    pub fn new(clouds: Option<&Clouds>, wind: &Wind, to_sun: Vec3) -> Self {
        let steps = (Wind::LONGEST_DRIFT_M as f32 / STEP_M) as usize + 2;
        let share = |c: &Clouds, i| c.sunlight(to_sun, wind.towards * (i as f32 * STEP_M));
        let shares = clouds.map_or(vec![1.0; 2], |c| (0..steps).map(|i| share(c, i)).collect());
        Self { shares }
    }

    pub fn after(&self, drift_m: f32) -> f32 {
        let last = self.shares.len() - 2;
        let at = (drift_m.max(0.0) / STEP_M).min(last as f32);
        let i = at as usize;
        let (a, b) = (self.shares[i], self.shares[i + 1]);
        a + (b - a) * (at - i as f32)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use glam::Vec2;

    const GRASS: Sway = Sway { lean: 2.0, swings_per_second: 1.1, flutter_m: 0.01, loose: true };

    #[test]
    fn an_hour_later_two_frames_still_differ() {
        let wind = Wind { towards: Vec2::X, speed: 4.0 };
        let now = at(&wind, &GRASS, 3600.0);
        let next = at(&wind, &GRASS, 3600.0 + 1.0 / 240.0);
        for (a, b) in now.beat.iter().zip(next.beat) {
            assert!((0.0..=TAU as f32).contains(a));
            assert!((a - b).abs() > 1e-4, "{a} {b}");
        }
    }

    #[test]
    fn without_clouds_the_sun_always_shines() {
        let sun = Sunshine::new(None, &Wind::CALM, Vec3::Y);
        assert!([0.0, 77.0, 1e9].iter().all(|m| sun.after(*m) == 1.0));
    }

    #[test]
    fn calm_air_moves_nothing() {
        assert_eq!(at(&Wind::CALM, &GRASS, 9.0).wind[2], 0.0);
        assert_eq!(farthest(&Wind::CALM, &GRASS, 10.0), 0.0);
    }
}
