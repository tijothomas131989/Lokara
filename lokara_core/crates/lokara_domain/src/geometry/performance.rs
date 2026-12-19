//! Phase 5.4 — Procedural Geometry Performance (Batching, Instancing, LODs, Cache Limits & Benchmarks).
//!
//! Completes Phase 5 — Procedural Geometry Core (`5.1`–`5.4`), including deterministic
//! seed-reproducibility verification for a small scene of primitives and a terrain grid.

use super::{
    estimate_mesh_gpu_bytes, simplify_mesh_cluster, GeneratorContext, GeneratorParams,
    GeneratorRegistry, MeshBuffer, SafeGeneratorCache, Vertex,
};
use crate::math::{mat4_from_trs, Transform};
use glam::{Quat, Vec3};
use serde::{Deserialize, Serialize};
use std::time::Instant;

/// Single placed instance of a reusable procedural mesh (`5.4.1` / `5.4.2`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshInstanceItem {
    pub object_id: String,
    pub transform: Transform,
    pub tint_rgba: [f32; 4],
}

/// CPU-batched static mesh combining multiple placed instances into one draw call (`5.4.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct StaticBatchGroup {
    pub generator_id: String,
    pub material_slot: String,
    pub instance_count: usize,
    pub mesh: MeshBuffer,
}

/// GPU instancing buffer layout descriptor (`5.4.2`).
pub const INSTANCE_STRIDE_BYTES: usize = 16 * 4 + 4 * 4; // Mat4 (64B) + RGBA tint (16B) = 80B

/// Compact instanced payload ready for Filament / wgpu GPU instancing (`5.4.2`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GpuInstanceBatch {
    pub mesh_key: String,
    pub material_slot: String,
    pub instance_count: usize,
    pub prototype_vertex_bytes: usize,
    pub instance_buffer_bytes: usize,
    pub model_matrices: Vec<[f32; 16]>,
    pub tints_rgba: Vec<[f32; 4]>,
    /// Ratio of memory saved versus duplicating the prototype mesh per instance.
    pub memory_savings_ratio: f32,
}

/// One level-of-detail entry in a mesh LOD chain (`5.4.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshLodLevel {
    pub lod_index: usize,
    pub screen_coverage_threshold: f32,
    pub cell_size_m: f32,
    pub vertex_count: usize,
    pub triangle_count: usize,
    pub reduction_ratio: f32,
    pub mesh: MeshBuffer,
}

/// Multi-level deterministic LOD chain (`5.4.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MeshLodChain {
    pub source_generator_id: String,
    pub levels: Vec<MeshLodLevel>,
}

/// RAM-tier-aware bounded mesh cache policy (`5.4.4`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MeshCacheLimits {
    pub ram_tier_label: String,
    pub max_entries: usize,
    pub max_bytes: usize,
}

impl MeshCacheLimits {
    /// Selects bounded cache limits proportional to available device RAM (`5.4.4`).
    pub fn for_available_ram_mb(avail_ram_mb: u64) -> Self {
        if avail_ram_mb <= 3072 {
            Self {
                ram_tier_label: "low_ram".into(),
                max_entries: 32,
                max_bytes: 16 * 1024 * 1024, // 16 MiB
            }
        } else if avail_ram_mb <= 6144 {
            Self {
                ram_tier_label: "balanced".into(),
                max_entries: 96,
                max_bytes: 48 * 1024 * 1024, // 48 MiB
            }
        } else {
            Self {
                ram_tier_label: "high_ram".into(),
                max_entries: 192,
                max_bytes: 96 * 1024 * 1024, // 96 MiB
            }
        }
    }

    pub fn create_cache(&self) -> SafeGeneratorCache {
        SafeGeneratorCache::new(self.max_entries, self.max_bytes)
    }
}

/// Live measurement & Phase 5 acceptance report returned over C-ABI FFI (`5.4.5`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeometryPerfReport {
    pub seed: u64,
    pub primitives_tested: usize,
    pub terrain_triangles: usize,
    pub batch_instance_count: usize,
    pub draw_calls_saved: usize,
    pub instanced_buffer_bytes: usize,
    pub instanced_memory_savings_ratio: f32,
    pub lod_triangle_counts: Vec<usize>,
    pub cache_limits: MeshCacheLimits,
    pub generation_time_us: u64,
    pub estimated_peak_bytes: usize,
    pub reproducible_from_seed: bool,
    pub summary: String,
}

