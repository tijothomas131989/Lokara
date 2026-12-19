//! Phase 7.1 — Deterministic Procedural Terrain System.
//!
//! Covers all 10 Phase 7.1 checkboxes:
//! 1. Heightfield representation (`TerrainHeightfield`)
//! 2. Noise-based terrain (`value_noise_2d`, `fbm_2d`, `ridged_fbm_2d`)
//! 3. Terrain mesh generation (`generate_terrain_chunk_mesh`)
//! 4. Mountain forms (ridged multifractal peaks)
//! 5. Hills and valleys (rolling fBm + valley basin carving)
//! 6. Cliffs and ledges (stepped terracing + escarpment blending)
//! 7. Slope calculation (central-difference normals & degrees)
//! 8. Terrain collision representation (`TerrainCollisionField`, grounding & raycast)
//! 9. Terrain material layers (elevation + slope splat weights + linear RGB palette)
//! 10. Terrain chunk boundaries (bit-exact shared edge sampling + seam verification)

use lokara_domain::geometry::{MeshBuffer, Vertex};
use serde::{Deserialize, Serialize};

/// Named terrain landform presets for interactive preview and generation (`7.1.4`–`7.1.6`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TerrainProfileId {
    #[default]
    AlpinePeaks,
    TerracedCanyons,
    RollingValley,
}

impl TerrainProfileId {
    pub fn from_slug(slug: &str) -> Self {
        match slug.trim().to_ascii_lowercase().as_str() {
            "terraced_canyons" | "canyons" => Self::TerracedCanyons,
            "rolling_valley" | "valley" => Self::RollingValley,
            _ => Self::AlpinePeaks,
        }
    }

    pub fn slug(self) -> &'static str {
        match self {
            Self::AlpinePeaks => "alpine_peaks",
            Self::TerracedCanyons => "terraced_canyons",
            Self::RollingValley => "rolling_valley",
        }
    }
}

/// Parametric controls for deterministic world terrain generation.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerrainProfileConfig {
    pub profile: TerrainProfileId,
    pub chunk_size_m: f32,
    pub resolution: u32,
    pub mountain_height_m: f32,
    pub hill_amplitude_m: f32,
    pub valley_depth_m: f32,
    /// Number of horizontal cliff/ledge terraces (`0` disables terracing).
    pub cliff_steps: u32,
    /// Blend strength of stepped ledges (`0.0..=1.0`).
    pub cliff_strength: f32,
    pub octaves: u32,
    pub base_frequency: f32,
}

impl TerrainProfileConfig {
    pub fn from_profile(profile: TerrainProfileId) -> Self {
        match profile {
            TerrainProfileId::AlpinePeaks => Self {
                profile,
                chunk_size_m: 32.0,
                resolution: 24,
                mountain_height_m: 15.0,
                hill_amplitude_m: 3.4,
                valley_depth_m: 2.2,
                cliff_steps: 2,
                cliff_strength: 0.25,
                octaves: 4,
                base_frequency: 0.055,
            },
            TerrainProfileId::TerracedCanyons => Self {
                profile,
                chunk_size_m: 32.0,
                resolution: 24,
                mountain_height_m: 13.0,
                hill_amplitude_m: 2.0,
                valley_depth_m: 3.0,
                cliff_steps: 5,
                cliff_strength: 0.78,
                octaves: 3,
                base_frequency: 0.06,
            },
            TerrainProfileId::RollingValley => Self {
                profile,
                chunk_size_m: 32.0,
                resolution: 24,
                mountain_height_m: 6.5,
                hill_amplitude_m: 3.8,
                valley_depth_m: 2.6,
                cliff_steps: 0,
                cliff_strength: 0.0,
                octaves: 4,
                base_frequency: 0.045,
            },
        }
    }

    pub fn clamped(mut self) -> Self {
        self.chunk_size_m = self.chunk_size_m.clamp(8.0, 256.0);
        self.resolution = self.resolution.clamp(4, 64);
        self.mountain_height_m = self.mountain_height_m.clamp(1.0, 48.0);
        self.hill_amplitude_m = self.hill_amplitude_m.clamp(0.0, 16.0);
        self.valley_depth_m = self.valley_depth_m.clamp(0.0, 16.0);
        self.cliff_steps = self.cliff_steps.min(8);
        self.cliff_strength = self.cliff_strength.clamp(0.0, 1.0);
        self.octaves = self.octaves.clamp(1, 6);
        self.base_frequency = self.base_frequency.clamp(0.01, 0.25);
        self
    }
}

