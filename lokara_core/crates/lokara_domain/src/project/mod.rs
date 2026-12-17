//! Versioned project manifest, stable object identity, and path-traversal guards.

use serde::{Deserialize, Serialize};
use thiserror::Error;

pub const CURRENT_PROJECT_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Error)]
pub enum ProjectDomainError {
    #[error("invalid project title: must be non-empty and <= 120 chars")]
    InvalidTitle,
    #[error("unsupported project schema version {found} (max supported: {max_supported})")]
    UnsupportedSchemaVersion { found: u32, max_supported: u32 },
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
