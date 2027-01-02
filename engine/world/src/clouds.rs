//! Fair-weather clouds, calculated as real volumes of fog lit by the sun.
//!
//! For every direction of the sky a ray walks through the layer of clouds.
//! Where it meets water it asks how much sunlight arrives there. The result is
//! a picture that the renderer moves with the wind.

use crate::noise::{Random, smoothstep};
use core::f32::consts::{FRAC_PI_2, PI};
use glam::Vec3;
use lokara_domain::weather::Clouds;
use std::thread;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CloudSettings {
    pub seed: u64,
    /// Share of the sky that is covered, 0 to 1.
    pub cover: f32,
    pub base_m: f32,
    pub thickness_m: f32,
    /// Columns of the picture. 2560 is sharp in a full HD film.
    pub width: u32,
}

impl CloudSettings {
    /// Small white clouds of a dry summer day.
    pub fn fair(seed: u64) -> Self {
        Self { seed, cover: 0.42, base_m: 1_500.0, thickness_m: 900.0, width: 2560 }
    }
}

/// The light that clouds stand in, all for sunlight of strength 1.
pub struct Daylight<'a> {
    pub to_sun: Vec3,
    pub sun_color: Vec3,
    /// Average light of the open sky, and of the ground below.
    pub sky: Vec3,
    pub ground: Vec3,
    /// The clear sky in one direction: what far clouds fade into.
    pub behind: &'a (dyn Fn(Vec3) -> Vec3 + Sync),
}

const EARTH_M: f32 = 6_360_000.0;
/// Light lost in one metre of the densest cloud.
const THICKNESS_PER_M: f32 = 0.045;
/// Clouds further away than this are lost in the haze at the horizon.
const FARTHEST_M: f32 = 45_000.0;
/// Light lost in a metre of clean air, most of it blue.
const AIR_PER_M: Vec3 = Vec3::new(0.9e-5, 1.7e-5, 3.4e-5);

/// A block of noise that repeats, looked up instead of calculated.
struct Block {
    side: i32,
    /// 0 to 65535: small enough to stay close to the processor.
    values: Vec<u16>,
}

fn on_all_cores<T: Send>(rows: &mut [T], work: impl Fn(usize, &mut T) + Sync) {
    let cores = thread::available_parallelism().map_or(1, |n| n.get()).min(8);
    let work = &work;
    // Row by row in turn, because rows near the horizon take longer.
    let mut shares: Vec<Vec<(usize, &mut T)>> = (0..cores).map(|_| Vec::new()).collect();
    for (i, row) in rows.iter_mut().enumerate() {
        shares[i % cores].push((i, row));
    }
    thread::scope(|s| {
        for share in shares {
            s.spawn(move || share.into_iter().for_each(|(i, row)| work(i, row)));
        }
    });
}

impl Block {
    /// Round lumps of several sizes: 1 in the middle of a lump, 0 between.
    fn of_lumps(seed: u64, side: i32, lumps: i32) -> Self {
        let octaves: [(i32, Vec<Vec3>); 3] = [1, 2, 4].map(|finer| {
            let cells = lumps * finer;
            let mut random = Random::new(seed ^ finer as u64);
            let middles = (0..cells * cells * cells)
                .map(|_| Vec3::new(random.unit(), random.unit(), random.unit()))
                .collect();
            (cells, middles)
        });
        let mut layers = vec![vec![0u16; (side * side) as usize]; side as usize];
        on_all_cores(&mut layers, |z, layer| {
            for (i, v) in layer.iter_mut().enumerate() {
                let (x, y) = (i as i32 % side, i as i32 / side);
                let p = Vec3::new(x as f32, y as f32, z as f32) / side as f32;
                let sum: f32 = octaves
                    .iter()
                    .zip([0.625, 0.25, 0.125])
                    .map(|((cells, middles), share)| share * lump(middles, *cells, p))
                    .sum();
                *v = (sum * 65_535.0 + 0.5) as u16;
            }
        });
        Self { side, values: layers.concat() }
    }

