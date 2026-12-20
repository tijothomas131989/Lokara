//! Versioned AI Director Data Contract (Spec §12, Phase 11).

pub mod agent_protocol;

use crate::project::QualityTier;
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use thiserror::Error;

pub const CURRENT_DIRECTOR_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Error)]
pub enum DirectorContractError {
    #[error("unsupported director plan schema version {0}")]
    UnsupportedSchema(u32),
    #[error("plan must contain at least one scene and one semantic anchor")]
    EmptyPlan,
    #[error("shot '{shot_id}' references unknown anchor '{anchor_id}'")]
    UnknownAnchorReference { shot_id: String, anchor_id: String },
    #[error("shot '{shot_id}' has invalid duration {duration_s}s")]
    InvalidShotDuration { shot_id: String, duration_s: f32 },
    #[error("duplicate identifier '{0}'")]
    DuplicateId(String),
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SemanticAnchor {
    pub anchor_id: String,
    pub role: String,
    pub biome: String,
    pub relative_to: Option<String>,
    pub min_clearance_m: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PlannedPropOrSubject {
    pub entity_id: String,
    pub generator_id: String,
    pub anchor_id: String,
    pub count: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PlannedCameraShot {
    pub shot_id: String,
    pub purpose: String,
    pub camera_type: String,
    pub target_anchor_id: String,
    pub duration_s: f32,
    pub fov_deg: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ProductionPlan {
    pub schema_version: u32,
    pub project_id: String,
    pub revision: u64,
    pub deterministic_seed: u64,
    pub quality_target: QualityTier,
    pub premise: String,
    pub anchors: Vec<SemanticAnchor>,
    pub entities: Vec<PlannedPropOrSubject>,
    pub shots: Vec<PlannedCameraShot>,
    pub logic_rule_refs: Vec<String>,
    pub unsupported_features: Vec<String>,
    pub warnings: Vec<String>,
}

impl ProductionPlan {
    pub fn validate(&self) -> Result<(), DirectorContractError> {
        if self.schema_version == 0 || self.schema_version > CURRENT_DIRECTOR_SCHEMA_VERSION {
            return Err(DirectorContractError::UnsupportedSchema(
                self.schema_version,
            ));
        }
        if self.anchors.is_empty() {
            return Err(DirectorContractError::EmptyPlan);
        }
        let mut anchor_ids = HashSet::new();
        for a in &self.anchors {
            if !anchor_ids.insert(a.anchor_id.as_str()) {
                return Err(DirectorContractError::DuplicateId(a.anchor_id.clone()));
            }
        }
        for s in &self.shots {
            if !anchor_ids.contains(s.target_anchor_id.as_str()) {
                return Err(DirectorContractError::UnknownAnchorReference {
                    shot_id: s.shot_id.clone(),
                    anchor_id: s.target_anchor_id.clone(),
                });
            }
            if !s.duration_s.is_finite() || s.duration_s <= 0.0 || s.duration_s > 600.0 {
                return Err(DirectorContractError::InvalidShotDuration {
                    shot_id: s.shot_id.clone(),
                    duration_s: s.duration_s,
                });
            }
        }
        Ok(())
    }

    /// Validates plan schema AND confirms all requested `generator_id`s exist in the registry (Phase 0.3.8).
    pub fn validate_with_registry(
        &self,
        arch: &crate::architecture_spec::ArchitectureSpec,
    ) -> Result<(), String> {
        self.validate().map_err(|e| e.to_string())?;
        for entity in &self.entities {
            if arch.find_generator(&entity.generator_id).is_none() {
                return Err(format!(
                    "entity '{}' requests unregistered generator '{}'",
                    entity.entity_id, entity.generator_id
                ));
            }
        }
        Ok(())
    }
}
