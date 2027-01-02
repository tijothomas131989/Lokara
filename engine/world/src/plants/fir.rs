//! Fir trees. Their form is grown here; bark and twigs are photographs.
//!
//! Every tree exists in four levels of detail made from the same branches, so
//! its outline stays the same when the level changes.

use super::{Card, Shade, Window, add_card};
use crate::noise::Random;
use core::f32::consts::TAU;
use glam::{Quat, Vec3};
use lokara_domain::scene::Mesh;
use lokara_domain::weather::Sway;

/// Distance up to which each level is drawn.
pub const UNTIL_M: [f32; 4] = [14.0, 36.0, 110.0, f32::INFINITY];

/// The trunk bends slowly; the twigs follow it and tremble besides.
pub const TRUNK: Sway =
    Sway { lean: 0.0042, swings_per_second: 0.28, flutter_m: 0.0, loose: false };
pub const TWIGS: Sway = Sway { flutter_m: 0.035, ..TRUNK };

pub struct Level {
    /// Missing in the last level: nobody sees a trunk from there.
    pub bark: Option<Mesh>,
    pub twigs: Mesh,
}

struct Branch {
    base: Vec3,
    /// Level direction away from the trunk.
    out: Vec3,
    length: f32,
    /// Rise at the trunk, per metre outwards; old branches hang.
    rise: f32,
    /// 0 at the lowest branch, 1 at the top.
    age: f32,
}

impl Branch {
    /// A point along the branch: it leaves with its rise and bends with its
    /// weight, then the tip turns to the light again.
    fn at(&self, t: f32) -> Vec3 {
        let x = t * self.length;
        let sag = -0.16 * (1.0 - self.age) * self.length * (t * t - 0.75 * t * t * t);
        self.base + self.out * x + Vec3::Y * (self.rise * x + sag)
    }

    fn direction(&self, t: f32) -> Vec3 {
        (self.at(t + 0.05) - self.at(t - 0.05)).normalize_or(self.out)
    }
}

pub struct Fir {
    pub height: f32,
    branches: Vec<Branch>,
    twist: Random,
}

/// Half the width of the crown where no branch has been cut short.
fn reach(height: f32, y: f32) -> f32 {
    let t = (1.0 - y / height).clamp(0.0, 1.0);
    height * 0.21 * libm::powf(t, 0.85) + 0.12
}

fn twig(i: usize) -> Window {
    let (x, y) = ((i % 2) as f32 * 0.5, (i / 2 % 2) as f32 * 0.5);
    [x + 0.004, y + 0.004, x + 0.496, y + 0.498]
}

impl Fir {
    pub fn grow(seed: u64, height: f32) -> Self {
        let mut random = Random::new(seed);
        let mut branches = Vec::new();
        let lowest = height * random.between(0.05, 0.13);
        let mut y = lowest;
        let mut heading = random.between(0.0, TAU);
        while y < height - 0.25 {
            let age = (y - lowest) / (height - lowest);
            for _ in 0..5 {
                // Branches stand in rings, each ring turned against the last.
                heading += TAU / 5.0 + random.between(-0.28, 0.28);
                let out = Vec3::new(libm::cosf(heading), 0.0, libm::sinf(heading));
                let weak = if random.unit() < 0.12 { 0.55 } else { 1.0 };
                branches.push(Branch {
                    base: Vec3::Y * (y + random.between(-0.1, 0.1)),
                    out,
                    length: reach(height, y) * random.between(0.78, 1.08) * weak,
                    rise: -0.22 + 0.85 * age * age + random.between(-0.08, 0.08),
                    age,
                });
            }
            heading += TAU / 10.0;
            y += 0.44 - 0.2 * age;
        }
        Self { height, branches, twist: random }
    }

    /// Leaves face away from the trunk and upwards; near the trunk it is dark.
    fn shade(&self, at: Vec3) -> Shade {
        let outwards = Vec3::new(at.x, 0.0, at.z);
        let share = outwards.length() / reach(self.height, at.y);
        Shade {
            normal: outwards.normalize_or(Vec3::X) * 0.75 + Vec3::Y * 0.65,
            openness: 0.3 + 0.7 * share * share,
        }
    }

    pub fn levels(&self) -> [Level; 4] {
        let bark = |sides, rings| Some(self.trunk(sides, rings));
        [
            Level { bark: bark(9, 7), twigs: self.fine() },
            Level { bark: bark(5, 2), twigs: self.coarse(1, 1.75, true) },
            Level { bark: bark(3, 1), twigs: self.coarse(4, 2.5, false) },
            Level { bark: None, twigs: self.coarse(7, 3.0, false) },
        ]
    }

