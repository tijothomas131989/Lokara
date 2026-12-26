//! Deterministic binary glTF 2.0 (`.glb`) world exporter with embedded procedural PBR textures.
//!
//! Consumes the approved Generate World JSON spec (`world_name`, `concept`, `theme`,
//! `disallow_low_poly`, `seed`, `world_specs`), reuses `lokara_engine::terrain`,
//! `lokara_engine::world_textures`, and `lokara_domain::geometry`, and emits a self-contained
//! `.glb` file featuring:
//! - High-tessellation smooth-normal terrain with embedded albedo/normal/roughness PNG maps
//! - Depth-feathered 64×64 ocean/lake surface with white shoreline foam & wave normal map
//! - Fractured, fBM-displaced granite/basalt boulders with rock albedo & normal maps
//! - Organic curved coastal palms with arching V-fronds & multi-branched broadleaf/pine trees
//!   with irregular displaced leaf-tuft clusters and baked inner AO
//! - Coastal driftwood logs, beach-grass tufts, and naturally proportioned human silhouettes
//! - Atomic `.tmp` + rename write with validated glTF 2.0 header and accessor bounds

use std::fs;
use std::path::Path;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use lokara_domain::geometry::{generate_cylinder, generate_uv_sphere, MeshBuffer};
use lokara_domain::math::DeterministicRng;
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::terrain::{fbm_2d, ridged_fbm_2d};
use crate::world_textures::{generate_world_pbr_textures, WorldPbrTextures};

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
    /// Optional app quality profile (`draft`, `balanced`, `high`, `studio`, `ultra`).
    #[serde(default)]
    pub quality_profile: Option<String>,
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
    pub texture_count: usize,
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
    base_color_tex: Option<usize>,
    normal_tex: Option<(usize, f32)>,
    mr_tex: Option<usize>,
}

