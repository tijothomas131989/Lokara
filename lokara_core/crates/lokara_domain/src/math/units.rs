//! Phase 4.1 — Canonical Units, Coordinate System, Spaces & Floating-Point Precision Policy.
//!
//! Frozen ADR-0001 conventions shared across every LOKARA subsystem:
//! - Distance: Metres (`1.0` = `1 m`)
//! - Time: Seconds (`s`)
//! - Angles: Radians internally (`deg` only at UI / serialized boundary where needed)
//! - Handedness: Right-Handed (`+X` Right, `+Y` Up, `-Z` Forward)
//! - Runtime precision: `f32` for GPU/Filament buffers & mobile RAM; `f64` for time/origin accumulation

use super::{
    Mat4, Quat, Transform, Vec3, WORLD_ANGLE_UNIT, WORLD_DISTANCE_UNIT, WORLD_FORWARD_AXIS,
    WORLD_HANDEDNESS, WORLD_RIGHT_AXIS, WORLD_TIME_UNIT, WORLD_UP_AXIS,
};
use serde::{Deserialize, Serialize};
use std::f32::consts::{PI, TAU};
use thiserror::Error;

/// Errors returned when validating world coordinates, frames, or spatial conversions.
#[derive(Debug, Error, Clone, PartialEq)]
pub enum SpatialUnitError {
    #[error("non-finite floating-point value in {context}")]
    NonFiniteValue { context: String },
    #[error("invalid frame rate {fps} (must be finite and > 0)")]
    InvalidFrameRate { fps: f32 },
    #[error("non-invertible transform matrix during world-to-local conversion")]
    SingularTransform,
    #[error("world coordinate magnitude {magnitude_m} m exceeds safe limit {max_m} m")]
    CoordinateOutOfSafeRange { magnitude_m: f32, max_m: f32 },
}

// --- 4.1.8 Precision policy constants ---

/// 0.1 mm weld / positional comparison tolerance.
pub const POSITION_EPSILON_M: f32 = 1e-4;
/// Angular comparison tolerance in radians (~0.00057 deg).
pub const ANGLE_EPSILON_RAD: f32 = 1e-5;
/// Temporal comparison tolerance in seconds (1 microsecond).
pub const TIME_EPSILON_S: f32 = 1e-6;
/// Unit-vector / normal comparison tolerance.
pub const NORMAL_EPSILON: f32 = 1e-6;
/// Distance from origin beyond which floating-origin rebasing should trigger (10 km).
pub const FLOATING_ORIGIN_SHIFT_THRESHOLD_M: f32 = 10_000.0;
/// Maximum safe single-precision world coordinate magnitude (100 km).
pub const MAX_SAFE_WORLD_COORD_M: f32 = 100_000.0;

/// Strongly typed world distance in metres (Phase 4.1.1).
#[derive(Debug, Clone, Copy, PartialEq, PartialOrd, Serialize, Deserialize)]
pub struct Metres(pub f32);

impl Metres {
    pub fn new(value: f32) -> Result<Self, SpatialUnitError> {
        if !value.is_finite() {
            return Err(SpatialUnitError::NonFiniteValue {
                context: "Metres".into(),
            });
        }
        Ok(Self(value))
    }

    pub fn value(self) -> f32 {
        self.0
    }

    pub fn to_mm(self) -> f32 {
        metres_to_mm(self.0)
    }

    pub fn to_cm(self) -> f32 {
        metres_to_cm(self.0)
    }

    pub fn to_km(self) -> f32 {
        metres_to_km(self.0)
    }

    pub fn from_mm(mm: f32) -> Self {
        Self(mm_to_metres(mm))
    }

    pub fn from_cm(cm: f32) -> Self {
        Self(cm_to_metres(cm))
    }

    pub fn from_km(km: f32) -> Self {
        Self(km_to_metres(km))
    }
}

/// Strongly typed simulation/timeline duration in seconds (Phase 4.1.2).
#[derive(Debug, Clone, Copy, PartialEq, PartialOrd, Serialize, Deserialize)]
pub struct Seconds(pub f32);

