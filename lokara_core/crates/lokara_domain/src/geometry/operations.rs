//! Phase 5.2 — Deterministic Procedural Mesh Operations.
//!
//! Covers all 12 Phase 5.2 items alongside existing primitives in `geometry/mod.rs`:
//! terrain grid generation, midpoint subdivision, deterministic vertex-clustering
//! simplification, compatible mesh merging with material/submesh preservation,
//! splitting by material slot or spatial region, and index/degenerate validation.

use super::{MaterialSlot, MeshBuffer, SubmeshRange, TriangleTopology, Vertex};
use crate::math::Aabb;
use glam::Vec3;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};
use thiserror::Error;

/// Errors returned by mesh operations (`5.2`).
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum MeshOperationError {
    #[error("cannot merge empty mesh list")]
    EmptyMergeInput,
    #[error("incompatible triangle topology: expected {expected:?}, got {actual:?}")]
    IncompatibleTopology {
        expected: TriangleTopology,
        actual: TriangleTopology,
    },
    #[error("incompatible tangent attribute presence across meshes being merged")]
    IncompatibleTangents,
    #[error("simplify cell_size_m must be finite and > 0")]
    InvalidCellSize,
    #[error("terrain grid resolution must be >= 1")]
    InvalidGridResolution,
}

/// Detailed index & degenerate triangle diagnostics (`5.2.12`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeshIndexValidationReport {
    pub vertex_count: usize,
    pub index_count: usize,
    pub triangle_count: usize,
    pub out_of_bounds_indices: usize,
    pub degenerate_index_triangles: usize,
    pub zero_area_triangles: usize,
    pub duplicate_triangles: usize,
    pub unused_vertices: usize,
    pub valid: bool,
    pub summary: String,
}

/// Validates indices, degenerate triangles, duplicate faces & unused vertices (`5.2.12`).
pub fn validate_indices_and_degenerates(mesh: &MeshBuffer) -> MeshIndexValidationReport {
    let tris = mesh.topology.decode_triangles(&mesh.indices);
    let mut oob = 0usize;
    let mut deg_idx = 0usize;
    let mut zero_area = 0usize;
    let mut dup = 0usize;
    let mut used = vec![false; mesh.vertices.len()];
    let mut seen_tris: BTreeSet<[u32; 3]> = BTreeSet::new();

    for tri in &tris {
        let mut tri_valid = true;
        for &idx in tri {
            if let Some(flag) = used.get_mut(idx as usize) {
                *flag = true;
            } else {
                oob += 1;
                tri_valid = false;
            }
        }
        if !tri_valid {
            continue;
        }
        if tri[0] == tri[1] || tri[1] == tri[2] || tri[2] == tri[0] {
            deg_idx += 1;
            continue;
        }
        let p0 = Vec3::from_array(mesh.vertices[tri[0] as usize].position);
        let p1 = Vec3::from_array(mesh.vertices[tri[1] as usize].position);
        let p2 = Vec3::from_array(mesh.vertices[tri[2] as usize].position);
        let area2 = (p1 - p0).cross(p2 - p0).length_squared();
        if !area2.is_finite() || area2 < 1e-12 {
            zero_area += 1;
            continue;
        }
        let mut key = *tri;
        key.sort_unstable();
        if !seen_tris.insert(key) {
            dup += 1;
        }
    }

    let unused_vertices = used.iter().filter(|&&u| !u).count();
    let valid = oob == 0 && deg_idx == 0 && zero_area == 0;
    let summary = format!(
        "tris={}, oob={}, deg_idx={}, zero_area={}, dup={}, unused_verts={}, valid={}",
        tris.len(),
        oob,
        deg_idx,
        zero_area,
        dup,
        unused_vertices,
        valid
    );

    MeshIndexValidationReport {
        vertex_count: mesh.vertices.len(),
        index_count: mesh.indices.len(),
        triangle_count: tris.len(),
        out_of_bounds_indices: oob,
        degenerate_index_triangles: deg_idx,
        zero_area_triangles: zero_area,
        duplicate_triangles: dup,
        unused_vertices,
        valid,
        summary,
    }
}

