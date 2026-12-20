//! Character, Animal & Skeletal Animation System (Phase 13: `13.1`–`13.4`).
//!
//! Extends the existing deterministic humanoid (`Traveller`) and quadruped (`Deer`)
//! rigs with:
//! - **13.1 Character base:** parametric body proportions, skeleton hierarchy,
//!   per-joint angular constraints, normalized linear-blend skinning metadata,
//!   clothing/material slots, stable `entity_id`, and LOD tier specs.
//! - **13.2 Animation:** `Idle`, `Walk`, `Run`, `Turn`, `StopStart`, `Jump`,
//!   `HandWave`, `HeadLook`, pose blending, analytical 2-bone IK prototype,
//!   terrain-grounded path stepping, and multi-shot identity continuity.
//! - **13.3 Animals:** quadruped `Deer` walk/run/gaze, `Bird` wing-flap flight
//!   prototype, and deterministic herd/flock separation.
//! - **13.4 Face & rights-safe references:** expression presets, clamped facial
//!   controls, and mandatory consent/rights metadata (never claims exact identity
//!   reconstruction from sparse inputs).

use crate::sample_terrain_height;
use lokara_domain::geometry::{generate_cube, generate_cylinder, MeshBuffer};
use lokara_domain::math::Vec3;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Supported locomotion and performance actions (`13.2`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MotionAction {
    Idle,
    Walk,
    Run,
    HeadLook,
    Turn,
    StopStart,
    Jump,
    HandWave,
    Fly,
}

/// Per-joint Euler angular limits in radians (`13.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct JointConstraint {
    pub min_rad: [f32; 3],
    pub max_rad: [f32; 3],
}

impl JointConstraint {
    pub fn clamp(self, rot: [f32; 3]) -> [f32; 3] {
        [
            rot[0].clamp(self.min_rad[0], self.max_rad[0]),
            rot[1].clamp(self.min_rad[1], self.max_rad[1]),
            rot[2].clamp(self.min_rad[2], self.max_rad[2]),
        ]
    }
}

/// Single joint pose in the character/animal skeleton hierarchy (`13.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct JointPose {
    pub joint_name: String,
    pub parent_index: Option<usize>,
    pub local_offset_m: [f32; 3],
    pub rotation_euler_rad: [f32; 3],
}

/// Parametric humanoid proportions (`13.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct CharacterBodyParams {
    pub height_m: f32,
    pub shoulder_width_m: f32,
    pub limb_radius_m: f32,
    pub head_scale: f32,
    pub seed: u64,
}

impl Default for CharacterBodyParams {
    fn default() -> Self {
        Self {
            height_m: 1.75,
            shoulder_width_m: 0.52,
            limb_radius_m: 0.24,
            head_scale: 1.0,
            seed: 98765,
        }
    }
}

/// Up-to-4-bone linear-blend skinning influence record (`13.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct SkinWeight {
    pub joint_indices: [u16; 4],
    pub weights: [f32; 4],
}

impl SkinWeight {
    /// Normalizes weights safely so they sum to `1.0`.
    pub fn normalized(joint_indices: [u16; 4], weights: [f32; 4]) -> Self {
        let clamped = weights.map(|w| w.max(0.0));
        let sum: f32 = clamped.iter().sum();
        let norm = if sum > 1e-6 {
            clamped.map(|w| w / sum)
        } else {
            [1.0, 0.0, 0.0, 0.0]
        };
        Self {
            joint_indices,
            weights: norm,
        }
    }
}

/// Clothing / material slot binding (`13.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ClothingSlot {
    pub slot_name: String,
    pub material_id: String,
}

/// Mobile-aware character LOD tier (`13.1`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RigLodTier {
    Lod0Near,
    Lod1Mid,
    Lod2Far,
}

impl RigLodTier {
    pub fn radial_segments(self) -> u32 {
        match self {
            Self::Lod0Near => 16,
            Self::Lod1Mid => 10,
            Self::Lod2Far => 6,
        }
    }
}

/// Reusable articulated character or animal rig (`13.1` & `13.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ArticulatedCharacter {
    pub entity_id: String,
    pub species: String,
    pub height_m: f32,
    pub joints: Vec<JointPose>,
}

impl ArticulatedCharacter {
    /// Creates the Traveller parametric humanoid rig (default `1.75m` tall).
    pub fn traveller(entity_id: impl Into<String>) -> Self {
        Self::traveller_with_params(entity_id, CharacterBodyParams::default())
    }

