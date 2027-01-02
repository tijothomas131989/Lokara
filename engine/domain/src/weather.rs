//! Wind and clouds, and the moment in the world at which they are seen.
//!
//! Everything that moves by itself is a function of the world's own time. A
//! piece of film drawn again next week shows the same gust in the same frame.

use crate::camera::Camera;
use glam::{Vec2, Vec3};

const PI: f32 = core::f32::consts::PI;

/// Who looks, and when: seconds since the world's clock began.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moment {
    pub camera: Camera,
    pub seconds: f64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Wind {
    /// Where the air goes, as (x, z) with length 1.
    pub towards: Vec2,
    /// Metres a second, a few metres above the ground. 5 is a fresh breeze.
    pub speed: f32,
}

impl Wind {
    pub const CALM: Self = Self { towards: Vec2::X, speed: 0.0 };
    /// A storm blows about 30.
    pub const MAX_SPEED: f32 = 40.0;
    /// The wind is faster up there, where nothing slows it.
    const ALOFT: f64 = 1.8;
    /// Clouds are a picture seen from one place. Moved much further than this
    /// they would look stretched, so they come to rest in a live view that
    /// stays open for minutes.
    pub const LONGEST_DRIFT_M: f64 = 900.0;

    pub fn is_valid(&self) -> bool {
        (self.towards.length() - 1.0).abs() < 1e-3 && (0.0..=Self::MAX_SPEED).contains(&self.speed)
    }

    /// How far the clouds have moved.
    pub fn cloud_drift(&self, seconds: f64) -> Vec2 {
        let way = f64::from(self.speed) * Self::ALOFT * seconds;
        let way = Self::LONGEST_DRIFT_M * libm::tanh(way / Self::LONGEST_DRIFT_M);
        self.towards * way as f32
    }
}

/// How a plant gives way to the wind.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Sway {
    /// Metres that a point one metre above the root moves in a wind of 10 m/s.
    /// Higher points move with the square of their height.
    pub lean: f32,
    /// How often it swings back and forth in a second.
    pub swings_per_second: f32,
    /// Metres that single leaves tremble in a wind of 10 m/s.
    pub flutter_m: f32,
    /// Blades of a patch of grass move on their own, parts of a tree together.
    pub loose: bool,
}

impl Sway {
    pub const STILL: Self =
        Self { lean: 0.0, swings_per_second: 1.0, flutter_m: 0.0, loose: false };

    pub fn is_valid(&self) -> bool {
        (0.0..=20.0).contains(&self.lean)
            && (0.01..=10.0).contains(&self.swings_per_second)
            && (0.0..=0.5).contains(&self.flutter_m)
    }
}

/// The clouds above, as a picture of the upper half of the sky. Columns go
/// round like those of a [`Sky`](crate::scene::Sky); rows run from straight up
/// to the horizon and are closer together near the horizon, where people look.
#[derive(Clone, Debug)]
pub struct Clouds {
    pub width: u32,
    pub height: u32,
    /// Light from the clouds in the unit of the sky's radiance, and the share
    /// of the sky behind that they hide.
    pub pixels: Vec<[f32; 4]>,
    /// Height of their underside, which decides how fast they seem to move.
    pub base_m: f32,
}

/// Bends the rows of a cloud picture. The sky's shader has the same number.
pub const CLOUD_ROWS: f32 = 0.7;
/// Sunlight that still comes through the thickest cloud.
const THROUGH_CLOUD: f32 = 0.12;

impl Clouds {
    /// Direction of a place in the picture, both from 0 to 1.
    pub fn direction(x: f32, y: f32) -> Vec3 {
        let heading = (x - 0.5) * 2.0 * PI;
        let up = libm::powf(1.0 - y, 1.0 / CLOUD_ROWS) * PI / 2.0;
        let level = libm::cosf(up);
        Vec3::new(-libm::sinf(heading) * level, libm::sinf(up), libm::cosf(heading) * level)
    }

    fn place(direction: Vec3) -> Vec2 {
        let heading = libm::atan2f(-direction.x, direction.z);
        let up = libm::asinf(direction.y.clamp(0.0, 1.0)) / (PI / 2.0);
        Vec2::new(heading / (2.0 * PI) + 0.5, 1.0 - libm::powf(up, CLOUD_ROWS))
    }