impl Default for TerrainProfileConfig {
    fn default() -> Self {
        Self::from_profile(TerrainProfileId::AlpinePeaks)
    }
}

/// Deterministic integer lattice hash mapped into `[0.0, 1.0]`.
#[inline]
pub fn hash_lattice_2d(seed: u64, ix: i32, iz: i32) -> f32 {
    let mut h = seed
        .wrapping_mul(0x9E37_79B9_7F4A_7C15)
        .wrapping_add((ix as i64 as u64).wrapping_mul(0xBF58_476D_1CE4_E5B9))
        .wrapping_add((iz as i64 as u64).wrapping_mul(0x94D0_49BB_1331_11EB));
    h = (h ^ (h >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    h = (h ^ (h >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    h ^= h >> 31;
    ((h >> 40) as u32) as f32 / ((1u32 << 24) as f32)
}

#[inline]
fn smoothstep(t: f32) -> f32 {
    t * t * (3.0 - 2.0 * t)
}

/// Continuous deterministic 2D value noise in `[0.0, 1.0]`.
pub fn value_noise_2d(seed: u64, x: f32, z: f32) -> f32 {
    let ix = x.floor() as i32;
    let iz = z.floor() as i32;
    let fx = smoothstep(x - x.floor());
    let fz = smoothstep(z - z.floor());

    let n00 = hash_lattice_2d(seed, ix, iz);
    let n10 = hash_lattice_2d(seed, ix + 1, iz);
    let n01 = hash_lattice_2d(seed, ix, iz + 1);
    let n11 = hash_lattice_2d(seed, ix + 1, iz + 1);

    let nx0 = n00 + (n10 - n00) * fx;
    let nx1 = n01 + (n11 - n01) * fx;
    nx0 + (nx1 - nx0) * fz
}

/// Multi-octave fractional Brownian motion (`[-1.0, 1.0]` centered around `0.0`).
pub fn fbm_2d(seed: u64, x: f32, z: f32, octaves: u32) -> f32 {
    let mut sum = 0.0_f32;
    let mut amp = 0.5_f32;
    let mut freq = 1.0_f32;
    let mut norm = 0.0_f32;
    for oct in 0..octaves.max(1) {
        let oct_seed = seed.wrapping_add((oct as u64 + 1).wrapping_mul(0x517C_C1B7_2722_0A95));
        let n = value_noise_2d(oct_seed, x * freq, z * freq) * 2.0 - 1.0;
        sum += n * amp;
        norm += amp;
        amp *= 0.5;
        freq *= 2.03;
    }
    if norm > 0.0 {
        sum / norm
    } else {
        0.0
    }
}

/// Ridged multifractal noise producing sharp alpine mountain crests (`[0.0, 1.0]`).
pub fn ridged_fbm_2d(seed: u64, x: f32, z: f32, octaves: u32) -> f32 {
    let mut sum = 0.0_f32;
    let mut amp = 0.55_f32;
    let mut freq = 1.0_f32;
    let mut norm = 0.0_f32;
    for oct in 0..octaves.max(1) {
        let oct_seed = seed.wrapping_add((oct as u64 + 17).wrapping_mul(0x9E37_79B1_85EB_CA87));
        let raw = value_noise_2d(oct_seed, x * freq, z * freq) * 2.0 - 1.0;
        let ridge = 1.0 - raw.abs();
        sum += ridge * ridge * amp;
        norm += amp;
        amp *= 0.48;
        freq *= 2.12;
    }
    if norm > 0.0 {
        (sum / norm).clamp(0.0, 1.0)
    } else {
        0.0
    }
}

/// Evaluates world-space terrain elevation at `(world_x, world_z)` deterministically.
///
/// Shared across chunk boundaries so neighboring chunks sample identical seam heights.
pub fn sample_terrain_elevation(
    seed: u64,
    config: &TerrainProfileConfig,
    world_x: f32,
    world_z: f32,
) -> f32 {
    let freq = config.base_frequency;
    let nx = world_x * freq;
    let nz = world_z * freq;

    // 1. Broad rolling hills & macro landform mask
    let hills = fbm_2d(seed, nx * 0.85, nz * 0.85, config.octaves);
    let hill_term = hills * config.hill_amplitude_m;

    // 2. Mountain ridges (stronger away from valley floor curve)
    let ridge = ridged_fbm_2d(seed ^ 0xA5A5_5A5A, nx * 1.15, nz * 1.15, config.octaves);
    let macro_mask = (value_noise_2d(seed ^ 0x3C6E_F372, nx * 0.45 + 3.1, nz * 0.45 - 1.7) * 1.25
        - 0.15)
        .clamp(0.0, 1.0);
    let mountain_term = ridge * ridge * macro_mask * config.mountain_height_m;

    // 3. Valley basin carving along a gentle sinuous trough
    let valley_axis = (world_z * 0.045).sin() * (config.chunk_size_m * 0.16);
    let dist_from_axis = ((world_x - valley_axis) / (config.chunk_size_m * 0.34)).abs();
    let valley_cut = (1.0 - dist_from_axis.clamp(0.0, 1.0)).powi(2) * config.valley_depth_m;

    let mut h = (hill_term + mountain_term - valley_cut + 1.8).max(-1.2);

    // 4. Cliffs and ledges (smooth terrace quantization preserving continuous slopes)
    if config.cliff_steps > 0 && config.cliff_strength > 0.0 {
        let max_ref = (config.mountain_height_m + config.hill_amplitude_m + 1.5).max(4.0);
        let step_h = max_ref / config.cliff_steps as f32;
        let scaled = h / step_h;
        let base_step = scaled.floor();
        let frac = scaled - base_step;
        // Steep riser near edge, flat ledge across top
        let terrace_frac = if frac < 0.72 {
            (frac / 0.72) * 0.18
        } else {
            0.18 + ((frac - 0.72) / 0.28) * 0.82
        };
        let terraced = (base_step + terrace_frac) * step_h;
        h = h + (terraced - h) * config.cliff_strength;
    }

    h
}

/// Evaluates world-space surface normal via central differences (`+Y` up).
pub fn sample_terrain_normal(
    seed: u64,
    config: &TerrainProfileConfig,
    world_x: f32,
    world_z: f32,
) -> [f32; 3] {
    let eps = (config.chunk_size_m / config.resolution.max(4) as f32).clamp(0.15, 1.5);
    let h_l = sample_terrain_elevation(seed, config, world_x - eps, world_z);
    let h_r = sample_terrain_elevation(seed, config, world_x + eps, world_z);
    let h_d = sample_terrain_elevation(seed, config, world_x, world_z - eps);
    let h_u = sample_terrain_elevation(seed, config, world_x, world_z + eps);
    let dx = (h_l - h_r) / (2.0 * eps);
    let dz = (h_d - h_u) / (2.0 * eps);
    let len = (dx * dx + 1.0 + dz * dz).sqrt().max(1e-6);
    [dx / len, 1.0 / len, dz / len]
}

/// Evaluates terrain slope angle in degrees (`0°` flat, `90°` vertical cliff).
pub fn sample_terrain_slope_deg(
    seed: u64,
    config: &TerrainProfileConfig,
    world_x: f32,
    world_z: f32,
) -> f32 {
    let n = sample_terrain_normal(seed, config, world_x, world_z);
    n[1].clamp(-1.0, 1.0).acos().to_degrees()
}

/// Terrain material layer classification (`7.1.9`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TerrainMaterialLayer {
    BasinSand,
    ValleyMeadow,
    AlpineGrass,
    CliffRock,
    SnowPeak,
}

impl TerrainMaterialLayer {
    pub fn label(self) -> &'static str {
        match self {
            Self::BasinSand => "Basin Sand",
            Self::ValleyMeadow => "Valley Meadow",
            Self::AlpineGrass => "Alpine Grass",
            Self::CliffRock => "Cliff Rock",
            Self::SnowPeak => "Snow Peak",
        }
    }

    /// Linear RGB baseline color for preview rendering & splat visualization.
    pub fn preview_rgb(self) -> [f32; 3] {
        match self {
            Self::BasinSand => [0.76, 0.67, 0.48],
            Self::ValleyMeadow => [0.20, 0.56, 0.28],
            Self::AlpineGrass => [0.29, 0.52, 0.26],
            Self::CliffRock => [0.46, 0.47, 0.50],
            Self::SnowPeak => [0.92, 0.95, 0.98],
        }
    }
}

/// Normalized material splat weights across all 5 layers (sum == `1.0`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct MaterialLayerWeights {
    pub basin_sand: f32,
    pub valley_meadow: f32,
    pub alpine_grass: f32,
    pub cliff_rock: f32,
    pub snow_peak: f32,
}

impl MaterialLayerWeights {
    pub fn evaluate(height_m: f32, slope_deg: f32, max_peak_m: f32) -> Self {
        let peak_ref = max_peak_m.max(6.0);
        let h_norm = (height_m / peak_ref).clamp(-0.2, 1.4);

        let mut basin = ((0.16 - h_norm) * 6.0).clamp(0.0, 1.0);
        let mut valley = (1.0 - ((h_norm - 0.20).abs() * 3.2)).clamp(0.0, 1.0);
        let mut alpine = (1.0 - ((h_norm - 0.48).abs() * 3.0)).clamp(0.0, 1.0);
        let mut snow = ((h_norm - 0.68) * 3.8).clamp(0.0, 1.0);
        let mut cliff = ((slope_deg - 24.0) / 22.0).clamp(0.0, 1.0);

        // Steep faces suppress loose snow & grass in favour of exposed cliff rock.
        let rock_suppress = 1.0 - cliff * 0.85;
        valley *= rock_suppress;
        alpine *= rock_suppress;
        snow *= 1.0 - ((slope_deg - 36.0) / 20.0).clamp(0.0, 0.9);
        basin *= 1.0 - cliff * 0.65;

        let total = basin + valley + alpine + cliff + snow;
        if total <= 1e-6 {
            return Self {
                basin_sand: 0.0,
                valley_meadow: 1.0,
                alpine_grass: 0.0,
                cliff_rock: 0.0,
                snow_peak: 0.0,
            };
        }
        basin /= total;
        valley /= total;
        alpine /= total;
        cliff /= total;
        snow /= total;
        Self {
            basin_sand: basin,
            valley_meadow: valley,
            alpine_grass: alpine,
            cliff_rock: cliff,
            snow_peak: snow,
        }
    }

    pub fn dominant(self) -> TerrainMaterialLayer {
        let pairs = [
            (self.basin_sand, TerrainMaterialLayer::BasinSand),
            (self.valley_meadow, TerrainMaterialLayer::ValleyMeadow),
            (self.alpine_grass, TerrainMaterialLayer::AlpineGrass),
            (self.cliff_rock, TerrainMaterialLayer::CliffRock),
            (self.snow_peak, TerrainMaterialLayer::SnowPeak),
        ];
        pairs
            .into_iter()
            .max_by(|a, b| a.0.total_cmp(&b.0))
            .map(|p| p.1)
            .unwrap_or(TerrainMaterialLayer::ValleyMeadow)
    }

    pub fn blended_rgb(self) -> [f32; 3] {
        let layers = [
            (
                self.basin_sand,
                TerrainMaterialLayer::BasinSand.preview_rgb(),
            ),
            (
                self.valley_meadow,
                TerrainMaterialLayer::ValleyMeadow.preview_rgb(),
            ),
            (
                self.alpine_grass,
                TerrainMaterialLayer::AlpineGrass.preview_rgb(),
            ),
            (
                self.cliff_rock,
                TerrainMaterialLayer::CliffRock.preview_rgb(),
            ),
            (self.snow_peak, TerrainMaterialLayer::SnowPeak.preview_rgb()),
        ];
        let mut r = 0.0;
        let mut g = 0.0;
        let mut b = 0.0;
        for (w, c) in layers {
            r += w * c[0];
            g += w * c[1];
            b += w * c[2];
        }
        [r.clamp(0.0, 1.0), g.clamp(0.0, 1.0), b.clamp(0.0, 1.0)]
    }
}

/// Dense heightfield grid backing a single terrain chunk (`7.1.1` & `7.1.10`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerrainHeightfield {
    pub seed: u64,
    pub chunk_x: i32,
    pub chunk_z: i32,
    pub origin_x: f32,
    pub origin_z: f32,
    pub size_m: f32,
    pub resolution: u32,
    pub heights: Vec<f32>,
    pub min_height_m: f32,
    pub max_height_m: f32,
    pub max_slope_deg: f32,
}

