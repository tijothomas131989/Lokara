//! Deterministic binary glTF 2.0 (`.glb`) world exporter for Google Filament PBR rendering.
//!
//! Consumes the approved Generate World JSON spec (`world_name`, `concept`, `theme`,
//! `disallow_low_poly`, `seed`, etc.), reuses `lokara_engine::terrain::{fbm_2d, ridged_fbm_2d}`
//! and `lokara_domain::geometry`, and emits a self-contained `.glb` file with:
//! - High-tessellation smooth-normal terrain mesh with elevation/slope PBR vertex colors
//! - Rippled low-roughness water surface (coastal sea or valley lake/river)
//! - Displaced granite boulders & cliff outcrops seated accurately on terrain height
//! - Multi-tiered organic forest trees on gentle vegetated slopes
//! - Grounded human figures when the world concept mentions people/beach/village
//! - Atomic `.tmp` + rename write with validated glTF 2.0 header and accessor min/max bounds

use std::fs;
use std::path::Path;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use lokara_domain::geometry::{generate_cylinder, generate_uv_sphere, MeshBuffer};
use lokara_domain::math::DeterministicRng;
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::terrain::{fbm_2d, ridged_fbm_2d};

#[derive(Debug, Clone, Deserialize)]
pub struct WorldGlbRequest {
    #[serde(default = "default_world_name")]
    pub world_name: String,
    #[serde(default)]
    pub concept: String,
    #[serde(default = "default_theme")]
    pub theme: String,
    #[serde(default = "default_true")]
    pub disallow_low_poly: bool,
    #[serde(default = "default_seed")]
    pub seed: u64,
    #[serde(default)]
    pub resolution: Option<u32>,
    #[serde(default)]
    pub size_m: Option<f32>,
    #[serde(default)]
    pub water_level_m: Option<f32>,
    #[serde(default)]
    pub mountain_height_m: Option<f32>,
    /// Optional approved Story LLM `world_specs` JSON driving elevation, biome, water, and props.
    #[serde(default)]
    pub world_specs: Option<serde_json::Value>,
}

fn sanitize_finite(v: f32, fallback: f32, min_v: f32, max_v: f32) -> f32 {
    if v.is_finite() {
        v.clamp(min_v, max_v)
    } else {
        fallback.clamp(min_v, max_v)
    }
}

fn default_world_name() -> String {
    "Untitled World".to_string()
}

fn default_theme() -> String {
    "photorealistic".to_string()
}

fn default_true() -> bool {
    true
}

