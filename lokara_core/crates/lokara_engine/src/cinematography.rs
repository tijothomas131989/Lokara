//! Camera, Cinematography & Timeline Engine (Phase 14: `14.1`–`14.3`).
//!
//! Reuses [`crate::CameraShot`], [`crate::EvaluatedCameraFrame`], and
//! [`crate::sample_terrain_height`] to direct persistent worlds into coherent
//! multi-shot sequences with:
//! - **14.1 Camera:** focal-length ↔ vertical FOV mapping (35mm full-frame),
//!   near/far planes, Orbit/Free/Follow/Spline modes, Catmull-Rom spline paths,
//!   terrain collision avoidance (`CAM-001`), optional deterministic shake & DoF metadata.
//! - **14.2 Shot management:** IDs, names, purpose, subject target, transitions,
//!   continuity metadata & single-frame preview evaluation.
//! - **14.3 Timeline:** frame rate/timebase, camera/animation/audio/event tracks,
//!   clip trim/move, keyframes, bounded undo/redo & selective shot rerender ranges.

use crate::{evaluate_timeline_camera, sample_terrain_height, CameraShot, EvaluatedCameraFrame};
use serde::{Deserialize, Serialize};
use std::collections::VecDeque;

const FULL_FRAME_HEIGHT_MM: f32 = 24.0;
const MAX_TIMELINE_UNDO: usize = 32;

/// Maps 35mm full-frame focal length (mm) to vertical field of view (degrees) (`14.1`).
pub fn focal_length_to_vfov_deg(focal_mm: f32) -> f32 {
    let f = focal_mm.clamp(12.0, 200.0);
    2.0 * (FULL_FRAME_HEIGHT_MM / (2.0 * f)).atan().to_degrees()
}

/// Maps vertical FOV (degrees) back to 35mm full-frame focal length (mm) (`14.1`).
pub fn vfov_deg_to_focal_length_mm(vfov_deg: f32) -> f32 {
    let half_rad = (vfov_deg.clamp(5.0, 120.0) * 0.5).to_radians();
    FULL_FRAME_HEIGHT_MM / (2.0 * half_rad.tan().max(1e-4))
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CameraRigMode {
    Orbit,
    Free,
    Follow,
    SplinePath,
}

/// Camera optics & optional depth-of-field parameters (`14.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct CameraOptics {
    pub focal_length_mm: f32,
    pub fov_deg: f32,
    pub near_m: f32,
    pub far_m: f32,
    pub dof_enabled: bool,
    pub focus_distance_m: f32,
    pub f_stop: f32,
}

impl CameraOptics {
    pub fn from_focal_mm(focal_length_mm: f32) -> Self {
        Self {
            focal_length_mm,
            fov_deg: focal_length_to_vfov_deg(focal_length_mm),
            near_m: 0.1,
            far_m: 1000.0,
            dof_enabled: focal_length_mm >= 50.0,
            focus_distance_m: 12.0,
            f_stop: if focal_length_mm >= 50.0 { 2.8 } else { 8.0 },
        }
    }
}

/// Optional deterministic camera shake (`14.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct CameraShakeConfig {
    pub enabled: bool,
    pub amplitude_m: f32,
    pub frequency_hz: f32,
}

impl Default for CameraShakeConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            amplitude_m: 0.04,
            frequency_hz: 6.5,
        }
    }
}

/// Evaluates a smooth uniform Catmull-Rom 3D spline at normalized `t` in `[0, 1]` (`14.1`).
pub fn eval_catmull_rom_spline(points: &[[f32; 3]], t: f32) -> [f32; 3] {
    if points.is_empty() {
        return [0.0, 0.0, 0.0];
    }
    if points.len() == 1 {
        return points[0];
    }
    let u = t.clamp(0.0, 1.0) * (points.len() - 1) as f32;
    let i1 = (u.floor() as usize).min(points.len() - 2);
    let f = u - i1 as f32;
    let p0 = points[i1.saturating_sub(1)];
    let p1 = points[i1];
    let p2 = points[i1 + 1];
    let p3 = points[(i1 + 2).min(points.len() - 1)];
    let f2 = f * f;
    let f3 = f2 * f;

    let mut out = [0.0f32; 3];
    for k in 0..3 {
        out[k] = 0.5
            * ((2.0 * p1[k])
                + (-p0[k] + p2[k]) * f
                + (2.0 * p0[k] - 5.0 * p1[k] + 4.0 * p2[k] - p3[k]) * f2
                + (-p0[k] + 3.0 * p1[k] - 3.0 * p2[k] + p3[k]) * f3);
    }
    out
}

