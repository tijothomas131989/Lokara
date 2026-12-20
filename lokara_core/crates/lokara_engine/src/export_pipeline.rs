//! Video & Still-Image Export Pipeline (Phase 15: `15.1`–`15.4`).
//!
//! Pure deterministic Rust foundation backing Android `MediaCodec` H.264/MP4
//! export, still-image reproducibility metadata, storage guards, and
//! crash-safe checkpoint recovery:
//! - **15.1 Render queue:** project & shot reference validation, frame count
//!   & storage estimation, resolution/FPS/quality selection, cancellation & checkpoints.
//! - **15.2 Encoding:** codec profile & bitrate selection contract (`video/avc` + AAC).
//! - **15.3 Still image:** camera/time/dimension spec with seed & version metadata.
//! - **15.4 Export recovery:** pause/resume from valid checkpoint, incomplete temp
//!   file detection (never presents `.tmp` as final), and low-storage rejection.

use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ExportResolution {
    Sd480,
    Hd720,
    Fhd1080,
    Uhd4k,
}

impl ExportResolution {
    pub fn dimensions(self) -> (u32, u32) {
        match self {
            Self::Sd480 => (854, 480),
            Self::Hd720 => (1280, 720),
            Self::Fhd1080 => (1920, 1080),
            Self::Uhd4k => (3840, 2160),
        }
    }