fn default_seed() -> u64 {
    4201
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WorldGlbExportResult {
    pub glb_path: String,
    pub bytes_written: u64,
    pub vertex_count: usize,
    pub triangle_count: usize,
    pub material_count: usize,
    pub node_count: usize,
    pub seed: u64,
    pub theme: String,
    pub is_coastal: bool,
    pub has_water: bool,
    pub tree_count: usize,
    pub boulder_count: usize,
    pub figure_count: usize,
    pub elapsed_ms: u64,
}

#[derive(Clone)]
struct GlbMaterial {
    name: &'static str,
    base_color: [f32; 4],
    metallic: f32,
    roughness: f32,
    double_sided: bool,
    alpha_blend: bool,
}

struct GlbPrimitive {
    name: &'static str,
    material_idx: usize,
    positions: Vec<[f32; 3]>,
    normals: Vec<[f32; 3]>,
    colors: Vec<[f32; 3]>,
    uvs: Vec<[f32; 2]>,
    indices: Vec<u32>,
}

impl GlbPrimitive {
    fn new(name: &'static str, material_idx: usize) -> Self {
        Self {
            name,
            material_idx,
            positions: Vec::new(),
            normals: Vec::new(),
            colors: Vec::new(),
            uvs: Vec::new(),
            indices: Vec::new(),
        }
    }

    fn append_mesh_with_color(
        &mut self,
        mesh: &MeshBuffer,
        offset: [f32; 3],
        scale: [f32; 3],
        color: [f32; 3],
        yaw_rad: f32,
    ) {
        let base = self.positions.len() as u32;
        let cy = yaw_rad.cos();
        let sy = yaw_rad.sin();
        for v in &mesh.vertices {
            let sx = v.position[0] * scale[0];
            let sy_p = v.position[1] * scale[1];
            let sz = v.position[2] * scale[2];
            let rx = sx * cy - sz * sy;
            let rz = sx * sy + sz * cy;
            self.positions
                .push([rx + offset[0], sy_p + offset[1], rz + offset[2]]);

            let nx = v.normal[0] / scale[0].max(0.05);
            let ny = v.normal[1] / scale[1].max(0.05);
            let nz = v.normal[2] / scale[2].max(0.05);
            let rnx = nx * cy - nz * sy;
            let rnz = nx * sy + nz * cy;
            let nlen = (rnx * rnx + ny * ny + rnz * rnz).sqrt().max(1e-5);
            self.normals.push([rnx / nlen, ny / nlen, rnz / nlen]);
            self.colors.push(color);
            self.uvs.push(v.uv);
        }
        for &idx in &mesh.indices {
            self.indices.push(base + idx);
        }
    }
}

fn lerp_rgb(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    let k = t.clamp(0.0, 1.0);
    [
        a[0] + (b[0] - a[0]) * k,
        a[1] + (b[1] - a[1]) * k,
        a[2] + (b[2] - a[2]) * k,
    ]
}

fn sample_world_height(
    seed: u64,
    x: f32,
    z: f32,
    size_m: f32,
    mountain_h: f32,
    is_coastal: bool,
    has_desert: bool,
) -> f32 {
    let half = size_m * 0.5;
    let nx = x / half;
    let nz = z / half;

    let fbm = fbm_2d(seed, x * 0.038, z * 0.038, 5);
    let detail = fbm_2d(seed.wrapping_add(97), x * 0.14, z * 0.14, 3) - 0.5;
    let ridge = ridged_fbm_2d(seed.wrapping_add(313), x * 0.032, z * 0.032, 4);

    if is_coastal {
        // Sea occupies +Z foreground; gentle wet beach rises into lush mid-forest and dramatic back mountains.
        let coast_curve = (x * 0.055 + 0.35).sin() * 0.12 + (fbm - 0.5) * 0.22;
        let land_t = ((-nz + 0.22) + coast_curve).clamp(-0.65, 1.5);
        if land_t <= 0.0 {
            return (land_t * 5.2 - 0.35 + detail * 0.45).max(-4.2);
        }
        // Gentle beach shelf from 0..0.28, rolling forest valley 0.28..0.68, towering peaks behind.
        let beach = (land_t / 0.28).clamp(0.0, 1.0) * 1.65;
        let forest_t = ((land_t - 0.22) / 0.48).clamp(0.0, 1.0);
        let forest = forest_t * forest_t * 5.4 + forest_t * (fbm - 0.35) * 3.8;
        let mtn_t = ((land_t - 0.52) / 0.62).clamp(0.0, 1.0);
        let mtn = mtn_t.powf(1.65) * mountain_h * (0.48 + 0.72 * ridge);
        // Subtle coastal headland framing on left/right far edges.
        let side_wings = ((nx.abs() - 0.68).max(0.0) * 2.2) * (land_t * 0.55).clamp(0.0, 1.0);
        beach + forest + mtn + side_wings * 4.5 + detail * (0.35 + mtn_t * 1.6)
    } else if has_desert {
        let dune = ((x * 0.09 + fbm * 2.6).sin() * 0.5 + 0.5).powf(1.4) * 3.8;
        let mesa = ((ridge - 0.45).max(0.0) * 2.4).min(1.0) * mountain_h * 0.72;
        dune + mesa + detail * 0.55 - 0.4
    } else {
        // Dramatic alpine valley with central river basin & surrounding stratified peaks.
        let valley_dist = (nx * nx * 1.15 + (nz * 0.32).powi(2)).sqrt();
        let basin = (valley_dist.clamp(0.0, 1.35)).powf(1.65);
        let ridge_peaks = basin * mountain_h * (0.45 + 0.65 * ridge);
        let hills = (fbm - 0.3) * 4.8;
        let river_carve = (-(x / 10.5).powi(2)).exp() * 2.2;
        (ridge_peaks + hills - river_carve + detail * 0.9).max(-2.6)
    }
}

fn terrain_pbr_color(
    height: f32,
    water_level: f32,
    slope_up: f32,
    mountain_h: f32,
    is_coastal: bool,
    has_desert: bool,
    theme: &str,
) -> [f32; 3] {
    let rel_h = height - water_level;
    let steepness = (1.0 - slope_up.clamp(0.0, 1.0)).clamp(0.0, 1.0);

    if theme == "scifi" {
        let base_metal = [0.16, 0.19, 0.24];
        let deck = [0.24, 0.27, 0.32];
        let ridge_col = [0.36, 0.42, 0.48];
        return lerp_rgb(
            lerp_rgb(base_metal, deck, (rel_h / 6.0).clamp(0.0, 1.0)),
            ridge_col,
            steepness,
        );
    }

    if has_desert {
        let sand_low = [0.58, 0.44, 0.28];
        let dune_mid = [0.71, 0.56, 0.36];
        let sandstone = [0.46, 0.28, 0.19];
        let c = lerp_rgb(sand_low, dune_mid, (rel_h / 5.0).clamp(0.0, 1.0));
        return lerp_rgb(c, sandstone, (steepness * 2.4).clamp(0.0, 1.0));
    }

    let wet_sand = [0.34, 0.27, 0.19];
    let dry_sand = [0.64, 0.55, 0.39];
    let damp_moss = [0.13, 0.24, 0.09];
    let rich_forest = [0.09, 0.19, 0.07];
    let meadow = [0.18, 0.29, 0.10];
    let cliff_rock = [0.26, 0.25, 0.23];
    let slate_peak = [0.42, 0.41, 0.39];
    let snow_cap = [0.80, 0.83, 0.86];

    let base = if is_coastal {
        if rel_h < -0.6 {
            [0.10, 0.17, 0.16]
        } else if rel_h < 0.45 {
            lerp_rgb([0.22, 0.21, 0.16], wet_sand, (rel_h + 0.6) / 1.05)
        } else if rel_h < 1.95 {
            lerp_rgb(wet_sand, dry_sand, (rel_h - 0.45) / 1.5)
        } else if rel_h < 3.4 {
            lerp_rgb(dry_sand, meadow, (rel_h - 1.95) / 1.45)
        } else if rel_h < mountain_h * 0.55 {
            lerp_rgb(meadow, rich_forest, (rel_h - 3.4) / 4.5)
        } else if rel_h < mountain_h * 0.92 {
            lerp_rgb(
                rich_forest,
                slate_peak,
                (rel_h - mountain_h * 0.55) / (mountain_h * 0.37),
            )
        } else {
            lerp_rgb(
                slate_peak,
                snow_cap,
                (rel_h - mountain_h * 0.92) / (mountain_h * 0.28),
            )
        }
    } else if rel_h < 0.35 {
        lerp_rgb(wet_sand, damp_moss, (rel_h + 0.5) / 0.85)
    } else if rel_h < mountain_h * 0.48 {
        lerp_rgb(damp_moss, meadow, (rel_h - 0.35) / 4.2)
    } else if rel_h < mountain_h * 0.88 {
        lerp_rgb(
            rich_forest,
            slate_peak,
            (rel_h - mountain_h * 0.48) / (mountain_h * 0.4),
        )
    } else {
        lerp_rgb(
            slate_peak,
            snow_cap,
            (rel_h - mountain_h * 0.88) / (mountain_h * 0.24),
        )
    };

    // Blend exposed stratified cliff rock onto steep slopes (real geology look, zero cartoon green cliffs).
    let rock_mask = ((steepness - 0.14) * 3.6).clamp(0.0, 1.0);
    let col = lerp_rgb(base, cliff_rock, rock_mask);
    if theme == "cartoon" {
        [
            (col[0] * 1.25).min(0.95),
            (col[1] * 1.25).min(0.95),
            (col[2] * 1.20).min(0.95),
        ]
    } else {
        col
    }
}

fn compute_smooth_normals(positions: &[[f32; 3]], indices: &[u32]) -> Vec<[f32; 3]> {
    let mut normals = vec![[0.0f32, 0.0, 0.0]; positions.len()];
    for tri in indices.as_chunks::<3>().0 {
        let i0 = tri[0] as usize;
        let i1 = tri[1] as usize;
        let i2 = tri[2] as usize;
        let p0 = positions[i0];
        let p1 = positions[i1];
        let p2 = positions[i2];
        let e1 = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]];
        let e2 = [p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]];
        let n = [
            e1[1] * e2[2] - e1[2] * e2[1],
            e1[2] * e2[0] - e1[0] * e2[2],
            e1[0] * e2[1] - e1[1] * e2[0],
        ];
        for &idx in &[i0, i1, i2] {
            normals[idx][0] += n[0];
            normals[idx][1] += n[1];
            normals[idx][2] += n[2];
        }
    }
    for n in &mut normals {
        let len = (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt();
        if len > 1e-6 {
            n[0] /= len;
            n[1] /= len;
            n[2] /= len;
        } else {
            *n = [0.0, 1.0, 0.0];
        }
    }
    normals
}

