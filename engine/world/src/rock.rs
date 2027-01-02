//! Boulders: a ball cut by planes, then worn by noise.
//!
//! These are stand-ins with a believable outline. Scanned rocks replace them
//! in close view; the photorealism rules do not allow them as final assets.

use crate::noise::{Random, layered3};
use glam::Vec3;
use lokara_domain::scene::Mesh;
use std::collections::HashMap;

pub fn boulder(seed: u64, detail: u32) -> Mesh {
    let (mut points, triangles) = ball(detail.min(6));
    let mut random = Random::new(seed);
    let mut direction = || {
        loop {
            let v = Vec3::new(
                random.between(-1.0, 1.0),
                random.between(-1.0, 1.0),
                random.between(-1.0, 1.0),
            );
            if (0.05..=1.0).contains(&v.length_squared()) {
                return v.normalize();
            }
        }
    };
    let cuts: Vec<Vec3> = (0..11).map(|_| direction()).collect();
    let depths: Vec<f32> = (0..11).map(|_| random.between(0.62, 0.95)).collect();
    let stretch =
        Vec3::new(random.between(0.8, 1.3), random.between(0.55, 0.85), random.between(0.8, 1.2));
    for p in &mut points {
        let mut q = *p;
        for (cut, depth) in cuts.iter().zip(&depths) {
            let over = q.dot(*cut) - depth;
            if over > 0.0 {
                q -= *cut * over * 0.93; // a little left over keeps edges worn
            }
        }
        let wear = layered3(seed, *p * 1.6, 4) * 0.10 + layered3(seed ^ 5, *p * 7.0, 3) * 0.025;
        *p = (q + *p * wear) * stretch;
    }
    finish(points, triangles)
}

fn finish(points: Vec<Vec3>, triangles: Vec<[u32; 3]>) -> Mesh {
    let mut normals = vec![Vec3::ZERO; points.len()];
    for t in &triangles {
        let [a, b, c] = t.map(|i| points[i as usize]);
        let face = (b - a).cross(c - a); // its length weights by area
        for &i in t {
            normals[i as usize] += face;
        }
    }
    Mesh {
        uvs: points.iter().map(|p| [p.x, p.z]).collect(),
        normals: normals.iter().map(|n| n.normalize_or(Vec3::Y).to_array()).collect(),
        positions: points.iter().map(|p| p.to_array()).collect(),
        triangles,
        openness: Vec::new(),
    }
}

/// An icosahedron with every triangle split into four, `detail` times.
fn ball(detail: u32) -> (Vec<Vec3>, Vec<[u32; 3]>) {
    let g = 1.618_034_f32;
    let mut points: Vec<Vec3> = [
        [-1.0, g, 0.0],
        [1.0, g, 0.0],
        [-1.0, -g, 0.0],
        [1.0, -g, 0.0],
        [0.0, -1.0, g],
        [0.0, 1.0, g],
        [0.0, -1.0, -g],
        [0.0, 1.0, -g],
        [g, 0.0, -1.0],
        [g, 0.0, 1.0],
        [-g, 0.0, -1.0],
        [-g, 0.0, 1.0],
    ]
    .into_iter()
    .map(|p| Vec3::from(p).normalize())
    .collect();
    let mut triangles: Vec<[u32; 3]> = vec![
        [0, 11, 5],
        [0, 5, 1],
        [0, 1, 7],
        [0, 7, 10],
        [0, 10, 11],
        [1, 5, 9],
        [5, 11, 4],
        [11, 10, 2],
        [10, 7, 6],
        [7, 1, 8],
        [3, 9, 4],
        [3, 4, 2],
        [3, 2, 6],
        [3, 6, 8],
        [3, 8, 9],
        [4, 9, 5],
        [2, 4, 11],
        [6, 2, 10],
        [8, 6, 7],
        [9, 8, 1],
    ];
    for _ in 0..detail {
        let mut middles: HashMap<(u32, u32), u32> = HashMap::new();
        let mut next = Vec::with_capacity(triangles.len() * 4);
        for [a, b, c] in triangles {
            let mut middle = |i: u32, j: u32| {
                *middles.entry((i.min(j), i.max(j))).or_insert_with(|| {
                    points.push((points[i as usize] + points[j as usize]).normalize());
                    points.len() as u32 - 1
                })
            };
            let (ab, bc, ca) = (middle(a, b), middle(b, c), middle(c, a));
            next.extend([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]]);
        }
        triangles = next;
    }
    (points, triangles)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn closed_outward_facing_and_repeatable() {
        for seed in 0..12 {
            let m = boulder(seed, 3);
            assert_eq!(m.triangles.len(), 1280);
            let mut edges: HashMap<(u32, u32), i32> = HashMap::new();
            let mut volume = 0.0;
            for t in &m.triangles {
                let [a, b, c] = t.map(|i| Vec3::from(m.positions[i as usize]));
                volume += a.dot(b.cross(c)) / 6.0;
                for (i, j) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
                    *edges.entry((i.min(j), i.max(j))).or_default() += if i < j { 1 } else { -1 };
                }
            }
            assert!(edges.values().all(|&v| v == 0), "a hole in the surface");
            assert!(volume > 0.5, "inside out or flat: {volume}");
            assert_eq!(m.positions, boulder(seed, 3).positions);
        }
    }
}
