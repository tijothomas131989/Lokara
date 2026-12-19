//! Phase 5.3 — Deterministic Procedural Generator Framework.
//!
//! Defines the `ProceduralMeshGenerator` trait, parameter schemas & strict range
//! validation, deterministic seed derivation, output metadata, cancellation tokens,
//! progress events, memory estimates, built-in generator registry, and a bounded
//! safe output cache.

use super::{
    estimate_mesh_gpu_bytes, generate_cone, generate_cube, generate_cylinder, generate_plane,
    generate_terrain_grid, generate_uv_sphere, MeshBuffer, MeshMetadata,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, VecDeque};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Instant;
use thiserror::Error;

/// Scalar parameter value type (`5.3.2`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ParamValueType {
    Float,
    Integer,
}

/// Self-describing parameter constraint for a procedural generator (`5.3.2` / `5.3.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeneratorParamSchema {
    pub name: String,
    pub label: String,
    pub value_type: ParamValueType,
    pub unit: String,
    pub default_value: f64,
    pub min_value: f64,
    pub max_value: f64,
    pub description: String,
}

/// Static descriptor exposed by every registered generator (`5.3.1` / `5.3.9`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeneratorDescriptor {
    pub generator_id: String,
    pub version: String,
    pub display_name: String,
    pub category: String,
    pub parameters: Vec<GeneratorParamSchema>,
}

/// Deterministic seed input with splitmix64 sub-stream derivation (`5.3.4`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeneratorSeed {
    pub seed: u64,
    pub stream_salt: u64,
}

impl GeneratorSeed {
    pub fn new(seed: u64) -> Self {
        Self {
            seed,
            stream_salt: 0,
        }
    }

    pub fn derive_sub_seed(self, salt: u64) -> u64 {
        let mut z = self
            .seed
            .wrapping_add(self.stream_salt.rotate_left(17))
            .wrapping_add(salt.wrapping_add(0x9E37_79B9_7F4A_7C15));
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }
}

/// Parameter bundle passed to a generator invocation (`5.3.2`–`5.3.4`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeneratorParams {
    pub seed: GeneratorSeed,
    #[serde(default)]
    pub values: BTreeMap<String, f64>,
}

impl GeneratorParams {
    pub fn with_seed(seed: u64) -> Self {
        Self {
            seed: GeneratorSeed::new(seed),
            values: BTreeMap::new(),
        }
    }

    pub fn set(mut self, key: impl Into<String>, value: f64) -> Self {
        self.values.insert(key.into(), value);
        self
    }

    pub fn get_f32(&self, key: &str, fallback: f32) -> f32 {
        self.values.get(key).copied().unwrap_or(fallback as f64) as f32
    }

    pub fn get_u32(&self, key: &str, fallback: u32) -> u32 {
        self.values
            .get(key)
            .copied()
            .unwrap_or(fallback as f64)
            .round() as u32
    }

    /// Validates parameter names, finiteness, integer checks & ranges, returning normalized params.
    pub fn normalize_and_validate(
        &self,
        schema: &[GeneratorParamSchema],
    ) -> Result<GeneratorParams, GeneratorError> {
        let mut normalized = BTreeMap::new();
        for key in self.values.keys() {
            if !schema.iter().any(|p| p.name == *key) {
                return Err(GeneratorError::UnknownParameter { name: key.clone() });
            }
        }
        for spec in schema {
            let raw = self
                .values
                .get(&spec.name)
                .copied()
                .unwrap_or(spec.default_value);
            if !raw.is_finite() {
                return Err(GeneratorError::NonFiniteParameter {
                    name: spec.name.clone(),
                });
            }
            if raw < spec.min_value || raw > spec.max_value {
                return Err(GeneratorError::ParameterOutOfRange {
                    name: spec.name.clone(),
                    value: raw.to_string(),
                    min: spec.min_value.to_string(),
                    max: spec.max_value.to_string(),
                });
            }
            let val = match spec.value_type {
                ParamValueType::Float => raw,
                ParamValueType::Integer => {
                    if (raw - raw.round()).abs() > 1e-6 {
                        return Err(GeneratorError::ExpectedIntegerParameter {
                            name: spec.name.clone(),
                            value: raw.to_string(),
                        });
                    }
                    raw.round()
                }
            };
            normalized.insert(spec.name.clone(), val);
        }
        Ok(GeneratorParams {
            seed: self.seed,
            values: normalized,
        })
    }
}

