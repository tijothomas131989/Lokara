//! Procedural Geometry Core & 3D-Print Mesh Validation (Phases 5 & 17).

pub mod generator;
pub mod operations;
pub mod performance;
pub mod representation;
pub use generator::*;
pub use operations::*;
pub use performance::*;
pub use representation::*;

use crate::math::{Aabb, CoordinateSpace, Transform};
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
    #[serde(default)]
    pub tangents: Vec<[f32; 4]>,
    #[serde(default)]
    pub topology: TriangleTopology,
    #[serde(default)]
    pub material_slots: Vec<MaterialSlot>,
    #[serde(default)]
    pub submeshes: Vec<SubmeshRange>,
    #[serde(default)]
    pub local_transform: Transform,
    #[serde(default = "default_generator_version")]
    pub generator_version: String,
    #[serde(default)]
    pub seed: u64,
    #[serde(default)]
    pub label: String,
}

fn default_generator_version() -> String {
    "1.0.0".to_string()
}

impl Default for MeshBuffer {
    fn default() -> Self {
        Self {
            generator_id: "mesh.empty.v1".to_string(),
            vertices: Vec::new(),
            indices: Vec::new(),
            material_slot: "default_matte".to_string(),
            tangents: Vec::new(),
            topology: TriangleTopology::TriangleList,
            material_slots: Vec::new(),
            submeshes: Vec::new(),
            local_transform: Transform::default(),
            generator_version: default_generator_version(),
            seed: 0,
            label: String::new(),
        }
    }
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
    /// Constructs a canonical Phase 5.1 mesh buffer with initialized material slot,
    /// submesh slice, identity local transform, and triangle-list topology.
    pub fn new(
        generator_id: impl Into<String>,
        material_slot: impl Into<String>,
        vertices: Vec<Vertex>,
        indices: Vec<u32>,
    ) -> Self {
        let gen_id = generator_id.into();
        let mat_slot = material_slot.into();
        let idx_len = indices.len() as u32;
        Self {
            label: gen_id.clone(),
            generator_id: gen_id,
            material_slots: vec![MaterialSlot::simple(&mat_slot)],
            submeshes: if idx_len > 0 {
                vec![SubmeshRange {
                    material_slot_index: 0,
                    index_offset: 0,
                    index_count: idx_len,
                }]
            } else {
                Vec::new()
            },
            material_slot: mat_slot,
            vertices,
            indices,
            ..Self::default()
        }
    }

    pub fn index_buffer(&self) -> IndexBuffer {
        IndexBuffer::new(self.topology, self.indices.clone())
    }

    pub fn bounding_box(&self) -> Option<Aabb> {
        let pts: Vec<[f32; 3]> = self.vertices.iter().map(|v| v.position).collect();
        Aabb::from_points(&pts)
    }

    pub fn bounding_volumes(&self) -> Option<MeshBounds> {
        MeshBounds::from_vertices(&self.vertices)
    }

    pub fn uv_bounds(&self) -> Option<UvBounds> {
        compute_uv_bounds(&self.vertices)
    }

    /// Ensures at least one material slot and full-range submesh exist when indices are present.
    pub fn ensure_default_slots_and_submeshes(&mut self) {
        if self.material_slots.is_empty() && !self.material_slot.is_empty() {
            self.material_slots
                .push(MaterialSlot::simple(&self.material_slot));
        }
        if self.submeshes.is_empty() && !self.indices.is_empty() && !self.material_slots.is_empty()
        {
            self.submeshes.push(SubmeshRange {
                material_slot_index: 0,
                index_offset: 0,
                index_count: self.indices.len() as u32,
            });
        }
    }

    /// Computes orthogonalized vertex tangents with handedness sign (`w = ±1.0`).
    pub fn recalculate_tangents(&mut self) {
        self.tangents = compute_mesh_tangents(&self.vertices, &self.indices, self.topology);
    }