impl TerrainHeightfield {
    pub fn generate(seed: u64, config: &TerrainProfileConfig, chunk_x: i32, chunk_z: i32) -> Self {
        let cfg = config.clone().clamped();
        let res = cfg.resolution;
        let stride = res + 1;
        // Center chunk (0,0) around world origin so preview cameras frame naturally.
        let origin_x = (chunk_x as f32 - 0.5) * cfg.chunk_size_m;
        let origin_z = (chunk_z as f32 - 0.5) * cfg.chunk_size_m;

        let mut heights = Vec::with_capacity((stride * stride) as usize);
        let mut min_h = f32::INFINITY;
        let mut max_h = f32::NEG_INFINITY;
        let mut max_slope = 0.0_f32;

        for iz in 0..=res {
            let wz = origin_z + (iz as f32 / res as f32) * cfg.chunk_size_m;
            for ix in 0..=res {
                let wx = origin_x + (ix as f32 / res as f32) * cfg.chunk_size_m;
                let y = sample_terrain_elevation(seed, &cfg, wx, wz);
                let slope = sample_terrain_slope_deg(seed, &cfg, wx, wz);
                min_h = min_h.min(y);
                max_h = max_h.max(y);
                max_slope = max_slope.max(slope);
                heights.push(y);
            }
        }

        Self {
            seed,
            chunk_x,
            chunk_z,
            origin_x,
            origin_z,
            size_m: cfg.chunk_size_m,
            resolution: res,
            heights,
            min_height_m: min_h,
            max_height_m: max_h,
            max_slope_deg: max_slope,
        }
    }

