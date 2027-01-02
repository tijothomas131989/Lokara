//! Patches of grass: single blades near the camera, pictures of whole tufts
//! between them, and only tufts, fewer and larger, far away.

use super::{Card, Shade, Window, add_card};
use crate::noise::Random;
use core::f32::consts::TAU;
use glam::{Quat, Vec3};
use lokara_domain::scene::Mesh;

/// Side of a patch. Patches stand closer than this, so their edges overlap.
pub const PATCH_M: f32 = 1.5;
/// Distance up to which each of the three meshes of a patch is drawn.
pub const UNTIL_M: [f32; 3] = [4.0, 14.0, 46.0];

/// Blades stand side by side in the left half of the picture, tip up.
const BLADES: u64 = 8;
/// Width and height in metres of the tufts below each other in the right half.
const TUFTS: [[f32; 2]; 4] = [[0.42, 0.21], [0.32, 0.18], [0.42, 0.17], [0.29, 0.19]];

/// The three meshes of one patch, near to far.
pub fn patch(seed: u64) -> [Mesh; 3] {
    let mut random = Random::new(seed);
    let mut meshes: [Mesh; 3] = Default::default();
    for (mesh, (blade_count, joints, tuft_count, size)) in
        meshes.iter_mut().zip([(620, 3, 46, 1.0), (150, 1, 62, 1.15), (0, 1, 17, 1.8)])
    {
        for _ in 0..blade_count {
            blade(mesh, joints, &mut random);
        }
        for _ in 0..tuft_count {
            tuft(mesh, size, &mut random);
        }
    }
    meshes
}

fn place(random: &mut Random) -> Vec3 {
    let half = PATCH_M * 0.5;
    Vec3::new(random.between(-half, half), -0.012, random.between(-half, half))
}

/// A strip that bends over and ends in a point.
fn blade(mesh: &mut Mesh, joints: u32, random: &mut Random) {
    let base = place(random);
    let turn = Quat::from_rotation_y(random.between(0.0, TAU));
    let (lean, side) = (turn * Vec3::Z, turn * Vec3::X);
    let height = 0.09 + 0.20 * random.unit() * random.between(0.5, 1.0);
    let bend = height * random.between(0.15, 0.95);
    let half_width = random.between(0.0022, 0.0042) * if joints > 1 { 1.0 } else { 1.8 };
    let strip = (random.next_u64() % BLADES) as f32;
    let u = |x: f32| (strip + 0.5 + x * 0.36) / (BLADES as f32 * 2.0);
    let first = mesh.positions.len() as u32;
    // The soft surface of a meadow, turned a little towards the blade's front.
    let normal = (Vec3::Y * 1.3 + lean * 0.45 + side * random.between(-0.4, 0.4)).normalize();
    let mut point = |t: f32, x: f32| {
        let at = base + Vec3::Y * height * (t - 0.22 * t * t) + lean * bend * t * t;
        mesh.positions.push((at + side * x * half_width * (1.0 - 0.55 * t)).to_array());
        mesh.normals.push(normal.to_array());
        mesh.uvs.push([u(x), 0.98 - 0.96 * t]);
        mesh.openness.push((0.25 + height * t / 0.13).min(1.0));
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

fn tuft(mesh: &mut Mesh, size: f32, random: &mut Random) {
    let kind = (random.next_u64() % TUFTS.len() as u64) as usize;
    let [width, height] = TUFTS[kind].map(|m| m * size * random.between(0.75, 1.25));
    let top = kind as f32 * 0.25;
    let window: Window = [0.504, top + 0.006, 0.996, top + 0.244];
    let turn = Quat::from_rotation_y(random.between(0.0, TAU));
    let lean = Vec3::new(random.between(-0.3, 0.3), 1.0, random.between(-0.3, 0.3));
    let card =
        Card { base: place(random), up: lean * height, side: turn * Vec3::X * width * 0.5, window };
    add_card(mesh, &card, |at| Shade {
        normal: Vec3::new(lean.x, 1.6, lean.z),
        openness: 0.3 + 0.75 * at.y / height,
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn patches_get_lighter_and_stay_in_their_place() {
        let meshes = patch(3);
        let weight = meshes.each_ref().map(|m| m.triangles.len());
        assert!(weight[0] < 3300 && weight[1] < 300 && weight[2] < 40, "{weight:?}");
        for p in meshes.iter().flat_map(|m| &m.positions) {
            assert!(p[0].abs() < 1.6 && p[2].abs() < 1.6 && (-0.02..0.6).contains(&p[1]), "{p:?}");
        }
    }
}