impl Seconds {
    pub fn new(value: f32) -> Result<Self, SpatialUnitError> {
        if !value.is_finite() {
            return Err(SpatialUnitError::NonFiniteValue {
                context: "Seconds".into(),
            });
        }
        Ok(Self(value))
    }

    pub fn value(self) -> f32 {
        self.0
    }

    pub fn to_ms(self) -> f32 {
        seconds_to_ms(self.0)
    }

    pub fn from_ms(ms: f32) -> Self {
        Self(ms_to_seconds(ms))
    }

    pub fn to_frames(self, fps: f32) -> Result<f32, SpatialUnitError> {
        seconds_to_frames(self.0, fps)
    }

    pub fn from_frames(frame: f32, fps: f32) -> Result<Self, SpatialUnitError> {
        Ok(Self(frames_to_seconds(frame, fps)?))
    }
}

/// Strongly typed internal angle in radians (Phase 4.1.3).
#[derive(Debug, Clone, Copy, PartialEq, PartialOrd, Serialize, Deserialize)]
pub struct Radians(pub f32);

impl Radians {
    pub fn new(value: f32) -> Result<Self, SpatialUnitError> {
        if !value.is_finite() {
            return Err(SpatialUnitError::NonFiniteValue {
                context: "Radians".into(),
            });
        }
        Ok(Self(value))
    }

    pub fn value(self) -> f32 {
        self.0
    }

    pub fn to_degrees(self) -> f32 {
        rad_to_deg(self.0)
    }

    pub fn from_degrees(deg: f32) -> Self {
        Self(deg_to_rad(deg))
    }

    /// Wraps angle into `[-PI, PI]`.
    pub fn wrap_pi(self) -> Self {
        Self(normalize_angle_rad(self.0))
    }

    /// Wraps angle into `[0, TAU)`.
    pub fn wrap_tau(self) -> Self {
        Self(self.0.rem_euclid(TAU))
    }
}

/// Coordinate system handedness (Phase 4.1.4).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CoordinateHandedness {
    /// Canonical LOKARA, glTF 2.0, Filament, and OpenGL convention.
    RightHanded,
    /// Interop target only (e.g., DirectX / Unity export adapters).
    LeftHanded,
}

/// Explicit frame of reference for positions, directions, and transforms (Phase 4.1.6).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CoordinateSpace {
    Local,
    World,
}

/// Point tagged with its explicit coordinate space to prevent silent space confusion.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct SpatialPoint {
    pub space: CoordinateSpace,
    pub coords: [f32; 3],
}

impl SpatialPoint {
    pub fn local(coords: [f32; 3]) -> Self {
        Self {
            space: CoordinateSpace::Local,
            coords,
        }
    }

    pub fn world(coords: [f32; 3]) -> Self {
        Self {
            space: CoordinateSpace::World,
            coords,
        }
    }
}

// --- 4.1.7 Conversion functions ---

pub fn metres_to_mm(m: f32) -> f32 {
    m * 1000.0
}

pub fn mm_to_metres(mm: f32) -> f32 {
    mm / 1000.0
}

pub fn metres_to_cm(m: f32) -> f32 {
    m * 100.0
}

pub fn cm_to_metres(cm: f32) -> f32 {
    cm / 100.0
}

pub fn metres_to_km(m: f32) -> f32 {
    m / 1000.0
}

pub fn km_to_metres(km: f32) -> f32 {
    km * 1000.0
}

pub fn seconds_to_ms(s: f32) -> f32 {
    s * 1000.0
}

pub fn ms_to_seconds(ms: f32) -> f32 {
    ms / 1000.0
}

pub fn seconds_to_frames(s: f32, fps: f32) -> Result<f32, SpatialUnitError> {
    if !fps.is_finite() || fps <= 0.0 {
        return Err(SpatialUnitError::InvalidFrameRate { fps });
    }
    Ok(s * fps)
}

pub fn frames_to_seconds(frame: f32, fps: f32) -> Result<f32, SpatialUnitError> {
    if !fps.is_finite() || fps <= 0.0 {
        return Err(SpatialUnitError::InvalidFrameRate { fps });
    }
    Ok(frame / fps)
}

pub fn deg_to_rad(deg: f32) -> f32 {
    deg.to_radians()
}