/// Cooperative cancellation token checked before/during generation stages (`5.3.6`).
#[derive(Debug, Clone, Default)]
pub struct GeneratorCancelToken(Arc<AtomicBool>);

impl GeneratorCancelToken {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn cancel(&self) {
        self.0.store(true, Ordering::Relaxed);
    }

    pub fn is_cancelled(&self) -> bool {
        self.0.load(Ordering::Relaxed)
    }
}

/// Per-invocation runtime context carrying cancellation and memory guardrails (`5.3.6` / `5.3.8`).
#[derive(Debug, Clone)]
pub struct GeneratorContext {
    pub cancel_token: GeneratorCancelToken,
    pub max_peak_bytes: usize,
}

impl Default for GeneratorContext {
    fn default() -> Self {
        Self {
            cancel_token: GeneratorCancelToken::new(),
            max_peak_bytes: 32 * 1024 * 1024, // 32 MiB safe mobile single-mesh ceiling
        }
    }
}

/// Progress snapshot emitted during generator execution (`5.3.7`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeneratorProgress {
    pub generator_id: String,
    pub stage: String,
    pub fraction: f32,
    pub message: String,
}

/// Pre-flight memory footprint estimate (`5.3.8`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeneratorMemoryEstimate {
    pub estimated_vertices: usize,
    pub estimated_triangles: usize,
    pub estimated_vertex_bytes: usize,
    pub estimated_index_bytes: usize,
    pub estimated_peak_bytes: usize,
}

impl GeneratorMemoryEstimate {
    pub fn from_counts(vertices: usize, triangles: usize) -> Self {
        let vertex_bytes = vertices * 32;
        let index_bytes = triangles * 3 * if vertices <= u16::MAX as usize { 2 } else { 4 };
        // Peak accounts for temporary scratch allocations (~1.5x output buffer)
        let peak_bytes = (vertex_bytes + index_bytes) * 3 / 2;
        Self {
            estimated_vertices: vertices,
            estimated_triangles: triangles,
            estimated_vertex_bytes: vertex_bytes,
            estimated_index_bytes: index_bytes,
            estimated_peak_bytes: peak_bytes,
        }
    }
}

/// Validated generator output with metadata, memory estimate & cache status (`5.3.5`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GeneratorOutput {
    pub mesh: MeshBuffer,
    pub metadata: MeshMetadata,
    pub cache_key: String,
    pub cache_hit: bool,
    pub memory_estimate: GeneratorMemoryEstimate,
    pub generation_us: u64,
}

/// Structured errors for generator registry, schema validation, budgets & cancellation.
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum GeneratorError {
    #[error("unknown generator_id '{generator_id}'")]
    UnknownGenerator { generator_id: String },
    #[error("unknown parameter '{name}'")]
    UnknownParameter { name: String },
    #[error("parameter '{name}' must be finite")]
    NonFiniteParameter { name: String },
    #[error("parameter '{name}' value {value} is outside allowed range [{min}..={max}]")]
    ParameterOutOfRange {
        name: String,
        value: String,
        min: String,
        max: String,
    },
    #[error("parameter '{name}' expected an integer, got {value}")]
    ExpectedIntegerParameter { name: String, value: String },
    #[error("generation cancelled for '{generator_id}'")]
    Cancelled { generator_id: String },
    #[error("estimated peak memory ({estimated_bytes} B) exceeds budget ({budget_bytes} B)")]
    MemoryBudgetExceeded {
        estimated_bytes: usize,
        budget_bytes: usize,
    },
    #[error("generator '{generator_id}' failed: {reason}")]
    ExecutionFailed {
        generator_id: String,
        reason: String,
    },
}

