//! Offline-First Timeline Audio & Ambient Sound Layer (Phase 18).
//!
//! Never depends on cloud voice generation. Tracks licence & attribution metadata.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AudioClipTrack {
    pub clip_id: String,
    pub relative_asset_path: String,
    pub start_s: f32,
    pub duration_s: f32,
    pub trim_in_s: f32,
    pub volume: f32,
    pub fade_in_s: f32,
    pub fade_out_s: f32,
    pub ambient_position: Option<[f32; 3]>,
    pub licence: String,
    pub attribution: String,
}

impl AudioClipTrack {
    /// Evaluates linear gain `[0.0, 1.0]` at timeline timestamp `time_s`, accounting for fade-in/out.
    pub fn gain_at_time(&self, time_s: f32) -> f32 {
        if self.duration_s <= 0.0
            || time_s < self.start_s
            || time_s > self.start_s + self.duration_s
        {
            return 0.0;
        }
        let local_t = time_s - self.start_s;
        let rem_t = self.duration_s - local_t;

        let in_factor = if self.fade_in_s > 1e-4 {
            (local_t / self.fade_in_s).clamp(0.0, 1.0)
        } else {
            1.0
        };
        let out_factor = if self.fade_out_s > 1e-4 {
            (rem_t / self.fade_out_s).clamp(0.0, 1.0)
        } else {
            1.0
        };
        (self.volume.clamp(0.0, 1.0) * in_factor * out_factor).clamp(0.0, 1.0)
    }
}