/// Combines repeated placements of `prototype` into a single static draw-call mesh (`5.4.1`).
pub fn batch_repeated_geometry(
    batch_id: &str,
    prototype: &MeshBuffer,
    instances: &[MeshInstanceItem],
) -> StaticBatchGroup {
    let mut vertices = Vec::with_capacity(prototype.vertices.len() * instances.len());
    let mut indices = Vec::with_capacity(prototype.indices.len() * instances.len());

    for inst in instances {
        let base = vertices.len() as u32;
        let mat = mat4_from_trs(
            Vec3::from_array(inst.transform.position),
            Quat::from_array(inst.transform.rotation_xyzw),
            Vec3::from_array(inst.transform.scale),
        );
        let normal_mat = mat.inverse().transpose();
        for v in &prototype.vertices {
            let p = mat.transform_point3(Vec3::from_array(v.position));
            let n_raw = normal_mat.transform_vector3(Vec3::from_array(v.normal));
            let n = if n_raw.length_squared() > 1e-12 && n_raw.is_finite() {
                n_raw.normalize()
            } else {
                Vec3::Y
            };
            vertices.push(Vertex {
                position: p.to_array(),
                normal: n.to_array(),
                uv: v.uv,
            });
        }
        indices.extend(prototype.indices.iter().map(|i| base + i));
    }

    let mut mesh = MeshBuffer::new(batch_id, &prototype.material_slot, vertices, indices);
    mesh.seed = prototype.seed;
    mesh.label = format!("StaticBatch({}x)", instances.len());
    StaticBatchGroup {
        generator_id: batch_id.to_string(),
        material_slot: prototype.material_slot.clone(),
        instance_count: instances.len(),
        mesh,
    }
}

/// Builds a compact GPU instancing payload keeping only one prototype mesh in VRAM (`5.4.2`).
pub fn build_gpu_instance_batch(
    mesh_key: &str,
    prototype: &MeshBuffer,
    instances: &[MeshInstanceItem],
) -> GpuInstanceBatch {
    let mut model_matrices = Vec::with_capacity(instances.len());
    let mut tints_rgba = Vec::with_capacity(instances.len());
    for inst in instances {
        let mat = mat4_from_trs(
            Vec3::from_array(inst.transform.position),
            Quat::from_array(inst.transform.rotation_xyzw),
            Vec3::from_array(inst.transform.scale),
        );
        model_matrices.push(mat.to_cols_array());
        tints_rgba.push(inst.tint_rgba);
    }
    let proto_bytes = estimate_mesh_gpu_bytes(prototype);
    let inst_bytes = instances.len() * INSTANCE_STRIDE_BYTES;
    let duplicated_bytes = proto_bytes.saturating_mul(instances.len());
    let instanced_total = proto_bytes.saturating_add(inst_bytes);
    let savings = if duplicated_bytes > 0 && duplicated_bytes > instanced_total {
        1.0 - (instanced_total as f32 / duplicated_bytes as f32)
    } else {
        0.0
    };

    GpuInstanceBatch {
        mesh_key: mesh_key.to_string(),
        material_slot: prototype.material_slot.clone(),
        instance_count: instances.len(),
        prototype_vertex_bytes: proto_bytes,
        instance_buffer_bytes: inst_bytes,
        model_matrices,
        tints_rgba,
        memory_savings_ratio: savings,
    }
}

/// Generates a deterministic LOD chain (`LOD0` original + clustered simplifications) (`5.4.3`).
pub fn generate_mesh_lod_chain(
    base_mesh: &MeshBuffer,
    lod_count: usize,
    base_cell_size_m: f32,
) -> MeshLodChain {
    let count = lod_count.max(1);
    let base_tris = base_mesh.indices.len() / 3;
    let mut levels = Vec::with_capacity(count);
    levels.push(MeshLodLevel {
        lod_index: 0,
        screen_coverage_threshold: 1.0,
        cell_size_m: 0.0,
        vertex_count: base_mesh.vertices.len(),
        triangle_count: base_tris,
        reduction_ratio: 1.0,
        mesh: base_mesh.clone(),
    });

    let mut cell = base_cell_size_m.max(0.05);
    for idx in 1..count {
        let simplified =
            simplify_mesh_cluster(base_mesh, cell).unwrap_or_else(|_| base_mesh.clone());
        let tris = simplified.indices.len() / 3;
        let ratio = if base_tris > 0 {
            tris as f32 / base_tris as f32
        } else {
            1.0
        };
        levels.push(MeshLodLevel {
            lod_index: idx,
            screen_coverage_threshold: 0.5_f32.powi(idx as i32),
            cell_size_m: cell,
            vertex_count: simplified.vertices.len(),
            triangle_count: tris,
            reduction_ratio: ratio,
            mesh: simplified,
        });
        cell *= 2.0;
    }

    MeshLodChain {
        source_generator_id: base_mesh.generator_id.clone(),
        levels,
    }
}