/// Builds the complete procedural world primitives and serializes them into a spec-compliant
/// glTF 2.0 binary (`.glb`) file written atomically to `output_path`.
pub fn export_world_glb(
    req: &WorldGlbRequest,
    output_path: &Path,
) -> Result<WorldGlbExportResult, String> {
    let start = Instant::now();
    let theme = req.theme.trim().to_ascii_lowercase();
    let specs_str = req
        .world_specs
        .as_ref()
        .map(|v| v.to_string().to_ascii_lowercase())
        .unwrap_or_default();
    let concept_lc =
        format!("{} {} {}", req.world_name, req.concept, specs_str).to_ascii_lowercase();
    let is_coastal = concept_lc.contains("sea")
        || concept_lc.contains("beach")
        || concept_lc.contains("ocean")
        || concept_lc.contains("coast")
        || concept_lc.contains("island")
        || concept_lc.contains("shore")
        || concept_lc.contains("bay");
    let has_desert = !is_coastal
        && (concept_lc.contains("desert")
            || concept_lc.contains("dune")
            || concept_lc.contains("canyon"));
    let has_people = concept_lc.contains("people")
        || concept_lc.contains("person")
        || concept_lc.contains("human")
        || concept_lc.contains("traveler")
        || concept_lc.contains("villager")
        || concept_lc.contains("beach");
    let has_forest = !has_desert
        || concept_lc.contains("forest")
        || concept_lc.contains("tree")
        || concept_lc.contains("plant");

    let spec_elev_m = req
        .world_specs
        .as_ref()
        .and_then(|s| s.get("terrain"))
        .and_then(|t| t.get("elevation_m"))
        .and_then(|v| v.as_f64())
        .map(|v| (v as f32 / 10.0).clamp(10.0, 38.0));
    let spec_water_m = req
        .world_specs
        .as_ref()
        .and_then(|s| s.get("hydrology"))
        .and_then(|h| h.get("water_level_m"))
        .and_then(|v| v.as_f64())
        .map(|v| v as f32);

    let res = req
        .resolution
        .unwrap_or(if req.disallow_low_poly { 64 } else { 36 })
        .clamp(24, 96);
    let size_m = sanitize_finite(req.size_m.unwrap_or(92.0), 92.0, 32.0, 180.0);
    let mountain_h = sanitize_finite(
        req.mountain_height_m
            .or(spec_elev_m)
            .unwrap_or(if is_coastal { 19.5 } else { 18.0 }),
        18.0,
        6.0,
        42.0,
    );
    let water_level = sanitize_finite(
        req.water_level_m.or(spec_water_m).unwrap_or(0.0),
        0.0,
        -6.0,
        12.0,
    );
    let has_water = !has_desert
        || concept_lc.contains("oasis")
        || concept_lc.contains("river")
        || concept_lc.contains("lake");

    let materials = vec![
        GlbMaterial {
            name: "terrain_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: if theme == "scifi" { 0.35 } else { 0.02 },
            roughness: if theme == "scifi" { 0.42 } else { 0.86 },
            double_sided: false,
            alpha_blend: false,
        },
        GlbMaterial {
            name: "water_pbr",
            base_color: if is_coastal {
                [0.05, 0.24, 0.34, 0.86]
            } else {
                [0.06, 0.22, 0.30, 0.84]
            },
            metallic: 0.08,
            roughness: 0.10,
            double_sided: true,
            alpha_blend: true,
        },
        GlbMaterial {
            name: "rock_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.04,
            roughness: 0.88,
            double_sided: false,
            alpha_blend: false,
        },
        GlbMaterial {
            name: "trunk_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.0,
            roughness: 0.94,
            double_sided: false,
            alpha_blend: false,
        },
        GlbMaterial {
            name: "foliage_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.0,
            roughness: 0.78,
            double_sided: true,
            alpha_blend: false,
        },
        GlbMaterial {
            name: "figure_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.02,
            roughness: 0.68,
            double_sided: false,
            alpha_blend: false,
        },
    ];

    // 1. High-tessellation smooth-normal terrain mesh.
    let mut terrain = GlbPrimitive::new("Terrain", 0);
    let stride = res + 1;
    let mut heights = Vec::with_capacity((stride * stride) as usize);
    for iz in 0..=res {
        let v = iz as f32 / res as f32;
        let z = (v - 0.5) * size_m;
        for ix in 0..=res {
            let u = ix as f32 / res as f32;
            let x = (u - 0.5) * size_m;
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            heights.push(y);
            terrain.positions.push([x, y, z]);
            terrain.uvs.push([u * 8.0, v * 8.0]);
        }
    }
    for iz in 0..res {
        for ix in 0..res {
            let a = iz * stride + ix;
            let b = a + 1;
            let c = a + stride;
            let d = c + 1;
            terrain.indices.extend_from_slice(&[a, c, b, b, c, d]);
        }
    }
    terrain.normals = compute_smooth_normals(&terrain.positions, &terrain.indices);
    terrain.colors = terrain
        .positions
        .iter()
        .zip(terrain.normals.iter())
        .map(|(p, n)| {
            terrain_pbr_color(
                p[1],
                water_level,
                n[1],
                mountain_h,
                is_coastal,
                has_desert,
                &theme,
            )
        })
        .collect();

    // 2. Rippled coastal sea / valley water surface.
    let mut water = GlbPrimitive::new("WaterSurface", 1);
    if has_water {
        let wres: u32 = 36;
        let wstride = wres + 1;
        for iz in 0..=wres {
            let v = iz as f32 / wres as f32;
            let z = (v - 0.5) * size_m;
            for ix in 0..=wres {
                let u = ix as f32 / wres as f32;
                let x = (u - 0.5) * size_m;
                let swell =
                    ((x * 0.24 + z * 0.19).sin() * 0.08) + ((x * 0.51 - z * 0.42).cos() * 0.04);
                water.positions.push([x, water_level + swell, z]);
                water.uvs.push([u * 12.0, v * 12.0]);
                water.colors.push([0.08, 0.34, 0.44]);
            }
        }
        for iz in 0..wres {
            for ix in 0..wres {
                let a = iz * wstride + ix;
                let b = a + 1;
                let c = a + wstride;
                let d = c + 1;
                water.indices.extend_from_slice(&[a, c, b, b, c, d]);
            }
        }
        water.normals = compute_smooth_normals(&water.positions, &water.indices);
    }

    // 3. Deterministic rocks, forest trees, and optional grounded beach figures.
    let mut rng = DeterministicRng::from_seed(req.seed.wrapping_add(77));
    let mut rocks = GlbPrimitive::new("CoastalBoulders", 2);
    let mut trunks = GlbPrimitive::new("TreeTrunks", 3);
    let mut foliage = GlbPrimitive::new("TreeCanopies", 4);
    let mut figures = GlbPrimitive::new("Figures", 5);

    let rock_base = generate_uv_sphere(
        1.0,
        if req.disallow_low_poly { 8 } else { 6 },
        if req.disallow_low_poly { 12 } else { 8 },
    );
    let trunk_base = generate_cylinder(0.22, 1.0, if req.disallow_low_poly { 10 } else { 6 });
    let crown_sphere = generate_uv_sphere(
        1.0,
        if req.disallow_low_poly { 7 } else { 5 },
        if req.disallow_low_poly { 10 } else { 7 },
    );
    let head_base = generate_uv_sphere(0.14, 6, 8);
    let torso_base = generate_cylinder(0.17, 0.72, 8);

    let mut boulder_count = 0usize;
    let rock_targets = if req.disallow_low_poly { 38 } else { 20 };
    for _ in 0..160 {
        if boulder_count >= rock_targets {
            break;
        }
        let x = rng.range_f32(-size_m * 0.44, size_m * 0.44);
        let z = rng.range_f32(-size_m * 0.44, size_m * 0.44);
        let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
        if y < water_level - 0.35 || y > mountain_h * 0.85 {
            continue;
        }
        let r = rng.range_f32(0.55, 2.35);
        let sy = r * rng.range_f32(0.45, 0.82);
        let shade = rng.range_f32(0.24, 0.44);
        rocks.append_mesh_with_color(
            &rock_base,
            [x, y + sy * 0.25, z],
            [
                r * rng.range_f32(0.85, 1.3),
                sy,
                r * rng.range_f32(0.85, 1.25),
            ],
            [shade, shade * 0.98, shade * 0.94],
            rng.range_f32(0.0, std::f32::consts::TAU),
        );
        boulder_count += 1;
    }

    let mut tree_count = 0usize;
    if has_forest {
        let tree_targets = if req.disallow_low_poly { 78 } else { 38 };
        for _ in 0..380 {
            if tree_count >= tree_targets {
                break;
            }
            let x = rng.range_f32(-size_m * 0.43, size_m * 0.43);
            let z = rng.range_f32(-size_m * 0.43, size_m * 0.43);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let min_tree_y = if is_coastal {
                water_level + 2.3
            } else {
                water_level + 0.8
            };
            if y < min_tree_y || y > mountain_h * 0.62 {
                continue;
            }
            // Check slope with quick finite difference so trees never cling to vertical cliffs.
            let hx = sample_world_height(
                req.seed,
                x + 0.9,
                z,
                size_m,
                mountain_h,
                is_coastal,
                has_desert,
            );
            let hz = sample_world_height(
                req.seed,
                x,
                z + 0.9,
                size_m,
                mountain_h,
                is_coastal,
                has_desert,
            );
            if (hx - y).abs() > 0.85 || (hz - y).abs() > 0.85 {
                continue;
            }
            let tree_h = rng.range_f32(2.6, 5.2);
            let yaw = rng.range_f32(0.0, std::f32::consts::TAU);
            trunks.append_mesh_with_color(
                &trunk_base,
                [x, y + tree_h * 0.45, z],
                [
                    rng.range_f32(0.85, 1.35),
                    tree_h * 0.9,
                    rng.range_f32(0.85, 1.35),
                ],
                [0.24, 0.16, 0.10],
                yaw,
            );
            // Layered organic foliage clusters instead of a single flat cartoon cone.
            let layers = if req.disallow_low_poly { 3 } else { 2 };
            for l in 0..layers {
                let lf = l as f32;
                let r = (1.55 - lf * 0.34) * rng.range_f32(0.85, 1.18);
                let g = rng.range_f32(0.20, 0.34) + lf * 0.04;
                foliage.append_mesh_with_color(
                    &crown_sphere,
                    [
                        x + rng.range_f32(-0.35, 0.35),
                        y + tree_h * 0.78 + lf * 0.92,
                        z + rng.range_f32(-0.35, 0.35),
                    ],
                    [r, r * rng.range_f32(0.68, 0.92), r],
                    [g * 0.36, g, g * 0.30],
                    yaw + lf * 1.1,
                );
            }
            tree_count += 1;
        }
    }

    let mut figure_count = 0usize;
    if has_people {
        let palette = [
            [0.74, 0.36, 0.24],
            [0.22, 0.44, 0.66],
            [0.78, 0.66, 0.28],
            [0.68, 0.66, 0.62],
            [0.28, 0.56, 0.48],
        ];
        for _ in 0..180 {
            if figure_count >= 12 {
                break;
            }
            let x = rng.range_f32(-size_m * 0.30, size_m * 0.30);
            let z = rng.range_f32(-size_m * 0.12, size_m * 0.28);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let target_min = if is_coastal {
                water_level + 0.35
            } else {
                water_level + 0.4
            };
            let target_max = if is_coastal {
                water_level + 2.1
            } else {
                water_level + 4.0
            };
            if y < target_min || y > target_max {
                continue;
            }
            let attire = palette[figure_count % palette.len()];
            // Torso + legs seated cleanly on terrain height y.
            figures.append_mesh_with_color(
                &torso_base,
                [x, y + 0.85, z],
                [1.0, 1.35, 0.72],
                attire,
                rng.range_f32(0.0, std::f32::consts::TAU),
            );
            figures.append_mesh_with_color(
                &head_base,
                [x, y + 1.56, z],
                [1.0, 1.05, 1.0],
                [0.62, 0.44, 0.32],
                0.0,
            );
            figure_count += 1;
        }
    }

    let primitives: Vec<GlbPrimitive> = [terrain, water, rocks, trunks, foliage, figures]
        .into_iter()
        .filter(|p| !p.positions.is_empty() && !p.indices.is_empty())
        .collect();

    let mut total_vertices = 0usize;
    let mut total_triangles = 0usize;
    for p in &primitives {
        total_vertices += p.positions.len();
        total_triangles += p.indices.len() / 3;
    }

    let glb_bytes = encode_glb(&primitives, &materials);

    if let Some(parent) = output_path.parent() {
        fs::create_dir_all(parent).map_err(|e| {
            format!(
                "failed to create parent directory {}: {e}",
                parent.display()
            )
        })?;
    }
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let tmp_path = output_path.with_extension(format!("glb.{stamp}.tmp"));
    fs::write(&tmp_path, &glb_bytes)
        .map_err(|e| format!("failed to write temp GLB {}: {e}", tmp_path.display()))?;
    if output_path.exists() {
        let _ = fs::remove_file(output_path);
    }
    fs::rename(&tmp_path, output_path)
        .map_err(|e| format!("failed to finalize GLB {}: {e}", output_path.display()))?;

    Ok(WorldGlbExportResult {
        glb_path: output_path.to_string_lossy().to_string(),
        bytes_written: glb_bytes.len() as u64,
        vertex_count: total_vertices,
        triangle_count: total_triangles,
        material_count: materials.len(),
        node_count: primitives.len(),
        seed: req.seed,
        theme,
        is_coastal,
        has_water,
        tree_count,
        boulder_count,
        figure_count,
        elapsed_ms: start.elapsed().as_millis() as u64,
    })
}

