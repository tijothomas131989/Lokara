//! Phase 5.1 — Canonical Mesh Representation Contract.
//!
//! Defines explicit types for triangle topology, index buffers, vertex attributes
//! (positions, normals, tangents with handedness, UVs), material slots & submeshes,
//! local transforms, bounding volumes (AABB + sphere), mesh metadata/generator IDs,
//! validation errors, and the `MeshRepresentationSpec` DTO exposed across FFI.

use super::{MeshBuffer, Vertex};
use crate::math::{Aabb, BoundingSphere, CoordinateSpace};
use glam::{Vec2, Vec3, Vec4};
use serde::{Deserialize, Serialize};
use thiserror::Error;

/// Triangle primitive assembly mode for index buffers (`5.1.3`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TriangleTopology {
    /// Independent triangles: every 3 indices form 1 CCW outward triangle.
    #[default]
    TriangleList,
    /// Connected strip: each index after the first 2 forms a triangle with alternating winding.
    TriangleStrip,
}

impl TriangleTopology {
    pub fn triangle_count(self, index_count: usize) -> usize {
        match self {
            Self::TriangleList => index_count / 3,
            Self::TriangleStrip => index_count.saturating_sub(2),
        }
    }

    /// Decodes the index buffer into CCW-consistent `[i0, i1, i2]` triangles.
    pub fn decode_triangles(self, indices: &[u32]) -> Vec<[u32; 3]> {
        match self {
            Self::TriangleList => indices
                .as_chunks::<3>()
                .0
                .iter()
                .map(|c| [c[0], c[1], c[2]])
                .collect(),
            Self::TriangleStrip => {
                if indices.len() < 3 {
                    return Vec::new();
                }
                let mut tris = Vec::with_capacity(indices.len() - 2);
                for i in 0..(indices.len() - 2) {
                    if i % 2 == 0 {
                        tris.push([indices[i], indices[i + 1], indices[i + 2]]);
                    } else {
                        tris.push([indices[i + 1], indices[i], indices[i + 2]]);
                    }
                }
                tris
            }
        }
    }
}

/// GPU index element width (`5.1.2`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum IndexFormat {
    U16,
    U32,
}

/// Validated typed view over a mesh's index buffer & topology (`5.1.2` / `5.1.3`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct IndexBuffer {
    pub topology: TriangleTopology,
    pub indices: Vec<u32>,
}

impl IndexBuffer {
    pub fn new(topology: TriangleTopology, indices: Vec<u32>) -> Self {
        Self { topology, indices }
    }

    pub fn triangle_count(&self) -> usize {
        self.topology.triangle_count(self.indices.len())
    }

    /// Prefers compact 16-bit indices when all indices fit in `0..=65535`.
    pub fn preferred_format(&self) -> IndexFormat {
        if self.indices.iter().all(|&i| i <= u16::MAX as u32) {
            IndexFormat::U16
        } else {
            IndexFormat::U32
        }
    }

    pub fn as_u16_if_fits(&self) -> Option<Vec<u16>> {
        if self.preferred_format() == IndexFormat::U16 {
            Some(self.indices.iter().map(|&i| i as u16).collect())
        } else {
            None
        }
    }

    pub fn byte_size(&self) -> usize {
        let stride = match self.preferred_format() {
            IndexFormat::U16 => std::mem::size_of::<u16>(),
            IndexFormat::U32 => std::mem::size_of::<u32>(),
        };
        self.indices.len() * stride
    }
}

/// UV range summary verifying texture coordinates are finite & inspectable (`5.1.6`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct UvBounds {
    pub min_u: f32,
    pub min_v: f32,
    pub max_u: f32,
    pub max_v: f32,
    pub is_unit_range: bool,
}

/// Material assignment descriptor attached to a mesh slot (`5.1.7`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MaterialSlot {
    pub slot_id: String,
    pub display_name: String,
    pub requires_tangents: bool,
    pub double_sided: bool,
}

impl MaterialSlot {
    pub fn simple(slot_id: impl Into<String>) -> Self {
        let id = slot_id.into();
        let display_name = id.replace('_', " ");
        Self {
            slot_id: id,
            display_name,
            requires_tangents: false,
            double_sided: false,
        }
    }
}

/// Contiguous index slice bound to a specific `MaterialSlot` (`5.1.7`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct SubmeshRange {
    pub material_slot_index: usize,
    pub index_offset: u32,
    pub index_count: u32,
}