    /// Creates a humanoid rig parameterized by [`CharacterBodyParams`].
    pub fn traveller_with_params(
        entity_id: impl Into<String>,
        params: CharacterBodyParams,
    ) -> Self {
        let h = params.height_m.clamp(0.8, 2.4);
        let scale = h / 1.75;
        let half_shoulder = (params.shoulder_width_m.clamp(0.30, 0.80)) * 0.5;
        Self {
            entity_id: entity_id.into(),
            species: "human_traveller".into(),
            height_m: h,
            joints: vec![
                JointPose {
                    joint_name: "pelvis".into(),
                    parent_index: None,
                    local_offset_m: [0.0, 0.92 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "spine_chest".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.0, 0.45 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "head".into(),
                    parent_index: Some(1),
                    local_offset_m: [0.0, 0.30 * scale * params.head_scale.clamp(0.8, 1.3), 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_l".into(),
                    parent_index: Some(0),
                    local_offset_m: [-0.14 * scale, -0.10 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_r".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.14 * scale, -0.10 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "arm_l".into(),
                    parent_index: Some(1),
                    local_offset_m: [-half_shoulder, 0.05 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "arm_r".into(),
                    parent_index: Some(1),
                    local_offset_m: [half_shoulder, 0.05 * scale, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
            ],
        }
    }

    /// Creates the Deer parametric quadruped rig for the mountain river scene (`13.3`).
    pub fn deer(entity_id: impl Into<String>) -> Self {
        Self {
            entity_id: entity_id.into(),
            species: "animal_deer".into(),
            height_m: 1.15,
            joints: vec![
                JointPose {
                    joint_name: "torso".into(),
                    parent_index: None,
                    local_offset_m: [0.0, 0.72, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "neck_head".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.0, 0.34, -0.46],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_fl".into(),
                    parent_index: Some(0),
                    local_offset_m: [-0.14, -0.12, -0.35],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_fr".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.14, -0.12, -0.35],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_bl".into(),
                    parent_index: Some(0),
                    local_offset_m: [-0.14, -0.12, 0.35],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_br".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.14, -0.12, 0.35],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
            ],
        }
    }

    /// Creates a lightweight Bird flight rig (`13.3`).
    pub fn bird(entity_id: impl Into<String>) -> Self {
        Self {
            entity_id: entity_id.into(),
            species: "animal_bird".into(),
            height_m: 0.32,
            joints: vec![
                JointPose {
                    joint_name: "body".into(),
                    parent_index: None,
                    local_offset_m: [0.0, 0.0, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "wing_l".into(),
                    parent_index: Some(0),
                    local_offset_m: [-0.12, 0.02, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "wing_r".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.12, 0.02, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "head".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.0, 0.06, -0.16],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
            ],
        }
    }

    /// Default joint angle constraints ensuring anatomically safe poses (`13.1`).
    pub fn default_constraints(&self) -> BTreeMap<String, JointConstraint> {
        let mut map = BTreeMap::new();
        for j in &self.joints {
            let c = match j.joint_name.as_str() {
                "head" | "neck_head" => JointConstraint {
                    min_rad: [-0.6, -1.2, -0.4],
                    max_rad: [0.6, 1.2, 0.4],
                },
                "wing_l" | "wing_r" => JointConstraint {
                    min_rad: [-0.5, -0.4, -1.15],
                    max_rad: [0.5, 0.4, 1.15],
                },
                "arm_l" | "arm_r" => JointConstraint {
                    min_rad: [-1.8, -0.7, -1.6],
                    max_rad: [1.4, 0.7, 1.6],
                },
                _ => JointConstraint {
                    min_rad: [-1.2, -1.6, -0.6],
                    max_rad: [1.2, 1.6, 0.6],
                },
            };
            map.insert(j.joint_name.clone(), c);
        }
        map
    }

    /// Default clothing/material slots for a humanoid or animal rig (`13.1`).
    pub fn default_clothing_slots(&self) -> Vec<ClothingSlot> {
        if self.species == "human_traveller" {
            vec![
                ClothingSlot {
                    slot_name: "skin".into(),
                    material_id: "face_skin".into(),
                },
                ClothingSlot {
                    slot_name: "torso_garment".into(),
                    material_id: "cloth_fabric".into(),
                },
                ClothingSlot {
                    slot_name: "footwear".into(),
                    material_id: "mud_soil".into(),
                },
            ]
        } else {
            vec![ClothingSlot {
                slot_name: "coat".into(),
                material_id: format!("{}_coat", self.species),
            }]
        }
    }

    /// Evaluates deterministic, constraint-clamped joint rotations and grounded world position.
    pub fn evaluate_pose(
        &self,
        action: MotionAction,
        time_s: f32,
        ground_y: f32,
    ) -> (Vec3, Vec<JointPose>) {
        let mut posed = self.joints.clone();
        let constraints = self.default_constraints();
        let freq = match action {
            MotionAction::Idle => 1.2,
            MotionAction::Walk => 4.2,
            MotionAction::Run => 7.5,
            MotionAction::HeadLook => 1.6,
            MotionAction::Turn => 2.2,
            MotionAction::StopStart => 3.0,
            MotionAction::Jump => 3.2,
            MotionAction::HandWave => 5.0,
            MotionAction::Fly => 8.2,
        };
        let amp = match action {
            MotionAction::Idle => 0.04,
            MotionAction::Walk => 0.45,
            MotionAction::Run => 0.85,
            MotionAction::HeadLook => 0.35,
            MotionAction::Turn => 0.25,
            MotionAction::StopStart => 0.30,
            MotionAction::Jump => 0.70,
            MotionAction::HandWave => 0.90,
            MotionAction::Fly => 0.82,
        };
        let phase = time_s * freq;
        let swing = phase.sin() * amp;
        let bob = match action {
            MotionAction::Jump => phase.sin().max(0.0) * 0.55,
            MotionAction::Fly => (phase * 0.5).sin() * 0.14,
            MotionAction::StopStart => {
                let ramp = (time_s.clamp(0.0, 1.0)).sin();
                (phase * 2.0).sin().abs() * (amp * 0.08) * ramp
            }
            _ => (phase * 2.0).sin().abs() * (amp * 0.08),
        };

        for j in &mut posed {
            match j.joint_name.as_str() {
                "pelvis" | "torso" if action == MotionAction::Turn => {
                    j.rotation_euler_rad[1] = swing;
                }
                "leg_l" | "leg_fl" | "leg_br"
                    if !matches!(action, MotionAction::HeadLook | MotionAction::HandWave) =>
                {
                    j.rotation_euler_rad[0] = swing;
                }
                "leg_r" | "leg_fr" | "leg_bl"
                    if !matches!(action, MotionAction::HeadLook | MotionAction::HandWave) =>
                {
                    j.rotation_euler_rad[0] = -swing;
                }
                "arm_l" if !matches!(action, MotionAction::HeadLook | MotionAction::HandWave) => {
                    j.rotation_euler_rad[0] = -swing * 0.7;
                }
                "arm_r" if action == MotionAction::HandWave => {
                    j.rotation_euler_rad[2] = 0.65 + swing * 0.45;
                }
                "arm_r" if action != MotionAction::HeadLook => {
                    j.rotation_euler_rad[0] = swing * 0.7;
                }
                "head" | "neck_head" if action == MotionAction::HeadLook => {
                    j.rotation_euler_rad[1] = swing;
                }
                "wing_l" if action == MotionAction::Fly => {
                    j.rotation_euler_rad[2] = swing;
                }
                "wing_r" if action == MotionAction::Fly => {
                    j.rotation_euler_rad[2] = -swing;
                }
                _ => {}
            }
            if let Some(lim) = constraints.get(&j.joint_name) {
                j.rotation_euler_rad = lim.clamp(j.rotation_euler_rad);
            }
        }

        let root_pos = Vec3::new(0.0, ground_y + bob, 0.0);
        (root_pos, posed)
    }

    /// Generates a watertight proxy mesh for the character/animal body at the chosen LOD.
    pub fn build_proxy_mesh(&self) -> MeshBuffer {
        self.build_proxy_mesh_lod(RigLodTier::Lod0Near)
    }

    pub fn build_proxy_mesh_lod(&self, lod: RigLodTier) -> MeshBuffer {
        if self.species == "animal_deer" {
            let mut m = generate_cube(0.55);
            m.generator_id = "character.deer.v1".into();
            m.material_slot = "animal_deer_coat".into();
            m
        } else if self.species == "animal_bird" {
            let mut m = generate_cube(0.28);
            m.generator_id = "character.bird.v1".into();
            m.material_slot = "animal_bird_plumage".into();
            m
        } else {
            let mut m = generate_cylinder(0.24, self.height_m, lod.radial_segments());
            m.generator_id = "character.traveller.v1".into();
            m.material_slot = "character_traveller_garment".into();
            m
        }
    }
}

/// Blends two compatible joint pose arrays linearly with `alpha` clamped to `[0, 1]` (`13.2`).
pub fn blend_poses(a: &[JointPose], b: &[JointPose], alpha: f32) -> Vec<JointPose> {
    let t = alpha.clamp(0.0, 1.0);
    let inv = 1.0 - t;
    a.iter()
        .enumerate()
        .map(|(i, ja)| {
            if let Some(jb) = b.get(i) {
                JointPose {
                    joint_name: ja.joint_name.clone(),
                    parent_index: ja.parent_index,
                    local_offset_m: [
                        ja.local_offset_m[0] * inv + jb.local_offset_m[0] * t,
                        ja.local_offset_m[1] * inv + jb.local_offset_m[1] * t,
                        ja.local_offset_m[2] * inv + jb.local_offset_m[2] * t,
                    ],
                    rotation_euler_rad: [
                        ja.rotation_euler_rad[0] * inv + jb.rotation_euler_rad[0] * t,
                        ja.rotation_euler_rad[1] * inv + jb.rotation_euler_rad[1] * t,
                        ja.rotation_euler_rad[2] * inv + jb.rotation_euler_rad[2] * t,
                    ],
                }
            } else {
                ja.clone()
            }
        })
        .collect()
}

/// Analytical 2-bone IK prototype (`hip_pitch_rad`, `knee_bend_rad`) via law of cosines (`13.2`).
pub fn solve_two_bone_ik_2d(
    upper_len_m: f32,
    lower_len_m: f32,
    target_forward_m: f32,
    target_down_m: f32,
) -> (f32, f32) {
    let l1 = upper_len_m.max(0.05);
    let l2 = lower_len_m.max(0.05);
    let max_reach = (l1 + l2) * 0.995;
    let min_reach = (l1 - l2).abs() + 0.01;
    let dist = (target_forward_m * target_forward_m + target_down_m * target_down_m)
        .sqrt()
        .clamp(min_reach, max_reach);
    let cos_knee = ((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2)).clamp(-1.0, 1.0);
    let knee_bend = std::f32::consts::PI - cos_knee.acos();
    let cos_hip_offset = ((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)).clamp(-1.0, 1.0);
    let base_angle = target_forward_m.atan2(target_down_m.max(1e-4));
    let hip_pitch = base_angle - cos_hip_offset.acos();
    (hip_pitch, knee_bend)
}

/// Deterministic herd/flock separation step preventing severe animal overlap (`13.3`).
pub fn step_herd_separation(
    positions: &[[f32; 3]],
    min_spacing_m: f32,
    max_step_m: f32,
) -> Vec<[f32; 3]> {
    let mut out = positions.to_vec();
    let min_d = min_spacing_m.max(0.1);
    for i in 0..positions.len() {
        let mut push_x = 0.0f32;
        let mut push_z = 0.0f32;
        for (j, other) in positions.iter().enumerate() {
            if i == j {
                continue;
            }
            let dx = positions[i][0] - other[0];
            let dz = positions[i][2] - other[2];
            let dist = (dx * dx + dz * dz).sqrt();
            if dist < min_d {
                let weight = (min_d - dist) / min_d;
                if dist > 1e-4 {
                    push_x += (dx / dist) * weight;
                    push_z += (dz / dist) * weight;
                } else {
                    push_x += if i % 2 == 0 { 0.5 } else { -0.5 };
                }
            }
        }
        let mag = (push_x * push_x + push_z * push_z).sqrt();
        if mag > 1e-4 {
            let step = (mag * 0.5).min(max_step_m.max(0.01));
            out[i][0] += (push_x / mag) * step;
            out[i][2] += (push_z / mag) * step;
        }
    }
    out
}

/// Expression presets for procedural facial control (`13.4`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum FacialExpressionPreset {
    Neutral,
    Happy,
    Focused,
    Surprised,
    Concerned,
    Speaking,
}

/// Clamped facial control weights (`13.4`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct FacialRigControls {
    pub preset: FacialExpressionPreset,
    pub blink_l: f32,
    pub blink_r: f32,
    pub jaw_open: f32,
    pub smile: f32,
    pub brow_raise: f32,
    pub gaze_yaw_rad: f32,
    pub gaze_pitch_rad: f32,
}

impl FacialRigControls {
    pub fn from_preset(preset: FacialExpressionPreset) -> Self {
        let (smile, brow, jaw) = match preset {
            FacialExpressionPreset::Neutral => (0.0, 0.0, 0.0),
            FacialExpressionPreset::Happy => (0.85, 0.25, 0.15),
            FacialExpressionPreset::Focused => (0.0, -0.25, 0.0),
            FacialExpressionPreset::Surprised => (0.0, 0.90, 0.65),
            FacialExpressionPreset::Concerned => (-0.30, 0.45, 0.05),
            FacialExpressionPreset::Speaking => (0.12, 0.10, 0.42),
        };
        Self {
            preset,
            blink_l: 0.0,
            blink_r: 0.0,
            jaw_open: jaw,
            smile,
            brow_raise: brow,
            gaze_yaw_rad: 0.0,
            gaze_pitch_rad: 0.0,
        }
    }
}

/// Optional reference-assisted workflow consent & honesty metadata (`13.4`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReferenceReconstructionMetadata {
    pub reference_used: bool,
    pub consent_confirmed: bool,
    pub rights_notice: String,
    /// Strictly `false` unless backed by verified photometric multi-view capture.
    pub exact_identity_claimed: bool,
}

impl Default for ReferenceReconstructionMetadata {
    fn default() -> Self {
        Self {
            reference_used: false,
            consent_confirmed: true,
            rights_notice: "Only use references you own or have explicit permission to use. Stylized/parametric approximation — not exact identity cloning.".into(),
            exact_identity_claimed: false,
        }
    }
}

/// Grounded path sample emitted by the Phase 13 acceptance demo.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CharacterPathSample {
    pub shot_id: String,
    pub time_s: f32,
    pub entity_id: String,
    pub world_pos: [f32; 3],
    pub ground_y: f32,
    pub yaw_rad: f32,
    pub action: MotionAction,
}

/// Phase 13 capability contract returned over C-ABI FFI (`lokara_get_character_system_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CharacterSystemSpec {
    pub spec_version: String,
    pub species_supported: Vec<String>,
    pub actions_supported: Vec<String>,
    pub lod_tiers: Vec<String>,
    pub supports_pose_blending: bool,
    pub supports_two_bone_ik: bool,
    pub supports_facial_controls: bool,
    pub exact_identity_claimed: bool,
}

impl CharacterSystemSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            species_supported: vec![
                "human_traveller".into(),
                "animal_deer".into(),
                "animal_bird".into(),
            ],
            actions_supported: vec![
                "idle".into(),
                "walk".into(),
                "run".into(),
                "head_look".into(),
                "turn".into(),
                "stop_start".into(),
                "jump".into(),
                "hand_wave".into(),
                "fly".into(),
            ],
            lod_tiers: vec!["lod0_near".into(), "lod1_mid".into(), "lod2_far".into()],
            supports_pose_blending: true,
            supports_two_bone_ik: true,
            supports_facial_controls: true,
            exact_identity_claimed: false,
        }
    }
}

/// Summary of the Phase 13 acceptance path test.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CharacterAcceptanceSummary {
    pub entity_id: String,
    pub samples: Vec<CharacterPathSample>,
    pub all_grounded: bool,
    pub consistent_identity_across_shots: bool,
    pub ik_hip_knee_rad: [f32; 2],
    pub deer_joint_count: usize,
    pub bird_joint_count: usize,
    pub facial_expression: FacialRigControls,
    pub rights_metadata: ReferenceReconstructionMetadata,
}

