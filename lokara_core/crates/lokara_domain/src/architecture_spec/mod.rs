//! Phase 0.3 Frozen Architecture Contracts, Generator Registry & Resource Budgets.
//!
//! Codifies coordinate & unit constants, generator registry interface,
//! AI agent protocol bounds, deterministic child seed policy, and tiered
//! resource budgets in `#![forbid(unsafe_code)]` Rust domain.

use crate::project::QualityTier;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct CoordinateConventionSpec {
    pub distance_unit: String,
    pub time_unit: String,
    pub angle_unit: String,
    pub handedness: String,
    pub up_axis: String,
    pub forward_axis: String,
    pub right_axis: String,
    pub stl_millimetres_per_metre: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct GeneratorDescriptor {
    pub generator_id: String,
    pub category: String,
    pub version: String,
    pub deterministic: bool,
    pub printable_capable: bool,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AgentProtocolSpec {
    pub protocol_version: String,
    pub max_context_tokens: u32,
    pub max_retries: u8,
    pub require_schema_validation: bool,
    pub require_user_plan_approval: bool,
    pub allow_arbitrary_code_exec: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ResourceBudgetTierSpec {
    pub tier: QualityTier,
    pub max_cached_chunks: usize,
    pub max_scene_triangles: usize,
    pub max_llm_memory_mb: u64,
    pub max_video_height_px: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ErrorDiagnosticContractSpec {
    pub bridge_envelope: String,
    pub subsystem_count: usize,
    pub masks_sensitive_paths: bool,
    pub panic_safe_ffi: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ArchitectureSpec {
    pub spec_version: String,
    pub coordinates: CoordinateConventionSpec,
    pub project_schema_version: u32,
    pub logic_schema_version: u32,
    pub seed_policy: String,
    pub agent_protocol: AgentProtocolSpec,
    pub generators: Vec<GeneratorDescriptor>,
    pub resource_budgets: Vec<ResourceBudgetTierSpec>,
    pub error_and_diagnostics: ErrorDiagnosticContractSpec,
}

impl ArchitectureSpec {
    /// Returns the frozen Phase 0.3 Architecture Decisions & Schema Contracts.
    pub fn v1() -> Self {
        Self {
            spec_version: "0.3.0".into(),
            coordinates: CoordinateConventionSpec {
                distance_unit: "metres".into(),
                time_unit: "seconds".into(),
                angle_unit: "radians".into(),
                handedness: "right_handed".into(),
                up_axis: "+Y".into(),
                forward_axis: "-Z".into(),
                right_axis: "+X".into(),
                stl_millimetres_per_metre: 1000,
            },
            project_schema_version: crate::project::CURRENT_PROJECT_SCHEMA_VERSION,
            logic_schema_version: 1,
            seed_policy: "SplitMix64 master seed + FNV-1a derived per-node child seeds (localized rebuild preserves siblings)".into(),
            agent_protocol: AgentProtocolSpec {
                protocol_version: "agent_protocol_v1".into(),
                max_context_tokens: 4096,
                max_retries: 2,
                require_schema_validation: true,
                require_user_plan_approval: true,
                allow_arbitrary_code_exec: false,
            },
            generators: builtin_generators(),
            resource_budgets: vec![
                ResourceBudgetTierSpec {
                    tier: QualityTier::Simplified,
                    max_cached_chunks: 16,
                    max_scene_triangles: 120_000,
                    max_llm_memory_mb: 1024,
                    max_video_height_px: 720,
                },
                ResourceBudgetTierSpec {
                    tier: QualityTier::Balanced,
                    max_cached_chunks: 32,
                    max_scene_triangles: 350_000,
                    max_llm_memory_mb: 2200,
                    max_video_height_px: 1080,
                },
                ResourceBudgetTierSpec {
                    tier: QualityTier::Advanced,
                    max_cached_chunks: 64,
                    max_scene_triangles: 900_000,
                    max_llm_memory_mb: 4200,
                    max_video_height_px: 1080,
                },
            ],
            error_and_diagnostics: ErrorDiagnosticContractSpec {
                bridge_envelope: "BridgeResponse<T> { ok, data, error }".into(),
                subsystem_count: crate::diagnostics_model::SubsystemGroup::ALL.len(),
                masks_sensitive_paths: true,
                panic_safe_ffi: true,
            },
        }
    }

    /// Resolves a generator ID against the frozen registry.
    pub fn find_generator(&self, generator_id: &str) -> Option<&GeneratorDescriptor> {
        self.generators
            .iter()
            .find(|g| g.generator_id == generator_id)
    }

    /// Validates all Phase 0.3 invariants.
    pub fn validate(&self) -> Result<(), String> {
        if self.coordinates.distance_unit != "metres"
            || self.coordinates.handedness != "right_handed"
            || self.coordinates.up_axis != "+Y"
            || self.coordinates.forward_axis != "-Z"
        {
            return Err(
                "coordinate convention must stay Metres / Right-Handed / +Y Up / -Z Forward".into(),
            );
        }
        if self.agent_protocol.allow_arbitrary_code_exec
            || !self.agent_protocol.require_schema_validation
        {
            return Err(
                "AI agent protocol must forbid code exec and require JSON validation".into(),
            );
        }
        if self.generators.is_empty() || self.resource_budgets.len() < 3 {
            return Err("generator registry and all 3 RAM resource budgets must be defined".into());
        }
        if self.error_and_diagnostics.subsystem_count != 14 {
            return Err("diagnostics contract must cover all 14 subsystem groups".into());
        }
        Ok(())
    }
}

/// Built-in deterministic procedural generator registry for v1.
pub fn builtin_generators() -> Vec<GeneratorDescriptor> {
    vec![
        GeneratorDescriptor {
            generator_id: "terrain.mountain_valley.v1".into(),
            category: "terrain".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Deterministic heightfield valley, cliffs, and slope grid.".into(),
        },
        GeneratorDescriptor {
            generator_id: "water.river.v1".into(),
            category: "water".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Downhill river channel surface mesh.".into(),
        },
        GeneratorDescriptor {
            generator_id: "water.waterfall.v1".into(),
            category: "water".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Vertical waterfall cascade ribbon and plunge pool.".into(),
        },
        GeneratorDescriptor {
            generator_id: "vegetation.pine_tree.v1".into(),
            category: "vegetation".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Slope-aware procedural pine trunk and layered foliage cones.".into(),
        },
        GeneratorDescriptor {
            generator_id: "props.rock.v1".into(),
            category: "props".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: true,
            description: "Deterministic displaced icosahedral boulder mesh.".into(),
        },
        GeneratorDescriptor {
            generator_id: "character.placeholder.v1".into(),
            category: "character".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Articulated humanoid rig for path grounding and motion actions.".into(),
        },
        GeneratorDescriptor {
            generator_id: "character.traveller.v1".into(),
            category: "character".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Primary story traveller articulated character rig.".into(),
        },
        GeneratorDescriptor {
            generator_id: "character.deer.v1".into(),
            category: "animal".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Quadruped deer rig with walk cycle and head-look gaze controller.".into(),
        },
        GeneratorDescriptor {
            generator_id: "primitive.cube.v1".into(),
            category: "primitive".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: true,
            description: "Watertight manifold unit-scaled primitive cube.".into(),
        },
        GeneratorDescriptor {
            generator_id: "primitive.plane.v1".into(),
            category: "primitive".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: false,
            description: "Subdivided ground plane primitive.".into(),
        },
        GeneratorDescriptor {
            generator_id: "primitive.cylinder.v1".into(),
            category: "primitive".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: true,
            description: "Watertight manifold cylinder primitive.".into(),
        },
        GeneratorDescriptor {
            generator_id: "primitive.cone.v1".into(),
            category: "primitive".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: true,
            description: "Watertight manifold cone primitive.".into(),
        },
        GeneratorDescriptor {
            generator_id: "primitive.sphere.v1".into(),
            category: "primitive".into(),
            version: "1.0.0".into(),
            deterministic: true,
            printable_capable: true,
            description: "Watertight manifold UV sphere primitive.".into(),
        },
    ]
}