/// Combined axis-aligned and spherical bounding volumes (`5.1.9`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct MeshBounds {
    pub aabb: Aabb,
    pub sphere: BoundingSphere,
}

impl MeshBounds {
    pub fn from_vertices(vertices: &[Vertex]) -> Option<Self> {
        let pts: Vec<[f32; 3]> = vertices.iter().map(|v| v.position).collect();
        let aabb = Aabb::from_points(&pts)?;
        let sphere = BoundingSphere::from_points(&pts)?;
        Some(Self { aabb, sphere })
    }
}

/// Canonical mesh metadata & deterministic provenance record (`5.1.10`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshMetadata {
    pub mesh_id: String,
    pub label: String,
    pub generator_id: String,
    pub generator_version: String,
    pub seed: u64,
    pub topology: TriangleTopology,
    pub index_format: IndexFormat,
    pub vertex_count: usize,
    pub index_count: usize,
    pub triangle_count: usize,
    pub has_normals: bool,
    pub has_tangents: bool,
    pub has_uvs: bool,
    pub material_slot_count: usize,
    pub submesh_count: usize,
    pub estimated_gpu_bytes: usize,
    pub coordinate_space: CoordinateSpace,
    pub bounds: Option<MeshBounds>,
}

/// Structured errors returned by `MeshBuffer::validate_representation`.
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum MeshRepresentationError {
    #[error("mesh contains no vertices")]
    EmptyVertices,
    #[error("triangle_list index count ({count}) is not divisible by 3")]
    InvalidTriangleListCount { count: usize },
    #[error("index {index} at position {position} exceeds vertex_count ({vertex_count})")]
    IndexOutOfBounds {
        position: usize,
        index: u32,
        vertex_count: usize,
    },
    #[error("tangent attribute count ({tangents}) does not match vertex count ({vertices})")]
    TangentCountMismatch { tangents: usize, vertices: usize },
    #[error("submesh range [{offset}..{end}] exceeds index count ({index_count})")]
    InvalidSubmeshRange {
        offset: u32,
        end: u32,
        index_count: usize,
    },
    #[error("submesh references missing material slot index {slot_index} (count {slot_count})")]
    InvalidMaterialSlot {
        slot_index: usize,
        slot_count: usize,
    },
    #[error("non-finite floating-point value detected in vertex {vertex_index} ({attribute})")]
    NonFiniteVertexAttribute {
        vertex_index: usize,
        attribute: &'static str,
    },
}

/// Computes UV bounds if all vertex UVs are finite.
pub fn compute_uv_bounds(vertices: &[Vertex]) -> Option<UvBounds> {
    if vertices.is_empty() {
        return None;
    }
    let mut min_u = f32::INFINITY;
    let mut min_v = f32::INFINITY;
    let mut max_u = f32::NEG_INFINITY;
    let mut max_v = f32::NEG_INFINITY;
    for v in vertices {
        let [u, w] = v.uv;
        if !u.is_finite() || !w.is_finite() {
            return None;
        }
        min_u = min_u.min(u);
        min_v = min_v.min(w);
        max_u = max_u.max(u);
        max_v = max_v.max(w);
    }
    Some(UvBounds {
        min_u,
        min_v,
        max_u,
        max_v,
        is_unit_range: min_u >= -1e-4
            && min_v >= -1e-4
            && max_u <= 1.0 + 1e-4
            && max_v <= 1.0 + 1e-4,
    })
}