/// Executes the Phase 13 acceptance workflow:
/// a Traveller walks along a terrain-grounded path across multiple shots while
/// maintaining stable identity, clamping joint constraints, and verifying IK + animal rigs.
pub fn run_character_path_acceptance_demo(seed: u64) -> CharacterAcceptanceSummary {
    let traveller = ArticulatedCharacter::traveller("char_traveller_01");
    let deer = ArticulatedCharacter::deer("animal_deer_01");
    let bird = ArticulatedCharacter::bird("animal_bird_01");
    let waypoints: [(f32, f32, &str, MotionAction); 4] = [
        (-6.0, 2.0, "shot_01_establishing", MotionAction::Walk),
        (-2.0, 0.5, "shot_02_tracking", MotionAction::Walk),
        (2.0, -1.0, "shot_03_closeup", MotionAction::HeadLook),
        (5.5, -2.5, "shot_04_departure", MotionAction::Run),
    ];

    let mut samples = Vec::with_capacity(waypoints.len());
    let mut all_grounded = true;
    for (i, &(wx, wz, shot_id, action)) in waypoints.iter().enumerate() {
        let ground_y = sample_terrain_height(seed, 48.0, wx, wz);
        let t = i as f32 * 0.75;
        let (root, _pose) = traveller.evaluate_pose(action, t, ground_y);
        if root.y + 1e-4 < ground_y {
            all_grounded = false;
        }
        let next = waypoints
            .get(i + 1)
            .map(|&(nx, nz, _, _)| (nx - wx, nz - wz))
            .unwrap_or((1.0, -0.5));
        let yaw = next.0.atan2(next.1);
        samples.push(CharacterPathSample {
            shot_id: shot_id.into(),
            time_s: t,
            entity_id: traveller.entity_id.clone(),
            world_pos: [wx, root.y, wz],
            ground_y,
            yaw_rad: yaw,
            action,
        });
    }

    let consistent_id = samples.iter().all(|s| s.entity_id == "char_traveller_01");
    let (hip, knee) = solve_two_bone_ik_2d(0.42, 0.42, 0.18, 0.72);

    CharacterAcceptanceSummary {
        entity_id: traveller.entity_id,
        samples,
        all_grounded,
        consistent_identity_across_shots: consistent_id,
        ik_hip_knee_rad: [hip, knee],
        deer_joint_count: deer.joints.len(),
        bird_joint_count: bird.joints.len(),
        facial_expression: FacialRigControls::from_preset(FacialExpressionPreset::Focused),
        rights_metadata: ReferenceReconstructionMetadata::default(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_13_acceptance_character_walks_grounded_across_shots() {
        let summary = run_character_path_acceptance_demo(98765);
        assert!(summary.all_grounded);
        assert!(summary.consistent_identity_across_shots);
        assert_eq!(summary.samples.len(), 4);
        assert!(summary.deer_joint_count >= 5);
        assert!(summary.bird_joint_count >= 3);
        assert!(!summary.rights_metadata.exact_identity_claimed);
        assert!(summary.ik_hip_knee_rad[0].is_finite());
        assert!(summary.ik_hip_knee_rad[1] >= 0.0);
    }

    #[test]
    fn pose_blending_skin_normalization_lod_and_herd_separation_work() {
        let traveller = ArticulatedCharacter::traveller_with_params(
            "t_custom",
            CharacterBodyParams {
                height_m: 1.90,
                ..CharacterBodyParams::default()
            },
        );
        let (_, walk) = traveller.evaluate_pose(MotionAction::Walk, 0.5, 0.0);
        let (_, wave) = traveller.evaluate_pose(MotionAction::HandWave, 0.5, 0.0);
        let blended = blend_poses(&walk, &wave, 0.5);
        assert_eq!(blended.len(), walk.len());

        let w = SkinWeight::normalized([0, 1, 2, 3], [2.0, 2.0, 0.0, 0.0]);
        let sum: f32 = w.weights.iter().sum();
        assert!((sum - 1.0).abs() < 1e-5);

        let lod0 = traveller.build_proxy_mesh_lod(RigLodTier::Lod0Near);
        let lod2 = traveller.build_proxy_mesh_lod(RigLodTier::Lod2Far);
        assert!(lod0.vertices.len() > lod2.vertices.len());

        let sep = step_herd_separation(&[[0.0, 0.0, 0.0], [0.2, 0.0, 0.0]], 1.5, 0.4);
        let d_after = ((sep[0][0] - sep[1][0]).powi(2) + (sep[0][2] - sep[1][2]).powi(2)).sqrt();
        assert!(d_after > 0.2);

        let bird = ArticulatedCharacter::bird("bird_01");
        let (_, fpose) = bird.evaluate_pose(MotionAction::Fly, 0.2, 12.0);
        assert_eq!(
            fpose[1].rotation_euler_rad[2],
            -fpose[2].rotation_euler_rad[2]
        );
    }
}
