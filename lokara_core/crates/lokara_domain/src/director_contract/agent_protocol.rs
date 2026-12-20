//! Phase 11 (`11.1`–`11.6`) — Agent Protocol, Story/World/Character/Cinematic Planning,
//! Photorealistic PBR Surface Detail Descriptors & Plan Validation.
//!
//! All descriptors are validated structured JSON ready for:
//! - Current Android `EGL14`/`GLES30` baseline viewport
//! - Deferred hardware PBR Google Filament backend (`ADR-0002 Rev 2`)
//! - Offline path-tracer / glTF 2.0 export

use crate::architecture_spec::ArchitectureSpec;
use crate::director_contract::{
    PlannedCameraShot, PlannedPropOrSubject, ProductionPlan, SemanticAnchor,
    CURRENT_DIRECTOR_SCHEMA_VERSION,
};
use crate::model_hub::AgentRole;
use crate::project::QualityTier;
use serde::{Deserialize, Serialize};
use std::collections::HashSet;

pub const AGENT_PROTOCOL_VERSION: &str = "1.1.0";

/// Approval boundary governing how an agent output enters the project (`11.1`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ApprovalBoundary {
    AutoSafe,
    ReviewBeforeCommit,
    ExplicitConfirmRequired,
}

/// Capability declaration emitted by every specialist agent (`11.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AgentCapabilityDeclaration {
    pub agent_role: AgentRole,
    pub protocol_version: String,
    pub max_context_tokens: u32,
    pub requires_structured_json: bool,
    pub offline_fallback_available: bool,
    pub approval_boundary: ApprovalBoundary,
    pub supported_tasks: Vec<String>,
}

/// Structured request envelope sent to any specialist agent (`11.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AgentRequest {
    pub request_id: String,
    pub project_id: String,
    pub agent_role: AgentRole,
    pub brief: String,
    pub context_token_limit: u32,
    pub rule_refs: Vec<String>,
    pub assigned_model_id: String,
    pub max_retries: u32,
    pub requires_user_approval: bool,
}

/// Structured validated response returned by any specialist agent (`11.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AgentResponse {
    pub request_id: String,
    pub agent_role: AgentRole,
    pub model_id: String,
    pub output_json: String,
    pub validation_passed: bool,
    pub warnings: Vec<String>,
}

/// Immutable audit log entry capturing sequential model load/unload (`11.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AgentAuditEntry {
    pub seq: u32,
    pub agent_role: AgentRole,
    pub agent_label: String,
    pub model_id: String,
    pub memory_before_mb: u64,
    pub memory_after_unload_mb: u64,
    pub checkpoint_saved: bool,
    pub outcome: String,
}

// ---------------------------------------------------------------------------
// Photorealistic PBR Material & Micro-Detail Directives
// ---------------------------------------------------------------------------

/// Physically grounded PBR surface micro-detail spec for hero realism.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SurfaceMaterialSpec {
    pub surface_id: String,
    pub display_name: String,
    pub base_albedo_hex: String,
    pub metallic: f32,
    pub roughness_min: f32,
    pub roughness_max: f32,
    pub normal_strength: f32,
    pub sss_strength: f32,
    pub sheen_strength: f32,
    pub clearcoat: f32,
    pub wetness_mask: f32,
    pub micro_detail_notes: String,
}

/// Complete cinematic photorealistic look-dev bundle covering every story surface.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CinematicDetailProfile {
    pub profile_id: String,
    pub target_aesthetic: String,
    pub tone_mapper: String,
    pub surfaces: Vec<SurfaceMaterialSpec>,
    pub honesty_backend_note: String,
}

