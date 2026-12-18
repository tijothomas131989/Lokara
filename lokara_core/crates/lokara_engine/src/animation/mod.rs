//! Character, Animal & Skeletal Animation System (Phase 13).
//!
//! Provides deterministic articulated humanoid (Traveller) and quadruped (Deer)
//! rigs with ground-adapted walk/idle/head-look animation cycles.

use lokara_domain::geometry::{generate_cube, generate_cylinder, MeshBuffer};
use lokara_domain::math::Vec3;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MotionAction {
    Idle,
    Walk,
    Run,
    HeadLook,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct JointPose {
    pub joint_name: String,
    pub parent_index: Option<usize>,
    pub local_offset_m: [f32; 3],
    pub rotation_euler_rad: [f32; 3],
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ArticulatedCharacter {
    pub entity_id: String,
    pub species: String,
    pub height_m: f32,
    pub joints: Vec<JointPose>,
}

impl ArticulatedCharacter {
    /// Creates the Traveller parametric humanoid rig (1.75m tall).
    pub fn traveller(entity_id: impl Into<String>) -> Self {
        Self {
            entity_id: entity_id.into(),
            species: "human_traveller".into(),
            height_m: 1.75,
            joints: vec![
                JointPose {
                    joint_name: "pelvis".into(),
                    parent_index: None,
                    local_offset_m: [0.0, 0.92, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "spine_chest".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.0, 0.45, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "head".into(),
                    parent_index: Some(1),
                    local_offset_m: [0.0, 0.30, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_l".into(),
                    parent_index: Some(0),
                    local_offset_m: [-0.14, -0.10, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "leg_r".into(),
                    parent_index: Some(0),
                    local_offset_m: [0.14, -0.10, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "arm_l".into(),
                    parent_index: Some(1),
                    local_offset_m: [-0.26, 0.05, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
                JointPose {
                    joint_name: "arm_r".into(),
                    parent_index: Some(1),
                    local_offset_m: [0.26, 0.05, 0.0],
                    rotation_euler_rad: [0.0, 0.0, 0.0],
                },
            ],
        }
    }

    /// Creates the Deer parametric quadruped rig for the mountain river scene.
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

    /// Evaluates deterministic joint rotations and terrain-grounded world position at `time_s`.
    pub fn evaluate_pose(
        &self,
        action: MotionAction,
        time_s: f32,
        ground_y: f32,
    ) -> (Vec3, Vec<JointPose>) {
        let mut posed = self.joints.clone();
        let freq = match action {
            MotionAction::Idle => 1.2,
            MotionAction::Walk => 4.2,
            MotionAction::Run => 7.5,
            MotionAction::HeadLook => 1.6,
        };
        let amp = match action {
            MotionAction::Idle => 0.04,
            MotionAction::Walk => 0.45,
            MotionAction::Run => 0.85,
            MotionAction::HeadLook => 0.35,
        };
        let phase = time_s * freq;
        let swing = phase.sin() * amp;
        let bob = (phase * 2.0).sin().abs() * (amp * 0.08);

        for j in &mut posed {
            match j.joint_name.as_str() {
                "leg_l" | "leg_fl" | "leg_br" if action != MotionAction::HeadLook => {
                    j.rotation_euler_rad[0] = swing;
                }
                "leg_r" | "leg_fr" | "leg_bl" if action != MotionAction::HeadLook => {
                    j.rotation_euler_rad[0] = -swing;
                }
                "arm_l" if action != MotionAction::HeadLook => {
                    j.rotation_euler_rad[0] = -swing * 0.7;
                }
                "arm_r" if action != MotionAction::HeadLook => {
                    j.rotation_euler_rad[0] = swing * 0.7;
                }
                "head" | "neck_head" if action == MotionAction::HeadLook => {
                    j.rotation_euler_rad[1] = swing;
                }
                _ => {}
            }
        }

        let root_pos = Vec3::new(0.0, ground_y + bob, 0.0);
        (root_pos, posed)
    }

    /// Generates a watertight proxy mesh for the character/animal body for viewport & LOD0.
    pub fn build_proxy_mesh(&self) -> MeshBuffer {
        if self.species == "animal_deer" {
            let mut m = generate_cube(0.55);
            m.generator_id = "character.deer.v1".into();
            m.material_slot = "animal_deer_coat".into();
            m
        } else {
            let mut m = generate_cylinder(0.24, self.height_m, 12);
            m.generator_id = "character.traveller.v1".into();
            m.material_slot = "character_traveller_garment".into();
            m
        }
    }
}