    /// Validates vertex finiteness, index bounds, topology alignment, tangents & submesh slices.
    pub fn validate_representation(&self) -> Result<(), MeshRepresentationError> {
        if self.vertices.is_empty() {
            return Err(MeshRepresentationError::EmptyVertices);
        }
        for (i, v) in self.vertices.iter().enumerate() {
            if !v.position.iter().all(|x| x.is_finite()) {
                return Err(MeshRepresentationError::NonFiniteVertexAttribute {
                    vertex_index: i,
                    attribute: "position",
                });
            }
            if !v.normal.iter().all(|x| x.is_finite()) {
                return Err(MeshRepresentationError::NonFiniteVertexAttribute {
                    vertex_index: i,
                    attribute: "normal",
                });
            }
            if !v.uv.iter().all(|x| x.is_finite()) {
                return Err(MeshRepresentationError::NonFiniteVertexAttribute {
                    vertex_index: i,
                    attribute: "uv",
                });
            }
        }
        if !self.tangents.is_empty() && self.tangents.len() != self.vertices.len() {
            return Err(MeshRepresentationError::TangentCountMismatch {
                tangents: self.tangents.len(),
                vertices: self.vertices.len(),
            });
        }
        if self.topology == TriangleTopology::TriangleList && !self.indices.len().is_multiple_of(3)
        {
            return Err(MeshRepresentationError::InvalidTriangleListCount {
                count: self.indices.len(),
            });
        }
        for (pos, &idx) in self.indices.iter().enumerate() {
            if idx as usize >= self.vertices.len() {
                return Err(MeshRepresentationError::IndexOutOfBounds {
                    position: pos,
                    index: idx,
                    vertex_count: self.vertices.len(),
                });
            }
        }
        for sm in &self.submeshes {
            if sm.material_slot_index >= self.material_slots.len() {
                return Err(MeshRepresentationError::InvalidMaterialSlot {
                    slot_index: sm.material_slot_index,
                    slot_count: self.material_slots.len(),
                });
            }
            let end = sm.index_offset.saturating_add(sm.index_count);
            if end as usize > self.indices.len() {
                return Err(MeshRepresentationError::InvalidSubmeshRange {
                    offset: sm.index_offset,
                    end,
                    index_count: self.indices.len(),
                });
            }
        }
        Ok(())
    }