    #[inline]
    pub fn grid_height(&self, ix: u32, iz: u32) -> f32 {
        let stride = self.resolution + 1;
        self.heights[(iz * stride + ix) as usize]
    }

    /// Bilinear interpolation query inside the chunk bounds.
    pub fn sample_local(&self, local_x: f32, local_z: f32) -> f32 {
        let u = (local_x / self.size_m).clamp(0.0, 1.0) * self.resolution as f32;
        let v = (local_z / self.size_m).clamp(0.0, 1.0) * self.resolution as f32;
        let ix0 = (u.floor() as u32).min(self.resolution);
        let iz0 = (v.floor() as u32).min(self.resolution);
        let ix1 = (ix0 + 1).min(self.resolution);
        let iz1 = (iz0 + 1).min(self.resolution);
        let tx = u - ix0 as f32;
        let tz = v - iz0 as f32;

        let h00 = self.grid_height(ix0, iz0);
        let h10 = self.grid_height(ix1, iz0);
        let h01 = self.grid_height(ix0, iz1);
        let h11 = self.grid_height(ix1, iz1);

        let hx0 = h00 + (h10 - h00) * tx;
        let hx1 = h01 + (h11 - h01) * tx;
        hx0 + (hx1 - hx0) * tz
    }

    /// Checks maximum seam elevation delta between this chunk's east edge and `east_neighbor`'s west edge.
    pub fn east_seam_max_error_m(&self, east_neighbor: &Self) -> f32 {
        if self.resolution != east_neighbor.resolution {
            return f32::INFINITY;
        }
        let mut max_err = 0.0_f32;
        for iz in 0..=self.resolution {
            let a = self.grid_height(self.resolution, iz);
            let b = east_neighbor.grid_height(0, iz);
            max_err = max_err.max((a - b).abs());
        }
        max_err
    }