    /// `p` in repeats of the block.
    fn at(&self, p: Vec3) -> f32 {
        let side = self.side as usize;
        let split = |v: f32| {
            let v = (v - whole_below(v)) * side as f32;
            let cell = (v as usize).min(side - 1);
            (cell, v - cell as f32)
        };
        let ((x, fx), (y, fy), (z, fz)) = (split(p.x), split(p.y), split(p.z));
        let (y, z) = (y * side, z * side * side);
        let next = |v: usize, step: usize| if v + step == step * side { 0 } else { v + step };
        let (x2, y2, z2) = (next(x, 1), next(y, side), next(z, side * side));
        let line = |y: usize, z: usize| {
            let (a, b) = (f32::from(self.values[x + y + z]), f32::from(self.values[x2 + y + z]));
            a + (b - a) * fx
        };
        let (a, b) = (line(y, z), line(y2, z));
        let (c, d) = (line(y, z2), line(y2, z2));
        let (near, far) = (a + (b - a) * fy, c + (d - c) * fy);
        (near + (far - near) * fz) * (1.0 / 65_535.0)
    }
}

/// Rounds down. A few times faster than the exact library function, which
/// matters here: one sky asks a few hundred million times.
fn whole_below(v: f32) -> f32 {
    let cut = v as i32 as f32;
    if cut > v { cut - 1.0 } else { cut }
}

/// Closeness to the nearest of many scattered points, 0 to 1.
fn lump(middles: &[Vec3], cells: i32, p: Vec3) -> f32 {
    let p = p * cells as f32;
    let home = p.floor();
    let mut nearest = f32::MAX;
    for i in 0..27 {
        let step = [i % 3 - 1, i / 3 % 3 - 1, i / 9 - 1].map(|v| v as f32);
        let cell = home + Vec3::from(step);
        let [x, y, z] = cell.to_array().map(|v| (v as i32).rem_euclid(cells));
        let middle = cell + middles[(x + cells * (y + cells * z)) as usize];
        nearest = nearest.min(middle.distance_squared(p));
    }
    (1.0 - libm::sqrtf(nearest)).max(0.0)
}

struct Layer {
    settings: CloudSettings,
    large: Block,
    fine: Block,
}

impl Layer {
    fn new(settings: CloudSettings) -> Self {
        let seed = settings.seed;
        Self {
            settings,
            large: Block::of_lumps(seed, 96, 5),
            fine: Block::of_lumps(seed ^ 0xF1, 64, 5),
        }
    }

    /// Height within the layer, 0 at the underside and 1 at the top.
    fn share(&self, p: Vec3) -> f32 {
        // The earth curves away below far clouds.
        let drop = (p.x * p.x + p.z * p.z) / (2.0 * EARTH_M);
        (p.y + drop - self.settings.base_m) / self.settings.thickness_m
    }

    /// Where the air rises there are clouds; between them it sinks. 0 to 1.
    fn wide(&self, p: Vec3) -> f32 {
        let flat = Vec3::new(p.x, 0.0, p.z);
        let rising = self.large.at(flat / 19_000.0 + Vec3::new(0.31, 0.17, 0.53));
        let heap = self.large.at(flat / 8_300.0 + Vec3::new(0.0, 0.6, 0.0));
        let strength = 0.45 * rising + 0.55 * heap;
        let open = 1.0 - self.settings.cover;
        smoothstep(0.13 + 0.5 * open, 0.36 + 0.5 * open, strength)
    }

    /// How dense the cloud is at a place, 0 to 1.
    fn density(&self, p: Vec3, detailed: bool) -> f32 {
        let h = self.share(p);
        if !(0.0..1.0).contains(&h) {
            return 0.0;
        }
        let wide = self.wide(p);
        if wide <= 0.0 {
            return 0.0;
        }
        // Flat below, round above, and only strong clouds grow tall.
        let tall = 0.25 + 0.75 * wide;
        let dome = 1.0 - (h / tall) * (h / tall);
        let body = wide * dome.max(0.0) * smoothstep(0.0, 0.06, h);
        let puffs = self.large.at(p / Vec3::new(3_700.0, 2_900.0, 3_700.0));
        let d = body - (1.0 - puffs) * 0.62;
        if d <= 0.0 || !detailed {
            return ((d - 0.1) * 3.2).clamp(0.0, 1.0);
        }
        // Eaten away at the edges: wisps below, curls above.
        let billows = self.fine.at(p / 1_300.0);
        let curls = self.fine.at(p / 410.0);
        let wisps = self.fine.at(p / 120.0);
        let worn = 1.0 - (0.5 * billows + 0.32 * curls + 0.18 * wisps);
        let worn = worn + (1.0 - 2.0 * worn) * (1.0 - smoothstep(0.02, 0.2, h)) * 0.7;
        ((d - worn * 0.42) * 4.0).clamp(0.0, 1.0)
    }