fn pad4(buf: &mut Vec<u8>, byte: u8) {
    while !buf.len().is_multiple_of(4) {
        buf.push(byte);
    }
}

fn push_f32_slice(buf: &mut Vec<u8>, values: &[f32]) -> (usize, usize) {
    pad4(buf, 0);
    let offset = buf.len();
    for v in values {
        buf.extend_from_slice(&v.to_le_bytes());
    }
    (offset, buf.len() - offset)
}

fn push_u32_slice(buf: &mut Vec<u8>, values: &[u32]) -> (usize, usize) {
    pad4(buf, 0);
    let offset = buf.len();
    for v in values {
        buf.extend_from_slice(&v.to_le_bytes());
    }
    (offset, buf.len() - offset)
}

fn encode_glb(primitives: &[GlbPrimitive], materials: &[GlbMaterial]) -> Vec<u8> {
    let mut bin = Vec::<u8>::new();
    let mut buffer_views = Vec::<serde_json::Value>::new();
    let mut accessors = Vec::<serde_json::Value>::new();
    let mut meshes = Vec::<serde_json::Value>::new();
    let mut nodes = Vec::<serde_json::Value>::new();
    let mut scene_nodes = Vec::<usize>::new();

    for (mesh_idx, prim) in primitives.iter().enumerate() {
        let mut min_p = [f32::MAX; 3];
        let mut max_p = [f32::MIN; 3];
        let mut flat_pos = Vec::with_capacity(prim.positions.len() * 3);
        for p in &prim.positions {
            for k in 0..3 {
                min_p[k] = min_p[k].min(p[k]);
                max_p[k] = max_p[k].max(p[k]);
                flat_pos.push(p[k]);
            }
        }
        let mut flat_nrm = Vec::with_capacity(prim.normals.len() * 3);
        for n in &prim.normals {
            flat_nrm.extend_from_slice(n);
        }
        let mut flat_col = Vec::with_capacity(prim.colors.len() * 3);
        for c in &prim.colors {
            flat_col.extend_from_slice(c);
        }
        let mut flat_uv = Vec::with_capacity(prim.uvs.len() * 2);
        for uv in &prim.uvs {
            flat_uv.extend_from_slice(uv);
        }

        let (pos_off, pos_len) = push_f32_slice(&mut bin, &flat_pos);
        let pos_bv = buffer_views.len();
        buffer_views.push(
            json!({ "buffer": 0, "byteOffset": pos_off, "byteLength": pos_len, "target": 34962 }),
        );
        let pos_acc = accessors.len();
        accessors.push(json!({
            "bufferView": pos_bv,
            "componentType": 5126,
            "count": prim.positions.len(),
            "type": "VEC3",
            "min": [min_p[0], min_p[1], min_p[2]],
            "max": [max_p[0], max_p[1], max_p[2]],
        }));

        let (nrm_off, nrm_len) = push_f32_slice(&mut bin, &flat_nrm);
        let nrm_bv = buffer_views.len();
        buffer_views.push(
            json!({ "buffer": 0, "byteOffset": nrm_off, "byteLength": nrm_len, "target": 34962 }),
        );
        let nrm_acc = accessors.len();
        accessors.push(json!({
            "bufferView": nrm_bv,
            "componentType": 5126,
            "count": prim.normals.len(),
            "type": "VEC3",
        }));

        let (col_off, col_len) = push_f32_slice(&mut bin, &flat_col);
        let col_bv = buffer_views.len();
        buffer_views.push(
            json!({ "buffer": 0, "byteOffset": col_off, "byteLength": col_len, "target": 34962 }),
        );
        let col_acc = accessors.len();
        accessors.push(json!({
            "bufferView": col_bv,
            "componentType": 5126,
            "count": prim.colors.len(),
            "type": "VEC3",
        }));

        let (uv_off, uv_len) = push_f32_slice(&mut bin, &flat_uv);
        let uv_bv = buffer_views.len();
        buffer_views.push(
            json!({ "buffer": 0, "byteOffset": uv_off, "byteLength": uv_len, "target": 34962 }),
        );
        let uv_acc = accessors.len();
        accessors.push(json!({
            "bufferView": uv_bv,
            "componentType": 5126,
            "count": prim.uvs.len(),
            "type": "VEC2",
        }));

        let (idx_off, idx_len) = push_u32_slice(&mut bin, &prim.indices);
        let idx_bv = buffer_views.len();
        buffer_views.push(
            json!({ "buffer": 0, "byteOffset": idx_off, "byteLength": idx_len, "target": 34963 }),
        );
        let idx_acc = accessors.len();
        accessors.push(json!({
            "bufferView": idx_bv,
            "componentType": 5125,
            "count": prim.indices.len(),
            "type": "SCALAR",
        }));

        meshes.push(json!({
            "name": prim.name,
            "primitives": [{
                "attributes": {
                    "POSITION": pos_acc,
                    "NORMAL": nrm_acc,
                    "COLOR_0": col_acc,
                    "TEXCOORD_0": uv_acc,
                },
                "indices": idx_acc,
                "material": prim.material_idx,
            }]
        }));
        nodes.push(json!({ "name": prim.name, "mesh": mesh_idx }));
        scene_nodes.push(mesh_idx);
    }

    pad4(&mut bin, 0x00);

    let mats_json: Vec<serde_json::Value> = materials
        .iter()
        .map(|m| {
            let mut obj = json!({
                "name": m.name,
                "pbrMetallicRoughness": {
                    "baseColorFactor": m.base_color,
                    "metallicFactor": m.metallic,
                    "roughnessFactor": m.roughness,
                },
                "doubleSided": m.double_sided,
            });
            if m.alpha_blend {
                obj["alphaMode"] = json!("BLEND");
            }
            obj
        })
        .collect();

    let root = json!({
        "asset": { "version": "2.0", "generator": "LOKARA lokara_core world_glb" },
        "scene": 0,
        "scenes": [{ "name": "LokaraWorld", "nodes": scene_nodes }],
        "nodes": nodes,
        "meshes": meshes,
        "materials": mats_json,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{ "byteLength": bin.len() }],
    });

    let mut json_bytes = serde_json::to_vec(&root).unwrap_or_default();
    pad4(&mut json_bytes, b' ');

    let total_len = 12 + 8 + json_bytes.len() + 8 + bin.len();
    let mut out = Vec::with_capacity(total_len);
    // GLB header: magic "glTF" (0x46546C67), version 2, totalLength
    out.extend_from_slice(&0x4654_6C67u32.to_le_bytes());
    out.extend_from_slice(&2u32.to_le_bytes());
    out.extend_from_slice(&(total_len as u32).to_le_bytes());
    // Chunk 0: JSON (0x4E4F534A)
    out.extend_from_slice(&(json_bytes.len() as u32).to_le_bytes());
    out.extend_from_slice(&0x4E4F_534Au32.to_le_bytes());
    out.extend_from_slice(&json_bytes);
    // Chunk 1: BIN\0 (0x004E4942)
    out.extend_from_slice(&(bin.len() as u32).to_le_bytes());
    out.extend_from_slice(&0x004E_4942u32.to_le_bytes());
    out.extend_from_slice(&bin);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exports_valid_coastal_photoreal_glb_with_pbr_primitives() {
        let dir = std::env::temp_dir().join(format!(
            "lokara_world_glb_test_{}",
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let out_path = dir.join("scene/world.glb");
        let req = WorldGlbRequest {
            world_name: "A Sea View Valley".into(),
            concept: "Ultra photorealistic sea, beach, forest, mountain, and people on beach"
                .into(),
            theme: "photorealistic".into(),
            disallow_low_poly: true,
            seed: 9001,
            resolution: Some(36),
            size_m: Some(80.0),
            water_level_m: Some(0.0),
            mountain_height_m: Some(18.0),
            world_specs: None,
        };
        let res = export_world_glb(&req, &out_path).expect("GLB export should succeed");
        assert!(out_path.exists());
        assert!(res.is_coastal);
        assert!(res.has_water);
        assert!(res.triangle_count > 3000);
        assert!(res.tree_count > 0);
        assert!(res.boulder_count > 0);

        let bytes = fs::read(&out_path).unwrap();
        assert!(bytes.len() > 1000);
        assert_eq!(&bytes[0..4], b"glTF");
        let version = u32::from_le_bytes(bytes[4..8].try_into().unwrap());
        assert_eq!(version, 2);
        let declared_len = u32::from_le_bytes(bytes[8..12].try_into().unwrap()) as usize;
        assert_eq!(declared_len, bytes.len());
        let json_len = u32::from_le_bytes(bytes[12..16].try_into().unwrap()) as usize;
        assert_eq!(&bytes[16..20], b"JSON");
        let json_slice = &bytes[20..20 + json_len];
        let parsed: serde_json::Value = serde_json::from_slice(json_slice).expect("valid GLB JSON");
        assert_eq!(parsed["asset"]["version"], "2.0");
        assert!(parsed["meshes"].as_array().unwrap().len() >= 4);
        assert_eq!(&bytes[20 + json_len + 4..20 + json_len + 8], b"BIN\0");

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn sanitizes_nan_inputs_and_respects_world_specs_biome() {
        let dir = std::env::temp_dir().join(format!(
            "lokara_world_glb_nan_{}",
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let out_path = dir.join("scene/world.glb");
        let req = WorldGlbRequest {
            world_name: "Quiet Cove".into(),
            concept: "Lush misty hills".into(),
            theme: "cinematic".into(),
            disallow_low_poly: true,
            seed: 42,
            resolution: Some(28),
            size_m: Some(f32::NAN),
            water_level_m: Some(f32::INFINITY),
            mountain_height_m: Some(f32::NEG_INFINITY),
            world_specs: Some(json!({
                "terrain": { "elevation_m": 220 },
                "hydrology": { "type": "coastal bay", "water_level_m": 0.25 }
            })),
        };
        let res = export_world_glb(&req, &out_path).expect("NaN inputs must be sanitized");
        assert!(res.is_coastal);
        assert!(res.has_water);
        assert!(res.bytes_written > 1000);
        let _ = fs::remove_dir_all(&dir);
    }
}
