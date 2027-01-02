//! Splits many copies of one mesh into groups that lie close together, so
//! groups outside the view cost nothing.

use glam::{Mat4, Vec3};
use lokara_domain::scene::{Mesh, ObjectBatch};

pub struct Group {
    pub transforms: Vec<Mat4>,
    pub middle: Vec3,
    pub half_size: Vec3,
}

/// Squares double in size with each doubling of the distance from the middle of
/// the world, so a wide forest does not fall into thousands of groups.
fn tile(tile_m: f32, place: Vec3) -> (u32, i64, i64) {
    let distance = place.x.abs().max(place.z.abs());
    let mut doubled = 0;
    let mut size = tile_m;
    while distance > size * 4.0 {
        size *= 2.0;
        doubled += 1;
    }
    (doubled, (place.x / size).floor() as i64, (place.z / size).floor() as i64)
}

pub fn group(meshes: &[Mesh], batch: &ObjectBatch, largest: usize) -> Vec<Group> {
    // One box for all levels: it must not change when the level does.
    let points = batch.levels.iter().flat_map(|l| &l.parts).flat_map(|p| &meshes[p.mesh].positions);
    let (low, high) = points.fold((Vec3::splat(f32::MAX), Vec3::splat(f32::MIN)), |(l, h), p| {
        (l.min(Vec3::from(*p)), h.max(Vec3::from(*p)))
    });
    let (centre, half) = ((low + high) * 0.5, (high - low) * 0.5);
    let tile = |m: &Mat4| tile(batch.tile_m, m.w_axis.truncate());
    let transforms = &batch.transforms;
    let mut sorted = transforms.clone();
    sorted.sort_by_key(tile);
    sorted
        .chunk_by(|a, b| tile(a) == tile(b))
        .flat_map(|t| t.chunks(largest.max(1)))
        .map(|t| {
            let (l, h) =
                t.iter().fold((Vec3::splat(f32::MAX), Vec3::splat(f32::MIN)), |(l, h), m| {
                    let c = m.transform_point3(centre);
                    let r = m.x_axis.truncate().abs() * half.x
                        + m.y_axis.truncate().abs() * half.y
                        + m.z_axis.truncate().abs() * half.z;
                    (l.min(c - r), h.max(c + r))
                });
            Group { transforms: t.to_vec(), middle: (l + h) * 0.5, half_size: (h - l) * 0.5 }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use glam::Quat;

    #[test]
    fn keeps_every_copy_inside_its_box() {
        let mesh = Mesh {
            positions: vec![[-1.0, 0.0, -2.0], [1.0, 3.0, 2.0], [0.5, 1.0, 0.0]],
            ..Mesh::default()
        };
        let all: Vec<Mat4> = (0..100)
            .map(|i| {
                let f = i as f32;
                Mat4::from_scale_rotation_translation(
                    Vec3::splat(0.5 + f * 0.01),
                    Quat::from_rotation_y(f),
                    Vec3::new(f * 1.7 - 60.0, f * 0.1, libm::sinf(f) * 50.0),
                )
            })
            .collect();
        let groups = group(core::slice::from_ref(&mesh), &ObjectBatch::fixed(0, 0, all), 8);
        assert_eq!(groups.iter().map(|g| g.transforms.len()).sum::<usize>(), 100);
        for g in &groups {
            assert!(g.transforms.len() <= 8);
            for m in &g.transforms {
                for p in &mesh.positions {
                    let d = (m.transform_point3(Vec3::from(*p)) - g.middle).abs() - g.half_size;
                    assert!(d.max_element() < 1e-3);
                }
            }
        }
    }

    #[test]
    fn a_wide_forest_makes_few_groups() {
        let trees = (0..40_000)
            .map(|i| Vec3::new((i % 200) as f32 * 5.0 - 500.0, 0.0, (i / 200) as f32 * 5.0 - 500.0))
            .map(Mat4::from_translation)
            .collect();
        let mesh = Mesh { positions: vec![[0.0; 3], [1.0; 3], [2.0; 3]], ..Mesh::default() };
        let batch = ObjectBatch { tile_m: 16.0, ..ObjectBatch::fixed(0, 0, trees) };
        assert!(group(&[mesh], &batch, usize::MAX).len() < 260);
    }
}