/// Enforces `CAM-001` terrain ground clearance so cameras never clip underground (`14.1`).
pub fn resolve_camera_terrain_collision(
    pos: [f32; 3],
    seed: u64,
    terrain_size_m: f32,
    min_clearance_m: f32,
) -> [f32; 3] {
    let ground_y = sample_terrain_height(seed, terrain_size_m, pos[0], pos[2]);
    [
        pos[0],
        pos[1].max(ground_y + min_clearance_m.max(0.25)),
        pos[2],
    ]
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShotPurpose {
    Establishing,
    Tracking,
    CloseUp,
    Dialogue,
    Reveal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TransitionType {
    Cut,
    CrossFade,
    DipToBlack,
    MatchCut,
}

/// Extended cinematography shot wrapping [`CameraShot`] (`14.2`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DirectorShot {
    pub shot: CameraShot,
    pub name: String,
    pub camera_id: String,
    pub rig_mode: CameraRigMode,
    pub subject_target_id: String,
    pub purpose: ShotPurpose,
    pub transition_in: TransitionType,
    pub optics: CameraOptics,
    pub shake: CameraShakeConfig,
    pub continuity_tags: Vec<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TimelineTrackKind {
    Camera,
    Animation,
    Audio,
    Event,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct TimelineKeyframe {
    pub time_s: f32,
    pub value: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TimelineClip {
    pub clip_id: String,
    pub track_kind: TimelineTrackKind,
    pub label: String,
    pub start_s: f32,
    pub duration_s: f32,
    pub source_id: String,
    pub keyframes: Vec<TimelineKeyframe>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct EventMarker {
    pub marker_id: String,
    pub time_s: f32,
    pub label: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
struct TimelineSnapshot {
    shots: Vec<DirectorShot>,
    clips: Vec<TimelineClip>,
    markers: Vec<EventMarker>,
}

/// Multi-track sequence timeline with bounded undo/redo (`14.3`).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CinematicTimeline {
    pub timeline_id: String,
    pub fps: u32,
    pub timebase_hz: u32,
    pub shots: Vec<DirectorShot>,
    pub clips: Vec<TimelineClip>,
    pub markers: Vec<EventMarker>,
    #[serde(skip)]
    undo_stack: VecDeque<TimelineSnapshot>,
    #[serde(skip)]
    redo_stack: VecDeque<TimelineSnapshot>,
}

impl CinematicTimeline {
    pub fn new(timeline_id: impl Into<String>, fps: u32) -> Self {
        let safe_fps = fps.clamp(12, 120);
        Self {
            timeline_id: timeline_id.into(),
            fps: safe_fps,
            timebase_hz: safe_fps * 1000,
            shots: Vec::new(),
            clips: Vec::new(),
            markers: Vec::new(),
            undo_stack: VecDeque::new(),
            redo_stack: VecDeque::new(),
        }
    }

    fn snapshot(&mut self) {
        if self.undo_stack.len() >= MAX_TIMELINE_UNDO {
            self.undo_stack.pop_front();
        }
        self.undo_stack.push_back(TimelineSnapshot {
            shots: self.shots.clone(),
            clips: self.clips.clone(),
            markers: self.markers.clone(),
        });
        self.redo_stack.clear();
    }

    pub fn undo(&mut self) -> bool {
        let Some(prev) = self.undo_stack.pop_back() else {
            return false;
        };
        self.redo_stack.push_back(TimelineSnapshot {
            shots: self.shots.clone(),
            clips: self.clips.clone(),
            markers: self.markers.clone(),
        });
        self.shots = prev.shots;
        self.clips = prev.clips;
        self.markers = prev.markers;
        true
    }

    pub fn redo(&mut self) -> bool {
        let Some(next) = self.redo_stack.pop_back() else {
            return false;
        };
        self.undo_stack.push_back(TimelineSnapshot {
            shots: self.shots.clone(),
            clips: self.clips.clone(),
            markers: self.markers.clone(),
        });
        self.shots = next.shots;
        self.clips = next.clips;
        self.markers = next.markers;
        true
    }

    pub fn total_duration_s(&self) -> f32 {
        let max_shot = self
            .shots
            .iter()
            .map(|s| s.shot.start_s + s.shot.duration_s)
            .fold(0.0f32, f32::max);
        let max_clip = self
            .clips
            .iter()
            .map(|c| c.start_s + c.duration_s)
            .fold(0.0f32, f32::max);
        max_shot.max(max_clip)
    }

    pub fn move_clip(&mut self, clip_id: &str, new_start_s: f32) -> bool {
        let Some(idx) = self.clips.iter().position(|c| c.clip_id == clip_id) else {
            return false;
        };
        self.snapshot();
        self.clips[idx].start_s = new_start_s.max(0.0);
        true
    }

    pub fn trim_clip(&mut self, clip_id: &str, new_duration_s: f32) -> bool {
        if new_duration_s <= 0.05 {
            return false;
        }
        let Some(idx) = self.clips.iter().position(|c| c.clip_id == clip_id) else {
            return false;
        };
        self.snapshot();
        self.clips[idx].duration_s = new_duration_s;
        true
    }

    pub fn upsert_keyframe(&mut self, clip_id: &str, time_s: f32, value: f32) -> bool {
        if !time_s.is_finite() || !value.is_finite() {
            return false;
        }
        let Some(idx) = self.clips.iter().position(|c| c.clip_id == clip_id) else {
            return false;
        };
        self.snapshot();
        let kfs = &mut self.clips[idx].keyframes;
        if let Some(existing) = kfs.iter_mut().find(|k| (k.time_s - time_s).abs() < 1e-3) {
            existing.value = value;
        } else {
            kfs.push(TimelineKeyframe { time_s, value });
            kfs.sort_by(|a, b| a.time_s.total_cmp(&b.time_s));
        }
        true
    }

    /// Returns the inclusive `(start_frame, end_frame)` window for selective shot rerendering (`14.3`).
    pub fn selective_shot_rerender_range(&self, shot_id: &str) -> Option<(u32, u32)> {
        let dshot = self.shots.iter().find(|s| s.shot.shot_id == shot_id)?;
        let start_f = (dshot.shot.start_s * self.fps as f32).floor().max(0.0) as u32;
        let end_f = ((dshot.shot.start_s + dshot.shot.duration_s) * self.fps as f32)
            .ceil()
            .max(start_f as f32 + 1.0) as u32;
        Some((start_f, end_f))
    }

    /// Evaluates the active camera at `time_s` with `CAM-001` ground clearance + optional shake.
    pub fn evaluate_at(
        &self,
        time_s: f32,
        seed: u64,
        terrain_size_m: f32,
    ) -> Option<EvaluatedCameraFrame> {
        let raw_shots: Vec<CameraShot> = self.shots.iter().map(|d| d.shot.clone()).collect();
        let mut frame = evaluate_timeline_camera(&raw_shots, time_s, seed, terrain_size_m, 1.2)?;
        if let Some(active) = self
            .shots
            .iter()
            .find(|s| time_s >= s.shot.start_s && time_s <= s.shot.start_s + s.shot.duration_s)
        {
            if active.shake.enabled {
                let w = time_s * active.shake.frequency_hz * std::f32::consts::TAU;
                frame.position[0] += w.sin() * active.shake.amplitude_m;
                frame.position[1] += (w * 1.37).cos() * active.shake.amplitude_m * 0.6;
            }
        }
        frame.position =
            resolve_camera_terrain_collision(frame.position, seed, terrain_size_m, 1.2);
        Some(frame)
    }
}

/// Phase 14 capability contract returned over C-ABI FFI (`lokara_get_cinematography_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CinematographySpec {
    pub spec_version: String,
    pub rig_modes: Vec<String>,
    pub shot_purposes: Vec<String>,
    pub transitions: Vec<String>,
    pub tracks_supported: Vec<String>,
    pub supports_spline_paths: bool,
    pub supports_selective_shot_rerender: bool,
    pub supports_camera_collision_guard: bool,
    pub dof_runtime_note: String,
}

impl CinematographySpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            rig_modes: vec!["orbit".into(), "free".into(), "follow".into(), "spline_path".into()],
            shot_purposes: vec![
                "establishing".into(),
                "tracking".into(),
                "close_up".into(),
                "dialogue".into(),
                "reveal".into(),
            ],
            transitions: vec![
                "cut".into(),
                "cross_fade".into(),
                "dip_to_black".into(),
                "match_cut".into(),
            ],
            tracks_supported: vec![
                "camera".into(),
                "animation".into(),
                "audio".into(),
                "event".into(),
            ],
            supports_spline_paths: true,
            supports_selective_shot_rerender: true,
            supports_camera_collision_guard: true,
            dof_runtime_note: "DoF parameters export to offline path-tracers & deferred Filament PBR; active Android EGL14/GLES30 live preview disables hardware bokeh pass.".into(),
        }
    }
}

/// Acceptance summary for the Phase 14 3-shot sequence demo.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CinematographyAcceptanceSummary {
    pub timeline_id: String,
    pub fps: u32,
    pub shot_count: usize,
    pub total_duration_s: f32,
    pub all_cameras_above_terrain: bool,
    pub focal_to_fov_24mm_deg: f32,
    pub focal_to_fov_85mm_deg: f32,
    pub selective_rerender_frames_shot2: [u32; 2],
    pub undo_restored_duration: bool,
    pub spline_midpoint: [f32; 3],
}

