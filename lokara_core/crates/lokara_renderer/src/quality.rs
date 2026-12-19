//! Phase 6.4 — Visual Quality Baseline (PBR, Shadows, Tone Mapping, AA, IBL, Fog & Presets).
//!
//! Completes Phase 6 — Renderer and Interactive 3D Viewport (`6.1`–`6.4`).

use serde::{Deserialize, Serialize};

/// Display tone-mapping curve (`6.4.3`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ToneMappingMode {
    #[default]
    AcesFilmic,
    Reinhard,
    Linear,
}

/// Anti-aliasing strategy selected per quality preset (`6.4.4`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AntiAliasingStrategy {
    None,
    #[default]
    Fxaa,
    Msaa4x,
}

/// High-level viewport quality preset (`6.4.7` / `6.4.8`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RenderQualityPreset {
    #[default]
    Preview,
    Final,
}

/// Concrete visual quality configuration pushed to renderer backends (`6.4.1`–`6.4.8`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct VisualQualitySettings {
    pub preset: RenderQualityPreset,
    pub pbr_baseline_enabled: bool,
    pub shadows_enabled: bool,
    pub tone_mapping: ToneMappingMode,
    pub anti_aliasing: AntiAliasingStrategy,
    pub environment_lighting_strength: f32,
    pub fog_enabled: bool,
    /// Clamped per `WEAT-001` (`0.05..=0.55`).
    pub fog_density: f32,
}

impl VisualQualitySettings {
    pub fn preview() -> Self {
        Self {
            preset: RenderQualityPreset::Preview,
            pbr_baseline_enabled: true,
            shadows_enabled: false,
            tone_mapping: ToneMappingMode::Reinhard,
            anti_aliasing: AntiAliasingStrategy::None,
            environment_lighting_strength: 0.45,
            fog_enabled: true,
            fog_density: 0.14,
        }
    }

    pub fn final_quality() -> Self {
        Self {
            preset: RenderQualityPreset::Final,
            pbr_baseline_enabled: true,
            shadows_enabled: true,
            tone_mapping: ToneMappingMode::AcesFilmic,
            anti_aliasing: AntiAliasingStrategy::Msaa4x,
            environment_lighting_strength: 0.65,
            fog_enabled: true,
            fog_density: 0.22,
        }
    }

    pub fn clamp_rules(&mut self) {
        self.fog_density = self.fog_density.clamp(0.05, 0.55);
        self.environment_lighting_strength = self.environment_lighting_strength.clamp(0.1, 1.5);
    }
}

impl Default for VisualQualitySettings {
    fn default() -> Self {
        Self::final_quality()
    }
}

/// Phase 6.4 visual quality capability contract returned over C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VisualQualitySpec {
    pub spec_version: String,
    pub pbr_baseline: String,
    pub shadow_baseline: String,
    pub tone_mapping_modes: Vec<String>,
    pub anti_aliasing_strategies: Vec<String>,
    pub environment_lighting: String,
    pub fog_baseline: String,
    pub quality_presets: Vec<String>,
}

impl VisualQualitySpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "6.4.0".into(),
            pbr_baseline: "Metallic-roughness + Blinn-Phong mobile specular baseline with smooth vertex normals.".into(),
            shadow_baseline: "Soft height & slope ambient-occlusion shadow attenuation grounding valleys (cascaded shadow maps target Filament PBR).".into(),
            tone_mapping_modes: vec!["aces_filmic".into(), "reinhard".into(), "linear".into()],
            anti_aliasing_strategies: vec!["none".into(), "fxaa".into(), "msaa_4x".into()],
            environment_lighting: "Hemispheric sky-zenith + ground-bounce ambient lighting matched to active mood.".into(),
            fog_baseline: "Exponential distance haze blended into mood sky color (density clamped 0.05–0.55 per WEAT-001).".into(),
            quality_presets: vec!["preview (fast interactive editing)".into(), "final (ACES Filmic + shadows + AA + full fog)".into()],
        }
    }
}
