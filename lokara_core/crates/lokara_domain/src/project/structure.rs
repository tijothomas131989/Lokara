//! Phase 2.2 Versioned Project Structure, Artifact Schemas, Cache vs Source
//! Classification, Stable Object IDs, Relative Asset Paths & Migration Policy.

use serde::{Deserialize, Serialize};

use super::{
    validate_project_id, validate_safe_relative_path, ProjectDomainError, ProjectManifest,
};

pub const CURRENT_ARTIFACT_SCHEMA_VERSION: u32 = 1;

pub const PROJECT_STANDARD_DIRS: [&str; 11] = [
    "story",
    "world",
    "world/regions",
    "characters",
    "animation",
    "camera",
    "materials",
    "references",
    "generated",
    "exports",
    "history",
];

pub const PROJECT_STANDARD_FILES: [&str; 7] = [
    "project.json",
    "story/brief.json",
    "story/story_plan.json",
    "world/world.json",
    "world/scene_graph.json",
    "camera/shots.json",
    "camera/timeline.json",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DataClassification {
    SourceData,
    RegenerableCache,
    UserExport,
    RecoverySnapshot,
}

impl DataClassification {
    pub fn for_relative_path(rel_path: &str) -> Self {
        let top = rel_path.split(['/', '\\']).next().unwrap_or("");
        match top {
            "generated" => Self::RegenerableCache,
            "exports" => Self::UserExport,
            "history" => Self::RecoverySnapshot,
            _ => Self::SourceData,
        }
    }
}

/// Validates a stable scene/project object identifier (`1..=64` ASCII `[A-Za-z0-9_-]`).
pub fn validate_stable_object_id(object_id: &str) -> Result<(), ProjectDomainError> {
    if object_id.is_empty() || object_id.len() > 64 {
        return Err(ProjectDomainError::InvalidObjectId(object_id.to_string()));
    }
    let mut chars = object_id.chars();
    let Some(first) = chars.next() else {
        return Err(ProjectDomainError::InvalidObjectId(object_id.to_string()));
    };
    if !first.is_ascii_alphanumeric() {
        return Err(ProjectDomainError::InvalidObjectId(object_id.to_string()));
    }
    if !chars.all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-') {
        return Err(ProjectDomainError::InvalidObjectId(object_id.to_string()));
    }
    Ok(())
}

