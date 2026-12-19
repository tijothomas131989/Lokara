//! Phase 6.3 — Interactive Viewport Controls, Gizmos & Debug Overlays.
//!
//! Defines canonical camera control modes (`orbit`, `pan`, `free_fly`),
//! transform gizmo modes, debug visualization modes, focusable scene targets,
//! and the `ViewportControlsSpec` DTO exposed across C-ABI FFI.

use serde::{Deserialize, Serialize};

/// Active camera interaction mode (`6.3.1`–`6.3.4`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ViewportCameraMode {
    #[default]
    Orbit,
    Pan,
    FreeFly,
}

/// Active transform gizmo mode (`6.3.8`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TransformGizmoMode {
    #[default]
    Move,
    Rotate,
    Scale,
}

/// Viewport rendering / debug visualization mode (`6.3.10`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ViewportDebugView {
    #[default]
    Shaded,
    Wireframe,
    Normals,
}

/// Focusable scene node anchor used by `Focus Selected Object` (`6.3.5` / `6.3.7`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FocusTargetNode {
    pub object_id: String,
    pub label: String,
    pub position: [f32; 3],
    pub focus_distance_m: f32,
}

impl FocusTargetNode {
    pub fn default_scene_targets() -> Vec<Self> {
        vec![
            Self {
                object_id: "terrain_main".into(),
                label: "Mountain Valley Terrain".into(),
                position: [0.0, 2.5, 0.0],
                focus_distance_m: 38.0,
            },
            Self {
                object_id: "waterfall_main".into(),
                label: "Valley Waterfall & River".into(),
                position: [0.0, 4.2, 0.0],
                focus_distance_m: 20.0,
            },
            Self {
                object_id: "traveller_01".into(),
                label: "Traveller (Marker Cube)".into(),
                position: [0.0, 3.0, 0.0],
                focus_distance_m: 14.0,
            },
            Self {
                object_id: "tree_cluster".into(),
                label: "Pine Forest (East Ridge)".into(),
                position: [7.5, 3.6, -4.5],
                focus_distance_m: 18.0,
            },
            Self {
                object_id: "camera_shot_1".into(),
                label: "Shot 1: Establishing Orbit".into(),
                position: [-6.0, 4.5, 6.0],
                focus_distance_m: 28.0,
            },
        ]
    }
}

/// Snapshot of active viewport controls state (`6.3.1`–`6.3.12`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ViewportControlsState {
    pub camera_mode: ViewportCameraMode,
    pub target: [f32; 3],
    pub selected_object_id: String,
    pub gizmo_mode: TransformGizmoMode,
    pub show_gizmo: bool,
    pub show_grid: bool,
    pub show_axes: bool,
    pub debug_view: ViewportDebugView,
    pub show_dev_perf_overlay: bool,
}

impl Default for ViewportControlsState {
    fn default() -> Self {
        Self {
            camera_mode: ViewportCameraMode::Orbit,
            target: [0.0, 2.5, 0.0],
            selected_object_id: "waterfall_main".into(),
            gizmo_mode: TransformGizmoMode::Move,
            show_gizmo: true,
            show_grid: true,
            show_axes: true,
            debug_view: ViewportDebugView::Shaded,
            show_dev_perf_overlay: false,
        }
    }
}

/// Phase 6.3 capability contract DTO returned over C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ViewportControlsSpec {
    pub spec_version: String,
    pub camera_modes: Vec<String>,
    pub gizmo_modes: Vec<String>,
    pub debug_views: Vec<String>,
    pub overlays: Vec<String>,
    pub default_targets_count: usize,
}

impl ViewportControlsSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "6.3.0".into(),
            camera_modes: vec![
                "orbit".into(),
                "pan".into(),
                "free_fly".into(),
                "focus_selected".into(),
                "reset_view".into(),
            ],
            gizmo_modes: vec!["move".into(), "rotate".into(), "scale".into()],
            debug_views: vec!["shaded".into(), "wireframe".into(), "normals".into()],
            overlays: vec![
                "world_grid".into(),
                "xyz_axes".into(),
                "transform_gizmo".into(),
                "generation_progress".into(),
                "developer_perf_hud".into(),
            ],
            default_targets_count: FocusTargetNode::default_scene_targets().len(),
        }
    }
}
