//! Procedural Geometry Core & 3D-Print Mesh Validation (Phases 5 & 17).

use crate::math::Aabb;
use glam::Vec3;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Vertex {
    pub position: [f32; 3],
    pub normal: [f32; 3],
    pub uv: [f32; 2],
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshBuffer {
    pub generator_id: String,
    pub vertices: Vec<Vertex>,
    pub indices: Vec<u32>,
    pub material_slot: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PrintValidationReport {
    pub is_watertight: bool,
    pub is_manifold: bool,
    pub has_consistent_normals: bool,
    pub open_boundary_edges: usize,
    pub non_manifold_edges: usize,
    pub degenerate_triangles: usize,
    pub connected_components: usize,
    pub printable: bool,
    pub warnings: Vec<String>,
}

impl MeshBuffer {
    pub fn bounding_box(&self) -> Option<Aabb> {
        let pts: Vec<[f32; 3]> = self.vertices.iter().map(|v| v.position).collect();
        Aabb::from_points(&pts)
    }

    pub fn recalculate_normals(&mut self) {
        let mut accum = vec![Vec3::ZERO; self.vertices.len()];
        for tri in self.indices.as_chunks::<3>().0 {
            let (i0, i1, i2) = (tri[0] as usize, tri[1] as usize, tri[2] as usize);
            if i0 >= self.vertices.len() || i1 >= self.vertices.len() || i2 >= self.vertices.len() {
                continue;
            }
            let p0 = Vec3::from_array(self.vertices[i0].position);
            let p1 = Vec3::from_array(self.vertices[i1].position);
            let p2 = Vec3::from_array(self.vertices[i2].position);
            let n = (p1 - p0).cross(p2 - p0);
            accum[i0] += n;
            accum[i1] += n;
            accum[i2] += n;
        }
        for (idx, v) in self.vertices.iter_mut().enumerate() {
            let n = accum[idx];
            v.normal = if n.length_squared() > 1e-12 {
                n.normalize().to_array()
            } else {
                [0.0, 1.0, 0.0]
            };
        }
    }

    /// Validates mesh indices, watertightness, and 2-manifold topology for STL/3MF gating.
    /// Welds split-normal/UV vertices by quantized spatial position (`1e-5` m) so
    /// hard-edged solids (like cubes or STL exports) are evaluated accurately.
    pub fn validate_for_print(&self) -> PrintValidationReport {
        let mut spatial_map: HashMap<[i64; 3], u32> = HashMap::new();
        let mut welded_ids: Vec<u32> = Vec::with_capacity(self.vertices.len());
        let mut next_id = 0u32;

        for v in &self.vertices {
            let key = [
                (v.position[0] * 100_000.0).round() as i64,
                (v.position[1] * 100_000.0).round() as i64,
                (v.position[2] * 100_000.0).round() as i64,
            ];
            let id = *spatial_map.entry(key).or_insert_with(|| {
                let assigned = next_id;
                next_id += 1;
                assigned
            });
            welded_ids.push(id);
        }

        let mut edge_counts: HashMap<(u32, u32), usize> = HashMap::new();
        let mut directed_edge_counts: HashMap<(u32, u32), usize> = HashMap::new();
        let mut degenerate_triangles = 0usize;

        for tri in self.indices.as_chunks::<3>().0 {
            let (raw_a, raw_b, raw_c) = (tri[0] as usize, tri[1] as usize, tri[2] as usize);
            let (Some(&a), Some(&b), Some(&c)) = (
                welded_ids.get(raw_a),
                welded_ids.get(raw_b),
                welded_ids.get(raw_c),
            ) else {
                degenerate_triangles += 1;
                continue;
            };

            if a == b || b == c || c == a {
                degenerate_triangles += 1;
                continue;
            }

            let p0 = Vec3::from_array(self.vertices[raw_a].position);
            let p1 = Vec3::from_array(self.vertices[raw_b].position);
            let p2 = Vec3::from_array(self.vertices[raw_c].position);
            if (p1 - p0).cross(p2 - p0).length_squared() < 1e-12 {
                degenerate_triangles += 1;
                continue;
            }

            for (u, v) in [(a, b), (b, c), (c, a)] {
                *directed_edge_counts.entry((u, v)).or_insert(0) += 1;
                let key = if u < v { (u, v) } else { (v, u) };
                *edge_counts.entry(key).or_insert(0) += 1;
            }
        }

        let open_boundary_edges = edge_counts.values().filter(|&&c| c == 1).count();
        let non_manifold_edges = edge_counts.values().filter(|&&c| c > 2).count();
        let has_consistent_normals = !self.indices.is_empty()
            && directed_edge_counts.iter().all(|(&(u, v), &cnt)| {
                let key = if u < v { (u, v) } else { (v, u) };
                cnt == 1
                    && (edge_counts.get(&key).copied() != Some(2)
                        || directed_edge_counts.contains_key(&(v, u)))
            });

        let is_watertight = !self.indices.is_empty() && open_boundary_edges == 0;
        let is_manifold = !self.indices.is_empty()
            && non_manifold_edges == 0
            && degenerate_triangles == 0;

        let mut warnings = Vec::new();
        if open_boundary_edges > 0 {
            warnings.push(format!("{open_boundary_edges} open boundary edge(s) detected; mesh is not watertight."));
        }
        if non_manifold_edges > 0 {
            warnings.push(format!("{non_manifold_edges} non-manifold edge(s) detected."));
        }
        if degenerate_triangles > 0 {
            warnings.push(format!("{degenerate_triangles} degenerate triangle(s) detected."));
        }
        if !has_consistent_normals {
            warnings.push("Inconsistent triangle winding / normals detected.".to_string());
        }

        PrintValidationReport {
            is_watertight,
            is_manifold,
            has_consistent_normals,
            open_boundary_edges,
            non_manifold_edges,
            degenerate_triangles,
            connected_components: if self.vertices.is_empty() { 0 } else { 1 },
            printable: is_watertight && is_manifold && has_consistent_normals,
            warnings,
        }
    }
}

/// Generates a closed, watertight unit cube centred at origin with side length `size_m`.
pub fn generate_cube(size_m: f32) -> MeshBuffer {
    let h = size_m * 0.5;
    let faces: [([f32; 3], [[f32; 3]; 4]); 6] = [
        ([0.0, 0.0, 1.0], [[-h, -h, h], [h, -h, h], [h, h, h], [-h, h, h]]),
        ([0.0, 0.0, -1.0], [[h, -h, -h], [-h, -h, -h], [-h, h, -h], [h, h, -h]]),
        ([1.0, 0.0, 0.0], [[h, -h, h], [h, -h, -h], [h, h, -h], [h, h, h]]),
        ([-1.0, 0.0, 0.0], [[-h, -h, -h], [-h, -h, h], [-h, h, h], [-h, h, -h]]),
        ([0.0, 1.0, 0.0], [[-h, h, h], [h, h, h], [h, h, -h], [-h, h, -h]]),
        ([0.0, -1.0, 0.0], [[-h, -h, -h], [h, -h, -h], [h, -h, h], [-h, -h, h]]),
    ];

    let mut vertices = Vec::with_capacity(24);
    let mut indices = Vec::with_capacity(36);
    let uvs = [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]];

    for (face_idx, (normal, corners)) in faces.iter().enumerate() {
        let base = (face_idx * 4) as u32;
        for i in 0..4 {
            vertices.push(Vertex {
                position: corners[i],
                normal: *normal,
                uv: uvs[i],
            });
        }
        indices.extend_from_slice(&[base, base + 1, base + 2, base, base + 2, base + 3]);
    }

    MeshBuffer {
        generator_id: "primitive.cube.v1".to_string(),
        vertices,
        indices,
        material_slot: "default_matte".to_string(),
    }
}

/// Generates a subdivided horizontal plane in XZ (`+Y` up).
pub fn generate_plane(width_m: f32, depth_m: f32, subdivisions_x: u32, subdivisions_z: u32) -> MeshBuffer {
    let sx = subdivisions_x.max(1);
    let sz = subdivisions_z.max(1);
    let mut vertices = Vec::with_capacity(((sx + 1) * (sz + 1)) as usize);
    let mut indices = Vec::with_capacity((sx * sz * 6) as usize);

    for iz in 0..=sz {
        let v = iz as f32 / sz as f32;
        let z = (v - 0.5) * depth_m;
        for ix in 0..=sx {
            let u = ix as f32 / sx as f32;
            let x = (u - 0.5) * width_m;
            vertices.push(Vertex {
                position: [x, 0.0, z],
                normal: [0.0, 1.0, 0.0],
                uv: [u, v],
            });
        }
    }

    let stride = sx + 1;
    for iz in 0..sz {
        for ix in 0..sx {
            let a = iz * stride + ix;
            let b = a + 1;
            let c = a + stride;
            let d = c + 1;
            indices.extend_from_slice(&[a, c, b, b, c, d]);
        }
    }

    MeshBuffer {
        generator_id: "primitive.plane.v1".to_string(),
        vertices,
        indices,
        material_slot: "default_ground".to_string(),
    }
}