    /// Checks maximum seam elevation delta between this chunk's south edge and `south_neighbor`'s north edge.
    pub fn south_seam_max_error_m(&self, south_neighbor: &Self) -> f32 {
        if self.resolution != south_neighbor.resolution {
            return f32::INFINITY;
        }
        let mut max_err = 0.0_f32;
        for ix in 0..=self.resolution {
            let a = self.grid_height(ix, self.resolution);
            let b = south_neighbor.grid_height(ix, 0);
            max_err = max_err.max((a - b).abs());
        }
        max_err
    }
}

/// Result of a collision grounding probe at `(world_x, world_z)` (`7.1.8`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct GroundProbeResult {
    pub world_x: f32,
    pub world_z: f32,
    pub height_y: f32,
    pub normal: [f32; 3],
    pub slope_deg: f32,
    pub material_layer: String,
    pub walkable: bool,
}

/// Lightweight deterministic terrain collision representation (`7.1.8`).
#[derive(Debug, Clone)]
pub struct TerrainCollisionField {
    pub seed: u64,
    pub config: TerrainProfileConfig,
    pub max_walkable_slope_deg: f32,
}

impl TerrainCollisionField {
    pub fn new(seed: u64, config: TerrainProfileConfig, max_walkable_slope_deg: f32) -> Self {
        Self {
            seed,
            config: config.clamped(),
            max_walkable_slope_deg: max_walkable_slope_deg.clamp(5.0, 80.0),
        }
    }