    /// Single twigs along each branch, left and right of it and at its tip.
    fn fine(&self) -> Mesh {
        let mut mesh = Mesh::default();
        let mut random = self.twist.clone();
        for b in &self.branches {
            let steps = (b.length / 0.21) as usize + 1;
            for i in 0..=steps {
                let t = 0.12 + 0.8 * i as f32 / steps as f32;
                let along = b.direction(t);
                let level = along.cross(Vec3::Y).normalize_or(Vec3::X);
                // Twigs near the tip are young and short.
                let length = (0.26 + 0.34 * (1.0 - t)) * random.between(0.8, 1.2);
                let side = if i % 2 == 0 { 1.0 } else { -1.0 };
                let open = if i == steps { 0.0 } else { side * random.between(0.6, 1.1) };
                let up = (along * libm::cosf(open) + level * libm::sinf(open)).normalize();
                let up = (up + Vec3::Y * random.between(-0.22, 0.12)).normalize() * length;
                let roll = Quat::from_axis_angle(up.normalize(), random.between(-0.6, 0.6));
                let flat = up.cross(Vec3::Y).normalize_or(Vec3::X);
                let card = Card {
                    base: b.at(t),
                    up,
                    side: roll * flat * length * 0.5,
                    window: twig((random.next_u64() % 4) as usize),
                };
                add_card(&mut mesh, &card, |at| self.shade(at));
            }
        }
        self.tip(&mut mesh, 0.5);
        mesh
    }

    /// One or two long twigs in place of a branch.
    fn coarse(&self, every: usize, wide: f32, crossed: bool) -> Mesh {
        let mut mesh = Mesh::default();
        for (i, b) in self.branches.iter().enumerate().step_by(every) {
            let up = b.at(1.0) - b.at(0.0);
            let flat = up.cross(Vec3::Y).normalize_or(Vec3::X);
            let hang = Quat::from_axis_angle(
                up.normalize_or(b.out),
                if i % 2 == 0 { 0.45 } else { -0.45 },
            );
            let half = (up.length() * 0.42).max(0.16) * wide;
            let mut card = Card {
                base: b.at(0.0),
                up: up * 1.06,
                side: hang * flat * half,
                window: twig(i % 2),
            };
            add_card(&mut mesh, &card, |at| self.shade(at));
            if crossed {
                card.side = Quat::from_axis_angle(up.normalize_or(b.out), 1.3) * card.side * 0.8;
                add_card(&mut mesh, &card, |at| self.shade(at));
            }
        }
        self.tip(&mut mesh, 0.5 * wide);
        mesh
    }

    fn tip(&self, mesh: &mut Mesh, length: f32) {
        for side in [Vec3::X, Vec3::Z] {
            let base = Vec3::Y * (self.height - length * 0.9);
            let card =
                Card { base, up: Vec3::Y * length, side: side * length * 0.35, window: twig(3) };
            add_card(mesh, &card, |at| self.shade(at));
        }
    }

    fn trunk(&self, sides: u32, rings: u32) -> Mesh {
        let mut mesh = Mesh::default();
        let radius = self.height * 0.0135;
        // Starts below the ground, which may slope.
        let bottom = -0.5;
        for ring in 0..=rings {
            let t = ring as f32 / rings as f32;
            let y = bottom + (self.height * 0.97 - bottom) * t;
            let root = 1.0 + 0.7 * libm::powf((1.0 - (y.max(0.0) / 0.9)).max(0.0), 2.0);
            let r = radius * (1.0 - t * 0.93) * root;
            for side in 0..=sides {
                let share = side as f32 / sides as f32;
                let out = Vec3::new(libm::cosf(share * TAU), 0.0, libm::sinf(share * TAU));
                mesh.positions.push((out * r + Vec3::Y * y).to_array());
                mesh.normals.push(out.to_array());
                mesh.uvs.push([share, -y]);
            }
        }
        let row = sides + 1;
        for (r, s) in (0..rings).flat_map(|r| (0..sides).map(move |s| (r, s))) {
            let (a, b) = (r * row + s, r * row + s + 1);
            mesh.triangles.extend([[a, a + row, b], [b, a + row, b + row]]);
        }
        mesh
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn levels_get_simpler_but_keep_their_size() {
        let fir = Fir::grow(5, 12.0);
        let levels = fir.levels();
        let weight: Vec<usize> = levels.iter().map(|l| l.twigs.triangles.len()).collect();
        assert!(
            weight[0] < 4500 && weight[1] < 900 && weight[2] < 180 && weight[3] < 64,
            "{weight:?}"
        );
        for l in &levels {
            let size =
                l.twigs.positions.iter().fold(Vec3::ZERO, |s, p| s.max(Vec3::from(*p).abs()));
            assert!((11.0..12.6).contains(&size.y), "{size}");
            // Pictures of far branches are wider: their edges are empty.
            assert!((1.9..3.9).contains(&size.x), "{size}");
        }
    }

    #[test]
    fn trunk_faces_look_outwards() {
        let trunk = Fir::grow(5, 12.0).trunk(9, 7);
        for t in &trunk.triangles {
            let [a, b, c] = t.map(|i| Vec3::from(trunk.positions[i as usize]));
            let middle = (a + b + c) / 3.0;
            assert!((b - a).cross(c - a).dot(Vec3::new(middle.x, 0.0, middle.z)) > 0.0);
        }
    }
}