struct GlbPrimitive {
    name: &'static str,
    material_idx: usize,
    positions: Vec<[f32; 3]>,
    normals: Vec<[f32; 3]>,
    colors: Vec<[f32; 4]>,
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
        tilt_x: f32,
    ) {
        let base = self.positions.len() as u32;
        let cy = yaw_rad.cos();
        let sy = yaw_rad.sin();
        let cx = tilt_x.cos();
        let sx = tilt_x.sin();
        for v in &mesh.vertices {
            let px = v.position[0] * scale[0];
            let py = v.position[1] * scale[1];
            let pz = v.position[2] * scale[2];
            // Tilt around X first, then rotate around Y.
            let ty = py * cx - pz * sx;
            let tz = py * sx + pz * cx;
            let rx = px * cy - tz * sy;
            let rz = px * sy + tz * cy;
            self.positions
                .push([rx + offset[0], ty + offset[1], rz + offset[2]]);

            let nx = v.normal[0] / scale[0].max(0.05);
            let ny = v.normal[1] / scale[1].max(0.05);
            let nz = v.normal[2] / scale[2].max(0.05);
            let tny = ny * cx - nz * sx;
            let tnz = ny * sx + nz * cx;
            let rnx = nx * cy - tnz * sy;
            let rnz = nx * sy + tnz * cy;
            let nlen = (rnx * rnx + tny * tny + rnz * rnz).sqrt().max(1e-5);
            self.normals.push([rnx / nlen, tny / nlen, rnz / nlen]);
            self.colors.push([color[0], color[1], color[2], 1.0]);
            self.uvs.push(v.uv);
        }
        for &idx in &mesh.indices {
            self.indices.push(base + idx);
        }
    }

    #[allow(clippy::too_many_arguments)]
    fn append_displaced_rock(
        &mut self,
        mesh: &MeshBuffer,
        seed: u64,
        offset: [f32; 3],
        scale: [f32; 3],
        base_color: [f32; 3],
        yaw_rad: f32,
        wet_line_y: f32,
    ) {
        let base = self.positions.len() as u32;
        let cy = yaw_rad.cos();
        let sy = yaw_rad.sin();
        let mut local_pos = Vec::with_capacity(mesh.vertices.len());
        for v in &mesh.vertices {
            let dir = v.position;
            let n1 = fbm_2d(seed, dir[0] * 1.9 + dir[2] * 1.3, dir[1] * 2.1, 3);
            let n2 = ridged_fbm_2d(
                seed.wrapping_add(41),
                dir[0] * 2.7,
                dir[2] * 2.7 + dir[1],
                3,
            );
            let bottom_flatten = if dir[1] < -0.35 { 0.80 } else { 1.0 };
            let disp = (0.74 + n1 * 0.28 + n2 * 0.26).clamp(0.58, 1.32);
            let sx = dir[0] * disp * scale[0];
            let sy_p = dir[1] * disp * bottom_flatten * scale[1];
            let sz = dir[2] * disp * scale[2];
            let rx = sx * cy - sz * sy;
            let rz = sx * sy + sz * cy;
            local_pos.push([rx + offset[0], sy_p + offset[1], rz + offset[2]]);
        }
        let local_nrm = compute_smooth_normals(&local_pos, &mesh.indices);
        for (idx, p) in local_pos.iter().enumerate() {
            let n = local_nrm[idx];
            let v = &mesh.vertices[idx];
            let wet_t = ((wet_line_y + 0.55 - p[1]) / 0.9).clamp(0.0, 1.0);
            let moss_t = ((n[1] - 0.62) * 2.5).clamp(0.0, 1.0) * (1.0 - wet_t) * 0.32;
            let ao = (0.68 + 0.32 * ((n[1] + 1.0) * 0.5)).clamp(0.55, 1.0);
            let col = lerp_rgb(base_color, [0.16, 0.24, 0.12], moss_t);
            let dark = lerp_rgb(
                col,
                [col[0] * 0.48, col[1] * 0.50, col[2] * 0.52],
                wet_t * 0.85,
            );
            self.positions.push(*p);
            self.normals.push(n);
            self.colors
                .push([dark[0] * ao, dark[1] * ao, dark[2] * ao, 1.0]);
            self.uvs.push([v.uv[0] * 2.0, v.uv[1] * 2.0]);
        }
        for &idx in &mesh.indices {
            self.indices.push(base + idx);
        }
    }

    fn append_displaced_foliage_tuft(
        &mut self,
        mesh: &MeshBuffer,
        seed: u64,
        offset: [f32; 3],
        scale: [f32; 3],
        base_color: [f32; 3],
        yaw_rad: f32,
    ) {
        let base = self.positions.len() as u32;
        let cy = yaw_rad.cos();
        let sy = yaw_rad.sin();
        let mut local_pos = Vec::with_capacity(mesh.vertices.len());
        for v in &mesh.vertices {
            let d = v.position;
            let n = fbm_2d(seed, d[0] * 3.1 + d[1] * 1.8, d[2] * 3.1 - d[1] * 1.5, 3);
            let n2 = fbm_2d(
                seed.wrapping_add(97),
                d[0] * 5.8,
                d[2] * 5.8 + d[1] * 4.2,
                2,
            );
            let lobe = ((d[0] * 4.8 + d[2] * 4.2).sin() * (d[1] * 3.7).cos()).abs() * 0.34;
            let disp = (0.52 + n * 0.52 + n2 * 0.24 + lobe).clamp(0.46, 1.48);
            let sx = d[0] * disp * scale[0];
            let sy_p = d[1] * disp * scale[1];
            let sz = d[2] * disp * scale[2];
            let rx = sx * cy - sz * sy;
            let rz = sx * sy + sz * cy;
            local_pos.push([rx + offset[0], sy_p + offset[1], rz + offset[2]]);
        }
        let local_nrm = compute_smooth_normals(&local_pos, &mesh.indices);
        for (idx, p) in local_pos.iter().enumerate() {
            let n = local_nrm[idx];
            let v = &mesh.vertices[idx];
            let h_ao = ((p[1] - offset[1]) / scale[1].max(0.25) + 0.65).clamp(0.0, 1.0);
            let sky_ao = (0.22 + 0.48 * ((n[1] + 0.92) * 0.52) + 0.42 * h_ao).clamp(0.18, 1.06);
            let warm = 0.92 + h_ao * 0.16;
            let tip = [
                (base_color[0] * warm * sky_ao).min(0.84),
                (base_color[1] * (0.96 + h_ao * 0.08) * sky_ao).min(0.86),
                (base_color[2] * 0.80 * sky_ao).min(0.68),
            ];
            self.positions.push(*p);
            self.normals.push(n);
            self.colors.push([tip[0], tip[1], tip[2], 1.0]);
            self.uvs.push([v.uv[0] * 3.5, v.uv[1] * 3.5]);
        }
        for &idx in &mesh.indices {
            self.indices.push(base + idx);
        }
    }

    fn append_palm_frond(
        &mut self,
        origin: [f32; 3],
        yaw_rad: f32,
        pitch_rad: f32,
        length: f32,
        width: f32,
        color: [f32; 3],
    ) {
        let base = self.positions.len() as u32;
        let segs = 6usize;
        let dir_x = yaw_rad.sin();
        let dir_z = yaw_rad.cos();
        let right_x = dir_z;
        let right_z = -dir_x;

        for i in 0..=segs {
            let t = i as f32 / segs as f32;
            let reach = t * length;
            let droop = reach * pitch_rad.tan() - t * t * length * 0.62;
            let w = width * (1.0 - (t - 0.35).abs() * 1.45).clamp(0.08, 1.0);
            let cx = origin[0] + dir_x * reach;
            let cy = origin[1] + droop;
            let cz = origin[2] + dir_z * reach;
            let shade = 0.72 + t * 0.32;
            let c = [color[0] * shade, color[1] * shade, color[2] * shade, 1.0];

            // V-folded spine + left/right drooping edges for real arching frond silhouette.
            self.positions
                .push([cx - right_x * w, cy - w * 0.28, cz - right_z * w]);
            self.normals.push([-right_x * 0.3, 0.9, -right_z * 0.3]);
            self.colors.push(c);
            self.uvs.push([0.0, t * 2.0]);

            self.positions.push([cx, cy + w * 0.08, cz]);
            self.normals.push([0.0, 1.0, 0.0]);
            self.colors.push(c);
            self.uvs.push([0.5, t * 2.0]);

            self.positions
                .push([cx + right_x * w, cy - w * 0.28, cz + right_z * w]);
            self.normals.push([right_x * 0.3, 0.9, right_z * 0.3]);
            self.colors.push(c);
            self.uvs.push([1.0, t * 2.0]);
        }

        for i in 0..segs as u32 {
            let r0 = base + i * 3;
            let r1 = r0 + 3;
            // Left blade
            self.indices
                .extend_from_slice(&[r0, r1, r0 + 1, r0 + 1, r1, r1 + 1]);
            // Right blade
            self.indices
                .extend_from_slice(&[r0 + 1, r1 + 1, r0 + 2, r0 + 2, r1 + 1, r1 + 2]);
        }
    }

    fn append_grass_tuft(&mut self, origin: [f32; 3], scale: f32, yaw_rad: f32, color: [f32; 3]) {
        let blades = 5usize;
        for blade in 0..blades {
            let ang = yaw_rad + blade as f32 * (std::f32::consts::TAU / blades as f32);
            let dx = ang.cos();
            let dz = ang.sin();
            let rx = -dz * 0.09 * scale;
            let rz = dx * 0.09 * scale;
            let reach = (0.28 + (blade % 2) as f32 * 0.14) * scale;
            let h = (0.34 + ((blade * 7) % 3) as f32 * 0.08) * scale;
            let base = self.positions.len() as u32;
            let dark = [color[0] * 0.62, color[1] * 0.64, color[2] * 0.58, 1.0];
            let lit = [
                (color[0] * 1.12).min(0.88),
                (color[1] * 1.10).min(0.88),
                (color[2] * 0.90).min(0.82),
                1.0,
            ];
            self.positions
                .push([origin[0] - rx, origin[1], origin[2] - rz]);
            self.positions
                .push([origin[0] + rx, origin[1], origin[2] + rz]);
            self.positions.push([
                origin[0] + dx * reach,
                origin[1] + h,
                origin[2] + dz * reach,
            ]);
            for _ in 0..3 {
                self.normals.push([dx * 0.25, 0.94, dz * 0.25]);
            }
            self.colors.extend_from_slice(&[dark, dark, lit]);
            self.uvs
                .extend_from_slice(&[[0.0, 0.0], [1.0, 0.0], [0.5, 1.0]]);
            self.indices.extend_from_slice(&[base, base + 1, base + 2]);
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

    let fbm = fbm_2d(seed, x * 0.036, z * 0.036, 5);
    let detail = fbm_2d(seed.wrapping_add(97), x * 0.16, z * 0.16, 4) - 0.5;
    let ridge = ridged_fbm_2d(seed.wrapping_add(313), x * 0.034, z * 0.034, 5);

    if is_coastal {
        let coast_curve = (x * 0.052 + 0.35).sin() * 0.14 + (fbm - 0.5) * 0.24;
        let land_t = ((-nz + 0.20) + coast_curve).clamp(-0.65, 1.5);
        if land_t <= 0.0 {
            return (land_t * 5.4 - 0.32 + detail * 0.35).max(-4.5);
        }
        let beach = (land_t / 0.28).clamp(0.0, 1.0) * 1.55;
        let forest_t = ((land_t - 0.22) / 0.46).clamp(0.0, 1.0);
        let forest = forest_t * forest_t * 5.6 + forest_t * (fbm - 0.32) * 4.2;
        let mtn_t = ((land_t - 0.48) / 0.62).clamp(0.0, 1.0);
        let mtn = mtn_t.powf(1.55) * mountain_h * (0.50 + 0.78 * ridge);
        let side_wings = ((nx.abs() - 0.62).max(0.0) * 2.5) * (land_t * 0.60).clamp(0.0, 1.0);
        beach + forest + mtn + side_wings * 5.5 + detail * (0.40 + mtn_t * 1.9)
    } else if has_desert {
        let dune = ((x * 0.09 + fbm * 2.6).sin() * 0.5 + 0.5).powf(1.4) * 3.8;
        let mesa = ((ridge - 0.45).max(0.0) * 2.4).min(1.0) * mountain_h * 0.72;
        dune + mesa + detail * 0.55 - 0.4
    } else {
        let valley_dist = (nx * nx * 1.15 + (nz * 0.32).powi(2)).sqrt();
        let basin = (valley_dist.clamp(0.0, 1.35)).powf(1.65);
        let ridge_peaks = basin * mountain_h * (0.45 + 0.65 * ridge);
        let hills = (fbm - 0.3) * 4.8;
        let river_carve = (-(x / 10.5).powi(2)).exp() * 2.2;
        (ridge_peaks + hills - river_carve + detail * 0.95).max(-2.6)
    }
}

#[allow(clippy::too_many_arguments)]
fn terrain_pbr_color(
    height: f32,
    water_level: f32,
    slope_up: f32,
    mountain_h: f32,
    is_coastal: bool,
    has_desert: bool,
    theme: &str,
    variation: f32,
) -> [f32; 3] {
    let rel_h = height - water_level;
    let steepness = (1.0 - slope_up.clamp(0.0, 1.0)).clamp(0.0, 1.0);
    let v = (0.90 + variation * 0.22).clamp(0.78, 1.12);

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

    let submerged_sand = [0.12, 0.22, 0.20];
    let wet_sand = [0.32, 0.24, 0.16];
    let dry_sand = [0.64, 0.54, 0.37];
    let coastal_grass = [0.20, 0.30, 0.12];
    let rich_forest = [0.09, 0.19, 0.07];
    let cliff_rock = [0.27, 0.26, 0.24];
    let slate_peak = [0.44, 0.42, 0.40];
    let snow_cap = [0.84, 0.86, 0.88];

    let base = if is_coastal {
        if rel_h < -0.7 {
            submerged_sand
        } else if rel_h < 0.42 {
            lerp_rgb(submerged_sand, wet_sand, (rel_h + 0.7) / 1.12)
        } else if rel_h < 1.85 {
            lerp_rgb(wet_sand, dry_sand, (rel_h - 0.42) / 1.43)
        } else if rel_h < 3.2 {
            lerp_rgb(dry_sand, coastal_grass, (rel_h - 1.85) / 1.35)
        } else if rel_h < mountain_h * 0.52 {
            lerp_rgb(coastal_grass, rich_forest, (rel_h - 3.2) / 4.2)
        } else if rel_h < mountain_h * 0.88 {
            lerp_rgb(
                rich_forest,
                slate_peak,
                (rel_h - mountain_h * 0.52) / (mountain_h * 0.36),
            )
        } else {
            lerp_rgb(
                slate_peak,
                snow_cap,
                (rel_h - mountain_h * 0.88) / (mountain_h * 0.28),
            )
        }
    } else if rel_h < 0.35 {
        lerp_rgb(wet_sand, [0.13, 0.23, 0.09], (rel_h + 0.5) / 0.85)
    } else if rel_h < mountain_h * 0.48 {
        lerp_rgb([0.13, 0.23, 0.09], coastal_grass, (rel_h - 0.35) / 4.2)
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

    let strata_band = ((height * 1.4 + variation * 1.8).sin() * 0.5 + 0.5) * 0.16;
    let rock_col = [
        (cliff_rock[0] + strata_band * 0.6).min(0.75),
        (cliff_rock[1] + strata_band * 0.55).min(0.75),
        (cliff_rock[2] + strata_band * 0.5).min(0.75),
    ];
    let rock_mask = ((steepness - 0.12) * 3.8).clamp(0.0, 1.0);
    let col = lerp_rgb(base, rock_col, rock_mask);
    if theme == "cartoon" {
        [
            (col[0] * 1.25).min(0.95),
            (col[1] * 1.25).min(0.95),
            (col[2] * 1.20).min(0.95),
        ]
    } else {
        [
            (col[0] * v).clamp(0.0, 1.0),
            (col[1] * v).clamp(0.0, 1.0),
            (col[2] * v).clamp(0.0, 1.0),
        ]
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

/// Builds the complete textured procedural world and serializes it into a spec-compliant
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
        || concept_lc.contains("woman")
        || concept_lc.contains("man");
    let is_jungle = concept_lc.contains("jungle")
        || concept_lc.contains("rainforest")
        || concept_lc.contains("tropical")
        || concept_lc.contains("amazon")
        || concept_lc.contains("canopy");
    let has_forest = !has_desert
        || is_jungle
        || concept_lc.contains("forest")
        || concept_lc.contains("tree")
        || concept_lc.contains("plant");

    let world_spec_layer = req.world_specs.as_ref().and_then(|s| s.get("world_spec"));
    let micro_obj = req
        .world_specs
        .as_ref()
        .and_then(|s| s.get("micro_detail_director"));
    let canopy_scale = micro_obj
        .and_then(|m| m.get("canopy_density"))
        .and_then(|v| v.as_f64())
        .map(|v| (v as f32).clamp(0.45, 1.5))
        .unwrap_or(1.0);
    let micro_tree_count = micro_obj
        .and_then(|m| m.get("tree_count"))
        .and_then(|v| v.as_u64())
        .map(|v| (((v as f32) * canopy_scale).round() as usize).clamp(24, 160));
    let micro_rock_count = micro_obj
        .and_then(|m| m.get("boulder_count"))
        .and_then(|v| v.as_u64())
        .map(|v| v.clamp(16, 96) as usize);
    let profile_lc = req
        .quality_profile
        .as_deref()
        .unwrap_or("balanced")
        .to_ascii_lowercase();
    let default_res = if !req.disallow_low_poly {
        48
    } else if profile_lc.contains("studio")
        || profile_lc.contains("ultra")
        || profile_lc.contains("high")
    {
        140
    } else {
        116
    };

    let spec_elev_m = world_spec_layer
        .and_then(|s| s.get("terrain"))
        .and_then(|t| t.get("elevation_m"))
        .and_then(|v| v.as_f64())
        .or_else(|| {
            req.world_specs
                .as_ref()
                .and_then(|s| s.get("terrain"))
                .and_then(|t| t.get("elevation_m"))
                .and_then(|v| v.as_f64())
        })
        .map(|v| (v as f32 / 10.0).clamp(10.0, 38.0));
    let spec_water_m = world_spec_layer
        .and_then(|s| s.get("hydrology"))
        .and_then(|h| h.get("water_level_m"))
        .and_then(|v| v.as_f64())
        .or_else(|| {
            req.world_specs
                .as_ref()
                .and_then(|s| s.get("hydrology"))
                .and_then(|h| h.get("water_level_m"))
                .and_then(|v| v.as_f64())
        })
        .map(|v| v as f32);

    let res = req.resolution.unwrap_or(default_res).clamp(24, 160);
    let size_m = sanitize_finite(req.size_m.unwrap_or(96.0), 96.0, 32.0, 180.0);
    let mountain_h = sanitize_finite(
        req.mountain_height_m
            .or(spec_elev_m)
            .unwrap_or(if is_coastal { 21.0 } else { 19.0 }),
        19.0,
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

    // Generate embedded 256×256 seamless PBR textures for photoreal worlds (64×64 low-poly).
    let tex_size = if req.disallow_low_poly { 256 } else { 64 };
    let tex_suite = generate_world_pbr_textures(tex_size, req.seed);

    // Texture indices match encode_glb's ordered array:
    // 0 terrain_albedo, 1 terrain_normal, 2 terrain_mr, 3 water_normal,
    // 4 rock_albedo, 5 rock_normal, 6 bark_albedo, 7 bark_normal,
    // 8 foliage_albedo, 9 foliage_normal
    let materials = vec![
        GlbMaterial {
            name: "terrain_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: if theme == "scifi" { 0.35 } else { 0.02 },
            roughness: if theme == "scifi" { 0.42 } else { 0.88 },
            double_sided: false,
            alpha_blend: false,
            base_color_tex: Some(0),
            normal_tex: Some((1, 1.15)),
            mr_tex: Some(2),
        },
        GlbMaterial {
            name: "water_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.08,
            roughness: 0.06,
            double_sided: true,
            alpha_blend: true,
            base_color_tex: None,
            normal_tex: Some((3, 0.46)),
            mr_tex: None,
        },
        GlbMaterial {
            name: "rock_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.03,
            roughness: 0.88,
            double_sided: false,
            alpha_blend: false,
            base_color_tex: Some(4),
            normal_tex: Some((5, 0.65)),
            mr_tex: None,
        },
        GlbMaterial {
            name: "trunk_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.0,
            roughness: 0.94,
            double_sided: false,
            alpha_blend: false,
            base_color_tex: Some(6),
            normal_tex: Some((7, 0.72)),
            mr_tex: None,
        },
        GlbMaterial {
            name: "foliage_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.0,
            roughness: 0.76,
            double_sided: true,
            alpha_blend: false,
            base_color_tex: Some(8),
            normal_tex: Some((9, 0.55)),
            mr_tex: None,
        },
        GlbMaterial {
            name: "figure_pbr",
            base_color: [1.0, 1.0, 1.0, 1.0],
            metallic: 0.02,
            roughness: 0.68,
            double_sided: false,
            alpha_blend: false,
            base_color_tex: None,
            normal_tex: None,
            mr_tex: None,
        },
    ];

    // 1. High-tessellation smooth-normal terrain mesh with tiled PBR micro-maps.
    let mut terrain = GlbPrimitive::new("Terrain", 0);
    let stride = res + 1;
    for iz in 0..=res {
        let v = iz as f32 / res as f32;
        let z = (v - 0.5) * size_m;
        for ix in 0..=res {
            let u = ix as f32 / res as f32;
            let x = (u - 0.5) * size_m;
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            terrain.positions.push([x, y, z]);
            terrain.uvs.push([u * 16.0, v * 16.0]);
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
            let var = fbm_2d(req.seed.wrapping_add(503), p[0] * 0.22, p[2] * 0.22, 3);
            let col = terrain_pbr_color(
                p[1],
                water_level,
                n[1],
                mountain_h,
                is_coastal,
                has_desert,
                &theme,
                var,
            );
            [col[0], col[1], col[2], 1.0]
        })
        .collect();

    // 2. Depth-feathered 64×64 ocean/lake water with turquoise shallows & white shoreline foam.
    let mut water = GlbPrimitive::new("WaterSurface", 1);
    if has_water {
        let wres: u32 = if req.disallow_low_poly { 64 } else { 32 };
        let wstride = wres + 1;
        for iz in 0..=wres {
            let v = iz as f32 / wres as f32;
            let z = (v - 0.5) * size_m;
            for ix in 0..=wres {
                let u = ix as f32 / wres as f32;
                let x = (u - 0.5) * size_m;
                let ground_y =
                    sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
                let depth = (water_level - ground_y).max(0.0);
                let swell =
                    ((x * 0.14 + z * 0.11).sin() * 0.055) + ((x * 0.29 - z * 0.23).cos() * 0.025);
                let swell_scaled = swell * (depth / 1.4).clamp(0.05, 1.0);
                water.positions.push([x, water_level + swell_scaled, z]);
                water.uvs.push([u * 5.0, v * 5.0]);

                let deep_t = (depth / if is_coastal { 3.4 } else { 2.6 }).clamp(0.0, 1.0);
                let shallow_col = if is_coastal {
                    [0.08, 0.30, 0.35]
                } else {
                    [0.08, 0.22, 0.20]
                };
                let deep_col = if is_coastal {
                    [0.02, 0.11, 0.19]
                } else {
                    [0.02, 0.08, 0.11]
                };
                let base_w = lerp_rgb(shallow_col, deep_col, deep_t);
                let foam_noise = fbm_2d(req.seed.wrapping_add(777), x * 0.55, z * 0.55, 3);
                let foam_band = if is_coastal && depth > 0.0 && depth < 0.44 {
                    ((1.0 - (depth / 0.44)).powf(1.6) * (0.42 + foam_noise * 0.62)).clamp(0.0, 0.72)
                } else if !is_coastal && depth > 0.0 && depth < 0.22 {
                    ((1.0 - (depth / 0.22)).powf(2.0) * (0.14 + foam_noise * 0.22)).clamp(0.0, 0.20)
                } else {
                    0.0
                };
                let rgb = lerp_rgb(base_w, [0.80, 0.85, 0.86], foam_band);
                let alpha = (depth / 0.55).clamp(0.0, 0.90).max(foam_band * 0.65);
                water.colors.push([rgb[0], rgb[1], rgb[2], alpha]);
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
        // Distant outer horizon skirt blended smoothly into deep water tone so
        // orbiting never reveals a stark dark olive slab edge.
        let inner = size_m * 0.495;
        let outer = 190.0f32;
        let skirt_y = water_level - 0.16;
        let skirt_col = if is_coastal {
            [0.02, 0.10, 0.18, 0.92]
        } else {
            [0.02, 0.08, 0.11, 0.88]
        };
        let strips = [
            // North (-Z)
            (
                [-outer, skirt_y, -outer],
                [outer, skirt_y, -outer],
                [-outer, skirt_y, -inner],
                [outer, skirt_y, -inner],
            ),
            // South (+Z)
            (
                [-outer, skirt_y, inner],
                [outer, skirt_y, inner],
                [-outer, skirt_y, outer],
                [outer, skirt_y, outer],
            ),
            // West (-X)
            (
                [-outer, skirt_y, -inner],
                [-inner, skirt_y, -inner],
                [-outer, skirt_y, inner],
                [-inner, skirt_y, inner],
            ),
            // East (+X)
            (
                [inner, skirt_y, -inner],
                [outer, skirt_y, -inner],
                [inner, skirt_y, inner],
                [outer, skirt_y, inner],
            ),
        ];
        for (p0, p1, p2, p3) in strips {
            let b = water.positions.len() as u32;
            water.positions.extend_from_slice(&[p0, p1, p2, p3]);
            water
                .uvs
                .extend_from_slice(&[[0.0, 0.0], [4.0, 0.0], [0.0, 4.0], [4.0, 4.0]]);
            water
                .colors
                .extend_from_slice(&[skirt_col, skirt_col, skirt_col, skirt_col]);
            water
                .indices
                .extend_from_slice(&[b, b + 2, b + 1, b + 1, b + 2, b + 3]);
        }
        water.normals = compute_smooth_normals(&water.positions, &water.indices);
    }

    // 3. Fractured boulders, organic palms + voluminous multi-tier jungle trees, shrubs & undergrowth.
    let mut rng = DeterministicRng::from_seed(req.seed.wrapping_add(77));
    let mut rocks = GlbPrimitive::new("CoastalBoulders", 2);
    let mut trunks = GlbPrimitive::new("TreeTrunks", 3);
    let mut foliage = GlbPrimitive::new("TreeCanopies", 4);
    let mut figures = GlbPrimitive::new("Figures", 5);

    let rock_base = generate_uv_sphere(
        1.0,
        if req.disallow_low_poly { 11 } else { 6 },
        if req.disallow_low_poly { 16 } else { 8 },
    );
    let trunk_base = generate_cylinder(0.20, 1.0, if req.disallow_low_poly { 10 } else { 6 });
    let crown_base = generate_uv_sphere(
        1.0,
        if req.disallow_low_poly { 10 } else { 5 },
        if req.disallow_low_poly { 14 } else { 7 },
    );
    let limb_base = generate_cylinder(0.09, 1.0, 7);
    let head_base = generate_uv_sphere(0.11, 8, 10);
    let torso_base = generate_cylinder(0.13, 0.48, 8);
    let leg_base = generate_cylinder(0.055, 0.78, 7);
    let arm_base = generate_cylinder(0.038, 0.48, 6);

    // Fractured craggy boulders & coastal rock clusters
    let mut boulder_count = 0usize;
    let rock_targets = micro_rock_count.unwrap_or(if req.disallow_low_poly { 64 } else { 20 });
    for idx in 0..320 {
        if boulder_count >= rock_targets {
            break;
        }
        let x = rng.range_f32(-size_m * 0.44, size_m * 0.44);
        let z = rng.range_f32(-size_m * 0.44, size_m * 0.44);
        let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
        if y < water_level - 0.35 || y > mountain_h * 0.85 {
            continue;
        }
        let r = rng.range_f32(0.42, 2.35);
        let sy = r * rng.range_f32(0.56, 0.96);
        let shade = rng.range_f32(0.32, 0.56);
        rocks.append_displaced_rock(
            &rock_base,
            req.seed.wrapping_add(idx as u64 * 31),
            [x, y + sy * 0.10, z],
            [
                r * rng.range_f32(0.82, 1.48),
                sy,
                r * rng.range_f32(0.80, 1.38),
            ],
            [shade, shade * 0.97, shade * 0.91],
            rng.range_f32(0.0, std::f32::consts::TAU),
            water_level,
        );
        boulder_count += 1;
    }

    // Coastal driftwood / fallen mossy jungle logs
    if (is_coastal || is_jungle) && req.disallow_low_poly {
        let mut logs = 0usize;
        let max_logs = if is_jungle { 18 } else { 10 };
        for _ in 0..140 {
            if logs >= max_logs {
                break;
            }
            let x = rng.range_f32(-size_m * 0.38, size_m * 0.38);
            let z = rng.range_f32(-size_m * 0.32, size_m * 0.30);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let min_l = if is_coastal {
                water_level + 0.55
            } else {
                water_level + 0.80
            };
            let max_l = if is_jungle {
                mountain_h * 0.42
            } else {
                water_level + 2.1
            };
            if y < min_l || y > max_l {
                continue;
            }
            let len = rng.range_f32(2.0, 4.4);
            trunks.append_mesh_with_color(
                &trunk_base,
                [x, y + 0.10, z],
                [0.58, len, 0.48],
                [0.34, 0.28, 0.21],
                rng.range_f32(0.0, std::f32::consts::TAU),
                1.48,
            );
            logs += 1;
        }
    }

    // Coastal palms on beach edge + voluminous multi-tier jungle/broadleaf trees inland
    let mut tree_count = 0usize;
    if has_forest {
        let default_trees = if req.disallow_low_poly {
            if is_jungle {
                132
            } else {
                104
            }
        } else {
            40
        };
        let tree_targets = micro_tree_count.unwrap_or(default_trees);
        for t_idx in 0..720 {
            if tree_count >= tree_targets {
                break;
            }
            let x = rng.range_f32(-size_m * 0.45, size_m * 0.45);
            let z = rng.range_f32(-size_m * 0.45, size_m * 0.45);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let min_tree_y = if is_coastal {
                water_level + 1.55
            } else {
                water_level + 0.72
            };
            if y < min_tree_y || y > mountain_h * 0.66 {
                continue;
            }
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
            if (hx - y).abs() > 1.05 || (hz - y).abs() > 1.05 {
                continue;
            }
            let yaw = rng.range_f32(0.0, std::f32::consts::TAU);

            // Beachline curved coconut palms (smooth tapered silhouette, weathered taupe-grey bark).
            if is_coastal && y < water_level + 3.45 {
                let segs = 6usize;
                let total_h = rng.range_f32(5.2, 8.2);
                let lean = rng.range_f32(0.14, 0.34);
                let dir_x = yaw.sin();
                let dir_z = yaw.cos();
                let mut cx = x;
                let mut cy = y;
                let mut cz = z;
                let seg_h = total_h / segs as f32;
                for s in 0..segs {
                    let sf = s as f32 / segs as f32;
                    let tilt = lean * (0.48 + sf * 0.95);
                    let nx = cx + dir_x * seg_h * tilt.sin();
                    let ny = cy + seg_h * tilt.cos();
                    let nz = cz + dir_z * seg_h * tilt.sin();
                    let radius_s = 1.12 - sf * 0.48;
                    let bark_shade = 0.84 + sf * 0.16;
                    trunks.append_mesh_with_color(
                        &trunk_base,
                        [(cx + nx) * 0.5, (cy + ny) * 0.5, (cz + nz) * 0.5],
                        [radius_s, seg_h * 1.18, radius_s],
                        [0.42 * bark_shade, 0.38 * bark_shade, 0.32 * bark_shade],
                        yaw,
                        tilt,
                    );
                    cx = nx;
                    cy = ny;
                    cz = nz;
                }
                let fronds = if req.disallow_low_poly { 12 } else { 6 };
                for f in 0..fronds {
                    let fy = yaw
                        + (f as f32 / fronds as f32) * std::f32::consts::TAU
                        + rng.range_f32(-0.18, 0.18);
                    let pitch = if f % 2 == 0 {
                        rng.range_f32(0.26, 0.56)
                    } else {
                        rng.range_f32(0.06, 0.28)
                    };
                    let g = rng.range_f32(0.32, 0.48);
                    foliage.append_palm_frond(
                        [cx, cy, cz],
                        fy,
                        pitch,
                        rng.range_f32(2.8, 4.1),
                        rng.range_f32(0.42, 0.62),
                        [g * 0.52, g, g * 0.25],
                    );
                }
            } else {
                // Multi-tier organic rainforest/broadleaf tree:
                // flared root buttress + curved tapering trunk + steep rising limbs
                // + overlapping rounded multi-lobe crown clusters (zero flat green pancakes!).
                let is_emergent = is_jungle && (t_idx % 5 == 0);
                let tree_h = if is_emergent {
                    rng.range_f32(6.8, 10.6)
                } else {
                    rng.range_f32(4.2, 7.6)
                };
                let lean = rng.range_f32(-0.12, 0.12);
                let base_r = rng.range_f32(1.15, 1.65) * if is_emergent { 1.25 } else { 1.0 };
                // Root flare collar
                trunks.append_mesh_with_color(
                    &trunk_base,
                    [x, y + 0.48, z],
                    [base_r * 1.45, 1.2, base_r * 1.45],
                    [0.24, 0.18, 0.12],
                    yaw,
                    lean * 0.5,
                );
                // Lower + upper tapering trunk segments
                let mid_h = tree_h * 0.46;
                let lx = x + yaw.sin() * mid_h * lean.sin() * 0.65;
                let lz = z + yaw.cos() * mid_h * lean.sin() * 0.65;
                trunks.append_mesh_with_color(
                    &trunk_base,
                    [x, y + mid_h * 0.52, z],
                    [base_r, mid_h * 1.12, base_r],
                    [0.27, 0.20, 0.13],
                    yaw,
                    lean,
                );
                trunks.append_mesh_with_color(
                    &trunk_base,
                    [lx, y + tree_h * 0.66, lz],
                    [base_r * 0.68, tree_h * 0.48, base_r * 0.68],
                    [0.30, 0.22, 0.15],
                    yaw + 0.35,
                    -lean * 0.6,
                );
                let branches = if req.disallow_low_poly {
                    if is_jungle {
                        6
                    } else {
                        5
                    }
                } else {
                    3
                };
                for b in 0..branches {
                    let bf = b as f32;
                    let byaw = yaw
                        + bf * (std::f32::consts::TAU / branches as f32)
                        + rng.range_f32(-0.42, 0.42);
                    let spread = rng.range_f32(1.05, 2.35) * if is_emergent { 1.25 } else { 1.0 };
                    let bh = tree_h * rng.range_f32(0.56, 0.90);
                    let bx = lx + byaw.sin() * spread;
                    let bz = lz + byaw.cos() * spread;
                    trunks.append_mesh_with_color(
                        &limb_base,
                        [
                            lx + byaw.sin() * spread * 0.44,
                            y + bh - 0.32,
                            lz + byaw.cos() * spread * 0.44,
                        ],
                        [0.88, spread * 1.25, 0.88],
                        [0.27, 0.20, 0.14],
                        byaw,
                        rng.range_f32(0.38, 0.82),
                    );
                    let g = rng.range_f32(0.20, 0.36);
                    let warm = rng.range_f32(0.46, 0.64);
                    let rad = rng.range_f32(1.10, 1.95) * if is_emergent { 1.20 } else { 1.0 };
                    // Main rounded organic bough cluster (height 0.78..1.16 of radius — NO flat pancakes)
                    foliage.append_displaced_foliage_tuft(
                        &crown_base,
                        req.seed.wrapping_add((t_idx * 17 + b * 7) as u64),
                        [bx, y + bh + rad * 0.36, bz],
                        [
                            rad * rng.range_f32(0.90, 1.22),
                            rad * rng.range_f32(0.76, 1.14),
                            rad * rng.range_f32(0.86, 1.18),
                        ],
                        [g * warm, g, g * 0.32],
                        byaw,
                    );
                    // Secondary offset sub-cluster breaks silhouette organically
                    if req.disallow_low_poly && (b % 2 == 0 || is_jungle) {
                        let sub_r = rad * rng.range_f32(0.58, 0.80);
                        let syaw = byaw + rng.range_f32(-0.85, 0.85);
                        foliage.append_displaced_foliage_tuft(
                            &crown_base,
                            req.seed.wrapping_add((t_idx * 29 + b * 13) as u64),
                            [
                                bx + syaw.sin() * rad * 0.62,
                                y + bh + rad * rng.range_f32(0.05, 0.68),
                                bz + syaw.cos() * rad * 0.62,
                            ],
                            [
                                sub_r * 1.08,
                                sub_r * rng.range_f32(0.72, 1.08),
                                sub_r * 0.96,
                            ],
                            [g * warm * 0.94, g * 1.04, g * 0.30],
                            syaw,
                        );
                    }
                }
                // Tall irregular sunlit central crown dome
                let g_top = rng.range_f32(0.24, 0.40);
                let top_r = rng.range_f32(1.45, 2.30) * if is_emergent { 1.25 } else { 1.0 };
                foliage.append_displaced_foliage_tuft(
                    &crown_base,
                    req.seed.wrapping_add(t_idx as u64 * 53),
                    [lx, y + tree_h * 0.92, lz],
                    [top_r * 1.04, top_r * 0.86, top_r * 0.98],
                    [g_top * 0.58, g_top, g_top * 0.32],
                    yaw,
                );
            }
            tree_count += 1;
        }
    }

    // Forest-floor broadleaf shrubs & fern undergrowth + lush layered grass tufts
    if req.disallow_low_poly {
        let mut shrubs = 0usize;
        let max_shrubs = if is_jungle { 72 } else { 42 };
        for s_idx in 0..460 {
            if shrubs >= max_shrubs {
                break;
            }
            let x = rng.range_f32(-size_m * 0.44, size_m * 0.44);
            let z = rng.range_f32(-size_m * 0.44, size_m * 0.44);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let min_s = if is_coastal {
                water_level + 2.1
            } else {
                water_level + 0.72
            };
            if y < min_s || y > mountain_h * 0.52 {
                continue;
            }
            let sr = rng.range_f32(0.55, 1.35);
            let sg = rng.range_f32(0.18, 0.34);
            foliage.append_displaced_foliage_tuft(
                &crown_base,
                req.seed.wrapping_add(900 + s_idx as u64 * 19),
                [x, y + sr * 0.32, z],
                [sr * 1.15, sr * rng.range_f32(0.68, 0.95), sr * 1.05],
                [sg * 0.56, sg, sg * 0.28],
                rng.range_f32(0.0, std::f32::consts::TAU),
            );
            shrubs += 1;
        }

        let mut tufts = 0usize;
        let max_tufts = if is_jungle { 240 } else { 150 };
        for _ in 0..760 {
            if tufts >= max_tufts {
                break;
            }
            let x = rng.range_f32(-size_m * 0.43, size_m * 0.43);
            let z = rng.range_f32(-size_m * 0.43, size_m * 0.43);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let min_grass_y = if is_coastal {
                water_level + 2.40
            } else {
                water_level + 0.85
            };
            if y < min_grass_y || y > mountain_h * 0.48 {
                continue;
            }
            let g = rng.range_f32(0.32, 0.52);
            foliage.append_grass_tuft(
                [x, y - 0.04, z],
                rng.range_f32(0.85, 1.65),
                rng.range_f32(0.0, std::f32::consts::TAU),
                [g * 0.56, g, g * 0.28],
            );
            tufts += 1;
        }
    }

    // Naturally proportioned multi-part silhouettes only when people are explicitly requested.
    let mut figure_count = 0usize;
    if has_people {
        let clothing = [
            [0.74, 0.70, 0.63], // natural linen
            [0.58, 0.50, 0.42], // warm khaki
            [0.60, 0.44, 0.36], // muted terracotta
            [0.36, 0.42, 0.36], // coastal sage
        ];
        let skin = [0.60, 0.43, 0.31];
        for _ in 0..160 {
            if figure_count >= 6 {
                break;
            }
            let x = rng.range_f32(-size_m * 0.26, size_m * 0.26);
            let z = rng.range_f32(-size_m * 0.08, size_m * 0.24);
            let y = sample_world_height(req.seed, x, z, size_m, mountain_h, is_coastal, has_desert);
            let target_min = if is_coastal {
                water_level + 0.55
            } else {
                water_level + 0.4
            };
            let target_max = if is_coastal {
                water_level + 1.9
            } else {
                water_level + 4.0
            };
            if y < target_min || y > target_max {
                continue;
            }
            let yaw = rng.range_f32(0.0, std::f32::consts::TAU);
            let attire = clothing[figure_count % clothing.len()];
            let sx = yaw.cos() * 0.08;
            let sz = -yaw.sin() * 0.08;
            // Left & right legs
            figures.append_mesh_with_color(
                &leg_base,
                [x - sx, y + 0.39, z - sz],
                [1.0, 1.0, 1.0],
                [0.22, 0.25, 0.30],
                yaw,
                0.0,
            );
            figures.append_mesh_with_color(
                &leg_base,
                [x + sx, y + 0.39, z + sz],
                [1.0, 1.0, 1.0],
                [0.22, 0.25, 0.30],
                yaw,
                0.0,
            );
            // Torso
            figures.append_mesh_with_color(
                &torso_base,
                [x, y + 1.02, z],
                [1.18, 1.0, 0.72],
                attire,
                yaw,
                0.0,
            );
            // Arms
            figures.append_mesh_with_color(
                &arm_base,
                [x - sx * 2.15, y + 0.99, z - sz * 2.15],
                [1.0, 1.0, 1.0],
                attire,
                yaw,
                0.08,
            );
            figures.append_mesh_with_color(
                &arm_base,
                [x + sx * 2.15, y + 0.99, z + sz * 2.15],
                [1.0, 1.0, 1.0],
                attire,
                yaw,
                -0.08,
            );
            // Head
            figures.append_mesh_with_color(
                &head_base,
                [x, y + 1.44, z],
                [0.95, 1.08, 1.0],
                skin,
                yaw,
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

    let glb_bytes = encode_glb(&primitives, &materials, &tex_suite);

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
        texture_count: 10,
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

fn push_png_bytes(buf: &mut Vec<u8>, png: &[u8]) -> (usize, usize) {
    pad4(buf, 0);
    let offset = buf.len();
    buf.extend_from_slice(png);
    (offset, png.len())
}

fn encode_glb(
    primitives: &[GlbPrimitive],
    materials: &[GlbMaterial],
    tex_suite: &WorldPbrTextures,
) -> Vec<u8> {
    let mut bin = Vec::<u8>::new();
    let mut buffer_views = Vec::<serde_json::Value>::new();
    let mut accessors = Vec::<serde_json::Value>::new();
    let mut meshes = Vec::<serde_json::Value>::new();
    let mut nodes = Vec::<serde_json::Value>::new();
    let mut scene_nodes = Vec::<usize>::new();

    // Embed all 10 seamless PNG PBR maps first (no `target` on image bufferViews per glTF 2.0 spec).
    let png_list: [&[u8]; 10] = [
        &tex_suite.terrain_albedo,
        &tex_suite.terrain_normal,
        &tex_suite.terrain_mr,
        &tex_suite.water_normal,
        &tex_suite.rock_albedo,
        &tex_suite.rock_normal,
        &tex_suite.bark_albedo,
        &tex_suite.bark_normal,
        &tex_suite.foliage_albedo,
        &tex_suite.foliage_normal,
    ];
    let mut images = Vec::<serde_json::Value>::with_capacity(png_list.len());
    let mut textures = Vec::<serde_json::Value>::with_capacity(png_list.len());
    for (idx, png) in png_list.iter().enumerate() {
        let (off, len) = push_png_bytes(&mut bin, png);
        let bv = buffer_views.len();
        buffer_views.push(json!({ "buffer": 0, "byteOffset": off, "byteLength": len }));
        images.push(json!({ "bufferView": bv, "mimeType": "image/png" }));
        textures.push(json!({ "sampler": 0, "source": idx }));
    }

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
        let mut flat_col = Vec::with_capacity(prim.colors.len() * 4);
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
            "type": "VEC4",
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
            let mut pbr = json!({
                "baseColorFactor": m.base_color,
                "metallicFactor": m.metallic,
                "roughnessFactor": m.roughness,
            });
            if let Some(t) = m.base_color_tex {
                pbr["baseColorTexture"] = json!({ "index": t });
            }
            if let Some(t) = m.mr_tex {
                pbr["metallicRoughnessTexture"] = json!({ "index": t });
            }
            let mut obj = json!({
                "name": m.name,
                "pbrMetallicRoughness": pbr,
                "doubleSided": m.double_sided,
            });
            if let Some((t, scale)) = m.normal_tex {
                obj["normalTexture"] = json!({ "index": t, "scale": scale });
            }
            if m.alpha_blend {
                obj["alphaMode"] = json!("BLEND");
            }
            obj
        })
        .collect();

    let root = json!({
        "asset": { "version": "2.0", "generator": "LOKARA lokara_core world_glb v2 (PBR textured)" },
        "scene": 0,
        "scenes": [{ "name": "LokaraWorld", "nodes": scene_nodes }],
        "nodes": nodes,
        "meshes": meshes,
        "materials": mats_json,
        "samplers": [{
            "magFilter": 9729,
            "minFilter": 9987,
            "wrapS": 10497,
            "wrapT": 10497
        }],
        "images": images,
        "textures": textures,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{ "byteLength": bin.len() }],
    });

    let mut json_bytes = serde_json::to_vec(&root).unwrap_or_default();
    pad4(&mut json_bytes, b' ');

    let total_len = 12 + 8 + json_bytes.len() + 8 + bin.len();
    let mut out = Vec::with_capacity(total_len);
    out.extend_from_slice(&0x4654_6C67u32.to_le_bytes());
    out.extend_from_slice(&2u32.to_le_bytes());
    out.extend_from_slice(&(total_len as u32).to_le_bytes());
    out.extend_from_slice(&(json_bytes.len() as u32).to_le_bytes());
    out.extend_from_slice(&0x4E4F_534Au32.to_le_bytes());
    out.extend_from_slice(&json_bytes);
    out.extend_from_slice(&(bin.len() as u32).to_le_bytes());
    out.extend_from_slice(&0x004E_4942u32.to_le_bytes());
    out.extend_from_slice(&bin);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exports_valid_coastal_photoreal_glb_with_pbr_textures() {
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
            resolution: Some(48),
            size_m: Some(88.0),
            water_level_m: Some(0.0),
            mountain_height_m: Some(20.0),
            world_specs: None,
            quality_profile: None,
        };
        let res = export_world_glb(&req, &out_path).expect("GLB export should succeed");
        assert!(out_path.exists());
        assert!(res.is_coastal);
        assert!(res.has_water);
        assert_eq!(res.texture_count, 10);
        assert!(res.triangle_count > 10_000);
        assert!(res.tree_count > 0);
        assert!(res.boulder_count > 0);

        let bytes = fs::read(&out_path).unwrap();
        assert_eq!(&bytes[0..4], b"glTF");
        let version = u32::from_le_bytes(bytes[4..8].try_into().unwrap());
        assert_eq!(version, 2);
        let declared_len = u32::from_le_bytes(bytes[8..12].try_into().unwrap()) as usize;
        assert_eq!(declared_len, bytes.len());
        let json_len = u32::from_le_bytes(bytes[12..16].try_into().unwrap()) as usize;
        let parsed: serde_json::Value =
            serde_json::from_slice(&bytes[20..20 + json_len]).expect("valid GLB JSON");
        assert_eq!(parsed["textures"].as_array().unwrap().len(), 10);
        assert_eq!(parsed["images"].as_array().unwrap().len(), 10);
        assert!(parsed["materials"][0]["normalTexture"].is_object());
        assert!(parsed["materials"][1]["normalTexture"].is_object());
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
            quality_profile: Some("balanced".into()),
        };
        let res = export_world_glb(&req, &out_path).expect("NaN inputs must be sanitized");
        assert!(res.is_coastal);
        assert!(res.has_water);
        assert_eq!(res.texture_count, 10);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn exports_jungle_with_micro_detail_director_and_dense_canopy() {
        let dir = std::env::temp_dir().join(format!(
            "lokara_world_glb_jungle_{}",
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let out_path = dir.join("scene/world.glb");
        let req = WorldGlbRequest {
            world_name: "Jungle".into(),
            concept: "Dense photorealistic tropical rainforest with river and mossy boulders"
                .into(),
            theme: "photorealistic".into(),
            disallow_low_poly: true,
            seed: 21079,
            resolution: Some(40),
            size_m: Some(96.0),
            water_level_m: Some(0.0),
            mountain_height_m: Some(21.0),
            world_specs: Some(json!({
                "micro_detail_director": {
                    "tree_count": 120,
                    "boulder_count": 56
                }
            })),
            quality_profile: Some("studio".into()),
        };
        let res = export_world_glb(&req, &out_path).expect("jungle GLB export should succeed");
        assert!(out_path.exists());
        assert_eq!(res.texture_count, 10);
        assert!(res.tree_count >= 100);
        assert!(res.boulder_count >= 48);
        assert!(res.triangle_count > 100_000);
        let _ = fs::remove_dir_all(&dir);
    }
}