    pub fn base_bitrate_bps(self) -> u32 {
        match self {
            Self::Sd480 => 1_800_000,
            Self::Hd720 => 4_000_000,
            Self::Fhd1080 => 8_000_000,
            Self::Uhd4k => 20_000_000,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ExportQuality {
    Draft,
    Balanced,
    Cinematic,
}

impl ExportQuality {
    pub fn bitrate_multiplier(self) -> f32 {
        match self {
            Self::Draft => 0.55,
            Self::Balanced => 1.0,
            Self::Cinematic => 1.45,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RenderJobState {
    Queued,
    Rendering,
    Paused,
    Completed,
    Failed,
    Cancelled,
    IncompleteNeedsRecovery,
}

/// Render queue request payload validated before invoking Android MediaCodec (`15.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RenderJobSpec {
    pub job_id: String,
    pub project_id: String,
    pub shot_ids: Vec<String>,
    pub resolution: ExportResolution,
    pub fps: u32,
    pub duration_s: f32,
    pub quality: ExportQuality,
    pub include_audio: bool,
}

/// Validation & estimation output for a [`RenderJobSpec`] (`15.1` & `15.2`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RenderJobEstimate {
    pub valid: bool,
    pub errors: Vec<String>,
    pub width: u32,
    pub height: u32,
    pub fps: u32,
    pub total_frames: u32,
    pub target_video_bitrate_bps: u32,
    pub audio_bitrate_bps: u32,
    pub estimated_output_bytes: u64,
    pub estimated_output_mb: f32,
    pub required_free_mb_with_headroom: f32,
    pub codec_mime: String,
    pub codec_profile: String,
}

/// Validates project/shots/storage and computes exact bitrate & frame estimates (`15.1`–`15.2`).
pub fn validate_render_job(
    spec: &RenderJobSpec,
    known_shot_ids: &[String],
    avail_storage_mb: u64,
) -> RenderJobEstimate {
    let mut errors = Vec::new();
    if spec.project_id.trim().is_empty() {
        errors.push("ERR_PROJECT_REQUIRED: project_id must not be empty.".into());
    }
    if spec.shot_ids.is_empty() {
        errors.push("ERR_NO_SHOTS: at least one shot_id is required.".into());
    } else if !known_shot_ids.is_empty() {
        let known: BTreeSet<&str> = known_shot_ids.iter().map(|s| s.as_str()).collect();
        for sid in &spec.shot_ids {
            if !known.contains(sid.as_str()) {
                errors.push(format!("ERR_SHOT_NOT_FOUND: shot '{sid}' missing."));
            }
        }
    }
    let safe_fps = spec.fps.clamp(15, 60);
    let safe_dur = spec.duration_s.clamp(0.5, 600.0);
    if spec.duration_s <= 0.0 || !spec.duration_s.is_finite() {
        errors.push("ERR_INVALID_DURATION: duration_s must be finite and > 0.".into());
    }

    let (width, height) = spec.resolution.dimensions();
    let total_frames = (safe_dur * safe_fps as f32).ceil().max(1.0) as u32;
    let fps_scale = (safe_fps as f32 / 30.0).clamp(0.6, 1.8);
    let video_bps =
        (spec.resolution.base_bitrate_bps() as f32 * spec.quality.bitrate_multiplier() * fps_scale)
            .round() as u32;
    let audio_bps = if spec.include_audio { 128_000 } else { 0 };
    let container_overhead = 1.06f64;
    let est_bytes =
        (((video_bps + audio_bps) as f64 / 8.0) * safe_dur as f64 * container_overhead) as u64;
    let est_mb = est_bytes as f32 / (1024.0 * 1024.0);
    let headroom_mb = (est_mb * 1.5).max(32.0);
    if avail_storage_mb > 0 && (avail_storage_mb as f32) < headroom_mb {
        errors.push(format!(
            "ERR_LOW_STORAGE: need ~{headroom_mb:.1} MB free (have {avail_storage_mb} MB)."
        ));
    }

    let profile = match spec.resolution {
        ExportResolution::Sd480 | ExportResolution::Hd720 => "AVCProfileMain",
        ExportResolution::Fhd1080 | ExportResolution::Uhd4k => "AVCProfileHigh",
    };

    RenderJobEstimate {
        valid: errors.is_empty(),
        errors,
        width,
        height,
        fps: safe_fps,
        total_frames,
        target_video_bitrate_bps: video_bps,
        audio_bitrate_bps: audio_bps,
        estimated_output_bytes: est_bytes,
        estimated_output_mb: est_mb,
        required_free_mb_with_headroom: headroom_mb,
        codec_mime: "video/avc".into(),
        codec_profile: profile.into(),
    }
}

/// Crash-safe persistent export job checkpoint (`15.4`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RenderJobCheckpoint {
    pub job_id: String,
    pub project_id: String,
    pub completed_frames: u32,
    pub total_frames: u32,
    pub temp_output_path: String,
    pub final_output_path: String,
    pub state: RenderJobState,
    pub error_message: Option<String>,
    pub updated_at_utc: String,
}

impl RenderJobCheckpoint {
    /// Detects interrupted temp outputs on restart and prevents presenting `.tmp` as final (`15.4`).
    pub fn recover_on_startup(&mut self) {
        if matches!(
            self.state,
            RenderJobState::Rendering | RenderJobState::Queued
        ) {
            self.state = RenderJobState::IncompleteNeedsRecovery;
            self.error_message =
                Some("Interrupted before container finalization; resume or restart safely.".into());
        }
    }

    /// Marks completion strictly when all frames finished and final path differs from `.tmp`.
    pub fn finalize_verified(&mut self) -> Result<(), String> {
        if self.completed_frames < self.total_frames {
            self.state = RenderJobState::IncompleteNeedsRecovery;
            return Err("ERR_INCOMPLETE_EXPORT: frame count below expected total.".into());
        }
        if self.final_output_path.ends_with(".tmp") || self.final_output_path.is_empty() {
            return Err("ERR_TEMP_NOT_FINAL: temporary file cannot be marked final.".into());
        }
        self.state = RenderJobState::Completed;
        self.error_message = None;
        Ok(())
    }
}

/// Still-image export descriptor with reproducibility metadata (`15.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct StillImageExportSpec {
    pub project_id: String,
    pub camera_id: String,
    pub time_s: f32,
    pub width: u32,
    pub height: u32,
    pub format: String,
    pub world_seed: u64,
    pub generator_version: String,
}

/// Phase 15 capability contract returned over C-ABI FFI (`lokara_get_export_pipeline_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExportPipelineSpec {
    pub spec_version: String,
    pub video_formats: Vec<String>,
    pub still_formats: Vec<String>,
    pub hardware_video_codec: String,
    pub audio_codec: String,
    pub supports_pause_resume: bool,
    pub supports_cancellation: bool,
    pub supports_checkpoint_recovery: bool,
    pub refuses_tmp_as_final: bool,
}

impl ExportPipelineSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            video_formats: vec!["mp4".into()],
            still_formats: vec!["png".into(), "jpg".into(), "webp".into()],
            hardware_video_codec: "video/avc (Android MediaCodec)".into(),
            audio_codec: "audio/mp4a-latm (AAC-LC 128 kbps)".into(),
            supports_pause_resume: true,
            supports_cancellation: true,
            supports_checkpoint_recovery: true,
            refuses_tmp_as_final: true,
        }
    }
}