/// Verifies that every ID in a scene is a valid, unique `StableObjectId`.
pub fn verify_unique_object_ids<'a, I>(ids: I) -> Result<usize, ProjectDomainError>
where
    I: IntoIterator<Item = &'a str>,
{
    let mut seen = std::collections::HashSet::new();
    let mut count = 0usize;
    for id in ids {
        validate_stable_object_id(id)?;
        if !seen.insert(id) {
            return Err(ProjectDomainError::DuplicateObjectId(id.to_string()));
        }
        count += 1;
    }
    Ok(count)
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RelativeAssetRef {
    pub relative_path: String,
    pub classification: DataClassification,
    pub sha256: Option<String>,
}

impl RelativeAssetRef {
    pub fn new(
        relative_path: impl Into<String>,
        sha256: Option<String>,
    ) -> Result<Self, ProjectDomainError> {
        let p = relative_path.into();
        validate_safe_relative_path(&p)?;
        let classification = DataClassification::for_relative_path(&p);
        Ok(Self {
            relative_path: p,
            classification,
            sha256,
        })
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StoryBriefFile {
    pub schema_version: u32,
    pub project_id: String,
    pub revision: u64,
    pub title: String,
    pub story_brief: String,
    pub primary_output: super::OutputTarget,
    pub relative_references: Vec<RelativeAssetRef>,
    pub updated_utc: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StoryPlanFile {
    pub schema_version: u32,
    pub project_id: String,
    pub deterministic_seed: u64,
    pub generator_version: String,
    pub summary: String,
    pub anchors: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WorldMetadataFile {
    pub schema_version: u32,
    pub project_id: String,
    pub deterministic_seed: u64,
    pub generator_version: String,
    pub engine_version: String,
    pub coordinate_system: String,
    pub distance_unit: String,
    pub active_region_ids: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CameraShotEntry {
    pub shot_id: String,
    pub label: String,
    pub start_s: f32,
    pub duration_s: f32,
    pub fov_deg: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CameraShotsFile {
    pub schema_version: u32,
    pub project_id: String,
    pub shots: Vec<CameraShotEntry>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CameraTimelineFile {
    pub schema_version: u32,
    pub project_id: String,
    pub fps: u32,
    pub duration_s: f32,
    pub active_shot_id: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectStorageBreakdown {
    pub source_bytes: u64,
    pub cache_bytes: u64,
    pub exports_bytes: u64,
    pub history_bytes: u64,
    pub total_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectPathEntry {
    pub relative_path: String,
    pub is_dir: bool,
    pub classification: DataClassification,
    pub exists: bool,
    pub size_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectMigrationPolicy {
    pub min_supported_schema: u32,
    pub max_supported_schema: u32,
    pub forward_incompatible_action: String,
    pub additive_repair_rule: String,
    pub snapshot_before_migration: bool,
}

impl ProjectMigrationPolicy {
    pub fn v1() -> Self {
        Self {
            min_supported_schema: 1,
            max_supported_schema: super::CURRENT_PROJECT_SCHEMA_VERSION,
            forward_incompatible_action:
                "Refuse opening or silent overwrite when schema_version > max_supported; prompt user update."
                    .into(),
            additive_repair_rule:
                "Auto-create missing Phase 2.2 directories and seed files non-destructively without overwriting edited files."
                    .into(),
            snapshot_before_migration: true,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectStructureSnapshot {
    pub project_id: String,
    pub schema_version: u32,
    pub revision: u64,
    pub deterministic_seed: u64,
    pub generator_version: String,
    pub engine_version: String,
    pub stable_object_id_count: usize,
    pub unique_object_ids_verified: bool,
    pub storage: ProjectStorageBreakdown,
    pub migration_policy: ProjectMigrationPolicy,
    pub entries: Vec<ProjectPathEntry>,
}

impl StoryBriefFile {
    pub fn from_manifest(manifest: &ProjectManifest, story_brief: &str) -> Self {
        Self {
            schema_version: CURRENT_ARTIFACT_SCHEMA_VERSION,
            project_id: manifest.project_id.clone(),
            revision: manifest.revision,
            title: manifest.title.clone(),
            story_brief: if story_brief.trim().is_empty() {
                manifest.description.clone()
            } else {
                story_brief.trim().to_string()
            },
            primary_output: manifest.primary_output,
            relative_references: Vec::new(),
            updated_utc: manifest.last_opened_utc.clone(),
        }
    }
}

impl StoryPlanFile {
    pub fn from_manifest(manifest: &ProjectManifest) -> Self {
        Self {
            schema_version: CURRENT_ARTIFACT_SCHEMA_VERSION,
            project_id: manifest.project_id.clone(),
            deterministic_seed: manifest.deterministic_seed,
            generator_version: manifest.generator_version.clone(),
            summary: format!("Deterministic baseline plan for '{}'", manifest.title),
            anchors: vec![
                "forest_path_start".into(),
                "waterfall_viewpoint".into(),
                "deer_riverbank".into(),
            ],
        }
    }
}

impl WorldMetadataFile {
    pub fn from_manifest(manifest: &ProjectManifest) -> Self {
        Self {
            schema_version: CURRENT_ARTIFACT_SCHEMA_VERSION,
            project_id: manifest.project_id.clone(),
            deterministic_seed: manifest.deterministic_seed,
            generator_version: manifest.generator_version.clone(),
            engine_version: manifest.engine_version.clone(),
            coordinate_system: "right_handed_y_up".into(),
            distance_unit: "metres".into(),
            active_region_ids: vec!["region_0_0".into()],
        }
    }
}

impl CameraShotsFile {
    pub fn default_for_project(project_id: &str) -> Self {
        Self {
            schema_version: CURRENT_ARTIFACT_SCHEMA_VERSION,
            project_id: project_id.to_string(),
            shots: vec![
                CameraShotEntry {
                    shot_id: "shot_establishing".into(),
                    label: "1. Establishing Orbit".into(),
                    start_s: 0.0,
                    duration_s: 4.0,
                    fov_deg: 50.0,
                },
                CameraShotEntry {
                    shot_id: "shot_tracking".into(),
                    label: "2. Traveller Tracking".into(),
                    start_s: 4.0,
                    duration_s: 5.0,
                    fov_deg: 46.0,
                },
                CameraShotEntry {
                    shot_id: "shot_reveal".into(),
                    label: "3. Waterfall & Deer Reveal".into(),
                    start_s: 9.0,
                    duration_s: 4.5,
                    fov_deg: 42.0,
                },
            ],
        }
    }
}

impl CameraTimelineFile {
    pub fn default_for_project(project_id: &str) -> Self {
        Self {
            schema_version: CURRENT_ARTIFACT_SCHEMA_VERSION,
            project_id: project_id.to_string(),
            fps: 30,
            duration_s: 13.5,
            active_shot_id: "shot_establishing".into(),
        }
    }
}

pub fn validate_project_relative_asset(
    project_id: &str,
    rel_path: &str,
) -> Result<(), ProjectDomainError> {
    validate_project_id(project_id)?;
    validate_safe_relative_path(rel_path)
}

/// Phase 2.3 Storage Reliability & Integrity Audit Report.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectIntegrityReport {
    pub project_id: String,
    pub manifest_checksum_valid: bool,
    pub scene_checksum_valid: bool,
    pub manifest_backup_present: bool,
    pub scene_backup_present: bool,
    pub orphan_tmp_files: Vec<String>,
    pub available_storage_mb: u64,
    pub storage_exhaustion_risk: bool,
    pub integrity_passed: bool,
    pub summary: String,
}
