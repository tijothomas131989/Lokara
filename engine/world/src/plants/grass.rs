//! Patches of grass: single blades near the camera, fewer and broader ones the
//! further away they are, so that a blade never gets thinner than a pixel.

use crate::noise::Random;
use core::f32::consts::TAU;
use glam::{Quat, Vec3};
use lokara_domain::scene::Mesh;
use lokara_domain::weather::Sway;

/// Side of a patch. Patches stand closer than this, so their edges overlap.
pub const PATCH_M: f32 = 1.5;
/// Distance up to which each of the three meshes of a patch is drawn.
pub const UNTIL_M: [f32; 3] = [3.5, 13.0, 46.0];

pub const SWAY: Sway = Sway { lean: 3.0, swings_per_second: 1.1, flutter_m: 0.006, loose: true };

/// Blades stand side by side in the picture, tip up.
const BLADES: u64 = 8;

/// The three meshes of one patch, near to far.
pub fn patch(seed: u64) -> [Mesh; 3] {
    let mut random = Random::new(seed);
    let mut meshes: [Mesh; 3] = Default::default();
    for (mesh, (blades, joints, wide)) in
        meshes.iter_mut().zip([(1250, 2, 1.0), (470, 1, 2.1), (50, 1, 4.4)])
    {
        for _ in 0..blades {
            blade(mesh, joints, wide, &mut random);
        }
    }
    meshes
}

fn place(random: &mut Random) -> Vec3 {
    let half = PATCH_M * 0.5;
    Vec3::new(random.between(-half, half), -0.012, random.between(-half, half))
}

/// A strip that bends over and ends in a point.
fn blade(mesh: &mut Mesh, joints: u32, wide: f32, random: &mut Random) {
    let base = place(random);
    let turn = Quat::from_rotation_y(random.between(0.0, TAU));
    let (lean, side) = (turn * Vec3::Z, turn * Vec3::X);
    let height = 0.07 + 0.22 * random.unit() * random.between(0.4, 1.0);
    let bend = height * random.between(0.15, 0.95);
    let half_width = random.between(0.0022, 0.0042) * wide;
    let strip = (random.next_u64() % BLADES) as f32;
    let u = |x: f32| (strip + 0.5 + x * 0.36) / BLADES as f32;
    let first = mesh.positions.len() as u32;
    // The soft surface of a meadow, turned a little towards the blade's front.
    let normal = (Vec3::Y * 1.3 + lean * 0.45 + side * random.between(-0.4, 0.4)).normalize();
    let mut point = |t: f32, x: f32| {
        let at = base + Vec3::Y * height * (t - 0.22 * t * t) + lean * bend * t * t;
        mesh.positions.push((at + side * x * half_width * (1.0 - 0.55 * t)).to_array());
        mesh.normals.push(normal.to_array());
        mesh.uvs.push([u(x), 0.98 - 0.96 * t]);
        mesh.openness.push((0.42 + height * t / 0.16).min(1.0));
    };
    for j in 0..joints {
        let t = j as f32 / joints as f32;
        point(t, -1.0);
        point(t, 1.0);
    }
    point(1.0, 0.0);
    for j in 0..joints {
        let a = first + j * 2;
        if j + 1 < joints {
            mesh.triangles.extend([[a, a + 1, a + 3], [a, a + 3, a + 2]]);
        } else {
            mesh.triangles.push([a, a + 1, a + 2]);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn patches_get_lighter_and_stay_in_their_place() {
        let meshes = patch(3);
        let weight = meshes.each_ref().map(|m| m.triangles.len());
        assert!(weight[0] < 4600 && weight[1] < 800 && weight[2] < 60, "{weight:?}");
        for p in meshes.iter().flat_map(|m| &m.positions) {
            assert!(p[0].abs() < 1.6 && p[2].abs() < 1.6 && (-0.02..0.6).contains(&p[1]), "{p:?}");
        }
    }
}