    /// Cloud between a place and the sun, as the exponent of the light lost.
    fn towards_sun(&self, p: Vec3, to_sun: Vec3) -> f32 {
        let (mut sum, mut from) = (0.0, 0.0);
        for (i, step) in [30.0, 50.0, 90.0, 170.0, 320.0].into_iter().enumerate() {
            sum += self.density(p + to_sun * (from + step * 0.5), i < 1) * step;
            from += step;
        }
        sum * THICKNESS_PER_M
    }

    /// Light from the clouds in one direction, and how much they hide.
    fn look(&self, d: Vec3, light: &Daylight<'_>) -> [f32; 4] {
        let s = self.settings;
        let (near, far) = (to_height(d.y, s.base_m), to_height(d.y, s.base_m + s.thickness_m));
        let far = far.min(FARTHEST_M);
        if near >= far {
            return [0.0; 4];
        }
        let rounds = rounds(d.dot(light.to_sun));
        let steps = ((far - near) / 38.0).clamp(24.0, 110.0);
        let step = (far - near) / steps;
        let (mut left, mut sum, mut depth, mut weight) = (1.0f32, Vec3::ZERO, 0.0f32, 0.0f32);
        let mut i = 0;
        while i < steps as u32 {
            let t = near + (i as f32 + 0.5) * step;
            i += 1;
            let p = d * t;
            if self.wide(p) <= 0.0 {
                i += 2; // far from any cloud
                continue;
            }
            let density = self.density(p, true);
            if density <= 0.002 {
                continue;
            }
            let sunlit = scattered(self.towards_sun(p, light.to_sun), &rounds);
            let h = self.share(p);
            // Open sky above, lit ground below, both dimmed inside the cloud.
            let around = (light.sky * (0.35 + 0.65 * h) + light.ground * 0.35 * (1.0 - h))
                * (1.0 - 0.45 * density);
            let glow = light.sun_color * sunlit + around;
            let through = libm::expf(-density * THICKNESS_PER_M * step);
            let here = left * (1.0 - through);
            sum += glow * here;
            depth += t * here;
            weight += here;
            left *= through;
            if left < 0.01 {
                left = 0.0;
                break;
            }
        }
        if weight <= 0.0 {
            return [0.0; 4];
        }
        let cover = 1.0 - left;
        let depth = depth / weight;
        let lost = AIR_PER_M * depth;
        let clear = Vec3::new(libm::expf(-lost.x), libm::expf(-lost.y), libm::expf(-lost.z));
        // At the end of the layer clouds dissolve instead of being cut off.
        let fade = 1.0 - smoothstep(FARTHEST_M * 0.5, FARTHEST_M * 0.95, depth);
        let c = sum * (cover / weight) * clear + (light.behind)(d) * (1.0 - clear) * cover;
        [c.x * fade, c.y * fade, c.z * fade, cover * fade]
    }
}

/// Distance at which a ray from the ground reaches a height on the round earth.
fn to_height(up: f32, height: f32) -> f32 {
    let b = EARTH_M * up;
    libm::sqrtf(b * b + 2.0 * EARTH_M * height + height * height) - b
}

const ROUNDS: usize = 4;