/// Computes MikkTSpace-compatible Gram-Schmidt orthogonalized vertex tangents (`xyz`)
/// with bitangent handedness sign (`w = +1.0` or `-1.0`) for normal-mapped PBR materials (`5.1.5`).
pub fn compute_mesh_tangents(
    vertices: &[Vertex],
    indices: &[u32],
    topology: TriangleTopology,
) -> Vec<[f32; 4]> {
    let mut tan1 = vec![Vec3::ZERO; vertices.len()];
    let mut tan2 = vec![Vec3::ZERO; vertices.len()];

    for [i0, i1, i2] in topology.decode_triangles(indices) {
        let (a, b, c) = (i0 as usize, i1 as usize, i2 as usize);
        if a >= vertices.len() || b >= vertices.len() || c >= vertices.len() {
            continue;
        }
        let v0 = Vec3::from_array(vertices[a].position);
        let v1 = Vec3::from_array(vertices[b].position);
        let v2 = Vec3::from_array(vertices[c].position);
        let w0 = Vec2::from_array(vertices[a].uv);
        let w1 = Vec2::from_array(vertices[b].uv);
        let w2 = Vec2::from_array(vertices[c].uv);

        let e1 = v1 - v0;
        let e2 = v2 - v0;
        let duv1 = w1 - w0;
        let duv2 = w2 - w0;
        let det = duv1.x * duv2.y - duv1.y * duv2.x;
        if det.abs() < 1e-8 || !det.is_finite() {
            continue;
        }
        let r = 1.0 / det;
        let sdir = (e1 * duv2.y - e2 * duv1.y) * r;
        let tdir = (e2 * duv1.x - e1 * duv2.x) * r;
        tan1[a] += sdir;
        tan1[b] += sdir;
        tan1[c] += sdir;
        tan2[a] += tdir;
        tan2[b] += tdir;
        tan2[c] += tdir;
    }

    let mut out = Vec::with_capacity(vertices.len());
    for (idx, v) in vertices.iter().enumerate() {
        let n_raw = Vec3::from_array(v.normal);
        let n = if n_raw.length_squared() > 1e-12 {
            n_raw.normalize()
        } else {
            Vec3::Y
        };
        let t = tan1[idx];
        let ortho = t - n * n.dot(t);
        let tangent = if ortho.length_squared() > 1e-12 && ortho.is_finite() {
            ortho.normalize()
        } else {
            // Deterministic fallback orthogonal axis when UVs are degenerate
            let helper = if n.x.abs() < 0.9 { Vec3::X } else { Vec3::Z };
            n.cross(helper).normalize()
        };
        let handedness = if n.cross(t).dot(tan2[idx]) < 0.0 {
            -1.0
        } else {
            1.0
        };
        out.push(Vec4::new(tangent.x, tangent.y, tangent.z, handedness).to_array());
    }
    out
}

/// Computes estimated GPU buffer footprint in bytes for vertex, optional tangent, and index streams.
pub fn estimate_mesh_gpu_bytes(mesh: &MeshBuffer) -> usize {
    // Vertex: position (12) + normal (12) + uv (8) = 32 bytes
    let vert_bytes = mesh.vertices.len() * (3 * 4 + 3 * 4 + 2 * 4);
    let tan_bytes = mesh.tangents.len() * (4 * 4);
    let idx_bytes = mesh.index_buffer().byte_size();
    vert_bytes + tan_bytes + idx_bytes
}

/// Phase 5.1 contract DTO returned across C-ABI FFI for Flutter inspection.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeshRepresentationSpec {
    pub vertex_attributes: Vec<String>,
    pub vertex_stride_bytes: usize,
    pub index_formats: Vec<String>,
    pub supported_topologies: Vec<String>,
    pub tangent_policy: String,
    pub uv_policy: String,
    pub material_slot_model: String,
    pub transform_space: String,
    pub bounding_volumes: Vec<String>,
    pub metadata_fields: Vec<String>,
}

impl MeshRepresentationSpec {
    pub fn v1() -> Self {
        Self {
            vertex_attributes: vec![
                "position: [f32; 3] (metres, local space)".into(),
                "normal: [f32; 3] (unit vector, area-weighted)".into(),
                "uv: [f32; 2] (primary texture channel)".into(),
                "tangent: optional [f32; 4] stream (xyz unit tangent, w handedness)".into(),
            ],
            vertex_stride_bytes: 32,
            index_formats: vec!["u16 (<= 65,535 vertices)".into(), "u32 (large meshes)".into()],
            supported_topologies: vec!["triangle_list (CCW outward)".into(), "triangle_strip".into()],
            tangent_policy: "Optional attribute stream computed via Lengyel Gram-Schmidt orthogonalization when PBR normal maps require tangents.".into(),
            uv_policy: "Finite primary UV0 channel with unit-range inspection via compute_uv_bounds().".into(),
            material_slot_model: "Named MaterialSlot table + contiguous SubmeshRange index slices (defaults to 1 slot covering full mesh).".into(),
            transform_space: "Local-space Transform (right-handed +Y up, -Z forward, metres, unit quaternion).".into(),
            bounding_volumes: vec!["Aabb (axis-aligned)".into(), "BoundingSphere (exact centroid radius)".into()],
            metadata_fields: vec![
                "mesh_id".into(),
                "label".into(),
                "generator_id".into(),
                "generator_version".into(),
                "seed".into(),
                "topology".into(),
                "index_format".into(),
                "estimated_gpu_bytes".into(),
            ],
        }
    }
}
