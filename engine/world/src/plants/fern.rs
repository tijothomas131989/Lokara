//! Ferns: the scanned plant near the camera, a few pictures of its fronds
//! further away.

use super::{Card, Shade, Window, add_card, add_plant};
use crate::noise::Random;
use core::f32::consts::TAU;
use glam::{Quat, Vec3};
use lokara_domain::scene::Mesh;
use lokara_domain::weather::Sway;

pub const SWAY: Sway = Sway { lean: 0.35, swings_per_second: 0.8, flutter_m: 0.012, loose: false };

/// Distance up to which each of the two meshes is drawn.
pub const UNTIL_M: [f32; 2] = [7.0, 34.0];

/// One whole frond in the scanned sheet, tip up.
const FROND: Window = [0.088, 0.108, 0.236, 0.950];

pub fn levels(seed: u64, scanned: &Mesh) -> [Mesh; 2] {
    let (mut near, mut far) = (Mesh::default(), Mesh::default());
    add_plant(&mut near, scanned, Vec3::ZERO, 1.0, Quat::IDENTITY, 0.35);
    let size = scanned.positions.iter().fold(Vec3::splat(0.1), |s, p| s.max(Vec3::from(*p).abs()));
    let reach = size.x.max(size.z);
    let mut random = Random::new(seed);
    const FRONDS: usize = 9;
    for i in 0..FRONDS {
        let heading = (i as f32 + random.between(-0.3, 0.3)) * TAU / FRONDS as f32;
        let out = Vec3::new(libm::cosf(heading), 0.0, libm::sinf(heading));
        let side = Vec3::new(-out.z, 0.0, out.x) * reach * 0.13;
        // Rises in its lower half and hangs in its upper half.
        let middle = out * reach * 0.5 + Vec3::Y * size.y * random.between(0.75, 1.0);
        let end = out * reach * random.between(0.85, 1.05) + Vec3::Y * size.y * 0.5;
        let [left, top, right, bottom] = FROND;
        let half = (top + bottom) * 0.5;
        for (base, tip, window) in [
            (Vec3::ZERO, middle, [left, half, right, bottom]),
            (middle, end, [left, top, right, half]),
        ] {
            add_card(&mut far, &Card { base, up: tip - base, side, window }, |at| Shade {
                normal: Vec3::Y * 1.5 + out * 0.6,
                openness: 0.4 + 0.6 * at.length() / reach,
            });
        }
    }
    [near, far]
}