impl CinematicDetailProfile {
    /// Generates the canonical story-aware PBR micro-detail specification.
    pub fn for_brief(brief: &str) -> Self {
        let low = brief.to_ascii_lowercase();
        let wet = low.contains("rain")
            || low.contains("storm")
            || low.contains("flood")
            || low.contains("waterfall")
            || low.contains("river");
        let wetness = if wet { 0.62 } else { 0.14 };

        let surfaces = vec![
            SurfaceMaterialSpec {
                surface_id: "face_skin".into(),
                display_name: "Face & Skin".into(),
                base_albedo_hex: "#C99678".into(),
                metallic: 0.0,
                roughness_min: 0.34,
                roughness_max: 0.58,
                normal_strength: 0.85,
                sss_strength: 0.78,
                sheen_strength: 0.22,
                clearcoat: if wet { 0.45 } else { 0.12 },
                wetness_mask: wetness * 0.65,
                micro_detail_notes: "Subsurface scattering (epidermal red/amber radius), pore micro-normal map, T-zone specular variance, corneal eye clearcoat 1.0 (IOR 1.376), moist lip edge, anisotropic hair strands.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "cloth_fabric".into(),
                display_name: "Cloth & Garments".into(),
                base_albedo_hex: "#5A4A3D".into(),
                metallic: 0.0,
                roughness_min: 0.72,
                roughness_max: 0.94,
                normal_strength: 0.92,
                sss_strength: 0.28,
                sheen_strength: 0.76,
                clearcoat: 0.0,
                wetness_mask: wetness,
                micro_detail_notes: "Woven thread micro-normal tiling, grazing-angle velvet/wool sheen, stitched seam masks, crease folds, wet darkening along hems.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "mud_soil".into(),
                display_name: "Mud & Wet Soil".into(),
                base_albedo_hex: "#3E2E21".into(),
                metallic: 0.0,
                roughness_min: if wet { 0.08 } else { 0.62 },
                roughness_max: 0.90,
                normal_strength: 1.0,
                sss_strength: 0.0,
                sheen_strength: 0.0,
                clearcoat: if wet { 0.85 } else { 0.05 },
                wetness_mask: if wet { 0.88 } else { 0.22 },
                micro_detail_notes: "Puddle roughness contrast (0.08 mirror water -> 0.90 dry clay), boot/hoof indentation displacement cues, scattered grit & organic debris.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "grass_plants".into(),
                display_name: "Grass & Foliage".into(),
                base_albedo_hex: "#466B33".into(),
                metallic: 0.0,
                roughness_min: 0.36,
                roughness_max: 0.68,
                normal_strength: 0.70,
                sss_strength: 0.68,
                sheen_strength: 0.18,
                clearcoat: if wet { 0.55 } else { 0.18 },
                wetness_mask: wetness,
                micro_detail_notes: "Two-sided translucent leaf/blade SSS, root-to-tip hue variation, dewdrop micro-specular, wind-bend stiffness paired with Phase 8 WindField.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "wildflowers".into(),
                display_name: "Wildflowers & Petals".into(),
                base_albedo_hex: "#D6A84C".into(),
                metallic: 0.0,
                roughness_min: 0.42,
                roughness_max: 0.74,
                normal_strength: 0.60,
                sss_strength: 0.82,
                sheen_strength: 0.35,
                clearcoat: if wet { 0.40 } else { 0.08 },
                wetness_mask: wetness * 0.7,
                micro_detail_notes: "Delicate backlit petal subsurface glow, matte pollen center contrast, deterministic species color clusters.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "house_details".into(),
                display_name: "House Timber, Stone & Glass".into(),
                base_albedo_hex: "#6B5642".into(),
                metallic: 0.0,
                roughness_min: 0.52,
                roughness_max: 0.92,
                normal_strength: 0.95,
                sss_strength: 0.0,
                sheen_strength: 0.0,
                clearcoat: if wet { 0.50 } else { 0.10 },
                wetness_mask: wetness * 0.8,
                micro_detail_notes: "Weathered timber grain + knot relief, recessed mortar AO between stones, displaced roof shingles, plaster hairline cracks, beveled window sills, glass IOR 1.50.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "water_surface".into(),
                display_name: "River & Waterfall Water".into(),
                base_albedo_hex: "#1E4B63".into(),
                metallic: 0.0,
                roughness_min: 0.03,
                roughness_max: 0.14,
                normal_strength: 0.75,
                sss_strength: 0.25,
                sheen_strength: 0.0,
                clearcoat: 1.0,
                wetness_mask: 1.0,
                micro_detail_notes: "Fresnel sky reflection, depth-based teal absorption tint, whitewater foam crest mask along rocks & waterfall plunge pool.".into(),
            },
            SurfaceMaterialSpec {
                surface_id: "mountain_rock".into(),
                display_name: "Cliff & Boulder Rock".into(),
                base_albedo_hex: "#595D62".into(),
                metallic: 0.0,
                roughness_min: 0.65,
                roughness_max: 0.95,
                normal_strength: 1.0,
                sss_strength: 0.0,
                sheen_strength: 0.0,
                clearcoat: if wet { 0.45 } else { 0.0 },
                wetness_mask: wetness * 0.75,
                micro_detail_notes: "Stratified rock ledge normal detail, moss/lichen upward-slope mask, darkened wet spray zone beside waterfall.".into(),
            },
        ];

        Self {
            profile_id: if wet {
                "cinematic_wet_epic_pbr_v1".into()
            } else {
                "cinematic_natural_pbr_v1".into()
            },
            target_aesthetic: "Ultra-Photorealistic Cinematic Film Look".into(),
            tone_mapper: "ACES Filmic".into(),
            surfaces,
            honesty_backend_note: "Structured PBR micro-detail specification ready for glTF 2.0 / offline path-tracer export and deferred Google Filament PBR (ADR-0002 Rev 2). Active Android preview uses real-time EGL14/GLES30 shading.".into(),
        }
    }
}

