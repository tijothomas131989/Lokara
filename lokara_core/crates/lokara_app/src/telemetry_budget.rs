//! Adaptive Memory & Thermal Governor (Phase 19, Spec §15).
//!
//! Adapts quality tiers dynamically based on measured free RAM, thermal state,
//! and rolling P95 frame times rather than trusting static device RAM labels.

use lokara_domain::project::QualityTier;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ThermalState {
    Nominal,
    Fair,
    Serious,
    Critical,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DeviceTelemetrySnapshot {
    pub free_ram_mb: u64,
    pub thermal_state: ThermalState,
    pub p95_frame_ms: f32,
    pub available_storage_mb: u64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BudgetDecision {
    pub recommended_tier: QualityTier,
    pub allow_ai_model_load: bool,
    pub pause_background_chunks: bool,
    pub warning: Option<String>,
}

/// Computes an adaptive runtime budget from live hardware telemetry.
pub fn evaluate_adaptive_budget(
    requested: QualityTier,
    telemetry: &DeviceTelemetrySnapshot,
) -> BudgetDecision {
    if telemetry.thermal_state == ThermalState::Critical || telemetry.free_ram_mb < 900 {
        return BudgetDecision {
            recommended_tier: QualityTier::Simplified,
            allow_ai_model_load: false,
            pause_background_chunks: true,
            warning: Some(
                "Device under critical memory or thermal pressure; downgraded to Simplified tier and paused background chunk/AI tasks."
                    .into(),
            ),
        };
    }

    if telemetry.thermal_state == ThermalState::Serious
        || telemetry.free_ram_mb < 2200
        || telemetry.p95_frame_ms > 33.3
    {
        let tier = match requested {
            QualityTier::Advanced => QualityTier::Balanced,
            other => other,
        };
        return BudgetDecision {
            recommended_tier: tier,
            allow_ai_model_load: telemetry.free_ram_mb >= 1800,
            pause_background_chunks: telemetry.thermal_state == ThermalState::Serious,
            warning: Some(
                "Adaptive governor throttled render/simulation budget to maintain smooth frame pacing."
                    .into(),
            ),
        };
    }

    BudgetDecision {
        recommended_tier: requested,
        allow_ai_model_load: telemetry.free_ram_mb >= 2048,
        pause_background_chunks: false,
        warning: None,
    }
}