    pub fn probe(&self, world_x: f32, world_z: f32) -> GroundProbeResult {
        let height_y = sample_terrain_elevation(self.seed, &self.config, world_x, world_z);
        let normal = sample_terrain_normal(self.seed, &self.config, world_x, world_z);
        let slope_deg = normal[1].clamp(-1.0, 1.0).acos().to_degrees();
        let weights = MaterialLayerWeights::evaluate(
            height_y,
            slope_deg,
            self.config.mountain_height_m + 1.5,
        );
        GroundProbeResult {
            world_x,
            world_z,
            height_y,
            normal,
            slope_deg,
            material_layer: weights.dominant().label().into(),
            walkable: slope_deg <= self.max_walkable_slope_deg,
        }
    }

    /// Simple fixed-step ray intersection against the heightfield surface.
    pub fn raycast_step(
        &self,
        origin: [f32; 3],
        direction: [f32; 3],
        max_distance_m: f32,
        step_m: f32,
    ) -> Option<[f32; 3]> {
        let len = (direction[0] * direction[0]
            + direction[1] * direction[1]
            + direction[2] * direction[2])
            .sqrt();
        if len <= 1e-6 {
            return None;
        }
        let d = [direction[0] / len, direction[1] / len, direction[2] / len];
        let step = step_m.clamp(0.1, 2.0);
        let mut t = 0.0_f32;
        while t <= max_distance_m {
            let px = origin[0] + d[0] * t;
            let py = origin[1] + d[1] * t;
            let pz = origin[2] + d[2] * t;
            let ty = sample_terrain_elevation(self.seed, &self.config, px, pz);
            if py <= ty {
                return Some([px, ty, pz]);
            }
            t += step;
        }
        None
    }
}

/// Generated chunk mesh + splatted layer vertex colors + boundary audit metadata.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerrainChunkMeshBundle {
    pub chunk_x: i32,
    pub chunk_z: i32,
    pub mesh: MeshBuffer,
    pub layer_colors_rgb: Vec<[f32; 3]>,
    pub min_height_m: f32,
    pub max_height_m: f32,
    pub max_slope_deg: f32,
    pub boundary_seam_error_m: f32,
    pub layer_percentages: Vec<LayerCoverage>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct LayerCoverage {
    pub layer: String,
    pub percent: f32,
}

/// Compact flat-buffer preview payload sent over C-ABI FFI directly to Flutter / GLES3.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerrainPreviewPayload {
    pub seed: u64,
    pub profile: String,
    pub chunk_size_m: f32,
    pub resolution: u32,
    pub vertex_count: usize,
    pub triangle_count: usize,
    pub min_height_m: f32,
    pub max_height_m: f32,
    pub max_slope_deg: f32,
    pub boundary_seam_error_m: f32,
    pub positions: Vec<f32>,
    pub colors: Vec<f32>,
    pub indices: Vec<u32>,
    pub layer_percentages: Vec<LayerCoverage>,
}

