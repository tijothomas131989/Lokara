//! Gradient noise and a small random generator, both exactly repeatable.

use glam::{Vec2, Vec3};

/// SplitMix64: tiny, well distributed, and the same on every machine.
#[derive(Clone, Debug)]
pub struct Random(u64);

impl Random {
    pub fn new(seed: u64) -> Self {
        Self(seed)
    }

    pub fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        mix(self.0)
    }

    /// 0 up to, not including, 1.
    pub fn unit(&mut self) -> f32 {
        (self.next_u64() >> 40) as f32 / (1u32 << 24) as f32
    }

    pub fn between(&mut self, low: f32, high: f32) -> f32 {
        low + (high - low) * self.unit()
    }
}

fn mix(mut z: u64) -> u64 {
    z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    z ^ (z >> 31)
}

fn hash(seed: u64, x: i32, y: i32, z: i32) -> u64 {
    let packed = (x as u32 as u64) | ((y as u32 as u64) << 32);
    mix(mix(seed ^ packed).wrapping_add(z as u32 as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15))
}

fn fade(t: f32) -> f32 {
    t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}

fn mix_f(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

/// Smooth noise, roughly -1 to 1, with features about one unit across.
pub fn noise3(seed: u64, p: Vec3) -> f32 {
    let cell = p.floor();
    let f = p - cell;
    let (x, y, z) = (cell.x as i32, cell.y as i32, cell.z as i32);
    let corner = |dx: i32, dy: i32, dz: i32| {
        let h = hash(seed, x.wrapping_add(dx), y.wrapping_add(dy), z.wrapping_add(dz));
        let d = f - Vec3::new(dx as f32, dy as f32, dz as f32);
        // The 12 edge directions of a cube (Perlin 2002), 4 of them twice.
        let (u, v) = match h & 15 {
            0..=3 => (d.x, d.y),
            4..=7 => (d.x, d.z),
            8..=11 => (d.y, d.z),
            12 | 14 => (d.x, d.y),
            _ => (d.y, d.z),
        };
        (if h & 1 == 0 { u } else { -u }) + (if h & 2 == 0 { v } else { -v })
    };
    let (u, v, w) = (fade(f.x), fade(f.y), fade(f.z));
    let low = mix_f(
        mix_f(corner(0, 0, 0), corner(1, 0, 0), u),
        mix_f(corner(0, 1, 0), corner(1, 1, 0), u),
        v,
    );
    let high = mix_f(
        mix_f(corner(0, 0, 1), corner(1, 0, 1), u),
        mix_f(corner(0, 1, 1), corner(1, 1, 1), u),
        v,
    );
    mix_f(low, high, w)
}

pub fn noise2(seed: u64, p: Vec2) -> f32 {
    noise3(seed, Vec3::new(p.x, 0.37, p.y))
}

/// Layers of noise, each twice as fine and half as strong.
pub fn layered3(seed: u64, p: Vec3, layers: u32) -> f32 {
    let (mut sum, mut strength, mut scale, mut total) = (0.0, 1.0, 1.0, 0.0);
    for i in 0..layers {
        sum += strength * noise3(seed.wrapping_add(u64::from(i) * 7919), p * scale);
        total += strength;
        strength *= 0.5;
        scale *= 2.03; // not exactly 2, so the layers' grids never line up
    }
    if total > 0.0 { sum / total } else { 0.0 }
}

pub fn layered2(seed: u64, p: Vec2, layers: u32) -> f32 {
    layered3(seed, Vec3::new(p.x, 0.37, p.y), layers)
}

/// How round a crest is; 0 would be a knife edge.
const CREST: f32 = 0.12;

/// Crests, for mountain ridges. 0 to 1.
pub fn ridges2(seed: u64, p: Vec2, layers: u32) -> f32 {
    let (mut sum, mut strength, mut scale, mut total, mut carry) = (0.0, 1.0, 1.0, 0.0, 1.0);
    for i in 0..layers {
        let v = noise2(seed.wrapping_add(u64::from(i) * 6007), p * scale);
        // A plain |v| has an infinitely sharp crest, and where two crests
        // cross a needle stands. Real crests are worn round.
        let n = 1.0 - (libm::sqrtf(v * v + CREST * CREST) - CREST);
        let n = n * n * carry;
        sum += strength * n;
        total += strength;
        carry = n.clamp(0.0, 1.0);
        strength *= 0.5;
        scale *= 2.03;
    }
    if total > 0.0 { sum / total } else { 0.0 }
}

pub fn smoothstep(low: f32, high: f32, v: f32) -> f32 {
    let t = ((v - low) / (high - low)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn noise_is_smooth_and_bounded() {
        let mut r = Random::new(5);
        for _ in 0..20_000 {
            let p = Vec3::new(r.between(-90.0, 90.0), r.between(-9.0, 9.0), r.between(-90.0, 90.0));
            let a = noise3(1, p);
            assert!(a.abs() <= 1.05, "{a}");
            assert!((a - noise3(1, p + Vec3::splat(0.001))).abs() < 0.02);
        }
    }

    const PINNED: u32 = 3_171_553_540;

    #[test]
    fn exact_values_never_change() {
        // If this fails, every saved world would look different. Do not just
        // update the numbers: add a new generator version instead.
        assert_eq!(Random::new(1).next_u64(), 0x910A_2DEC_8902_5CC1);
        let p = Vec3::new(1.3, 2.7, -4.1);
        assert_eq!(noise3(7, p).to_bits(), PINNED);
        assert_ne!(noise3(7, p), noise3(8, p));
    }

    #[test]
    fn random_covers_its_range() {
        let mut r = Random::new(3);
        let v: Vec<f32> = (0..10_000).map(|_| r.unit()).collect();
        assert!(v.iter().all(|x| (0.0..1.0).contains(x)));
        let mean = v.iter().sum::<f32>() / 10_000.0;
        assert!((mean - 0.5).abs() < 0.02, "{mean}");
    }
}