/// Core interface implemented by every procedural mesh generator (`5.3.1`).
pub trait ProceduralMeshGenerator: Send + Sync {
    fn descriptor(&self) -> GeneratorDescriptor;
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate;
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError>;
}

/// Builds a canonical deterministic cache key across `(generator_id, version, seed, sorted params)`.
pub fn build_generator_cache_key(
    generator_id: &str,
    version: &str,
    normalized: &GeneratorParams,
) -> String {
    let mut parts = vec![
        format!("id={generator_id}"),
        format!("v={version}"),
        format!("s={}", normalized.seed.seed),
        format!("salt={}", normalized.seed.stream_salt),
    ];
    for (k, v) in &normalized.values {
        parts.push(format!("{k}={:.6}", v));
    }
    parts.join("|")
}

/// Bounded LRU-style safe output cache refusing invalid meshes (`5.3.10`).
#[derive(Debug)]
pub struct SafeGeneratorCache {
    max_entries: usize,
    max_bytes: usize,
    current_bytes: usize,
    order: VecDeque<String>,
    entries: BTreeMap<String, (MeshBuffer, MeshMetadata, usize)>,
}

impl SafeGeneratorCache {
    pub fn new(max_entries: usize, max_bytes: usize) -> Self {
        Self {
            max_entries: max_entries.max(1),
            max_bytes: max_bytes.max(1024),
            current_bytes: 0,
            order: VecDeque::new(),
            entries: BTreeMap::new(),
        }
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    pub fn current_bytes(&self) -> usize {
        self.current_bytes
    }

    pub fn get(&mut self, key: &str) -> Option<(MeshBuffer, MeshMetadata)> {
        let (mesh, meta, _) = self.entries.get(key)?;
        let out = (mesh.clone(), meta.clone());
        self.touch(key);
        Some(out)
    }

    /// Inserts only validated meshes fitting within `max_bytes`, evicting oldest entries as needed.
    pub fn insert(&mut self, key: String, mesh: MeshBuffer, meta: MeshMetadata) -> bool {
        if mesh.validate_representation().is_err() {
            return false;
        }
        let bytes = estimate_mesh_gpu_bytes(&mesh);
        if bytes > self.max_bytes {
            return false;
        }
        if let Some((_, _, old_bytes)) = self.entries.remove(&key) {
            self.current_bytes = self.current_bytes.saturating_sub(old_bytes);
            self.order.retain(|k| k != &key);
        }
        while (self.entries.len() >= self.max_entries
            || self.current_bytes.saturating_add(bytes) > self.max_bytes)
            && !self.order.is_empty()
        {
            if let Some(evict_key) = self.order.pop_front() {
                if let Some((_, _, evicted_bytes)) = self.entries.remove(&evict_key) {
                    self.current_bytes = self.current_bytes.saturating_sub(evicted_bytes);
                }
            }
        }
        self.current_bytes += bytes;
        self.order.push_back(key.clone());
        self.entries.insert(key, (mesh, meta, bytes));
        true
    }

    pub fn clear(&mut self) {
        self.entries.clear();
        self.order.clear();
        self.current_bytes = 0;
    }

    fn touch(&mut self, key: &str) {
        self.order.retain(|k| k != key);
        self.order.push_back(key.to_string());
    }
}

/// Deterministic registry holding all built-in and custom procedural mesh generators (`5.3.9`).
pub struct GeneratorRegistry {
    generators: BTreeMap<String, Box<dyn ProceduralMeshGenerator>>,
}

impl GeneratorRegistry {
    pub fn new() -> Self {
        Self {
            generators: BTreeMap::new(),
        }
    }

    pub fn with_builtins() -> Self {
        let mut reg = Self::new();
        reg.register(Box::new(CubeGenerator));
        reg.register(Box::new(SphereGenerator));
        reg.register(Box::new(PlaneGenerator));
        reg.register(Box::new(CylinderGenerator));
        reg.register(Box::new(ConeGenerator));
        reg.register(Box::new(TerrainGridGenerator));
        reg
    }

