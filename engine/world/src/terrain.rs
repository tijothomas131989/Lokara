//! Ground around a place, fine near the centre and coarse far away.

use crate::noise::{layered2, ridges2, smoothstep};
use glam::{Vec2, Vec3};
use lokara_domain::scene::Mesh;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct TerrainSettings {
    pub seed: u64,
    /// Distance from the centre to the edge.
    pub reach_m: f32,
    /// Nearly level ground at the centre, where things are placed.
    pub clearing_radius_m: f32,
    pub mountain_height_m: f32,
    /// Squares along one side; an even number.
    pub squares: u32,
}

#[derive(Clone, Copy, Debug)]
pub struct Terrain {
    settings: TerrainSettings,
}

impl Terrain {
    pub fn new(settings: TerrainSettings) -> Self {
        Self { settings }
    }

    /// Ground height at any place; the mesh is a sample of this.
    pub fn height(&self, at: Vec2) -> f32 {
        let s = &self.settings;
        let distance = libm::hypotf(at.x, at.y);
        let bumps =
            layered2(s.seed, at / 9.0, 4) * 0.55 + layered2(s.seed ^ 11, at / 1.7, 3) * 0.05;
        let hills = smoothstep(s.clearing_radius_m * 0.6, s.clearing_radius_m * 3.0, distance);
        let rolling = (layered2(s.seed ^ 23, at / 60.0, 4) + 0.35) * 14.0 * hills;
        let far = smoothstep(s.clearing_radius_m * 2.5, s.reach_m * 0.9, distance);
        // Finer layers would fall between the far grid lines and turn into needles.
        let peaks = ridges2(s.seed ^ 37, at / (s.reach_m * 0.45), 4);
        bumps + rolling + peaks * s.mountain_height_m * far
    }

    pub fn normal(&self, at: Vec2) -> Vec3 {
        let step = 0.15 + libm::hypotf(at.x, at.y) * 0.004;
        let dx = self.height(at + Vec2::new(step, 0.0)) - self.height(at - Vec2::new(step, 0.0));
        let dz = self.height(at + Vec2::new(0.0, step)) - self.height(at - Vec2::new(0.0, step));
        Vec3::new(-dx, 2.0 * step, -dz).normalize_or(Vec3::Y)
    }

    /// Grid line position: squares grow with the cube of the distance.
    fn line(&self, i: u32) -> f32 {
        let t = i as f32 / self.settings.squares as f32 * 2.0 - 1.0;
        (0.12 * t + 0.88 * t * t * t) * self.settings.reach_m
    }

    /// The ground as it is drawn: flat triangles, which far from the centre lie
    /// metres away from the smooth height.
    pub fn drawn(&self) -> DrawnGround {
        let side = self.settings.squares as usize + 1;
        let lines: Vec<f32> = (0..side).map(|i| self.line(i as u32)).collect();
        let heights = (0..side * side)
            .map(|i| self.height(Vec2::new(lines[i % side], lines[i / side])))
            .collect();
        DrawnGround { land: *self, lines, heights }
    }

    pub fn mesh(&self) -> Mesh {
        let n = self.settings.squares;
        let side = n + 1;
        let count = (side * side) as usize;
        let mut mesh = Mesh {
            positions: Vec::with_capacity(count),
            normals: Vec::with_capacity(count),
            uvs: Vec::with_capacity(count),
            triangles: Vec::with_capacity((n * n * 2) as usize),
            openness: Vec::new(),
        };
        for z in 0..side {
            for x in 0..side {
                let at = Vec2::new(self.line(x), self.line(z));
                mesh.positions.push([at.x, self.height(at), at.y]);
                mesh.normals.push(self.normal(at).to_array());
                mesh.uvs.push(at.to_array());
            }
        }
        for z in 0..n {
            for x in 0..n {
                let (a, b) = (z * side + x, z * side + x + 1);
                let (c, d) = (a + side, b + side);
                // Alternate the diagonal, so slopes show no striped pattern.
                if (x + z) % 2 == 0 {
                    mesh.triangles.extend([[a, c, b], [b, c, d]]);
                } else {
                    mesh.triangles.extend([[a, c, d], [a, d, b]]);
                }
            }
        }
        mesh
    }
}