/// Runs the Phase 5.4 performance benchmark & Phase 5 seed-reproducibility acceptance test (`5.4.5`).
pub fn run_geometry_performance_benchmark(seed: u64, avail_ram_mb: u64) -> GeometryPerfReport {
    let start = Instant::now();
    let reg = GeneratorRegistry::with_builtins();
    let ctx = GeneratorContext::default();
    let limits = MeshCacheLimits::for_available_ram_mb(avail_ram_mb);
    let mut cache = limits.create_cache();

    let terrain_params = GeneratorParams::with_seed(seed)
        .set("width_m", 32.0)
        .set("depth_m", 32.0)
        .set("subdivisions_x", 24.0)
        .set("subdivisions_z", 24.0)
        .set("amplitude_m", 4.0);
    let terrain_run1 = reg
        .execute_cached(
            "terrain.grid.v1",
            &terrain_params,
            &ctx,
            Some(&mut cache),
            &mut |_| {},
        )
        .expect("terrain.grid.v1 should succeed");
    // Re-generate without cache to prove strict seed reproducibility (Phase 5 Acceptance).
    let terrain_run2 = reg
        .execute_cached("terrain.grid.v1", &terrain_params, &ctx, None, &mut |_| {})
        .expect("terrain.grid.v1 rerun should succeed");
    let reproducible = terrain_run1.mesh.vertices == terrain_run2.mesh.vertices
        && terrain_run1.mesh.indices == terrain_run2.mesh.indices;

    let cube = reg
        .execute_cached(
            "primitive.cube.v1",
            &GeneratorParams::with_seed(seed).set("size_m", 1.2),
            &ctx,
            Some(&mut cache),
            &mut |_| {},
        )
        .expect("cube should succeed");
    let sphere = reg
        .execute_cached(
            "primitive.sphere.v1",
            &GeneratorParams::with_seed(seed)
                .set("radius_m", 1.0)
                .set("rings", 10.0)
                .set("sectors", 14.0),
            &ctx,
            Some(&mut cache),
            &mut |_| {},
        )
        .expect("sphere should succeed");

    // 16 repeated placements for static batching & GPU instancing comparison
    let instances: Vec<MeshInstanceItem> = (0..16)
        .map(|i| {
            let x = (i % 4) as f32 * 4.0 - 6.0;
            let z = (i / 4) as f32 * 4.0 - 6.0;
            MeshInstanceItem {
                object_id: format!("inst_{i}"),
                transform: Transform {
                    position: [x, 0.0, z],
                    ..Default::default()
                },
                tint_rgba: [1.0, 1.0, 1.0, 1.0],
            }
        })
        .collect();

    let batch = batch_repeated_geometry("batch.rocks.v1", &sphere.mesh, &instances);
    let instanced = build_gpu_instance_batch("sphere_lod0", &sphere.mesh, &instances);
    let lods = generate_mesh_lod_chain(&terrain_run1.mesh, 3, 2.0);
    let lod_triangle_counts: Vec<usize> = lods.levels.iter().map(|l| l.triangle_count).collect();
    let elapsed_us = start.elapsed().as_micros() as u64;
    let peak_bytes = terrain_run1.memory_estimate.estimated_peak_bytes
        + estimate_mesh_gpu_bytes(&batch.mesh)
        + estimate_mesh_gpu_bytes(&cube.mesh);

    let summary = format!(
        "5.4 perf ok: terrain={} tris, batch={}x (saved {} calls), instanced savings={:.0}%, LODs={:?}, seed_reproducible={}, {} us.",
        terrain_run1.metadata.triangle_count,
        batch.instance_count,
        batch.instance_count.saturating_sub(1),
        instanced.memory_savings_ratio * 100.0,
        lod_triangle_counts,
        reproducible,
        elapsed_us
    );

    GeometryPerfReport {
        seed,
        primitives_tested: 2,
        terrain_triangles: terrain_run1.metadata.triangle_count,
        batch_instance_count: batch.instance_count,
        draw_calls_saved: batch.instance_count.saturating_sub(1),
        instanced_buffer_bytes: instanced.instance_buffer_bytes,
        instanced_memory_savings_ratio: instanced.memory_savings_ratio,
        lod_triangle_counts,
        cache_limits: limits,
        generation_time_us: elapsed_us,
        estimated_peak_bytes: peak_bytes,
        reproducible_from_seed: reproducible,
        summary,
    }
}