    pub fn register(&mut self, generator: Box<dyn ProceduralMeshGenerator>) {
        let desc = generator.descriptor();
        self.generators.insert(desc.generator_id, generator);
    }

    pub fn descriptors(&self) -> Vec<GeneratorDescriptor> {
        self.generators.values().map(|g| g.descriptor()).collect()
    }

    pub fn count(&self) -> usize {
        self.generators.len()
    }

    pub fn execute_cached(
        &self,
        generator_id: &str,
        raw_params: &GeneratorParams,
        ctx: &GeneratorContext,
        cache: Option<&mut SafeGeneratorCache>,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<GeneratorOutput, GeneratorError> {
        let start = Instant::now();
        let gen =
            self.generators
                .get(generator_id)
                .ok_or_else(|| GeneratorError::UnknownGenerator {
                    generator_id: generator_id.to_string(),
                })?;
        let desc = gen.descriptor();
        let normalized = raw_params.normalize_and_validate(&desc.parameters)?;
        let cache_key = build_generator_cache_key(&desc.generator_id, &desc.version, &normalized);
        let mem_est = gen.estimate_memory(&normalized);

        if ctx.cancel_token.is_cancelled() {
            return Err(GeneratorError::Cancelled {
                generator_id: desc.generator_id,
            });
        }
        if mem_est.estimated_peak_bytes > ctx.max_peak_bytes {
            return Err(GeneratorError::MemoryBudgetExceeded {
                estimated_bytes: mem_est.estimated_peak_bytes,
                budget_bytes: ctx.max_peak_bytes,
            });
        }

        if let Some(c) = cache {
            if let Some((mesh, metadata)) = c.get(&cache_key) {
                on_progress(GeneratorProgress {
                    generator_id: desc.generator_id.clone(),
                    stage: "cache_hit".into(),
                    fraction: 1.0,
                    message: "Returned validated mesh from safe generator cache.".into(),
                });
                return Ok(GeneratorOutput {
                    mesh,
                    metadata,
                    cache_key,
                    cache_hit: true,
                    memory_estimate: mem_est,
                    generation_us: start.elapsed().as_micros() as u64,
                });
            }
            let mesh = gen.generate_mesh(ctx, &normalized, on_progress)?;
            mesh.validate_representation()
                .map_err(|e| GeneratorError::ExecutionFailed {
                    generator_id: desc.generator_id.clone(),
                    reason: e.to_string(),
                })?;
            let metadata = mesh.metadata(&cache_key);
            let _ = c.insert(cache_key.clone(), mesh.clone(), metadata.clone());
            on_progress(GeneratorProgress {
                generator_id: desc.generator_id.clone(),
                stage: "complete".into(),
                fraction: 1.0,
                message: "Generated and cached validated mesh.".into(),
            });
            return Ok(GeneratorOutput {
                mesh,
                metadata,
                cache_key,
                cache_hit: false,
                memory_estimate: mem_est,
                generation_us: start.elapsed().as_micros() as u64,
            });
        }

        let mesh = gen.generate_mesh(ctx, &normalized, on_progress)?;
        mesh.validate_representation()
            .map_err(|e| GeneratorError::ExecutionFailed {
                generator_id: desc.generator_id.clone(),
                reason: e.to_string(),
            })?;
        let metadata = mesh.metadata(&cache_key);
        on_progress(GeneratorProgress {
            generator_id: desc.generator_id,
            stage: "complete".into(),
            fraction: 1.0,
            message: "Generated validated mesh.".into(),
        });
        Ok(GeneratorOutput {
            mesh,
            metadata,
            cache_key,
            cache_hit: false,
            memory_estimate: mem_est,
            generation_us: start.elapsed().as_micros() as u64,
        })
    }
}

impl Default for GeneratorRegistry {
    fn default() -> Self {
        Self::with_builtins()
    }
}

fn float_param(
    name: &str,
    label: &str,
    unit: &str,
    default_value: f64,
    min_value: f64,
    max_value: f64,
    description: &str,
) -> GeneratorParamSchema {
    GeneratorParamSchema {
        name: name.into(),
        label: label.into(),
        value_type: ParamValueType::Float,
        unit: unit.into(),
        default_value,
        min_value,
        max_value,
        description: description.into(),
    }
}

fn int_param(
    name: &str,
    label: &str,
    default_value: f64,
    min_value: f64,
    max_value: f64,
    description: &str,
) -> GeneratorParamSchema {
    GeneratorParamSchema {
        name: name.into(),
        label: label.into(),
        value_type: ParamValueType::Integer,
        unit: "count".into(),
        default_value,
        min_value,
        max_value,
        description: description.into(),
    }
}

fn check_cancel(id: &str, ctx: &GeneratorContext) -> Result<(), GeneratorError> {
    if ctx.cancel_token.is_cancelled() {
        Err(GeneratorError::Cancelled {
            generator_id: id.to_string(),
        })
    } else {
        Ok(())
    }
}

struct CubeGenerator;
impl ProceduralMeshGenerator for CubeGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "primitive.cube.v1".into(),
            version: "1.0.0".into(),
            display_name: "Cube".into(),
            category: "primitive".into(),
            parameters: vec![float_param(
                "size_m",
                "Size",
                "m",
                1.0,
                0.01,
                1000.0,
                "Edge length of the watertight cube.",
            )],
        }
    }
    fn estimate_memory(&self, _params: &GeneratorParams) -> GeneratorMemoryEstimate {
        GeneratorMemoryEstimate::from_counts(24, 12)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("primitive.cube.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "primitive.cube.v1".into(),
            stage: "build".into(),
            fraction: 0.5,
            message: "Building cube faces.".into(),
        });
        let mut m = generate_cube(params.get_f32("size_m", 1.0));
        m.seed = params.seed.seed;
        Ok(m)
    }
}