/// Summary returned by `lokara_run_export_pipeline_demo`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExportAcceptanceSummary {
    pub valid_estimate: RenderJobEstimate,
    pub low_storage_rejected: bool,
    pub recovered_interrupted_state: RenderJobState,
    pub temp_refused_as_final: bool,
    pub finalized_cleanly: bool,
    pub still_metadata: StillImageExportSpec,
}

/// Executes the Phase 15 acceptance workflow proving validation, low-storage guard,
/// interrupt recovery, `.tmp` rejection, finalization, and still metadata reproducibility.
pub fn run_export_pipeline_acceptance_demo(seed: u64) -> ExportAcceptanceSummary {
    let known_shots = vec![
        "shot_01_establishing".to_string(),
        "shot_02_tracking".to_string(),
    ];
    let spec = RenderJobSpec {
        job_id: "job_demo_01".into(),
        project_id: "mountain_valley_01".into(),
        shot_ids: known_shots.clone(),
        resolution: ExportResolution::Hd720,
        fps: 30,
        duration_s: 6.0,
        quality: ExportQuality::Balanced,
        include_audio: true,
    };
    let valid_estimate = validate_render_job(&spec, &known_shots, 2048);
    let low_storage_rejected = !validate_render_job(&spec, &known_shots, 5).valid;

    let mut ckpt = RenderJobCheckpoint {
        job_id: spec.job_id.clone(),
        project_id: spec.project_id.clone(),
        completed_frames: 45,
        total_frames: valid_estimate.total_frames,
        temp_output_path: "exports/demo.mp4.tmp".into(),
        final_output_path: "exports/demo.mp4.tmp".into(),
        state: RenderJobState::Rendering,
        error_message: None,
        updated_at_utc: "2026-12-20T00:00:00Z".into(),
    };
    ckpt.recover_on_startup();
    let recovered_state = ckpt.state;
    let temp_refused = ckpt.finalize_verified().is_err();

    ckpt.completed_frames = ckpt.total_frames;
    ckpt.final_output_path = "exports/demo.mp4".into();
    let finalized_cleanly = ckpt.finalize_verified().is_ok();

    let still = StillImageExportSpec {
        project_id: spec.project_id,
        camera_id: "cam_wide_24".into(),
        time_s: 2.5,
        width: 1920,
        height: 1080,
        format: "png".into(),
        world_seed: seed,
        generator_version: "lokara-world-gen-7.6.0".into(),
    };

    ExportAcceptanceSummary {
        valid_estimate,
        low_storage_rejected,
        recovered_interrupted_state: recovered_state,
        temp_refused_as_final: temp_refused,
        finalized_cleanly,
        still_metadata: still,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_15_acceptance_validates_recovers_and_refuses_incomplete_tmp() {
        let s = run_export_pipeline_acceptance_demo(98765);
        assert!(s.valid_estimate.valid);
        assert_eq!(s.valid_estimate.total_frames, 180);
        assert!(s.low_storage_rejected);
        assert_eq!(
            s.recovered_interrupted_state,
            RenderJobState::IncompleteNeedsRecovery
        );
        assert!(s.temp_refused_as_final);
        assert!(s.finalized_cleanly);
        assert_eq!(s.still_metadata.world_seed, 98765);
    }

    #[test]
    fn rejects_unknown_shot_ids_and_empty_project() {
        let spec = RenderJobSpec {
            job_id: "j2".into(),
            project_id: "".into(),
            shot_ids: vec!["missing_shot".into()],
            resolution: ExportResolution::Fhd1080,
            fps: 30,
            duration_s: 4.0,
            quality: ExportQuality::Cinematic,
            include_audio: false,
        };
        let est = validate_render_job(&spec, &["shot_01".into()], 4096);
        assert!(!est.valid);
        assert_eq!(est.errors.len(), 2);
    }
}