    /// What was seen in this direction before the clouds drifted.
    pub fn before_drift(&self, direction: Vec3, drift: Vec2) -> Vec3 {
        let flat = Vec2::new(direction.x, direction.z) - drift / self.base_m * direction.y;
        Vec3::new(flat.x, direction.y, flat.y).normalize_or(Vec3::Y)
    }

    /// Light and cover in one direction; nothing below the horizon.
    pub fn at(&self, direction: Vec3) -> [f32; 4] {
        if direction.y <= 0.0 {
            return [0.0; 4];
        }
        let p = Self::place(direction);
        let x = p.x * self.width as f32 - 0.5;
        let y = (p.y * self.height as f32 - 0.5).clamp(0.0, self.height as f32 - 1.0);
        let (left, top) = (libm::floorf(x), libm::floorf(y));
        let pixel = |column: i64, row: u32| {
            let column = column.rem_euclid(i64::from(self.width)) as usize;
            let row = row.min(self.height - 1) as usize;
            self.pixels[row * self.width as usize + column]
        };
        let (column, row) = (left as i64, top as u32);
        let corners = [
            pixel(column, row),
            pixel(column + 1, row),
            pixel(column, row + 1),
            pixel(column + 1, row + 1),
        ];
        let (fx, fy) = (x - left, y - top);
        let shares = [(1.0 - fx) * (1.0 - fy), fx * (1.0 - fy), (1.0 - fx) * fy, fx * fy];
        core::array::from_fn(|i| corners.iter().zip(shares).map(|(c, s)| c[i] * s).sum())
    }

    /// The share of sunlight that reaches the ground, 1 under open sky.
    pub fn sunlight(&self, to_sun: Vec3, drift: Vec2) -> f32 {
        let cover = self.at(self.before_drift(to_sun, drift))[3];
        1.0 - cover * (1.0 - THROUGH_CLOUD)
    }

    pub(crate) fn is_valid(&self) -> bool {
        (8..=4096).contains(&self.width)
            && (8..=4096).contains(&self.height)
            && self.pixels.len() == self.width as usize * self.height as usize
            && (100.0..=20_000.0).contains(&self.base_m)
            && self.pixels.iter().all(|[r, g, b, cover]| {
                [r, g, b].iter().all(|v| (0.0..60_000.0).contains(*v))
                    && (0.0..=1.0).contains(cover)
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// One dark cloud in the north-east quarter, otherwise open sky.
    fn clouds() -> Clouds {
        let (width, height) = (64, 32);
        let pixels = (0..width * height)
            .map(|i| if (40..44).contains(&(i % width)) { [0.5, 0.5, 0.5, 1.0] } else { [0.0; 4] })
            .collect();
        Clouds { width, height, pixels, base_m: 1000.0 }
    }

    #[test]
    fn every_direction_has_its_place() {
        for (x, y) in [(0.1, 0.2), (0.5, 0.9), (0.93, 0.5), (0.7, 0.99)] {
            let p = Clouds::place(Clouds::direction(x, y));
            assert!(p.distance(Vec2::new(x, y)) < 1e-3, "{x} {y} {p}");
        }
    }

    #[test]
    fn a_cloud_before_the_sun_takes_most_of_its_light() {
        let c = clouds();
        assert!(c.is_valid());
        let hidden = Clouds::direction(42.0 / 64.0, 0.5);
        assert!((c.sunlight(hidden, Vec2::ZERO) - THROUGH_CLOUD).abs() < 1e-3);
        assert!((c.sunlight(-Vec3::Z, Vec2::ZERO) - 1.0).abs() < 1e-3);
        // The same cloud somewhat later, seen where the wind has carried it.
        let drift = Vec2::new(300.0, -80.0);
        let over = Vec3::new(hidden.x / hidden.y, 1.0, hidden.z / hidden.y);
        let moved = over + Vec3::new(0.3, 0.0, -0.08);
        assert!((c.sunlight(moved.normalize(), drift) - THROUGH_CLOUD).abs() < 1e-3);
    }

    #[test]
    fn clouds_follow_the_wind_and_never_run_away() {
        let wind = Wind { towards: Vec2::Y, speed: 5.0 };
        let (ten, later) = (wind.cloud_drift(10.0), wind.cloud_drift(1e6));
        assert!((85.0..=90.0).contains(&ten.y), "{ten}");
        assert!(later.length() <= 900.0);
        assert_eq!(Wind::CALM.cloud_drift(50.0), Vec2::ZERO);
    }
}