struct SphereGenerator;
impl ProceduralMeshGenerator for SphereGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "primitive.sphere.v1".into(),
            version: "1.0.0".into(),
            display_name: "UV Sphere".into(),
            category: "primitive".into(),
            parameters: vec![
                float_param(
                    "radius_m",
                    "Radius",
                    "m",
                    1.0,
                    0.01,
                    500.0,
                    "Sphere radius.",
                ),
                int_param("rings", "Rings", 12.0, 4.0, 128.0, "Latitude rings."),
                int_param("sectors", "Sectors", 16.0, 6.0, 256.0, "Longitude sectors."),
            ],
        }
    }
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate {
        let rings = params.get_u32("rings", 12) as usize;
        let sectors = params.get_u32("sectors", 16) as usize;
        let verts = 2 + rings.saturating_sub(1) * sectors;
        let tris = 2 * sectors + rings.saturating_sub(2) * sectors * 2;
        GeneratorMemoryEstimate::from_counts(verts, tris)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("primitive.sphere.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "primitive.sphere.v1".into(),
            stage: "build".into(),
            fraction: 0.5,
            message: "Generating UV sphere rings.".into(),
        });
        let mut m = generate_uv_sphere(
            params.get_f32("radius_m", 1.0),
            params.get_u32("rings", 12),
            params.get_u32("sectors", 16),
        );
        m.seed = params.seed.seed;
        Ok(m)
    }
}