/// Things stand on this, so that none of them floats.
pub struct DrawnGround {
    land: Terrain,
    lines: Vec<f32>,
    heights: Vec<f32>,
}

impl DrawnGround {
    pub fn height(&self, at: Vec2) -> f32 {
        let side = self.lines.len();
        let find = |v: f32| {
            let i = self.lines.partition_point(|l| *l <= v).clamp(1, side - 1) - 1;
            (i, ((v - self.lines[i]) / (self.lines[i + 1] - self.lines[i])).clamp(0.0, 1.0))
        };
        let ((x, u), (z, v)) = (find(at.x), find(at.y));
        let h = |dx: usize, dz: usize| self.heights[(z + dz) * side + x + dx];
        let (a, b, c, d) = (h(0, 0), h(1, 0), h(0, 1), h(1, 1));
        // The same diagonals as in `mesh`.
        if (x + z) % 2 == 0 {
            if u + v <= 1.0 {
                a + (b - a) * u + (c - a) * v
            } else {
                d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
            }
        } else if u >= v {
            a + (b - a) * u + (d - b) * v
        } else {
            a + (d - c) * u + (c - a) * v
        }
    }

    pub fn normal(&self, at: Vec2) -> Vec3 {
        self.land.normal(at)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn terrain() -> Terrain {
        Terrain::new(TerrainSettings {
            seed: 4,
            reach_m: 600.0,
            clearing_radius_m: 25.0,
            mountain_height_m: 140.0,
            squares: 64,
        })
    }

    #[test]
    fn the_middle_is_level_and_the_edge_is_not() {
        let t = terrain();
        for i in 0..50 {
            let a = i as f32;
            let p = Vec2::new(libm::cosf(a), libm::sinf(a)) * (a / 5.0);
            assert!(t.height(p).abs() < 1.2, "{p} {}", t.height(p));
        }
        let highest = (0..60)
            .map(|i| t.height(Vec2::new(libm::cosf(i as f32), libm::sinf(i as f32)) * 560.0))
            .fold(f32::MIN, f32::max);
        assert!(highest > 50.0, "{highest}");
    }

    #[test]
    fn things_stand_on_the_drawn_triangles() {
        let t = terrain();
        let (m, ground) = (t.mesh(), t.drawn());
        for t in m.triangles.iter().step_by(7) {
            let [a, b, c] = t.map(|i| Vec3::from(m.positions[i as usize]));
            let p = a * 0.5 + b * 0.3 + c * 0.2;
            assert!((ground.height(Vec2::new(p.x, p.z)) - p.y).abs() < 0.01, "{p}");
        }
    }

    #[test]
    fn far_mountains_have_no_needles() {
        let t = crate::clearing::terrain(48_213);
        let m = t.mesh();
        let side = t.settings.squares as usize + 1;
        for z in 1..side - 1 {
            for x in 1..side - 1 {
                let p = |x: usize, z: usize| Vec3::from(m.positions[z * side + x]);
                let here = p(x, z);
                let around = [p(x - 1, z), p(x + 1, z), p(x, z - 1), p(x, z + 1)];
                let highest = around.iter().map(|a| a.y).fold(f32::MIN, f32::max);
                let spacing = (around[1].x - around[0].x).min(around[3].z - around[2].z) * 0.5;
                assert!(here.y - highest < spacing * 1.2 + 0.1, "needle at {here}");
            }
        }
    }

    #[test]
    fn faces_look_up_and_agree_with_their_normals() {
        let m = terrain().mesh();
        for t in &m.triangles {
            let [a, b, c] = t.map(|i| Vec3::from(m.positions[i as usize]));
            let face = (b - a).cross(c - a);
            assert!(face.y > 0.0);
        }
        assert!(m.normals.iter().all(|n| n[1] > 0.0));
    }
}
