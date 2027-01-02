//! Where each pass of a final picture looks from, and where the sun stands.
//!
//! The points fill their area evenly (the R2 sequence), so 16 passes already
//! look smooth and every frame gets the same pattern: a frame never depends
//! on the one before.

use core::f32::consts::{FRAC_PI_2, TAU};
use glam::Vec3;

const SUN_RADIUS: f32 = 0.004_7; // radians, as seen from the earth

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Sample {
    /// Inside one pixel, -0.5 to 0.5.
    pub pixel: [f32; 2],
    /// On the lens, inside a circle of radius 1.
    pub lens: [f32; 2],
    /// On the sun's disc, inside a circle of radius 1.
    pub sun: [f32; 2],
    /// Within the time the shutter is open, 0 to 1.
    pub moment: f32,
}

/// Evenly spread points in seven dimensions.
fn spread(index: u32, dimension: i32) -> f32 {
    // Root of x^8 = x + 1, which generalises the golden ratio to 7 dimensions.
    const ROOT: f64 = 1.096_981_557_798_559_8;
    let step = libm::pow(1.0 / ROOT, f64::from(dimension + 1));
    let v = 0.5 + step * f64::from(index);
    (v - libm::floor(v)) as f32
}

fn disc(a: f32, b: f32) -> [f32; 2] {
    let (r, t) = (libm::sqrtf(a), b * TAU);
    [r * libm::cosf(t), r * libm::sinf(t)]
}

pub fn sample(index: u32) -> Sample {
    let u = |d| spread(index, d);
    if index == 0 {
        return Sample { pixel: [0.0; 2], lens: [0.0; 2], sun: [0.0; 2], moment: 0.0 };
    }
    Sample {
        pixel: [u(0) - 0.5, u(1) - 0.5],
        lens: disc(u(2), u(3)),
        sun: disc(u(4), u(5)),
        moment: u(6),
    }
}

pub fn sun_direction(centre: Vec3, offset: [f32; 2]) -> Vec3 {
    let centre = centre.normalize_or(Vec3::NEG_Y);
    let (side, up) = centre.any_orthonormal_pair();
    (centre + (side * offset[0] + up * offset[1]) * SUN_RADIUS).normalize()
}

const _: () = assert!(SUN_RADIUS < FRAC_PI_2);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn points_stay_inside_and_balance_out() {
        let n = 64;
        let mut mean = [0.0f32; 6];
        for i in 0..n {
            let s = sample(i);
            assert!(s.pixel.iter().all(|v| v.abs() <= 0.5));
            for d in [s.lens, s.sun] {
                assert!(d[0] * d[0] + d[1] * d[1] <= 1.0);
            }
            for (m, v) in mean.iter_mut().zip([s.pixel, s.lens, s.sun].concat()) {
                *m += v / n as f32;
            }
        }
        assert!(mean.iter().all(|m| m.abs() < 0.06), "{mean:?}");
    }

    #[test]
    fn a_single_pass_is_the_plain_camera() {
        assert_eq!(sample(0).lens, [0.0; 2]);
    }

    #[test]
    fn the_sun_moves_by_its_own_size_at_most() {
        let d = Vec3::new(0.3, -1.0, 0.2).normalize();
        assert!(sun_direction(d, [1.0, 0.0]).angle_between(d) < SUN_RADIUS * 1.01);
    }
}