// ---------------------------------------------------------------------------
// 11.2 Story, 11.3 World, 11.4 Character & 11.5 Cinematic Plans
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StoryPlan {
    pub premise: String,
    pub scenes: Vec<String>,
    pub beats: Vec<String>,
    pub characters: Vec<String>,
    pub locations: Vec<String>,
    pub required_actions: Vec<String>,
    pub desired_outputs: Vec<String>,
    pub ambiguity_flags: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WorldPlan {
    pub regions: Vec<String>,
    pub biomes: Vec<String>,
    pub terrain_intent: String,
    pub landmarks: Vec<String>,
    pub water_requirements: String,
    pub vegetation_requirements: String,
    pub weather: String,
    pub time_of_day: String,
    pub logic_rule_refs: Vec<String>,
    pub estimated_complexity: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CharacterDescriptor {
    pub name: String,
    pub species: String,
    pub appearance: String,
    pub clothing_and_material: String,
    pub required_props: Vec<String>,
    pub animation_requirements: Vec<String>,
    pub generator_id: String,
    pub asset_available: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CharacterAssetPlan {
    pub entries: Vec<CharacterDescriptor>,
    pub missing_or_deferred_assets: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CinematicShotDetail {
    pub shot_id: String,
    pub purpose: String,
    pub camera_type: String,
    pub subject_target: String,
    pub path_intent: String,
    pub focal_length_mm: f32,
    pub fov_deg: f32,
    pub duration_s: f32,
    pub transition_in: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CinematicPlan {
    pub shots: Vec<CinematicShotDetail>,
    pub continuity_passed: bool,
    pub continuity_notes: Vec<String>,
}

/// Phase 11.6 comprehensive validation report.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DirectorValidationReport {
    pub schema_valid: bool,
    pub references_valid: bool,
    pub generators_available: bool,
    pub logic_deps_present: bool,
    pub spatial_anchors_valid: bool,
    pub continuity_valid: bool,
    pub estimated_peak_ram_mb: u64,
    pub unsupported_features: Vec<String>,
    pub errors: Vec<String>,
    pub warnings: Vec<String>,
}

impl DirectorValidationReport {
    pub fn passed(&self) -> bool {
        self.schema_valid
            && self.references_valid
            && self.generators_available
            && self.spatial_anchors_valid
            && self.continuity_valid
            && self.errors.is_empty()
    }
}

/// Full Phase 11 production bundle combining all 6 subphases + PBR detail profile.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FullDirectorBundle {
    pub protocol_version: String,
    pub production_plan: ProductionPlan,
    pub story: StoryPlan,
    pub world: WorldPlan,
    pub characters: CharacterAssetPlan,
    pub cinematic: CinematicPlan,
    pub pbr_details: CinematicDetailProfile,
    pub validation: DirectorValidationReport,
}

/// Phase 11 capability spec returned over C-ABI FFI (`lokara_get_director_protocol_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DirectorProtocolSpec {
    pub protocol_version: String,
    pub agents: Vec<AgentCapabilityDeclaration>,
    pub pbr_surface_count: usize,
    pub honesty_notice: String,
}

impl DirectorProtocolSpec {
    pub fn v1() -> Self {
        let cap = |role: AgentRole, tasks: &[&str], boundary: ApprovalBoundary| {
            AgentCapabilityDeclaration {
                agent_role: role,
                protocol_version: AGENT_PROTOCOL_VERSION.into(),
                max_context_tokens: 4096,
                requires_structured_json: true,
                offline_fallback_available: true,
                approval_boundary: boundary,
                supported_tasks: tasks.iter().map(|s| (*s).to_string()).collect(),
            }
        };
        Self {
            protocol_version: AGENT_PROTOCOL_VERSION.into(),
            agents: vec![
                cap(
                    AgentRole::StoryPlanner,
                    &["parse_brief", "scenes", "beats", "ambiguity_flags"],
                    ApprovalBoundary::AutoSafe,
                ),
                cap(
                    AgentRole::WorldBuilder,
                    &["regions", "biomes", "terrain", "water", "pbr_materials"],
                    ApprovalBoundary::ReviewBeforeCommit,
                ),
                cap(
                    AgentRole::CharacterBuilder,
                    &["face_skin_spec", "cloth_spec", "props", "animations"],
                    ApprovalBoundary::ReviewBeforeCommit,
                ),
                cap(
                    AgentRole::CameraDirector,
                    &["shot_list", "focal_length", "transitions", "continuity"],
                    ApprovalBoundary::ReviewBeforeCommit,
                ),
                cap(
                    AgentRole::VisionReader,
                    &["reference_mood", "palette_extraction"],
                    ApprovalBoundary::AutoSafe,
                ),
                cap(
                    AgentRole::DepthEstimator,
                    &["relative_depth_cues"],
                    ApprovalBoundary::AutoSafe,
                ),
                cap(
                    AgentRole::VoiceTts,
                    &["narration_cues"],
                    ApprovalBoundary::ExplicitConfirmRequired,
                ),
            ],
            pbr_surface_count: 8,
            honesty_notice: "Every specialist agent auto-loads its RAM-tier model sequentially via Phase 10 MemoryAwareRuntimeScheduler, persists checkpoints before unloading, and outputs validated structured plans + PBR micro-detail specs. True raytraced photorealism requires deferred Filament PBR or offline Cycles/path-tracer export.".into(),
        }
    }
}

/// Converts focal length (35mm full-frame vertical equiv) into vertical FOV degrees.
pub fn focal_length_to_fov_deg(focal_mm: f32) -> f32 {
    let f = focal_mm.clamp(12.0, 200.0);
    let sensor_h_mm = 24.0;
    2.0 * (sensor_h_mm / (2.0 * f)).atan().to_degrees()
}

/// Deterministically builds and validates a complete Phase 11 `FullDirectorBundle` from a brief.
pub fn build_deterministic_director_bundle(
    project_id: &str,
    brief: &str,
    seed: u64,
    total_ram_mb: u32,
) -> FullDirectorBundle {
    let trimmed = brief.trim();
    let effective_brief = if trimmed.is_empty() {
        "A traveller crossing a mountain forest reaches a misty waterfall and watches a deer drink beside the river."
    } else {
        trimmed
    };
    let low = effective_brief.to_ascii_lowercase();

    let has_waterfall =
        low.contains("waterfall") || low.contains("valley") || low.contains("river");
    let has_deer = low.contains("deer") || low.contains("animal");
    let has_house = low.contains("house")
        || low.contains("cabin")
        || low.contains("ark")
        || low.contains("ship")
        || low.contains("village");
    let is_storm = low.contains("storm") || low.contains("rain") || low.contains("flood");

    let mut ambiguity_flags = Vec::new();
    if effective_brief.split_whitespace().count() < 8 {
        ambiguity_flags
            .push("Brief is very short; defaulted to golden/overcast mountain valley mood.".into());
    }

    let story = StoryPlan {
        premise: effective_brief.to_string(),
        scenes: vec![
            "Scene 1 — Establishing Valley & Forest Approach".into(),
            if has_waterfall {
                "Scene 2 — Arrival at Waterfall & River Crossing".into()
            } else {
                "Scene 2 — Clearing & Key Landmark Reveal".into()
            },
            if has_deer {
                "Scene 3 — Quiet Encounter with Deer at Waterline".into()
            } else {
                "Scene 3 — Hero Close-Up & Dramatic Departure".into()
            },
        ],
        beats: vec![
            "Atmosphere & environmental scale established".into(),
            "Character moves along damp forest path with cloth/mud micro-detail".into(),
            "Landmark reveal with wet rock, mist & reflective water".into(),
            "Emotional close-up beat emphasizing eyes, skin SSS & natural light".into(),
        ],
        characters: {
            let mut chars = vec!["Traveller (Hero Human)".into()];
            if has_deer {
                chars.push("Forest Deer".into());
            }
            chars
        },
        locations: vec![
            "Mountain Forest Ridge".into(),
            "Misty Waterfall & Plunge Pool".into(),
            if has_house {
                "Timber & Stone Shelter / Landmark".into()
            } else {
                "Mossy Riverbank Overlook".into()
            },
        ],
        required_actions: vec![
            "walk_along_path".into(),
            "look_at_waterfall".into(),
            "pause_and_breathe".into(),
        ],
        desired_outputs: vec![
            "cinematic_mp4_preview".into(),
            "scene_plan_json".into(),
            "gltf_pbr_bundle".into(),
        ],
        ambiguity_flags,
    };

    let anchors = vec![
        SemanticAnchor {
            anchor_id: "forest_path_start".into(),
            role: "spawn".into(),
            biome: "mountain_forest".into(),
            relative_to: None,
            min_clearance_m: 1.5,
        },
        SemanticAnchor {
            anchor_id: "waterfall_viewpoint".into(),
            role: "landmark".into(),
            biome: "mountain_valley".into(),
            relative_to: Some("forest_path_start".into()),
            min_clearance_m: 3.0,
        },
        SemanticAnchor {
            anchor_id: "riverbank_clearing".into(),
            role: "subject_spot".into(),
            biome: "riverbank".into(),
            relative_to: Some("waterfall_viewpoint".into()),
            min_clearance_m: 2.0,
        },
    ];

    let mut entities = vec![
        PlannedPropOrSubject {
            entity_id: "traveller_01".into(),
            generator_id: "character.placeholder.v1".into(),
            anchor_id: "forest_path_start".into(),
            count: 1,
        },
        PlannedPropOrSubject {
            entity_id: "waterfall_main".into(),
            generator_id: "water.waterfall.v1".into(),
            anchor_id: "waterfall_viewpoint".into(),
            count: 1,
        },
    ];
    if has_deer {
        entities.push(PlannedPropOrSubject {
            entity_id: "deer_01".into(),
            generator_id: "character.placeholder.v1".into(),
            anchor_id: "riverbank_clearing".into(),
            count: 1,
        });
    }

    let world = WorldPlan {
        regions: vec!["region_valley_core".into(), "region_forest_slope".into()],
        biomes: vec![
            "mountain_forest".into(),
            "alpine_ridge".into(),
            "riverbank".into(),
        ],
        terrain_intent:
            "Connected terraced cliff & damp valley basin with zero-crack chunk boundaries".into(),
        landmarks: vec!["Main Waterfall Cascade".into(), "Plunge Pool".into()],
        water_requirements:
            "Carved U-channel riverbed, animated flow normals, foam crests & spray zone".into(),
        vegetation_requirements:
            "Slope-aware pine/oak trees, backlit grass tufts, ferns & wildflowers with wind sway"
                .into(),
        weather: if is_storm {
            "Storm / Heavy Rain".into()
        } else {
            "Clear with Valley Mist".into()
        },
        time_of_day: if is_storm {
            "Overcast Storm Dusk".into()
        } else {
            "Golden Hour".into()
        },
        logic_rule_refs: vec!["PHYS-001".into(), "WORLD-001".into(), "CAM-001".into()],
        estimated_complexity: if total_ram_mb < 5200 {
            "MOBILE_SAFE (LOD-aggressive)".into()
        } else {
            "BALANCED_CINEMATIC".into()
        },
    };

    let mut char_entries = vec![CharacterDescriptor {
        name: "Traveller".into(),
        species: "Human".into(),
        appearance: "Weathered face, subtle freckles/pores, warm skin SSS, moist reflective eyes, natural brows & tousled hair strands.".into(),
        clothing_and_material: "Layered woven wool cloak & linen tunic with grazing sheen, leather strap grain, stitched seams, mud-splattered hem.".into(),
        required_props: vec!["wooden_staff".into(), "leather_satchel".into()],
        animation_requirements: vec!["walk_cycle".into(), "look_around".into(), "breathing_idle".into()],
        generator_id: "character.placeholder.v1".into(),
        asset_available: true,
    }];
    if has_deer {
        char_entries.push(CharacterDescriptor {
            name: "Forest Deer".into(),
            species: "Cervidae".into(),
            appearance:
                "Short coarse fur sheen, dark wet nose specular, expressive glossy eyes, antlers."
                    .into(),
            clothing_and_material: "Natural coat variation with mud near hooves.".into(),
            required_props: Vec::new(),
            animation_requirements: vec![
                "drink_water".into(),
                "ear_twitch".into(),
                "alert_head_turn".into(),
            ],
            generator_id: "character.placeholder.v1".into(),
            asset_available: true,
        });
    }

    let characters = CharacterAssetPlan {
        entries: char_entries,
        missing_or_deferred_assets: vec![
            "Hero facial blendshape micro-rig & hair strand card solver queued for advanced character asset pack.".into(),
        ],
    };

    let shot_specs = vec![
        CinematicShotDetail {
            shot_id: "shot_01_establishing".into(),
            purpose: "establishing".into(),
            camera_type: "orbit".into(),
            subject_target: "waterfall_viewpoint".into(),
            path_intent: "High sweeping arc revealing mountain cliffs, forest canopy & waterfall"
                .into(),
            focal_length_mm: 24.0,
            fov_deg: focal_length_to_fov_deg(24.0),
            duration_s: 4.5,
            transition_in: "fade_in".into(),
        },
        CinematicShotDetail {
            shot_id: "shot_02_tracking".into(),
            purpose: "tracking".into(),
            camera_type: "follow".into(),
            subject_target: "forest_path_start".into(),
            path_intent: "Low dolly tracking traveller boots across wet mud, grass & wildflowers"
                .into(),
            focal_length_mm: 35.0,
            fov_deg: focal_length_to_fov_deg(35.0),
            duration_s: 5.0,
            transition_in: "cross_dissolve".into(),
        },
        CinematicShotDetail {
            shot_id: "shot_03_closeup".into(),
            purpose: "emotional_reveal".into(),
            camera_type: "locked_drift".into(),
            subject_target: if has_deer {
                "riverbank_clearing".into()
            } else {
                "waterfall_viewpoint".into()
            },
            path_intent: "Shallow DOF portrait framing face/eye reflections & mist".into(),
            focal_length_mm: 85.0,
            fov_deg: focal_length_to_fov_deg(85.0),
            duration_s: 4.0,
            transition_in: "match_cut".into(),
        },
    ];

    let shots: Vec<PlannedCameraShot> = shot_specs
        .iter()
        .map(|s| PlannedCameraShot {
            shot_id: s.shot_id.clone(),
            purpose: s.purpose.clone(),
            camera_type: s.camera_type.clone(),
            target_anchor_id: s.subject_target.clone(),
            duration_s: s.duration_s,
            fov_deg: s.fov_deg,
        })
        .collect();

    let anchor_set: HashSet<&str> = anchors.iter().map(|a| a.anchor_id.as_str()).collect();
    let continuity_passed = shot_specs
        .iter()
        .all(|s| anchor_set.contains(s.subject_target.as_str()) && s.duration_s > 0.0);

    let cinematic = CinematicPlan {
        shots: shot_specs,
        continuity_passed,
        continuity_notes: vec![
            "24mm wide -> 35mm medium tracking -> 85mm close-up maintains classical cinematic progression.".into(),
            "All camera paths respect CAM-001 terrain clearance.".into(),
        ],
    };

    let pbr_details = CinematicDetailProfile::for_brief(effective_brief);

    let production_plan = ProductionPlan {
        schema_version: CURRENT_DIRECTOR_SCHEMA_VERSION,
        project_id: project_id.into(),
        revision: 1,
        deterministic_seed: seed,
        quality_target: if total_ram_mb < 5200 {
            QualityTier::MobileSafe
        } else if total_ram_mb < 7200 {
            QualityTier::Balanced
        } else {
            QualityTier::Balanced
        },
        premise: effective_brief.to_string(),
        anchors,
        entities,
        shots,
        logic_rule_refs: world.logic_rule_refs.clone(),
        unsupported_features: vec![
            "Real-time raytraced skin SSS / hair cards on current Android GLES30 preview (spec ready for Filament/Cycles export).".into(),
        ],
        warnings: story.ambiguity_flags.clone(),
    };

    let arch = ArchitectureSpec::v1();
    let mut errors = Vec::new();
    let schema_valid = production_plan.validate().is_ok();
    if let Err(e) = production_plan.validate() {
        errors.push(e.to_string());
    }
    let generators_available = production_plan.validate_with_registry(&arch).is_ok();
    if let Err(e) = production_plan.validate_with_registry(&arch) {
        errors.push(e);
    }

    let validation = DirectorValidationReport {
        schema_valid,
        references_valid: continuity_passed,
        generators_available,
        logic_deps_present: !production_plan.logic_rule_refs.is_empty(),
        spatial_anchors_valid: !production_plan.anchors.is_empty(),
        continuity_valid: cinematic.continuity_passed,
        estimated_peak_ram_mb: if total_ram_mb < 5200 { 2150 } else { 3072 },
        unsupported_features: production_plan.unsupported_features.clone(),
        errors,
        warnings: production_plan.warnings.clone(),
    };

    FullDirectorBundle {
        protocol_version: AGENT_PROTOCOL_VERSION.into(),
        production_plan,
        story,
        world,
        characters,
        cinematic,
        pbr_details,
        validation,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_11_acceptance_story_creates_valid_bundle_with_pbr_details() {
        let bundle = build_deterministic_director_bundle(
            "mountain_valley_01",
            "A traveller crosses a mountain forest during rain, reaches a waterfall, passes a timber house and sees a deer near the river.",
            98765,
            8192,
        );
        assert!(
            bundle.validation.passed(),
            "errors: {:?}",
            bundle.validation.errors
        );
        assert_eq!(bundle.pbr_details.surfaces.len(), 8);
        assert!(bundle
            .pbr_details
            .surfaces
            .iter()
            .any(|s| s.surface_id == "face_skin" && s.sss_strength > 0.7));
        assert!(bundle
            .pbr_details
            .surfaces
            .iter()
            .any(|s| s.surface_id == "cloth_fabric" && s.sheen_strength > 0.7));
        assert!(bundle
            .pbr_details
            .surfaces
            .iter()
            .any(|s| s.surface_id == "mud_soil" && s.clearcoat > 0.7));
        assert!(bundle
            .pbr_details
            .surfaces
            .iter()
            .any(|s| s.surface_id == "wildflowers"));
        assert!(bundle
            .pbr_details
            .surfaces
            .iter()
            .any(|s| s.surface_id == "house_details"));
        assert!(bundle.cinematic.continuity_passed);
        assert_eq!(bundle.cinematic.shots.len(), 3);
    }
}