struct PlaneGenerator;
impl ProceduralMeshGenerator for PlaneGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "primitive.plane.v1".into(),
            version: "1.0.0".into(),
            display_name: "Plane".into(),
            category: "primitive".into(),
            parameters: vec![
                float_param(
                    "width_m",
                    "Width",
                    "m",
                    4.0,
                    0.05,
                    5000.0,
                    "Extent along X.",
                ),
                float_param(
                    "depth_m",
                    "Depth",
                    "m",
                    4.0,
                    0.05,
                    5000.0,
                    "Extent along Z.",
                ),
                int_param(
                    "subdivisions_x",
                    "Subdivisions X",
                    4.0,
                    1.0,
                    256.0,
                    "Grid segments along X.",
                ),
                int_param(
                    "subdivisions_z",
                    "Subdivisions Z",
                    4.0,
                    1.0,
                    256.0,
                    "Grid segments along Z.",
                ),
            ],
        }
    }
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate {
        let sx = params.get_u32("subdivisions_x", 4) as usize;
        let sz = params.get_u32("subdivisions_z", 4) as usize;
        GeneratorMemoryEstimate::from_counts((sx + 1) * (sz + 1), sx * sz * 2)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("primitive.plane.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "primitive.plane.v1".into(),
            stage: "build".into(),
            fraction: 0.5,
            message: "Generating plane grid.".into(),
        });
        let mut m = generate_plane(
            params.get_f32("width_m", 4.0),
            params.get_f32("depth_m", 4.0),
            params.get_u32("subdivisions_x", 4),
            params.get_u32("subdivisions_z", 4),
        );
        m.seed = params.seed.seed;
        Ok(m)
    }
}

struct CylinderGenerator;
impl ProceduralMeshGenerator for CylinderGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "primitive.cylinder.v1".into(),
            version: "1.0.0".into(),
            display_name: "Cylinder".into(),
            category: "primitive".into(),
            parameters: vec![
                float_param(
                    "radius_m",
                    "Radius",
                    "m",
                    0.5,
                    0.01,
                    500.0,
                    "Cylinder radius.",
                ),
                float_param(
                    "height_m",
                    "Height",
                    "m",
                    2.0,
                    0.01,
                    500.0,
                    "Cylinder height along +Y.",
                ),
                int_param("segments", "Segments", 16.0, 6.0, 256.0, "Radial segments."),
            ],
        }
    }
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate {
        let seg = params.get_u32("segments", 16) as usize;
        GeneratorMemoryEstimate::from_counts(2 + seg * 2, seg * 4)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("primitive.cylinder.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "primitive.cylinder.v1".into(),
            stage: "build".into(),
            fraction: 0.5,
            message: "Generating cylinder caps and walls.".into(),
        });
        let mut m = generate_cylinder(
            params.get_f32("radius_m", 0.5),
            params.get_f32("height_m", 2.0),
            params.get_u32("segments", 16),
        );
        m.seed = params.seed.seed;
        Ok(m)
    }
}

struct ConeGenerator;
impl ProceduralMeshGenerator for ConeGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "primitive.cone.v1".into(),
            version: "1.0.0".into(),
            display_name: "Cone".into(),
            category: "primitive".into(),
            parameters: vec![
                float_param("radius_m", "Radius", "m", 0.5, 0.01, 500.0, "Base radius."),
                float_param(
                    "height_m",
                    "Height",
                    "m",
                    2.0,
                    0.01,
                    500.0,
                    "Cone height along +Y.",
                ),
                int_param("segments", "Segments", 16.0, 6.0, 256.0, "Radial segments."),
            ],
        }
    }
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate {
        let seg = params.get_u32("segments", 16) as usize;
        GeneratorMemoryEstimate::from_counts(2 + seg, seg * 2)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("primitive.cone.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "primitive.cone.v1".into(),
            stage: "build".into(),
            fraction: 0.5,
            message: "Generating cone surface.".into(),
        });
        let mut m = generate_cone(
            params.get_f32("radius_m", 0.5),
            params.get_f32("height_m", 2.0),
            params.get_u32("segments", 16),
        );
        m.seed = params.seed.seed;
        Ok(m)
    }
}