/// Generates a deterministic domain-level heightfield terrain grid (`5.2.6`).
/// Uses deterministic trigonometric octave layering so pure-domain tests and previews
/// require zero external noise crates or unsafe code.
pub fn generate_terrain_grid(
    width_m: f32,
    depth_m: f32,
    subdivisions_x: u32,
    subdivisions_z: u32,
    amplitude_m: f32,
    seed: u64,
) -> Result<MeshBuffer, MeshOperationError> {
    if subdivisions_x == 0 || subdivisions_z == 0 {
        return Err(MeshOperationError::InvalidGridResolution);
    }
    let sx = subdivisions_x;
    let sz = subdivisions_z;
    let phase_x = ((seed & 0xFFFF) as f32) * 0.017;
    let phase_z = (((seed >> 16) & 0xFFFF) as f32) * 0.019;

    let mut vertices = Vec::with_capacity(((sx + 1) * (sz + 1)) as usize);
    let mut indices = Vec::with_capacity((sx * sz * 6) as usize);

    for iz in 0..=sz {
        let v = iz as f32 / sz as f32;
        let z = (v - 0.5) * depth_m;
        for ix in 0..=sx {
            let u = ix as f32 / sx as f32;
            let x = (u - 0.5) * width_m;
            let h1 = (u * std::f32::consts::TAU * 1.5 + phase_x).sin()
                * (v * std::f32::consts::TAU * 1.5 + phase_z).cos();
            let h2 = 0.4
                * (u * std::f32::consts::TAU * 3.0 - phase_z).cos()
                * (v * std::f32::consts::TAU * 3.0 + phase_x).sin();
            let y = (h1 + h2) * amplitude_m;
            vertices.push(Vertex {
                position: [x, y, z],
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

    let mut mesh = MeshBuffer::new("terrain.grid.v1", "terrain_default", vertices, indices);
    mesh.seed = seed;
    mesh.label = format!("Terrain Grid {sx}x{sz}");
    mesh.recalculate_normals();
    Ok(mesh)
}

/// Performs deterministic 1-to-4 midpoint triangle subdivision (`5.2.8`).
/// Preserves per-edge vertex sharing, material slots, submesh slices, and metadata.
pub fn subdivide_mesh(mesh: &MeshBuffer) -> MeshBuffer {
    let mut base = mesh.clone();
    base.ensure_default_slots_and_submeshes();

    let mut vertices = base.vertices.clone();
    let mut edge_midpoints: BTreeMap<(u32, u32), u32> = BTreeMap::new();
    let mut get_midpoint = |a: u32, b: u32, verts: &mut Vec<Vertex>| -> u32 {
        let key = if a < b { (a, b) } else { (b, a) };
        if let Some(&idx) = edge_midpoints.get(&key) {
            return idx;
        }
        let va = verts[a as usize];
        let vb = verts[b as usize];
        let pos = [
            (va.position[0] + vb.position[0]) * 0.5,
            (va.position[1] + vb.position[1]) * 0.5,
            (va.position[2] + vb.position[2]) * 0.5,
        ];
        let n_sum = Vec3::from_array(va.normal) + Vec3::from_array(vb.normal);
        let normal = if n_sum.length_squared() > 1e-12 {
            n_sum.normalize().to_array()
        } else {
            [0.0, 1.0, 0.0]
        };
        let uv = [(va.uv[0] + vb.uv[0]) * 0.5, (va.uv[1] + vb.uv[1]) * 0.5];
        let new_idx = verts.len() as u32;
        verts.push(Vertex {
            position: pos,
            normal,
            uv,
        });
        edge_midpoints.insert(key, new_idx);
        new_idx
    };

    let mut new_indices = Vec::new();
    let mut new_submeshes = Vec::new();

    for sm in &base.submeshes {
        let start = sm.index_offset as usize;
        let end = (sm.index_offset.saturating_add(sm.index_count) as usize).min(base.indices.len());
        let slice = &base.indices[start..end];
        let tris = base.topology.decode_triangles(slice);
        let sm_out_start = new_indices.len() as u32;

        for [i0, i1, i2] in tris {
            if i0 as usize >= vertices.len()
                || i1 as usize >= vertices.len()
                || i2 as usize >= vertices.len()
            {
                continue;
            }
            let m01 = get_midpoint(i0, i1, &mut vertices);
            let m12 = get_midpoint(i1, i2, &mut vertices);
            let m20 = get_midpoint(i2, i0, &mut vertices);
            new_indices.extend_from_slice(&[
                i0, m01, m20, // corner 0
                m01, i1, m12, // corner 1
                m20, m12, i2, // corner 2
                m01, m12, m20, // center
            ]);
        }

        let sm_out_count = new_indices.len() as u32 - sm_out_start;
        if sm_out_count > 0 {
            new_submeshes.push(SubmeshRange {
                material_slot_index: sm.material_slot_index,
                index_offset: sm_out_start,
                index_count: sm_out_count,
            });
        }
    }

    let mut out = MeshBuffer {
        generator_id: base.generator_id,
        vertices,
        indices: new_indices,
        material_slot: base.material_slot,
        tangents: Vec::new(),
        topology: TriangleTopology::TriangleList,
        material_slots: base.material_slots,
        submeshes: new_submeshes,
        local_transform: base.local_transform,
        generator_version: base.generator_version,
        seed: base.seed,
        label: base.label,
    };
    out.recalculate_normals();
    out
}

/// Simplifies a mesh deterministically via uniform 3D spatial vertex clustering (`5.2.9`).
/// Collapses vertices within the same `cell_size_m` voxel, drops degenerate faces,
/// recalculates normals, and preserves material slots & submeshes.
pub fn simplify_mesh_cluster(
    mesh: &MeshBuffer,
    cell_size_m: f32,
) -> Result<MeshBuffer, MeshOperationError> {
    if !cell_size_m.is_finite() || cell_size_m <= 0.0 {
        return Err(MeshOperationError::InvalidCellSize);
    }
    let mut base = mesh.clone();
    base.ensure_default_slots_and_submeshes();

    let inv = 1.0 / cell_size_m;
    let mut clusters: BTreeMap<[i64; 3], (Vec3, Vec3, [f32; 2], usize)> = BTreeMap::new();
    let mut remap_key: Vec<[i64; 3]> = Vec::with_capacity(base.vertices.len());

    for v in &base.vertices {
        let key = [
            (v.position[0] * inv).floor() as i64,
            (v.position[1] * inv).floor() as i64,
            (v.position[2] * inv).floor() as i64,
        ];
        let entry = clusters
            .entry(key)
            .or_insert((Vec3::ZERO, Vec3::ZERO, [0.0, 0.0], 0));
        entry.0 += Vec3::from_array(v.position);
        entry.1 += Vec3::from_array(v.normal);
        entry.2[0] += v.uv[0];
        entry.2[1] += v.uv[1];
        entry.3 += 1;
        remap_key.push(key);
    }

    let mut key_to_idx: BTreeMap<[i64; 3], u32> = BTreeMap::new();
    let mut new_verts = Vec::with_capacity(clusters.len());
    for (key, (p_sum, n_sum, uv_sum, count)) in clusters {
        let inv_c = 1.0 / count as f32;
        let normal = if n_sum.length_squared() > 1e-12 {
            n_sum.normalize().to_array()
        } else {
            [0.0, 1.0, 0.0]
        };
        let idx = new_verts.len() as u32;
        key_to_idx.insert(key, idx);
        new_verts.push(Vertex {
            position: (p_sum * inv_c).to_array(),
            normal,
            uv: [uv_sum[0] * inv_c, uv_sum[1] * inv_c],
        });
    }

    let mut new_indices = Vec::new();
    let mut new_submeshes = Vec::new();

    for sm in &base.submeshes {
        let start = sm.index_offset as usize;
        let end = (sm.index_offset.saturating_add(sm.index_count) as usize).min(base.indices.len());
        let tris = base.topology.decode_triangles(&base.indices[start..end]);
        let sm_start = new_indices.len() as u32;
        for [i0, i1, i2] in tris {
            let (Some(k0), Some(k1), Some(k2)) = (
                remap_key.get(i0 as usize),
                remap_key.get(i1 as usize),
                remap_key.get(i2 as usize),
            ) else {
                continue;
            };
            let (n0, n1, n2) = (key_to_idx[k0], key_to_idx[k1], key_to_idx[k2]);
            if n0 == n1 || n1 == n2 || n2 == n0 {
                continue;
            }
            new_indices.extend_from_slice(&[n0, n1, n2]);
        }
        let count = new_indices.len() as u32 - sm_start;
        if count > 0 {
            new_submeshes.push(SubmeshRange {
                material_slot_index: sm.material_slot_index,
                index_offset: sm_start,
                index_count: count,
            });
        }
    }

    let mut out = MeshBuffer {
        generator_id: base.generator_id,
        vertices: new_verts,
        indices: new_indices,
        material_slot: base.material_slot,
        tangents: Vec::new(),
        topology: TriangleTopology::TriangleList,
        material_slots: base.material_slots,
        submeshes: new_submeshes,
        local_transform: base.local_transform,
        generator_version: base.generator_version,
        seed: base.seed,
        label: base.label,
    };
    out.recalculate_normals();
    Ok(out)
}

/// Merges compatible meshes while preserving distinct material slots & submesh ranges (`5.2.10`).
pub fn merge_compatible_meshes(
    generator_id: &str,
    meshes: &[MeshBuffer],
) -> Result<MeshBuffer, MeshOperationError> {
    let first = meshes.first().ok_or(MeshOperationError::EmptyMergeInput)?;
    let expected_topo = first.topology;
    let first_has_tan = !first.tangents.is_empty();

    for m in meshes.iter().skip(1) {
        if m.topology != expected_topo {
            return Err(MeshOperationError::IncompatibleTopology {
                expected: expected_topo,
                actual: m.topology,
            });
        }
        if (!m.tangents.is_empty()) != first_has_tan {
            return Err(MeshOperationError::IncompatibleTangents);
        }
    }

    let mut vertices = Vec::new();
    let mut tangents = Vec::new();
    let mut indices = Vec::new();
    let mut material_slots: Vec<MaterialSlot> = Vec::new();
    let mut slot_lookup: BTreeMap<String, usize> = BTreeMap::new();
    let mut submeshes: Vec<SubmeshRange> = Vec::new();

    for m in meshes {
        let mut owned = m.clone();
        owned.ensure_default_slots_and_submeshes();
        let vert_offset = vertices.len() as u32;
        let idx_offset = indices.len() as u32;
        vertices.extend_from_slice(&owned.vertices);
        if first_has_tan {
            tangents.extend_from_slice(&owned.tangents);
        }
        indices.extend(owned.indices.iter().map(|i| i + vert_offset));

        let mut local_to_global = Vec::with_capacity(owned.material_slots.len());
        for slot in &owned.material_slots {
            let g_idx = *slot_lookup.entry(slot.slot_id.clone()).or_insert_with(|| {
                let assigned = material_slots.len();
                material_slots.push(slot.clone());
                assigned
            });
            local_to_global.push(g_idx);
        }

        for sm in &owned.submeshes {
            let mapped = local_to_global
                .get(sm.material_slot_index)
                .copied()
                .unwrap_or(0);
            submeshes.push(SubmeshRange {
                material_slot_index: mapped,
                index_offset: idx_offset + sm.index_offset,
                index_count: sm.index_count,
            });
        }
    }

    let primary_slot = material_slots
        .first()
        .map(|s| s.slot_id.clone())
        .unwrap_or_else(|| "default_matte".into());

    Ok(MeshBuffer {
        generator_id: generator_id.to_string(),
        vertices,
        indices,
        material_slot: primary_slot,
        tangents,
        topology: expected_topo,
        material_slots,
        submeshes,
        label: generator_id.to_string(),
        ..MeshBuffer::default()
    })
}

/// Splits a mesh into one compacted `MeshBuffer` per material slot (`5.2.11`).
pub fn split_mesh_by_material(mesh: &MeshBuffer) -> BTreeMap<String, MeshBuffer> {
    let mut base = mesh.clone();
    base.ensure_default_slots_and_submeshes();

    let mut groups: BTreeMap<String, Vec<[u32; 3]>> = BTreeMap::new();
    for sm in &base.submeshes {
        let slot_id = base
            .material_slots
            .get(sm.material_slot_index)
            .map(|s| s.slot_id.clone())
            .unwrap_or_else(|| base.material_slot.clone());
        let start = sm.index_offset as usize;
        let end = (sm.index_offset.saturating_add(sm.index_count) as usize).min(base.indices.len());
        let tris = base.topology.decode_triangles(&base.indices[start..end]);
        groups.entry(slot_id).or_default().extend(tris);
    }

    let mut out = BTreeMap::new();
    for (slot_id, tris) in groups {
        out.insert(slot_id.clone(), compact_triangles(&base, &slot_id, &tris));
    }
    out
}

/// Splits a mesh into `(inside_region, outside_region)` using triangle centroids vs an `Aabb` (`5.2.11`).
pub fn split_mesh_by_region(mesh: &MeshBuffer, region: &Aabb) -> (MeshBuffer, MeshBuffer) {
    let mut inside_tris = Vec::new();
    let mut outside_tris = Vec::new();

    for tri in mesh.topology.decode_triangles(&mesh.indices) {
        let (Some(v0), Some(v1), Some(v2)) = (
            mesh.vertices.get(tri[0] as usize),
            mesh.vertices.get(tri[1] as usize),
            mesh.vertices.get(tri[2] as usize),
        ) else {
            continue;
        };
        let c = (Vec3::from_array(v0.position)
            + Vec3::from_array(v1.position)
            + Vec3::from_array(v2.position))
            / 3.0;
        let in_box = c.x >= region.min[0]
            && c.x <= region.max[0]
            && c.y >= region.min[1]
            && c.y <= region.max[1]
            && c.z >= region.min[2]
            && c.z <= region.max[2];
        if in_box {
            inside_tris.push(tri);
        } else {
            outside_tris.push(tri);
        }
    }

    (
        compact_triangles(mesh, &mesh.material_slot, &inside_tris),
        compact_triangles(mesh, &mesh.material_slot, &outside_tris),
    )
}

fn compact_triangles(base: &MeshBuffer, slot_id: &str, tris: &[[u32; 3]]) -> MeshBuffer {
    let mut remap: BTreeMap<u32, u32> = BTreeMap::new();
    let mut vertices = Vec::new();
    let mut tangents = Vec::new();
    let mut indices = Vec::with_capacity(tris.len() * 3);
    let copy_tan = base.tangents.len() == base.vertices.len() && !base.tangents.is_empty();

    for tri in tris {
        for &old in tri {
            let new_idx = *remap.entry(old).or_insert_with(|| {
                let assigned = vertices.len() as u32;
                vertices.push(base.vertices[old as usize]);
                if copy_tan {
                    tangents.push(base.tangents[old as usize]);
                }
                assigned
            });
            indices.push(new_idx);
        }
    }

    let mut out = MeshBuffer::new(&base.generator_id, slot_id, vertices, indices);
    out.tangents = tangents;
    out.seed = base.seed;
    out.label = format!("{}:{slot_id}", base.label);
    out.generator_version = base.generator_version.clone();
    out
}

/// Phase 5.2 capability contract DTO returned across C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeshOperationsSpec {
    pub primitives: Vec<String>,
    pub operations: Vec<String>,
    pub subdivision_method: String,
    pub simplification_method: String,
    pub split_modes: Vec<String>,
    pub validation_checks: Vec<String>,
}

impl MeshOperationsSpec {
    pub fn v1() -> Self {
        Self {
            primitives: vec![
                "generate_cube".into(),
                "generate_uv_sphere".into(),
                "generate_plane".into(),
                "generate_cylinder".into(),
                "generate_cone".into(),
                "generate_terrain_grid".into(),
            ],
            operations: vec![
                "recalculate_normals".into(),
                "subdivide_mesh".into(),
                "simplify_mesh_cluster".into(),
                "merge_compatible_meshes".into(),
                "split_mesh_by_material".into(),
                "split_mesh_by_region".into(),
                "validate_indices_and_degenerates".into(),
            ],
            subdivision_method: "Deterministic 1-to-4 midpoint edge-cached subdivision (BTreeMap edge keys).".into(),
            simplification_method: "Deterministic uniform 3D spatial vertex clustering with degenerate triangle culling.".into(),
            split_modes: vec![
                "by_material (compacted MeshBuffer per MaterialSlot)".into(),
                "by_region (triangle-centroid Aabb inside/outside partition)".into(),
            ],
            validation_checks: vec![
                "out_of_bounds_indices".into(),
                "degenerate_index_triangles".into(),
                "zero_area_triangles".into(),
                "duplicate_triangles".into(),
                "unused_vertices".into(),
            ],
        }
    }
}