    pub fn metadata(&self, mesh_id: impl Into<String>) -> MeshMetadata {
        let idx_buf = self.index_buffer();
        let has_normals = !self.vertices.is_empty()
            && self
                .vertices
                .iter()
                .all(|v| Vec3::from_array(v.normal).length_squared() > 1e-6);
        let has_uvs = self.uv_bounds().is_some();
        MeshMetadata {
            mesh_id: mesh_id.into(),
            label: if self.label.is_empty() {
                self.generator_id.clone()
            } else {
                self.label.clone()
            },
            generator_id: self.generator_id.clone(),
            generator_version: self.generator_version.clone(),
            seed: self.seed,
            topology: self.topology,
            index_format: idx_buf.preferred_format(),
            vertex_count: self.vertices.len(),
            index_count: self.indices.len(),
            triangle_count: idx_buf.triangle_count(),
            has_normals,
            has_tangents: self.tangents.len() == self.vertices.len() && !self.tangents.is_empty(),
            has_uvs,
            material_slot_count: self
                .material_slots
                .len()
                .max(usize::from(!self.material_slot.is_empty())),
            submesh_count: self.submeshes.len(),
            estimated_gpu_bytes: estimate_mesh_gpu_bytes(self),
            coordinate_space: CoordinateSpace::Local,
            bounds: self.bounding_volumes(),
        }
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
        let is_manifold =
            !self.indices.is_empty() && non_manifold_edges == 0 && degenerate_triangles == 0;

        let mut warnings = Vec::new();
        if open_boundary_edges > 0 {
            warnings.push(format!(
                "{open_boundary_edges} open boundary edge(s) detected; mesh is not watertight."
            ));
        }
        if non_manifold_edges > 0 {
            warnings.push(format!(
                "{non_manifold_edges} non-manifold edge(s) detected."
            ));
        }
        if degenerate_triangles > 0 {
            warnings.push(format!(
                "{degenerate_triangles} degenerate triangle(s) detected."
            ));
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
        (
            [0.0, 0.0, 1.0],
            [[-h, -h, h], [h, -h, h], [h, h, h], [-h, h, h]],
        ),
        (
            [0.0, 0.0, -1.0],
            [[h, -h, -h], [-h, -h, -h], [-h, h, -h], [h, h, -h]],
        ),
        (
            [1.0, 0.0, 0.0],
            [[h, -h, h], [h, -h, -h], [h, h, -h], [h, h, h]],
        ),
        (
            [-1.0, 0.0, 0.0],
            [[-h, -h, -h], [-h, -h, h], [-h, h, h], [-h, h, -h]],
        ),
        (
            [0.0, 1.0, 0.0],
            [[-h, h, h], [h, h, h], [h, h, -h], [-h, h, -h]],
        ),
        (
            [0.0, -1.0, 0.0],
            [[-h, -h, -h], [h, -h, -h], [h, -h, h], [-h, -h, h]],
        ),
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

    MeshBuffer::new("primitive.cube.v1", "default_matte", vertices, indices)
}

/// Generates a subdivided horizontal plane in XZ (`+Y` up).
pub fn generate_plane(
    width_m: f32,
    depth_m: f32,
    subdivisions_x: u32,
    subdivisions_z: u32,
) -> MeshBuffer {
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

    MeshBuffer::new("primitive.plane.v1", "default_ground", vertices, indices)
}

/// Generates a closed, watertight cylinder centred at origin along `+Y`.
pub fn generate_cylinder(radius_m: f32, height_m: f32, segments: u32) -> MeshBuffer {
    let seg = segments.max(6);
    let r = radius_m.max(0.01);
    let half_h = height_m.max(0.01) * 0.5;
    let mut vertices = Vec::new();
    let mut indices = Vec::new();

    // Bottom center (0) and top center (1)
    vertices.push(Vertex {
        position: [0.0, -half_h, 0.0],
        normal: [0.0, -1.0, 0.0],
        uv: [0.5, 0.5],
    });
    vertices.push(Vertex {
        position: [0.0, half_h, 0.0],
        normal: [0.0, 1.0, 0.0],
        uv: [0.5, 0.5],
    });

    // Ring vertices: 2 + i*2 (bottom), 2 + i*2 + 1 (top)
    for i in 0..seg {
        let angle = (i as f32 / seg as f32) * std::f32::consts::TAU;
        let (sin_a, cos_a) = angle.sin_cos();
        let x = r * cos_a;
        let z = r * sin_a;
        let u = i as f32 / seg as f32;
        vertices.push(Vertex {
            position: [x, -half_h, z],
            normal: [cos_a, 0.0, sin_a],
            uv: [u, 0.0],
        });
        vertices.push(Vertex {
            position: [x, half_h, z],
            normal: [cos_a, 0.0, sin_a],
            uv: [u, 1.0],
        });
    }

    for i in 0..seg {
        let next = (i + 1) % seg;
        let b0 = 2 + i * 2;
        let t0 = b0 + 1;
        let b1 = 2 + next * 2;
        let t1 = b1 + 1;
        // Side quad (CCW outward when looking from +X/+Z with angle increasing +X -> +Z)
        indices.extend_from_slice(&[b0, t0, b1, b1, t0, t1]);
        // Bottom cap (-Y outward)
        indices.extend_from_slice(&[0, b0, b1]);
        // Top cap (+Y outward)
        indices.extend_from_slice(&[1, t1, t0]);
    }

    MeshBuffer::new("primitive.cylinder.v1", "default_matte", vertices, indices)
}

/// Generates a closed, watertight cone centred at origin with apex at `+Y`.
pub fn generate_cone(radius_m: f32, height_m: f32, segments: u32) -> MeshBuffer {
    let seg = segments.max(6);
    let r = radius_m.max(0.01);
    let half_h = height_m.max(0.01) * 0.5;
    let mut vertices = Vec::new();
    let mut indices = Vec::new();

    // 0: bottom center, 1: apex
    vertices.push(Vertex {
        position: [0.0, -half_h, 0.0],
        normal: [0.0, -1.0, 0.0],
        uv: [0.5, 0.5],
    });
    vertices.push(Vertex {
        position: [0.0, half_h, 0.0],
        normal: [0.0, 1.0, 0.0],
        uv: [0.5, 1.0],
    });

    for i in 0..seg {
        let angle = (i as f32 / seg as f32) * std::f32::consts::TAU;
        let (sin_a, cos_a) = angle.sin_cos();
        vertices.push(Vertex {
            position: [r * cos_a, -half_h, r * sin_a],
            normal: [cos_a, 0.35, sin_a],
            uv: [i as f32 / seg as f32, 0.0],
        });
    }

    for i in 0..seg {
        let next = (i + 1) % seg;
        let b0 = 2 + i;
        let b1 = 2 + next;
        indices.extend_from_slice(&[b0, 1, b1]);
        indices.extend_from_slice(&[0, b0, b1]);
    }

    let mut mesh = MeshBuffer::new("primitive.cone.v1", "default_matte", vertices, indices);
    mesh.recalculate_normals();
    mesh
}

/// Generates a closed, watertight UV sphere centred at origin.
pub fn generate_uv_sphere(radius_m: f32, rings: u32, sectors: u32) -> MeshBuffer {
    let r_count = rings.max(4);
    let s_count = sectors.max(6);
    let radius = radius_m.max(0.01);
    let mut vertices = Vec::new();
    let mut indices = Vec::new();

    // 0: north pole (+Y), 1: south pole (-Y)
    vertices.push(Vertex {
        position: [0.0, radius, 0.0],
        normal: [0.0, 1.0, 0.0],
        uv: [0.5, 1.0],
    });
    vertices.push(Vertex {
        position: [0.0, -radius, 0.0],
        normal: [0.0, -1.0, 0.0],
        uv: [0.5, 0.0],
    });

    for ring in 1..r_count {
        let phi = (ring as f32 / r_count as f32) * std::f32::consts::PI;
        let (sin_p, cos_p) = phi.sin_cos();
        for sec in 0..s_count {
            let theta = (sec as f32 / s_count as f32) * std::f32::consts::TAU;
            let (sin_t, cos_t) = theta.sin_cos();
            let nx = sin_p * cos_t;
            let ny = cos_p;
            let nz = sin_p * sin_t;
            vertices.push(Vertex {
                position: [radius * nx, radius * ny, radius * nz],
                normal: [nx, ny, nz],
                uv: [
                    sec as f32 / s_count as f32,
                    1.0 - (ring as f32 / r_count as f32),
                ],
            });
        }
    }

    // North pole fan
    for sec in 0..s_count {
        let next = (sec + 1) % s_count;
        let v0 = 2 + sec;
        let v1 = 2 + next;
        indices.extend_from_slice(&[0, v1, v0]);
    }
    // Middle quads
    for ring in 0..(r_count - 2) {
        let row0 = 2 + ring * s_count;
        let row1 = row0 + s_count;
        for sec in 0..s_count {
            let next = (sec + 1) % s_count;
            let a = row0 + sec;
            let b = row0 + next;
            let c = row1 + sec;
            let d = row1 + next;
            indices.extend_from_slice(&[a, b, c, b, d, c]);
        }
    }
    // South pole fan
    let last_row = 2 + (r_count - 2) * s_count;
    for sec in 0..s_count {
        let next = (sec + 1) % s_count;
        let v0 = last_row + sec;
        let v1 = last_row + next;
        indices.extend_from_slice(&[1, v0, v1]);
    }

    MeshBuffer::new("primitive.sphere.v1", "default_matte", vertices, indices)
}