/// Builds and validates the Phase 14 establishing + tracking + close-up sequence.
pub fn run_cinematography_acceptance_demo(seed: u64) -> CinematographyAcceptanceSummary {
    let mut tl = CinematicTimeline::new("seq_mountain_waterfall_01", 24);
    tl.shots = vec![
        DirectorShot {
            shot: CameraShot {
                shot_id: "shot_01_establishing".into(),
                start_s: 0.0,
                duration_s: 4.0,
                start_pos: [-18.0, 14.0, 22.0],
                end_pos: [-8.0, 10.0, 14.0],
                target: [0.0, 3.5, -2.0],
                fov_deg: focal_length_to_vfov_deg(24.0),
            },
            name: "Valley Establishing".into(),
            camera_id: "cam_wide_24".into(),
            rig_mode: CameraRigMode::SplinePath,
            subject_target_id: "waterfall_main".into(),
            purpose: ShotPurpose::Establishing,
            transition_in: TransitionType::DipToBlack,
            optics: CameraOptics::from_focal_mm(24.0),
            shake: CameraShakeConfig::default(),
            continuity_tags: vec!["golden_hour".into(), "valley_north".into()],
        },
        DirectorShot {
            shot: CameraShot {
                shot_id: "shot_02_tracking".into(),
                start_s: 4.0,
                duration_s: 5.0,
                start_pos: [-6.0, 5.0, 8.0],
                end_pos: [4.0, 4.5, 6.0],
                target: [0.0, 2.5, 0.0],
                fov_deg: focal_length_to_vfov_deg(35.0),
            },
            name: "Traveller Tracking".into(),
            camera_id: "cam_track_35".into(),
            rig_mode: CameraRigMode::Follow,
            subject_target_id: "char_traveller_01".into(),
            purpose: ShotPurpose::Tracking,
            transition_in: TransitionType::Cut,
            optics: CameraOptics::from_focal_mm(35.0),
            shake: CameraShakeConfig {
                enabled: true,
                amplitude_m: 0.02,
                frequency_hz: 5.0,
            },
            continuity_tags: vec!["golden_hour".into(), "traveller_right".into()],
        },
        DirectorShot {
            shot: CameraShot {
                shot_id: "shot_03_closeup".into(),
                start_s: 9.0,
                duration_s: 3.0,
                start_pos: [1.5, 3.2, 2.8],
                end_pos: [1.0, 3.0, 2.1],
                target: [0.0, 2.8, 0.0],
                fov_deg: focal_length_to_vfov_deg(85.0),
            },
            name: "Waterfall Close-Up".into(),
            camera_id: "cam_portrait_85".into(),
            rig_mode: CameraRigMode::Orbit,
            subject_target_id: "char_traveller_01".into(),
            purpose: ShotPurpose::CloseUp,
            transition_in: TransitionType::CrossFade,
            optics: CameraOptics::from_focal_mm(85.0),
            shake: CameraShakeConfig::default(),
            continuity_tags: vec!["golden_hour".into(), "eyeline_match".into()],
        },
    ];
    tl.clips = vec![
        TimelineClip {
            clip_id: "clip_cam_01".into(),
            track_kind: TimelineTrackKind::Camera,
            label: "Establishing".into(),
            start_s: 0.0,
            duration_s: 4.0,
            source_id: "shot_01_establishing".into(),
            keyframes: vec![TimelineKeyframe {
                time_s: 0.0,
                value: 24.0,
            }],
        },
        TimelineClip {
            clip_id: "clip_anim_01".into(),
            track_kind: TimelineTrackKind::Animation,
            label: "Traveller Walk".into(),
            start_s: 4.0,
            duration_s: 5.0,
            source_id: "char_traveller_01".into(),
            keyframes: vec![],
        },
        TimelineClip {
            clip_id: "clip_audio_01".into(),
            track_kind: TimelineTrackKind::Audio,
            label: "Waterfall Ambience".into(),
            start_s: 0.0,
            duration_s: 12.0,
            source_id: "sfx_waterfall_bed".into(),
            keyframes: vec![],
        },
    ];
    tl.markers.push(EventMarker {
        marker_id: "mk_01".into(),
        time_s: 4.0,
        label: "Cut to Traveller".into(),
    });

    let mut above_terrain = true;
    for t_step in 0..=12 {
        let t = t_step as f32;
        if let Some(frame) = tl.evaluate_at(t, seed, 48.0) {
            let gy = sample_terrain_height(seed, 48.0, frame.position[0], frame.position[2]);
            if frame.position[1] < gy + 1.0 {
                above_terrain = false;
            }
        } else {
            above_terrain = false;
        }
    }

    let orig_dur = tl.clips[1].duration_s;
    assert!(tl.trim_clip("clip_anim_01", 3.5));
    assert!(tl.undo());
    let undo_ok = (tl.clips[1].duration_s - orig_dur).abs() < 1e-4;
    let rerender = tl
        .selective_shot_rerender_range("shot_02_tracking")
        .unwrap_or((0, 0));
    let spline_mid = eval_catmull_rom_spline(
        &[[-18.0, 14.0, 22.0], [-10.0, 12.0, 16.0], [0.0, 8.0, 10.0]],
        0.5,
    );

    CinematographyAcceptanceSummary {
        timeline_id: tl.timeline_id.clone(),
        fps: tl.fps,
        shot_count: tl.shots.len(),
        total_duration_s: tl.total_duration_s(),
        all_cameras_above_terrain: above_terrain,
        focal_to_fov_24mm_deg: focal_length_to_vfov_deg(24.0),
        focal_to_fov_85mm_deg: focal_length_to_vfov_deg(85.0),
        selective_rerender_frames_shot2: [rerender.0, rerender.1],
        undo_restored_duration: undo_ok,
        spline_midpoint: spline_mid,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_14_acceptance_three_shot_sequence_stays_grounded_and_undoable() {
        let s = run_cinematography_acceptance_demo(98765);
        assert_eq!(s.shot_count, 3);
        assert_eq!(s.fps, 24);
        assert!((s.total_duration_s - 12.0).abs() < 1e-4);
        assert!(s.all_cameras_above_terrain);
        assert!(s.focal_to_fov_24mm_deg > s.focal_to_fov_85mm_deg);
        assert_eq!(s.selective_rerender_frames_shot2, [96, 216]);
        assert!(s.undo_restored_duration);
    }

    #[test]
    fn focal_length_roundtrip_spline_and_clip_ops_work() {
        for f in [24.0f32, 35.0, 50.0, 85.0] {
            let fov = focal_length_to_vfov_deg(f);
            let back = vfov_deg_to_focal_length_mm(fov);
            assert!((back - f).abs() < 0.05);
        }
        let mut tl = CinematicTimeline::new("edit_test", 30);
        tl.clips.push(TimelineClip {
            clip_id: "c1".into(),
            track_kind: TimelineTrackKind::Camera,
            label: "Cam".into(),
            start_s: 0.0,
            duration_s: 2.0,
            source_id: "s1".into(),
            keyframes: vec![],
        });
        assert!(tl.move_clip("c1", 1.5));
        assert!(tl.upsert_keyframe("c1", 2.0, 35.0));
        assert_eq!(tl.clips[0].keyframes.len(), 1);
        assert!(tl.undo());
        assert!(tl.clips[0].keyframes.is_empty());
        assert!(tl.undo());
        assert!((tl.clips[0].start_s - 0.0).abs() < 1e-5);
        assert!(tl.redo());
        assert!((tl.clips[0].start_s - 1.5).abs() < 1e-5);
    }
}