pub fn rad_to_deg(rad: f32) -> f32 {
    rad.to_degrees()
}

/// Normalizes an angle in radians to `[-PI, PI]`.
pub fn normalize_angle_rad(rad: f32) -> f32 {
    let wrapped = (rad + PI).rem_euclid(TAU) - PI;
    if wrapped <= -PI {
        PI
    } else {
        wrapped
    }
}

/// Converts a canonical Right-Handed `+Y` Up `-Z` Forward point to Left-Handed by flipping Z.
pub fn right_handed_to_left_handed_z(p: Vec3) -> Vec3 {
    Vec3::new(p.x, p.y, -p.z)
}

/// Converts canonical Y-Up (`+X` Right, `+Y` Up, `-Z` Forward) to Z-Up (`+X` Right, `+Y` Forward, `+Z` Up)
/// for Blender & STL/3MF 3D-print export.
pub fn y_up_to_z_up(p: Vec3) -> Vec3 {
    Vec3::new(p.x, -p.z, p.y)
}

/// Inverse of [y_up_to_z_up]: converts Z-Up (`+X` Right, `+Y` Forward, `+Z` Up) back to canonical Y-Up.
pub fn z_up_to_y_up(p: Vec3) -> Vec3 {
    Vec3::new(p.x, p.z, -p.y)
}

/// Transforms a point from `Local` space to `World` space using `object_transform` (Phase 4.1.6).
pub fn local_to_world_point(local: Vec3, object_transform: &Transform) -> Vec3 {
    object_transform.to_mat4().transform_point3(local)
}

/// Transforms a point from `World` space back into `Local` space using `object_transform`.
pub fn world_to_local_point(
    world: Vec3,
    object_transform: &Transform,
) -> Result<Vec3, SpatialUnitError> {
    let mat: Mat4 = object_transform.to_mat4();
    if mat.determinant().abs() < NORMAL_EPSILON {
        return Err(SpatialUnitError::SingularTransform);
    }
    Ok(mat.inverse().transform_point3(world))
}

/// Transforms a direction vector from `Local` space to `World` space (rotation only, normalized).
pub fn local_to_world_direction(local_dir: Vec3, object_transform: &Transform) -> Vec3 {
    let q = Quat::from_array(object_transform.rotation_xyzw).normalize();
    let v = q * local_dir;
    v.try_normalize().unwrap_or(Vec3::ZERO)
}

/// Transforms a direction vector from `World` space into `Local` space (inverse rotation, normalized).
pub fn world_to_local_direction(world_dir: Vec3, object_transform: &Transform) -> Vec3 {
    let q = Quat::from_array(object_transform.rotation_xyzw).normalize();
    let v = q.inverse() * world_dir;
    v.try_normalize().unwrap_or(Vec3::ZERO)
}

// --- 4.1.5 Axis & handedness verification ---

/// Verifies that the canonical axis basis is orthonormal and mathematically right-handed.
/// In right-handed coordinates: `Right (+X) × Up (+Y) = +Z`, so `Forward (-Z)` yields dot `-1.0`.
pub fn verify_canonical_basis() -> bool {
    let right = Vec3::from_array(WORLD_RIGHT_AXIS);
    let up = Vec3::from_array(WORLD_UP_AXIS);
    let forward = Vec3::from_array(WORLD_FORWARD_AXIS);
    let ortho = right.dot(up).abs() < NORMAL_EPSILON
        && up.dot(forward).abs() < NORMAL_EPSILON
        && right.dot(forward).abs() < NORMAL_EPSILON;
    let unit = (right.length() - 1.0).abs() < NORMAL_EPSILON
        && (up.length() - 1.0).abs() < NORMAL_EPSILON
        && (forward.length() - 1.0).abs() < NORMAL_EPSILON;
    let rh = (right.cross(up).dot(forward) + 1.0).abs() < NORMAL_EPSILON;
    ortho && unit && rh
}

// --- 4.1.8 Precision policy helpers ---

pub fn approx_eq_f32(a: f32, b: f32, eps: f32) -> bool {
    a.is_finite() && b.is_finite() && (a - b).abs() <= eps
}

