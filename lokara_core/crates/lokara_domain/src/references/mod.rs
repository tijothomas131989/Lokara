//! Reference Image Provenance, Consent & Multi-View Uncertainty (Phase 16).

use crate::project::validate_safe_relative_path;
use serde::{Deserialize, Serialize};
use thiserror::Error;

pub const MAX_REFERENCE_IMAGE_BYTES: u64 = 25 * 1024 * 1024;

#[derive(Debug, Error)]
pub enum ReferenceError {
    #[error("unsupported reference image extension '{0}' (allowed: png, jpg, jpeg, webp)")]
    UnsupportedFormat(String),
    #[error("reference image exceeds 25 MB limit ({0} bytes)")]
    FileTooLarge(u64),
    #[error("explicit rights/consent attestation required for identifiable subject references")]
    ConsentRequired,
    #[error("invalid relative reference path: {0}")]
    UnsafePath(String),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ReferenceKind {
    EnvironmentMood,
    IdentifiablePersonMultiView,
    PropObject,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReferenceAttachment {
    pub reference_id: String,
    pub relative_path: String,
    pub kind: ReferenceKind,
    pub file_size_bytes: u64,
    pub consent_confirmed: bool,
    pub source_notes: String,
    pub view_angle_deg: Option<f32>,
}

impl ReferenceAttachment {
    pub fn validate(&self) -> Result<(), ReferenceError> {
        validate_safe_relative_path(&self.relative_path)
            .map_err(|e| ReferenceError::UnsafePath(e.to_string()))?;

        let ext = self
            .relative_path
            .rsplit('.')
            .next()
            .unwrap_or_default()
            .to_ascii_lowercase();
        if !matches!(ext.as_str(), "png" | "jpg" | "jpeg" | "webp") {
            return Err(ReferenceError::UnsupportedFormat(ext));
        }
        if self.file_size_bytes == 0 || self.file_size_bytes > MAX_REFERENCE_IMAGE_BYTES {
            return Err(ReferenceError::FileTooLarge(self.file_size_bytes));
        }
        if self.kind == ReferenceKind::IdentifiablePersonMultiView && !self.consent_confirmed {
            return Err(ReferenceError::ConsentRequired);
        }
        Ok(())
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MultiViewCoverageReport {
    pub view_count: usize,
    pub angular_span_deg: f32,
    pub confidence_label: String,
    pub warnings: Vec<String>,
}

/// Evaluates multi-view coverage honestly without overclaiming 3D reconstruction fidelity.
pub fn evaluate_multiview_coverage(views: &[ReferenceAttachment]) -> MultiViewCoverageReport {
    let angles: Vec<f32> = views.iter().filter_map(|v| v.view_angle_deg).collect();
    let span = if angles.len() >= 2 {
        let min_a = angles.iter().copied().fold(f32::INFINITY, f32::min);
        let max_a = angles.iter().copied().fold(f32::NEG_INFINITY, f32::max);
        (max_a - min_a).clamp(0.0, 360.0)
    } else {
        0.0
    };

    let mut warnings = Vec::new();
    if views.len() < 3 {
        warnings.push(
            "Fewer than 3 views provided; back/side geometry will be procedurally approximated."
                .into(),
        );
    }
    if span < 120.0 {
        warnings.push(format!(
            "Angular coverage is {span:.0} deg; >= 180 deg recommended for multi-view subjects."
        ));
    }

    let confidence_label = if views.len() >= 6 && span >= 180.0 {
        "moderate_multi_view".into()
    } else {
        "low_single_or_partial_view".into()
    };

    MultiViewCoverageReport {
        view_count: views.len(),
        angular_span_deg: span,
        confidence_label,
        warnings,
    }
}