/// Generates a terrain chunk mesh with material layer colors and verifies east/south seam continuity.
pub fn generate_terrain_chunk_mesh(
    seed: u64,
    config: &TerrainProfileConfig,
    chunk_x: i32,
    chunk_z: i32,
) -> TerrainChunkMeshBundle {
    let cfg = config.clone().clamped();
    let hf = TerrainHeightfield::generate(seed, &cfg, chunk_x, chunk_z);
    let east = TerrainHeightfield::generate(seed, &cfg, chunk_x + 1, chunk_z);
    let south = TerrainHeightfield::generate(seed, &cfg, chunk_x, chunk_z + 1);
    let seam_err = hf
        .east_seam_max_error_m(&east)
        .max(hf.south_seam_max_error_m(&south));

    let res = hf.resolution;
    let stride = res + 1;
    let v_count = (stride * stride) as usize;
    let mut vertices = Vec::with_capacity(v_count);
    let mut layer_colors_rgb = Vec::with_capacity(v_count);
    let mut indices = Vec::with_capacity((res * res * 6) as usize);

    let mut counts = [0u32; 5]; // Sand, Meadow, Alpine, Cliff, Snow
    let peak_ref = (cfg.mountain_height_m + cfg.hill_amplitude_m * 0.5).max(6.0);

    for iz in 0..=res {
        let v = iz as f32 / res as f32;
        let wz = hf.origin_z + v * hf.size_m;
        for ix in 0..=res {
            let u = ix as f32 / res as f32;
            let wx = hf.origin_x + u * hf.size_m;
            let wy = hf.grid_height(ix, iz);
            let normal = sample_terrain_normal(seed, &cfg, wx, wz);
            let slope_deg = normal[1].clamp(-1.0, 1.0).acos().to_degrees();
            let weights = MaterialLayerWeights::evaluate(wy, slope_deg, peak_ref);
            let dom = weights.dominant();
            match dom {
                TerrainMaterialLayer::BasinSand => counts[0] += 1,
                TerrainMaterialLayer::ValleyMeadow => counts[1] += 1,
                TerrainMaterialLayer::AlpineGrass => counts[2] += 1,
                TerrainMaterialLayer::CliffRock => counts[3] += 1,
                TerrainMaterialLayer::SnowPeak => counts[4] += 1,
            }
            vertices.push(Vertex {
                position: [wx, wy, wz],
                normal,
                uv: [u, v],
            });
            layer_colors_rgb.push(weights.blended_rgb());
        }
    }

    for iz in 0..res {
        for ix in 0..res {
            let a = iz * stride + ix;
            let b = a + 1;
            let c = a + stride;
            let d = c + 1;
            indices.extend_from_slice(&[a, c, b, b, c, d]);
        }
    }

    let mesh = MeshBuffer::new(
        "terrain.heightfield.v1",
        format!("terrain_chunk_{chunk_x}_{chunk_z}"),
        vertices,
        indices,
    );

    let total_v = v_count.max(1) as f32;
    let labels = [
        TerrainMaterialLayer::BasinSand,
        TerrainMaterialLayer::ValleyMeadow,
        TerrainMaterialLayer::AlpineGrass,
        TerrainMaterialLayer::CliffRock,
        TerrainMaterialLayer::SnowPeak,
    ];
    let layer_percentages = labels
        .iter()
        .zip(counts.iter())
        .map(|(layer, count)| LayerCoverage {
            layer: layer.label().into(),
            percent: (*count as f32 / total_v) * 100.0,
        })
        .collect();

    TerrainChunkMeshBundle {
        chunk_x,
        chunk_z,
        mesh,
        layer_colors_rgb,
        min_height_m: hf.min_height_m,
        max_height_m: hf.max_height_m,
        max_slope_deg: hf.max_slope_deg,
        boundary_seam_error_m: seam_err,
        layer_percentages,
    }
}

/// Builds the compact flat-buffer preview payload used directly by Flutter & GLES3.
pub fn build_terrain_preview_payload(
    seed: u64,
    profile_slug: &str,
    mountain_height_m: f32,
    cliff_steps: u32,
    resolution: u32,
) -> TerrainPreviewPayload {
    let profile = TerrainProfileId::from_slug(profile_slug);
    let mut cfg = TerrainProfileConfig::from_profile(profile);
    cfg.mountain_height_m = mountain_height_m;
    cfg.cliff_steps = cliff_steps;
    cfg.cliff_strength = if cliff_steps == 0 {
        0.0
    } else if profile == TerrainProfileId::TerracedCanyons {
        0.78
    } else {
        0.42
    };
    cfg.resolution = resolution;
    cfg = cfg.clamped();

    let bundle = generate_terrain_chunk_mesh(seed, &cfg, 0, 0);
    let mut positions = Vec::with_capacity(bundle.mesh.vertices.len() * 3);
    for v in &bundle.mesh.vertices {
        positions.extend_from_slice(&v.position);
    }
    let mut colors = Vec::with_capacity(bundle.layer_colors_rgb.len() * 3);
    for c in &bundle.layer_colors_rgb {
        colors.extend_from_slice(c);
    }

    TerrainPreviewPayload {
        seed,
        profile: profile.slug().into(),
        chunk_size_m: cfg.chunk_size_m,
        resolution: cfg.resolution,
        vertex_count: bundle.mesh.vertices.len(),
        triangle_count: bundle.mesh.indices.len() / 3,
        min_height_m: bundle.min_height_m,
        max_height_m: bundle.max_height_m,
        max_slope_deg: bundle.max_slope_deg,
        boundary_seam_error_m: bundle.boundary_seam_error_m,
        positions,
        colors,
        indices: bundle.mesh.indices,
        layer_percentages: bundle.layer_percentages,
    }
}

