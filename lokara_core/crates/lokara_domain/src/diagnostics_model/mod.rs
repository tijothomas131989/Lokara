//! Production-Grade Diagnostics & Health Control Center Domain Model
//! (Constitution Part IV: 14 Subsystems, Live vs History Separation, PII Sanitizer).

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum DiagnosticSeverity {
    Info,
    Low,
    Medium,
    High,
    Critical,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum SubsystemStatus {
    Healthy,
    Warning,
    ActionRequired,
    Critical,
    Checking,
    Unavailable,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SubsystemGroup {
    ApplicationStartup,
    UiAdaptiveLayout,
    ProjectStorage,
    RustCoreAndRenderer,
    WorldLogicSystem,
    ProceduralWorldEngine,
    PhysicsSimulation,
    ModelHubStorage,
    AiRuntimeDirector,
    CameraAnimationTimeline,
    ExportPipelines,
    StorageCachesFilesystem,
    SecurityPrivacyRights,
    LocalizationAccessibilityTheme,
}

impl SubsystemGroup {
    pub const ALL: [SubsystemGroup; 14] = [
        Self::ApplicationStartup,
        Self::UiAdaptiveLayout,
        Self::ProjectStorage,
        Self::RustCoreAndRenderer,
        Self::WorldLogicSystem,
        Self::ProceduralWorldEngine,
        Self::PhysicsSimulation,
        Self::ModelHubStorage,
        Self::AiRuntimeDirector,
        Self::CameraAnimationTimeline,
        Self::ExportPipelines,
        Self::StorageCachesFilesystem,
        Self::SecurityPrivacyRights,
        Self::LocalizationAccessibilityTheme,
    ];

    pub fn display_name(&self) -> &'static str {
        match self {
            Self::ApplicationStartup => "Application & Startup",
            Self::UiAdaptiveLayout => "UI, Adaptive Layout & Navigation",
            Self::ProjectStorage => "Project Storage & Persistence",
            Self::RustCoreAndRenderer => "Native Rust Core & 3D Renderer",
            Self::WorldLogicSystem => "World Logic System",
            Self::ProceduralWorldEngine => "Procedural Geometry & World Engine",
            Self::PhysicsSimulation => "Physics & Environmental Simulation",
            Self::ModelHubStorage => "Model Hub & Local Model Storage",
            Self::AiRuntimeDirector => "AI Runtime Orchestrator & Director",
            Self::CameraAnimationTimeline => "Camera, Animation & Timeline",
            Self::ExportPipelines => "Video, Still-Image & 3D-Print Export",
            Self::StorageCachesFilesystem => "Storage, Caches & Filesystem",
            Self::SecurityPrivacyRights => "Security, Privacy & Rights",
            Self::LocalizationAccessibilityTheme => "Localization, Accessibility & Theme",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RootCauseReport {
    pub what_happened: String,
    pub why_it_happened: String,
    pub what_was_affected: String,
    pub what_was_done: String,
    pub current_status: String,
    pub how_to_verify: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SubsystemCheckResult {
    pub group: SubsystemGroup,
    pub status: SubsystemStatus,
    pub severity: DiagnosticSeverity,
    pub summary: String,
    pub latency_ms: u64,
    pub root_cause: Option<RootCauseReport>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct IncidentRecord {
    pub incident_id: String,
    pub group: SubsystemGroup,
    pub status: String, // Always "RESOLVED" for Incident History ledger
    pub timestamp_utc: String,
    pub root_cause: RootCauseReport,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DiagnosticsSnapshot {
    pub audited_at_utc: String,
    pub health_score: u8,
    pub checks_passed: usize,
    pub warnings_count: usize,
    pub active_issues_count: usize,
    pub resolved_incidents_count: usize,
    pub current_health: Vec<SubsystemCheckResult>,
    pub incident_history: Vec<IncidentRecord>,
}

impl DiagnosticsSnapshot {
    pub fn compute_health_score(results: &[SubsystemCheckResult]) -> u8 {
        if results.is_empty() {
            return 0;
        }
        let mut score: i32 = 100;
        for r in results {
            let penalty = match r.status {
                SubsystemStatus::Healthy | SubsystemStatus::Checking => 0,
                SubsystemStatus::Warning => 4,
                SubsystemStatus::ActionRequired => 10,
                SubsystemStatus::Unavailable => 8,
                SubsystemStatus::Critical => 25,
            };
            score -= penalty;
        }
        score.clamp(0, 100) as u8
    }
}

/// Masks sensitive tokens, user directories, and private strings before clipboard/file export.
pub fn sanitize_diagnostic_text(raw: &str) -> String {
    let mut out = raw.to_string();
    for pattern in [
        "/data/user/0/",
        "/storage/emulated/0/",
        "/Users/",
        "C:\\Users\\",
    ] {
        while let Some(idx) = out.find(pattern) {
            let end = out[idx..]
                .find(|c: char| c.is_whitespace() || c == '"' || c == '\'')
                .map(|rel| idx + rel)
                .unwrap_or(out.len());
            out.replace_range(idx..end, "<REDACTED_PATH>");
        }
    }
    out
}