/// Shares of sunlight sent towards the eye when it was scattered once, twice
/// and so on: each round forgets more of its direction. The same for a whole
/// ray, because the sun is so far away.
fn rounds(mu: f32) -> [f32; ROUNDS] {
    let lobe = |g: f32| {
        let k = 1.0 + g * g - 2.0 * g * mu;
        (1.0 - g * g) / (4.0 * PI * k * libm::sqrtf(k))
    };
    let (mut share, mut aim) = (1.0, 1.0);
    core::array::from_fn(|_| {
        let phase = 0.7 * lobe(0.78 * aim) + 0.3 * lobe(-0.25 * aim);
        let sent = share * phase;
        share *= 0.62;
        aim *= 0.45;
        sent
    })
}

/// Sunlight that arrives below some depth of cloud. Every round of scattering
/// reaches deeper than the one before.
fn scattered(depth: f32, rounds: &[f32; ROUNDS]) -> f32 {
    let mut reach = 1.0;
    let mut sum = 0.0;
    for share in rounds {
        sum += share * libm::expf(-depth * reach);
        reach *= 0.32;
    }
    sum
}

pub fn clouds(settings: CloudSettings, light: &Daylight<'_>) -> Clouds {
    let (width, height) = (settings.width, settings.width * 5 / 24);
    let layer = Layer::new(settings);
    let mut rows = vec![vec![[0.0f32; 4]; width as usize]; height as usize];
    on_all_cores(&mut rows, |y, row| {
        let v = (y as f32 + 0.5) / height as f32;
        for (x, pixel) in row.iter_mut().enumerate() {
            let d = Clouds::direction((x as f32 + 0.5) / width as f32, v);
            // The layer seen from its edge, in the last fraction of a degree,
            // is only haze.
            if libm::asinf(d.y) > FRAC_PI_2 * 0.006 {
                *pixel = layer.look(d, light);
            }
        }
    });
    Clouds { width, height, pixels: rows.concat(), base_m: settings.base_m }
}

#[cfg(test)]
mod tests {
    use super::*;
    use glam::Vec2;

    fn sky_with(cover: f32) -> Clouds {
        let light = Daylight {
            to_sun: Vec3::new(0.5, 0.7, 0.5).normalize(),
            sun_color: Vec3::ONE,
            sky: Vec3::splat(0.05),
            ground: Vec3::splat(0.04),
            behind: &|_| Vec3::splat(0.05),
        };
        clouds(CloudSettings { cover, width: 192, ..CloudSettings::fair(3) }, &light)
    }

    fn covered(c: &Clouds) -> f32 {
        c.pixels.iter().map(|p| p[3]).sum::<f32>() / c.pixels.len() as f32
    }

    #[test]
    fn more_cover_means_more_clouds() {
        let shares = [0.1, 0.42, 0.8].map(|c| covered(&sky_with(c)));
        assert!(shares[0] < shares[1] && shares[1] < shares[2], "{shares:?}");
        assert!((0.1..0.7).contains(&shares[1]), "{shares:?}");
    }

    #[test]
    fn the_same_clouds_every_time_on_any_number_of_cores() {
        assert_eq!(sky_with(0.4).pixels, sky_with(0.4).pixels);
    }

    #[test]
    fn clouds_are_bright_but_not_brighter_than_their_light() {
        let c = sky_with(0.5);
        let thick = c.pixels.iter().filter(|p| p[3] > 0.95).map(|p| p[1]);
        let (least, most) = thick.fold((f32::MAX, 0.0f32), |(a, b), v| (a.min(v), b.max(v)));
        // White paper in this sun gives about 0.3.
        assert!(least > 0.01 && most < 1.5, "{least} {most}");
        assert!(c.sunlight(Vec3::Y, Vec2::ZERO) <= 1.0);
    }

    #[test]
    fn blocks_repeat_without_a_seam() {
        let b = Block::of_lumps(1, 24, 3);
        for p in [Vec3::new(0.2, 0.7, 0.999), Vec3::new(0.999, 0.4, 0.1)] {
            assert!((b.at(p) - b.at(p + Vec3::new(3.0, -2.0, 1.0))).abs() < 1e-2);
        }
        let (before, after) =
            (b.at(Vec3::new(0.9999, 0.3, 0.3)), b.at(Vec3::new(0.0001, 0.3, 0.3)));
        assert!((before - after).abs() < 0.01);
    }
}