/// Phase 7.1 capability contract returned over C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerrainSystemSpec {
    pub spec_version: String,
    pub noise_models: Vec<String>,
    pub landform_profiles: Vec<String>,
    pub material_layers: Vec<String>,
    pub collision_queries: Vec<String>,
    pub chunk_boundary_guarantee: String,
}

impl TerrainSystemSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "7.1.0".into(),
            noise_models: vec!["value_noise_2d".into(), "fbm_2d".into(), "ridged_fbm_2d".into()],
            landform_profiles: vec![
                "alpine_peaks".into(),
                "terraced_canyons".into(),
                "rolling_valley".into(),
            ],
            material_layers: vec![
                "Basin Sand".into(),
                "Valley Meadow".into(),
                "Alpine Grass".into(),
                "Cliff Rock".into(),
                "Snow Peak".into(),
            ],
            collision_queries: vec![
                "probe_height_normal_slope".into(),
                "walkability_check".into(),
                "raycast_step".into(),
            ],
            chunk_boundary_guarantee: "World-space deterministic lattice sampling ensures 0.000m shared edge delta across adjacent terrain chunks.".into(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_7_1_heightfield_seams_collision_and_material_layers_verify() {
        let cfg = TerrainProfileConfig::from_profile(TerrainProfileId::AlpinePeaks);
        let c00 = TerrainHeightfield::generate(98765, &cfg, 0, 0);
        let c10 = TerrainHeightfield::generate(98765, &cfg, 1, 0);
        let c01 = TerrainHeightfield::generate(98765, &cfg, 0, 1);

        // Shared edges between adjacent chunks match bit-exactly (0.0m error).
        assert!(c00.east_seam_max_error_m(&c10) < 1e-5);
        assert!(c00.south_seam_max_error_m(&c01) < 1e-5);

        // Deterministic repeatability from same seed.
        let c00_b = TerrainHeightfield::generate(98765, &cfg, 0, 0);
        assert_eq!(c00.heights, c00_b.heights);

        // Mesh bundle contains expected vertex/triangle counts & valid normalized material layers.
        let bundle = generate_terrain_chunk_mesh(98765, &cfg, 0, 0);
        let stride = (cfg.resolution + 1) as usize;
        assert_eq!(bundle.mesh.vertices.len(), stride * stride);
        assert_eq!(
            bundle.mesh.indices.len(),
            (cfg.resolution * cfg.resolution * 6) as usize
        );
        assert!(bundle.boundary_seam_error_m < 1e-5);
        assert!(bundle.max_height_m > bundle.min_height_m);
        let pct_sum: f32 = bundle.layer_percentages.iter().map(|l| l.percent).sum();
        assert!((pct_sum - 100.0).abs() < 0.05);

        // Collision grounding & raycast hit surface accurately.
        let collider = TerrainCollisionField::new(98765, cfg, 38.0);
        let p = collider.probe(0.0, 0.0);
        assert!(p.normal[1] > 0.0 && p.normal[1] <= 1.0);
        let hit =
            collider.raycast_step([0.0, p.height_y + 12.0, 0.0], [0.0, -1.0, 0.0], 30.0, 0.25);
        assert!(hit.is_some());
        assert!((hit.unwrap()[1] - p.height_y).abs() < 0.35);

        // Terraced canyon profile actually produces steeper cliff slopes than rolling valley.
        let canyon_cfg = TerrainProfileConfig::from_profile(TerrainProfileId::TerracedCanyons);
        let valley_cfg = TerrainProfileConfig::from_profile(TerrainProfileId::RollingValley);
        let canyon = TerrainHeightfield::generate(42, &canyon_cfg, 0, 0);
        let valley = TerrainHeightfield::generate(42, &valley_cfg, 0, 0);
        assert!(canyon.max_slope_deg > valley.max_slope_deg);
    }
}