pub fn approx_eq_vec3(a: Vec3, b: Vec3, eps: f32) -> bool {
    approx_eq_f32(a.x, b.x, eps) && approx_eq_f32(a.y, b.y, eps) && approx_eq_f32(a.z, b.z, eps)
}

/// Returns `true` if a world position is far enough from the origin to trigger floating-origin rebasing.
pub fn requires_floating_origin_shift(world_pos: Vec3) -> bool {
    world_pos.length() >= FLOATING_ORIGIN_SHIFT_THRESHOLD_M
}

/// Validates that a world position is finite and within the safe single-precision coordinate envelope.
pub fn validate_world_position(world_pos: Vec3) -> Result<(), SpatialUnitError> {
    if !world_pos.is_finite() {
        return Err(SpatialUnitError::NonFiniteValue {
            context: "world_position".into(),
        });
    }
    let mag = world_pos.length();
    if mag > MAX_SAFE_WORLD_COORD_M {
        return Err(SpatialUnitError::CoordinateOutOfSafeRange {
            magnitude_m: mag,
            max_m: MAX_SAFE_WORLD_COORD_M,
        });
    }
    Ok(())
}

/// Machine-readable Phase 4.1 precision policy DTO.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct FloatingPointPrecisionPolicy {
    pub runtime_precision: String,
    pub accumulation_precision: String,
    pub position_epsilon_m: f32,
    pub angle_epsilon_rad: f32,
    pub time_epsilon_s: f32,
    pub normal_epsilon: f32,
    pub floating_origin_shift_threshold_m: f32,
    pub max_safe_world_coord_m: f32,
    pub summary: String,
}

/// Machine-readable Phase 4.1 Units & Coordinate System contract exposed over FFI & UI.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SpatialCoordinateSpec {
    pub distance_unit: String,
    pub time_unit: String,
    pub angle_unit: String,
    pub handedness: String,
    pub up_axis: [f32; 3],
    pub forward_axis: [f32; 3],
    pub right_axis: [f32; 3],
    pub basis_verified_right_handed: bool,
    pub spaces: Vec<String>,
    pub conversions: Vec<String>,
    pub precision_policy: FloatingPointPrecisionPolicy,
}

impl SpatialCoordinateSpec {
    pub fn v1() -> Self {
        Self {
            distance_unit: WORLD_DISTANCE_UNIT.into(),
            time_unit: WORLD_TIME_UNIT.into(),
            angle_unit: WORLD_ANGLE_UNIT.into(),
            handedness: WORLD_HANDEDNESS.into(),
            up_axis: WORLD_UP_AXIS,
            forward_axis: WORLD_FORWARD_AXIS,
            right_axis: WORLD_RIGHT_AXIS,
            basis_verified_right_handed: verify_canonical_basis(),
            spaces: vec![
                "local (object-relative origin, meters, radians)".into(),
                "world (scene root origin, meters, right-handed Y-up -Z-forward)".into(),
            ],
            conversions: vec![
                "length: m <-> cm <-> mm <-> km".into(),
                "time: s <-> ms <-> frames(fps)".into(),
                "angle: rad <-> deg (rad internal, deg at UI boundary)".into(),
                "axes: Y-up <-> Z-up (Blender / STL / 3MF print export)".into(),
                "handedness: RH (-Z forward) <-> LH (+Z forward) for interop".into(),
                "space: local_to_world / world_to_local (point & direction)".into(),
            ],
            precision_policy: FloatingPointPrecisionPolicy {
                runtime_precision: "f32".into(),
                accumulation_precision: "f64".into(),
                position_epsilon_m: POSITION_EPSILON_M,
                angle_epsilon_rad: ANGLE_EPSILON_RAD,
                time_epsilon_s: TIME_EPSILON_S,
                normal_epsilon: NORMAL_EPSILON,
                floating_origin_shift_threshold_m: FLOATING_ORIGIN_SHIFT_THRESHOLD_M,
                max_safe_world_coord_m: MAX_SAFE_WORLD_COORD_M,
                summary: "f32 runtime buffers (GPU/Filament friendly) with f64 accumulation for large-world origin offsets & long timelines; rebase origin at 10 km.".into(),
            },
        }
    }
}
