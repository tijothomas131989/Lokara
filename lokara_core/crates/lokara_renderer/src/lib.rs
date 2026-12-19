//! Native 3D Renderer Bridge (ADR-0002 Rev 2: Active EGL14/GLES30 backend, Filament PBR planned).
//!
//! Coordinates surface attach/detach/resize, zero-copy SurfaceTexture bindings,
//! orbit camera transforms, and quality tier switching without coupling `lokara_domain`.

pub mod controls;
pub mod integration;
pub mod quality;
pub mod selection;
pub use controls::*;
pub use integration::*;
pub use quality::*;
pub use selection::*;

use lokara_app::{AppError, RendererPort};
use lokara_domain::project::QualityTier;
use lokara_engine::SceneGraph;
use serde::{Deserialize, Serialize};
use std::sync::Mutex;

/// Explicit backend capabilities reported by the active renderer (`ADR-0002 Rev 2`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RendererCapabilities {
    pub active_backend: String,
    pub planned_pbr_backend: String,
    pub supports_vulkan: bool,
    pub supports_gles3: bool,
    pub supports_surface_texture: bool,
    pub supports_hardware_pbr_ibl: bool,
    pub supports_cascaded_shadows: bool,
    pub supports_instanced_draw: bool,
    pub quality_profiles: Vec<String>,
}

impl RendererCapabilities {
    pub fn active_android_gles3() -> Self {
        Self {
            active_backend: "android_gles3_egl14".into(),
            planned_pbr_backend: "google_filament_pbr".into(),
            supports_vulkan: false,
            supports_gles3: true,
            supports_surface_texture: true,
            supports_hardware_pbr_ibl: false,
            supports_cascaded_shadows: false,
            supports_instanced_draw: true,
            quality_profiles: vec!["MOBILE_SAFE".into(), "BALANCED".into(), "CINEMATIC".into()],
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FilamentViewportState {
    pub backend_name: String,
    pub planned_pbr_backend: String,
    pub surface_handle: Option<u64>,
    pub width: u32,
    pub height: u32,
    pub quality_tier: QualityTier,
    pub submitted_node_count: usize,
    pub camera_yaw_rad: f32,
    pub camera_pitch_rad: f32,
    pub camera_distance_m: f32,
}

impl Default for FilamentViewportState {
    fn default() -> Self {
        Self {
            backend_name: "android_gles3_egl14".into(),
            planned_pbr_backend: "google_filament_pbr".into(),
            surface_handle: None,
            width: 0,
            height: 0,
            quality_tier: QualityTier::Balanced,
            submitted_node_count: 0,
            camera_yaw_rad: 0.6,
            camera_pitch_rad: 0.45,
            camera_distance_m: 38.0,
        }
    }
}

pub struct FilamentRendererAdapter {
    state: Mutex<FilamentViewportState>,
}

impl Default for FilamentRendererAdapter {
    fn default() -> Self {
        Self {
            state: Mutex::new(FilamentViewportState::default()),
        }
    }
}

impl FilamentRendererAdapter {
    pub fn snapshot_state(&self) -> FilamentViewportState {
        self.state.lock().map(|g| g.clone()).unwrap_or_default()
    }
}

impl RendererPort for FilamentRendererAdapter {
    fn attach_surface(&self, surface_handle: u64, width: u32, height: u32) -> Result<(), AppError> {
        let mut guard = self
            .state
            .lock()
            .map_err(|_| AppError::Project("renderer lock poisoned".into()))?;
        guard.surface_handle = Some(surface_handle);
        guard.width = width.max(1);
        guard.height = height.max(1);
        Ok(())
    }

    fn submit_scene(&self, scene: &SceneGraph, quality: QualityTier) -> Result<(), AppError> {
        let mut guard = self
            .state
            .lock()
            .map_err(|_| AppError::Project("renderer lock poisoned".into()))?;
        guard.quality_tier = quality;
        guard.submitted_node_count = scene.nodes.len();
        Ok(())
    }

    fn set_camera_orbit(
        &self,
        yaw_rad: f32,
        pitch_rad: f32,
        distance_m: f32,
    ) -> Result<(), AppError> {
        let mut guard = self
            .state
            .lock()
            .map_err(|_| AppError::Project("renderer lock poisoned".into()))?;
        guard.camera_yaw_rad = yaw_rad;
        guard.camera_pitch_rad = pitch_rad.clamp(-1.45, 1.45);
        guard.camera_distance_m = distance_m.clamp(1.5, 400.0);
        Ok(())
    }

    fn pause_surface(&self) -> Result<(), AppError> {
        let mut guard = self
            .state
            .lock()
            .map_err(|_| AppError::Project("renderer lock poisoned".into()))?;
        guard.surface_handle = None;
        Ok(())
    }

    fn is_surface_ready(&self) -> bool {
        self.state
            .lock()
            .map(|g| g.surface_handle.is_some())
            .unwrap_or(false)
    }
}
