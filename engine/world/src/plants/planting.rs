//! Where plants grow: a meadow in the clearing, firs around it and up the
//! slopes until they become too steep or too high.

use super::grass::PATCH_M;
use crate::noise::{Random, layered2, smoothstep};
use crate::terrain::DrawnGround;
use core::f32::consts::TAU;
use glam::{Mat4, Quat, Vec2, Vec3};

pub const GRASS_RADIUS_M: f32 = 46.0;
/// Trees leave the clearing free, so that the camera is never inside one.
pub const TREES_FROM_M: f32 = 19.0;
pub const TREES_UNTIL_M: f32 = 560.0;

/// Stands on the ground, turned about its own axis. `follow` is how much it
/// leans with the slope.
fn stand(ground: &DrawnGround, at: Vec2, size: Vec3, heading: f32, follow: f32) -> Mat4 {
    let up = Vec3::Y.lerp(ground.normal(at), follow).normalize_or(Vec3::Y);
    let turn = Quat::from_rotation_arc(Vec3::Y, up) * Quat::from_rotation_y(heading);
    Mat4::from_scale_rotation_translation(size, turn, Vec3::new(at.x, ground.height(at), at.y))
}

fn sort_into<const KINDS: usize>(
    places: impl Iterator<Item = (usize, Mat4)>,
) -> [Vec<Mat4>; KINDS] {
    let mut kinds = [const { Vec::new() }; KINDS];
    places.for_each(|(kind, place)| kinds[kind % KINDS].push(place));
    kinds
}

/// Patches on a grid, with bare places where the noise is low.
pub fn grass<const KINDS: usize>(seed: u64, ground: &DrawnGround) -> [Vec<Mat4>; KINDS] {
    let mut random = Random::new(seed ^ 0x6A55);
    let step = PATCH_M * 0.92;
    let reach = (GRASS_RADIUS_M / step) as i32;
    let cells = (-reach..=reach).flat_map(|z| (-reach..=reach).map(move |x| (x, z)));
    sort_into(cells.filter_map(|(x, z)| {
        let (shift_x, shift_z, kind, heading) =
            (random.unit() - 0.5, random.unit() - 0.5, random.next_u64(), random.next_u64() % 4);
        let at = Vec2::new(x as f32 + shift_x * 0.25, z as f32 + shift_z * 0.25) * step;
        let growth = layered2(seed ^ 0x6A, at / 6.5, 3) + 0.24;
        if growth < 0.0 || at.length() > GRASS_RADIUS_M || ground.normal(at).y < 0.8 {
            return None;
        }
        // Thin at the edge of a bare place, tall in the middle of a meadow.
        let tall = 0.6 + 0.9 * smoothstep(0.0, 0.55, growth);
        let size = Vec3::new(1.05, tall, 1.05);
        let heading = heading as f32 * TAU / 4.0 + shift_x * 0.3;
        Some((kind as usize % KINDS, stand(ground, at, size, heading, 1.0)))
    }))
}

/// Ferns in groups, more of them in the shade of the forest's edge.
pub fn ferns<const KINDS: usize>(seed: u64, ground: &DrawnGround) -> [Vec<Mat4>; KINDS] {
    let mut random = Random::new(seed ^ 0xFE21);
    let mut places = Vec::new();
    for _ in 0..70 {
        let distance = 4.0 + 34.0 * libm::sqrtf(random.unit());
        let heading = random.between(0.0, TAU);
        let middle = Vec2::new(libm::cosf(heading), libm::sinf(heading)) * distance;
        for _ in 0..2 + random.next_u64() % 5 {
            let at = middle + Vec2::new(random.between(-1.3, 1.3), random.between(-1.3, 1.3));
            let size = Vec3::splat(random.between(0.75, 1.5));
            let place = stand(ground, at, size, random.between(0.0, TAU), 0.8);
            places.push(((random.next_u64() % KINDS as u64) as usize, place));
        }
    }
    sort_into(places.into_iter())
}

/// Firs on a loose grid that opens towards the distance, where a tree covers
/// few pixels and a gap between two cannot be seen.
pub fn firs<const KINDS: usize>(seed: u64, ground: &DrawnGround) -> [Vec<Mat4>; KINDS] {
    let mut random = Random::new(seed ^ 0xF12);
    let mut places = Vec::new();
    let mut distance = TREES_FROM_M;
    while distance < TREES_UNTIL_M {
        let gap = 3.7 + distance * 0.03;
        let around = (TAU * distance / gap) as u32;
        let first = random.between(0.0, TAU);
        for i in 0..around {
            let heading = first + (i as f32 + random.between(-0.42, 0.42)) * TAU / around as f32;
            let away = distance + random.between(0.0, gap);
            let at = Vec2::new(libm::cosf(heading), libm::sinf(heading)) * away;
            let (chance, kind) = (random.unit(), random.next_u64());
            let (size, turn) = (random.unit(), random.between(0.0, TAU));
            let forest = layered2(seed ^ 0xF0, at / 38.0, 3) + 0.38;
            let edge = smoothstep(TREES_FROM_M - 4.0, TREES_FROM_M + 16.0, away);
            let level = smoothstep(0.60, 0.80, ground.normal(at).y);
            let low = 1.0 - smoothstep(60.0, 125.0, ground.height(at));
            if chance > smoothstep(0.0, 0.3, forest) * edge * level * low {
                continue;
            }
            // Trees on the upper edge of a forest are small.
            let size = (0.55 + 0.75 * size) * (0.6 + 0.4 * low);
            let slim = size * (0.9 + 0.25 * chance);
            let place = stand(ground, at, Vec3::new(slim, size, slim), turn, 0.0);
            places.push(((kind % KINDS as u64) as usize, place));
        }
        distance += gap * 0.9;
    }
    sort_into(places.into_iter())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::clearing::terrain;

    #[test]
    fn plants_stand_on_the_ground_and_trees_leave_the_clearing_free() {
        let ground = terrain(48_213).drawn();
        let (grass, ferns, firs) = (
            grass::<4>(1, &ground).concat(),
            ferns::<4>(1, &ground).concat(),
            firs::<4>(1, &ground).concat(),
        );
        assert!(grass.len() > 1500 && ferns.len() > 150 && firs.len() > 2000);
        for place in grass.iter().chain(&ferns).chain(&firs) {
            let p = place.w_axis;
            assert!((p.y - ground.height(Vec2::new(p.x, p.z))).abs() < 1e-3);
        }
        let nearest = firs.iter().map(|t| t.w_axis.truncate().with_y(0.0).length());
        assert!(nearest.fold(f32::MAX, f32::min) >= TREES_FROM_M - 0.1);
    }
}