struct TerrainGridGenerator;
impl ProceduralMeshGenerator for TerrainGridGenerator {
    fn descriptor(&self) -> GeneratorDescriptor {
        GeneratorDescriptor {
            generator_id: "terrain.grid.v1".into(),
            version: "1.0.0".into(),
            display_name: "Terrain Grid".into(),
            category: "terrain".into(),
            parameters: vec![
                float_param(
                    "width_m",
                    "Width",
                    "m",
                    40.0,
                    1.0,
                    10000.0,
                    "Terrain width along X.",
                ),
                float_param(
                    "depth_m",
                    "Depth",
                    "m",
                    40.0,
                    1.0,
                    10000.0,
                    "Terrain depth along Z.",
                ),
                int_param(
                    "subdivisions_x",
                    "Subdivisions X",
                    16.0,
                    1.0,
                    512.0,
                    "Grid cells along X.",
                ),
                int_param(
                    "subdivisions_z",
                    "Subdivisions Z",
                    16.0,
                    1.0,
                    512.0,
                    "Grid cells along Z.",
                ),
                float_param(
                    "amplitude_m",
                    "Amplitude",
                    "m",
                    4.0,
                    0.0,
                    1000.0,
                    "Peak height modulation.",
                ),
            ],
        }
    }
    fn estimate_memory(&self, params: &GeneratorParams) -> GeneratorMemoryEstimate {
        let sx = params.get_u32("subdivisions_x", 16) as usize;
        let sz = params.get_u32("subdivisions_z", 16) as usize;
        GeneratorMemoryEstimate::from_counts((sx + 1) * (sz + 1), sx * sz * 2)
    }
    fn generate_mesh(
        &self,
        ctx: &GeneratorContext,
        params: &GeneratorParams,
        on_progress: &mut dyn FnMut(GeneratorProgress),
    ) -> Result<MeshBuffer, GeneratorError> {
        check_cancel("terrain.grid.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "terrain.grid.v1".into(),
            stage: "heightfield".into(),
            fraction: 0.4,
            message: "Evaluating deterministic terrain heightfield.".into(),
        });
        let sub_seed = params.seed.derive_sub_seed(0x7E44_A110);
        let mesh = generate_terrain_grid(
            params.get_f32("width_m", 40.0),
            params.get_f32("depth_m", 40.0),
            params.get_u32("subdivisions_x", 16),
            params.get_u32("subdivisions_z", 16),
            params.get_f32("amplitude_m", 4.0),
            sub_seed,
        )
        .map_err(|e| GeneratorError::ExecutionFailed {
            generator_id: "terrain.grid.v1".into(),
            reason: e.to_string(),
        })?;
        check_cancel("terrain.grid.v1", ctx)?;
        on_progress(GeneratorProgress {
            generator_id: "terrain.grid.v1".into(),
            stage: "normals".into(),
            fraction: 0.85,
            message: "Calculated terrain vertex normals.".into(),
        });
        Ok(mesh)
    }
}

/// Phase 5.3 capability contract DTO returned across C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeneratorFrameworkSpec {
    pub builtin_generators: Vec<String>,
    pub seed_policy: String,
    pub cancellation_model: String,
    pub progress_reporting: String,
    pub memory_budget_policy: String,
    pub cache_policy: String,
}

impl GeneratorFrameworkSpec {
    pub fn v1() -> Self {
        let builtins = GeneratorRegistry::with_builtins()
            .descriptors()
            .into_iter()
            .map(|d| format!("{} ({} params)", d.generator_id, d.parameters.len()))
            .collect();
        Self {
            builtin_generators: builtins,
            seed_policy: "GeneratorSeed (u64 + stream_salt) with splitmix64 sub-seed derivation.".into(),
            cancellation_model: "Cooperative GeneratorCancelToken (Arc<AtomicBool>) checked at every generation stage.".into(),
            progress_reporting: "GeneratorProgress { generator_id, stage, fraction, message } events.".into(),
            memory_budget_policy: "Pre-flight GeneratorMemoryEstimate blocks invocations exceeding max_peak_bytes (32 MiB mobile default).".into(),
            cache_policy: "Bounded SafeGeneratorCache (LRU eviction by entry count & byte cap); validates meshes before caching.".into(),
        }
    }
}
