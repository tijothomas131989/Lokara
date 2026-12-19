//! Phase 6.2 — Renderer Scene, Lights, Basic Materials & Surface Lifecycle State.
//!
//! Tracks camera configuration, directional/point/spot lights, environment background
//! mood, basic material presets, mesh buffer upload versioning (to avoid redundant
//! per-frame CPU copies), and surface resize/pause/resume/recreation counts.

use serde::{Deserialize, Serialize};

/// Sky/background environment mood presets (`6.2.8`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EnvironmentMood {
    #[default]
    GoldenHour,
    Daylight,
    Dusk,
    AlpineMist,
}

impl EnvironmentMood {
    pub fn as_key(self) -> &'static str {
        match self {
            Self::GoldenHour => "golden_hour",
            Self::Daylight => "daylight",
            Self::Dusk => "dusk",
            Self::AlpineMist => "alpine_mist",
        }
    }
}

/// Basic material rendering preset (`6.2.5`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BasicMaterialPreset {
    #[default]
    TerrainPbr,
    ClayMatte,
    Metallic,
}

/// Camera configuration attached to the active scene (`6.2.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RendererCameraConfig {
    pub fov_deg: f32,
    pub near_m: f32,
    pub far_m: f32,
    pub yaw_rad: f32,
    pub pitch_rad: f32,
    pub distance_m: f32,
}

impl Default for RendererCameraConfig {
    fn default() -> Self {
        Self {
            fov_deg: 48.0,
            near_m: 0.25,
            far_m: 300.0,
            yaw_rad: 0.6,
            pitch_rad: 0.45,
            distance_m: 36.0,
        }
    }
}

/// Directional key sun light (`6.2.6`). Elevation floor matches `LIGHT-001` (8 deg).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DirectionalLightConfig {
    pub enabled: bool,
    pub elevation_deg: f32,
    pub azimuth_deg: f32,
    pub intensity: f32,
}

impl Default for DirectionalLightConfig {
    fn default() -> Self {
        Self {
            enabled: true,
            elevation_deg: 32.0,
            azimuth_deg: 42.0,
            intensity: 1.0,
        }
    }
}

impl DirectionalLightConfig {
    pub fn normalized_direction(&self) -> [f32; 3] {
        let el = self.elevation_deg.clamp(8.0, 85.0).to_radians();
        let az = self.azimuth_deg.to_radians();
        let horiz = el.cos();
        [horiz * az.sin(), el.sin(), horiz * az.cos()]
    }
}

/// Point light configuration (`6.2.7`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PointLightConfig {
    pub enabled: bool,
    pub position: [f32; 3],
    pub intensity: f32,
    pub range_m: f32,
}

impl Default for PointLightConfig {
    fn default() -> Self {
        Self {
            enabled: true,
            position: [0.0, 8.5, 0.0],
            intensity: 1.0,
            range_m: 26.0,
        }
    }
}

/// Spot light configuration (`6.2.7`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SpotLightConfig {
    pub enabled: bool,
    pub position: [f32; 3],
    pub target: [f32; 3],
    pub cone_angle_deg: f32,
    pub intensity: f32,
}

impl Default for SpotLightConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            position: [6.0, 12.0, 8.0],
            target: [0.0, 2.5, 0.0],
            cone_angle_deg: 28.0,
            intensity: 1.35,
        }
    }
}

/// Complete Phase 6.2 renderer integration state DTO.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RendererSceneIntegrationState {
    pub surface_width: u32,
    pub surface_height: u32,
    pub surface_paused: bool,
    pub surface_recreation_count: u32,
    pub mesh_upload_version: u64,
    pub avoided_redundant_uploads: u64,
    pub camera: RendererCameraConfig,
    pub environment_mood: EnvironmentMood,
    pub material_preset: BasicMaterialPreset,
    pub directional_light: DirectionalLightConfig,
    pub point_light: PointLightConfig,
    pub spot_light: SpotLightConfig,
    pub no_per_frame_cpu_copies: bool,
}

impl Default for RendererSceneIntegrationState {
    fn default() -> Self {
        Self {
            surface_width: 1280,
            surface_height: 720,
            surface_paused: false,
            surface_recreation_count: 0,
            mesh_upload_version: 1,
            avoided_redundant_uploads: 0,
            camera: RendererCameraConfig::default(),
            environment_mood: EnvironmentMood::GoldenHour,
            material_preset: BasicMaterialPreset::TerrainPbr,
            directional_light: DirectionalLightConfig::default(),
            point_light: PointLightConfig::default(),
            spot_light: SpotLightConfig::default(),
            no_per_frame_cpu_copies: true,
        }
    }
}

impl RendererSceneIntegrationState {
    /// Updates camera safely clamping FOV (`CAM-002`: 24–75°) and pitch.
    pub fn set_camera(&mut self, mut cam: RendererCameraConfig) {
        cam.fov_deg = cam.fov_deg.clamp(24.0, 75.0);
        cam.pitch_rad = cam.pitch_rad.clamp(0.08, 1.42);
        cam.distance_m = cam.distance_m.clamp(8.0, 120.0);
        self.camera = cam;
    }

    /// Marks a resize cleanly.
    pub fn handle_resize(&mut self, width: u32, height: u32) {
        self.surface_width = width.max(64);
        self.surface_height = height.max(64);
    }

    /// Tracks buffer uploads to skip redundant CPU-to-GPU copies when the version matches.
    pub fn register_mesh_upload(&mut self, next_version: u64) -> bool {
        if next_version == self.mesh_upload_version && self.mesh_upload_version > 0 {
            self.avoided_redundant_uploads += 1;
            false
        } else {
            self.mesh_upload_version = next_version;
            true
        }
    }

    /// Records renderer surface recreation.
    pub fn record_recreation(&mut self) {
        self.surface_recreation_count += 1;
        self.surface_paused = false;
    }
}

/// Phase 6.2 capability & integration contract returned over C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RendererIntegrationSpec {
    pub spec_version: String,
    pub light_types: Vec<String>,
    pub environment_moods: Vec<String>,
    pub material_presets: Vec<String>,
    pub lifecycle_events: Vec<String>,
    pub cpu_copy_policy: String,
}

impl RendererIntegrationSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "6.2.0".into(),
            light_types: vec![
                "directional_key (sun elevation >= 8 deg per LIGHT-001, azimuth 0-360 deg)".into(),
                "point_light (warm local lantern with distance attenuation)".into(),
                "spot_light (focused cone highlight with smooth penumbra)".into(),
            ],
            environment_moods: vec![
                "golden_hour".into(),
                "daylight".into(),
                "dusk".into(),
                "alpine_mist".into(),
            ],
            material_presets: vec!["terrain_pbr".into(), "clay_matte".into(), "metallic".into()],
            lifecycle_events: vec![
                "create_surface".into(),
                "resize_surface".into(),
                "pause_surface".into(),
                "resume_surface".into(),
                "recreate_surface".into(),
                "dispose_surface".into(),
            ],
            cpu_copy_policy: "Dirty-version upload guard ensures vertex/normal/color/index buffers are transferred only when the scene seed changes — zero per-frame CPU mesh copies.".into(),
        }
    }
}
