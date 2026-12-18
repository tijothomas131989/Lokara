//! Versioned project manifest, stable object identity, and path-traversal guards.

pub mod structure;

pub use structure::{
    validate_project_relative_asset, validate_stable_object_id, verify_unique_object_ids,
    CameraShotEntry, CameraShotsFile, CameraTimelineFile, DataClassification,
    ProjectIntegrityReport, ProjectMigrationPolicy, ProjectPathEntry, ProjectStorageBreakdown,
    ProjectStructureSnapshot, RelativeAssetRef, StoryBriefFile, StoryPlanFile, WorldMetadataFile,
    CURRENT_ARTIFACT_SCHEMA_VERSION, PROJECT_STANDARD_DIRS, PROJECT_STANDARD_FILES,
};

use serde::{Deserialize, Serialize};
use thiserror::Error;

pub const CURRENT_PROJECT_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Error)]
pub enum ProjectDomainError {
    #[error("invalid project title: must be non-empty and <= 120 chars")]
    InvalidTitle,
    #[error("unsupported project schema version {found} (max supported: {max_supported})")]
    UnsupportedSchemaVersion { found: u32, max_supported: u32 },
    #[error("unsafe project id rejected: {0}")]
    InvalidProjectId(String),
    #[error("invalid stable object id: {0}")]
    InvalidObjectId(String),
    #[error("duplicate stable object id: {0}")]
    DuplicateObjectId(String),
    #[error("unsafe relative path rejected (path traversal or absolute path): {0}")]
    UnsafePath(String),
    #[error("invalid manifest checksum")]
    InvalidChecksum,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum QualityTier {
    Simplified,
    Balanced,
    Advanced,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OutputTarget {
    Explore,
    StillImage,
    Video,
    Print3d,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectManifest {
    pub schema_version: u32,
    pub project_id: String,
    pub title: String,
    pub description: String,
    pub revision: u64,
    pub deterministic_seed: u64,
    pub engine_version: String,
    pub generator_version: String,
    pub quality_tier: QualityTier,
    pub primary_output: OutputTarget,
    pub created_utc: String,
    pub last_opened_utc: String,
    pub archived: bool,
}

impl ProjectManifest {
    pub fn new(
        project_id: impl Into<String>,
        title: impl Into<String>,
        description: impl Into<String>,
        deterministic_seed: u64,
        timestamp_utc: impl Into<String>,
    ) -> Result<Self, ProjectDomainError> {
        let title = title.into().trim().to_string();
        if title.is_empty() || title.chars().count() > 120 {
            return Err(ProjectDomainError::InvalidTitle);
        }
        let ts = timestamp_utc.into();
        Ok(Self {
            schema_version: CURRENT_PROJECT_SCHEMA_VERSION,
            project_id: project_id.into(),
            title,
            description: description.into(),
            revision: 1,
            deterministic_seed,
            engine_version: env!("CARGO_PKG_VERSION").to_string(),
            generator_version: "1.0.0".to_string(),
            quality_tier: QualityTier::Balanced,
            primary_output: OutputTarget::Explore,
            created_utc: ts.clone(),
            last_opened_utc: ts,
            archived: false,
        })
    }

    pub fn validate(&self) -> Result<(), ProjectDomainError> {
        validate_project_id(&self.project_id)?;
        if self.schema_version == 0 || self.schema_version > CURRENT_PROJECT_SCHEMA_VERSION {
            return Err(ProjectDomainError::UnsupportedSchemaVersion {
                found: self.schema_version,
                max_supported: CURRENT_PROJECT_SCHEMA_VERSION,
            });
        }
        if self.title.trim().is_empty() || self.title.chars().count() > 120 {
            return Err(ProjectDomainError::InvalidTitle);
        }
        Ok(())
    }

    pub fn rename(
        &mut self,
        next_title: impl Into<String>,
        timestamp_utc: impl Into<String>,
    ) -> Result<(), ProjectDomainError> {
        let clean = next_title.into().trim().to_string();
        if clean.is_empty() || clean.chars().count() > 120 {
            return Err(ProjectDomainError::InvalidTitle);
        }
        self.title = clean;
        self.revision = self.revision.saturating_add(1);
        self.last_opened_utc = timestamp_utc.into();
        Ok(())
    }

    pub fn duplicate_as(
        &self,
        new_id: impl Into<String>,
        new_title: impl Into<String>,
        timestamp_utc: impl Into<String>,
    ) -> Result<Self, ProjectDomainError> {
        let id = new_id.into();
        validate_project_id(&id)?;
        let clean_title = new_title.into().trim().to_string();
        if clean_title.is_empty() || clean_title.chars().count() > 120 {
            return Err(ProjectDomainError::InvalidTitle);
        }
        let ts = timestamp_utc.into();
        Ok(Self {
            schema_version: CURRENT_PROJECT_SCHEMA_VERSION,
            project_id: id,
            title: clean_title,
            description: self.description.clone(),
            revision: 1,
            deterministic_seed: self.deterministic_seed,
            engine_version: env!("CARGO_PKG_VERSION").to_string(),
            generator_version: self.generator_version.clone(),
            quality_tier: self.quality_tier,
            primary_output: self.primary_output,
            created_utc: ts.clone(),
            last_opened_utc: ts,
            archived: false,
        })
    }

    pub fn set_archived(&mut self, archived: bool, timestamp_utc: impl Into<String>) {
        self.archived = archived;
        self.revision = self.revision.saturating_add(1);
        self.last_opened_utc = timestamp_utc.into();
    }

    pub fn mark_opened(&mut self, timestamp_utc: impl Into<String>) {
        self.last_opened_utc = timestamp_utc.into();
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProjectHealthStatus {
    Ok,
    NeedsRecovery,
    UnsupportedVersion,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProjectInventoryItem {
    pub project_id: String,
    pub status: ProjectHealthStatus,
    pub manifest: Option<ProjectManifest>,
    pub detected_schema_version: Option<u32>,
    pub storage_bytes: u64,
    pub node_count: usize,
    pub has_backup_snapshot: bool,
    pub diagnostic_message: Option<String>,
}

/// Validates that a project folder ID is a safe single path segment without traversal.
pub fn validate_project_id(project_id: &str) -> Result<(), ProjectDomainError> {
    validate_safe_relative_path(project_id)?;
    if project_id.contains('/') || project_id.contains('\\') || project_id.starts_with('.') {
        return Err(ProjectDomainError::InvalidProjectId(project_id.to_string()));
    }
    Ok(())
}

/// Validates that an asset or project-relative path cannot escape its root directory.
pub fn validate_safe_relative_path(rel_path: &str) -> Result<(), ProjectDomainError> {
    if rel_path.is_empty() || rel_path.starts_with('/') || rel_path.starts_with('\\') {
        return Err(ProjectDomainError::UnsafePath(rel_path.to_string()));
    }
    if rel_path.contains('\0') {
        return Err(ProjectDomainError::UnsafePath(rel_path.to_string()));
    }
    // Reject Windows drive prefixes like C:
    if rel_path.as_bytes().get(1) == Some(&b':') {
        return Err(ProjectDomainError::UnsafePath(rel_path.to_string()));
    }
    for segment in rel_path.split(['/', '\\']) {
        if segment == ".." || segment == "." {
            return Err(ProjectDomainError::UnsafePath(rel_path.to_string()));
        }
    }
    Ok(())
}
