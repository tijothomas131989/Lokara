//! Phase 4.2 — Dependable Math Primitives (Vectors, Matrices, Quaternions,
//! Boundary Euler, Transform Composition, Interpolation, Splines, Easing, Angles & Distances).
//!
//! All internal angles are in **radians** (`Quat` canonical for rotations).
//! Euler degree conversions are explicitly scoped to UI / authoring boundaries only.

use super::units::{normalize_angle_rad, NORMAL_EPSILON};
use super::{Mat4, Quat, Transform, Vec2, Vec3};
use serde::{Deserialize, Serialize};
use std::f32::consts::PI;

// --- 4.2.1 Vector2 & Vector3 Operations ---

pub fn vec2_add(a: Vec2, b: Vec2) -> Vec2 {
    a + b
}

pub fn vec2_sub(a: Vec2, b: Vec2) -> Vec2 {
    a - b
}

pub fn vec2_scale(v: Vec2, s: f32) -> Vec2 {
    v * s
}

pub fn vec2_length(v: Vec2) -> f32 {
    v.length()
}

pub fn vec2_distance(a: Vec2, b: Vec2) -> f32 {
    a.distance(b)
}

pub fn vec3_add(a: Vec3, b: Vec3) -> Vec3 {
    a + b
}

pub fn vec3_sub(a: Vec3, b: Vec3) -> Vec3 {
    a - b
}

pub fn vec3_scale(v: Vec3, s: f32) -> Vec3 {
    v * s
}

pub fn vec3_component_mul(a: Vec3, b: Vec3) -> Vec3 {
    a * b
}

pub fn vec3_length(v: Vec3) -> f32 {
    v.length()
}

pub fn vec3_distance(a: Vec3, b: Vec3) -> f32 {
    a.distance(b)
}

pub fn vec3_clamp_magnitude(v: Vec3, max_len: f32) -> Vec3 {
    if !v.is_finite() || !max_len.is_finite() || max_len <= 0.0 {
        return Vec3::ZERO;
    }
    let len = v.length();
    if len > max_len {
        v * (max_len / len)
    } else {
        v
    }
}

pub fn vec3_project(v: Vec3, onto: Vec3) -> Vec3 {
    let denom = onto.length_squared();
    if denom <= NORMAL_EPSILON * NORMAL_EPSILON || !v.is_finite() || !onto.is_finite() {
        return Vec3::ZERO;
    }
    onto * (v.dot(onto) / denom)
}

pub fn vec3_reflect(incident: Vec3, normal: Vec3) -> Vec3 {
    let n = safe_normalize_vec3(normal);
    if n == Vec3::ZERO {
        return incident;
    }
    incident - 2.0 * incident.dot(n) * n
}

// --- 4.2.2 Dot & Cross Products ---

pub fn vec2_dot(a: Vec2, b: Vec2) -> f32 {
    a.dot(b)
}

/// 2D pseudo-cross product returning the signed Z component (`a.x*b.y - a.y*b.x`).
pub fn vec2_cross_z(a: Vec2, b: Vec2) -> f32 {
    a.perp_dot(b)
}

pub fn vec3_dot(a: Vec3, b: Vec3) -> f32 {
    a.dot(b)
}

pub fn vec3_cross(a: Vec3, b: Vec3) -> Vec3 {
    a.cross(b)
}

// --- 4.2.3 Normalization & Safe Zero Handling ---

pub fn safe_normalize_vec2(v: Vec2) -> Vec2 {
    if !v.is_finite() {
        return Vec2::ZERO;
    }
    let len_sq = v.length_squared();
    if len_sq <= NORMAL_EPSILON * NORMAL_EPSILON {
        Vec2::ZERO
    } else {
        v / len_sq.sqrt()
    }
}

pub fn safe_normalize_vec3(v: Vec3) -> Vec3 {
    if !v.is_finite() {
        return Vec3::ZERO;
    }
    let len_sq = v.length_squared();
    if len_sq <= NORMAL_EPSILON * NORMAL_EPSILON {
        Vec3::ZERO
    } else {
        v / len_sq.sqrt()
    }
}

pub fn safe_normalize_quat(q: Quat) -> Quat {
    if !q.is_finite() {
        return Quat::IDENTITY;
    }
    let len_sq = q.length_squared();
    if len_sq <= NORMAL_EPSILON * NORMAL_EPSILON {
        Quat::IDENTITY
    } else {
        q.normalize()
    }
}

// --- 4.2.4 Matrix Transformations ---

pub fn mat4_from_trs(translation: Vec3, rotation: Quat, scale: Vec3) -> Mat4 {
    Mat4::from_scale_rotation_translation(scale, safe_normalize_quat(rotation), translation)
}

pub fn mat4_look_at_rh(eye: Vec3, target: Vec3, up: Vec3) -> Mat4 {
    let safe_up = {
        let u = safe_normalize_vec3(up);
        if u == Vec3::ZERO {
            Vec3::Y
        } else {
            u
        }
    };
    Mat4::look_at_rh(eye, target, safe_up)
}

pub fn mat4_perspective_rh(fov_y_rad: f32, aspect: f32, z_near: f32, z_far: f32) -> Mat4 {
    Mat4::perspective_rh(
        fov_y_rad,
        aspect.max(0.01),
        z_near.max(1e-4),
        z_far.max(z_near + 1e-2),
    )
}

pub fn mat4_inverse_safe(m: Mat4) -> Option<Mat4> {
    if !m.is_finite() || m.determinant().abs() <= NORMAL_EPSILON {
        None
    } else {
        Some(m.inverse())
    }
}

pub fn mat4_transform_point(m: Mat4, p: Vec3) -> Vec3 {
    m.transform_point3(p)
}

pub fn mat4_transform_direction(m: Mat4, d: Vec3) -> Vec3 {
    safe_normalize_vec3(m.transform_vector3(d))
}

// --- 4.2.5 Quaternion Rotation ---

pub fn quat_from_axis_angle_safe(axis: Vec3, angle_rad: f32) -> Quat {
    let n = safe_normalize_vec3(axis);
    if n == Vec3::ZERO || !angle_rad.is_finite() {
        return Quat::IDENTITY;
    }
    Quat::from_axis_angle(n, angle_rad)
}

/// Computes the shortest rotation quaternion mapping direction `from` onto `to`,
/// safely handling zero, parallel, and anti-parallel edge cases without NaN.
pub fn quat_between_vectors_safe(from: Vec3, to: Vec3) -> Quat {
    let a = safe_normalize_vec3(from);
    let b = safe_normalize_vec3(to);
    if a == Vec3::ZERO || b == Vec3::ZERO {
        return Quat::IDENTITY;
    }
    let dot = a.dot(b).clamp(-1.0, 1.0);
    if dot > 1.0 - NORMAL_EPSILON {
        return Quat::IDENTITY;
    }
    if dot < -1.0 + NORMAL_EPSILON {
        let ortho = if a.x.abs() < 0.9 { Vec3::X } else { Vec3::Y };
        let axis = safe_normalize_vec3(a.cross(ortho));
        return Quat::from_axis_angle(axis, PI);
    }
    safe_normalize_quat(Quat::from_rotation_arc(a, b))
}

pub fn quat_slerp_shortest(a: Quat, b: Quat, t: f32) -> Quat {
    let qa = safe_normalize_quat(a);
    let mut qb = safe_normalize_quat(b);
    if qa.dot(qb) < 0.0 {
        qb = -qb;
    }
    qa.slerp(qb, t.clamp(0.0, 1.0))
}

pub fn quat_rotate_vec3(q: Quat, v: Vec3) -> Vec3 {
    safe_normalize_quat(q) * v
}

// --- 4.2.6 Euler Conversion at UI Boundaries Only ---

/// Explicit UI-boundary Euler degrees (`YXZ` intrinsic order).
/// Never store as canonical internal rotation; convert to/from [Quat] at UI edges.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct EulerUiDegrees {
    pub yaw_deg: f32,
    pub pitch_deg: f32,
    pub roll_deg: f32,
}

pub fn ui_euler_deg_to_quat(e: EulerUiDegrees) -> Quat {
    if !e.yaw_deg.is_finite() || !e.pitch_deg.is_finite() || !e.roll_deg.is_finite() {
        return Quat::IDENTITY;
    }
    safe_normalize_quat(Quat::from_euler(
        glam::EulerRot::YXZ,
        e.yaw_deg.to_radians(),
        e.pitch_deg.to_radians(),
        e.roll_deg.to_radians(),
    ))
}

pub fn quat_to_ui_euler_deg(q: Quat) -> EulerUiDegrees {
    let (yaw, pitch, roll) = safe_normalize_quat(q).to_euler(glam::EulerRot::YXZ);
    EulerUiDegrees {
        yaw_deg: yaw.to_degrees(),
        pitch_deg: pitch.to_degrees(),
        roll_deg: roll.to_degrees(),
    }
}

// --- 4.2.7 Transform Composition ---

pub fn compose_transforms(parent: &Transform, child: &Transform) -> Transform {
    let ps = Vec3::from_array(parent.scale);
    let pq = safe_normalize_quat(Quat::from_array(parent.rotation_xyzw));
    let pt = Vec3::from_array(parent.position);

    let cs = Vec3::from_array(child.scale);
    let cq = safe_normalize_quat(Quat::from_array(child.rotation_xyzw));
    let ct = Vec3::from_array(child.position);

    let world_scale = ps * cs;
    let world_rot = safe_normalize_quat(pq * cq);
    let world_pos = pt + pq * (ps * ct);

    Transform {
        position: world_pos.to_array(),
        rotation_xyzw: world_rot.to_array(),
        scale: world_scale.to_array(),
    }
}

pub fn inverse_transform_safe(t: &Transform) -> Option<Transform> {
    let s = Vec3::from_array(t.scale);
    if !t.is_finite()
        || s.x.abs() <= NORMAL_EPSILON
        || s.y.abs() <= NORMAL_EPSILON
        || s.z.abs() <= NORMAL_EPSILON
    {
        return None;
    }
    let inv_s = Vec3::new(1.0 / s.x, 1.0 / s.y, 1.0 / s.z);
    let inv_q = safe_normalize_quat(Quat::from_array(t.rotation_xyzw)).inverse();
    let inv_t = inv_q * (-(Vec3::from_array(t.position) * inv_s));
    Some(Transform {
        position: inv_t.to_array(),
        rotation_xyzw: inv_q.to_array(),
        scale: inv_s.to_array(),
    })
}

pub fn interpolate_transforms(a: &Transform, b: &Transform, t: f32) -> Transform {
    let alpha = t.clamp(0.0, 1.0);
    let pos = Vec3::from_array(a.position).lerp(Vec3::from_array(b.position), alpha);
    let rot = quat_slerp_shortest(
        Quat::from_array(a.rotation_xyzw),
        Quat::from_array(b.rotation_xyzw),
        alpha,
    );
    let scale = Vec3::from_array(a.scale).lerp(Vec3::from_array(b.scale), alpha);
    Transform {
        position: pos.to_array(),
        rotation_xyzw: rot.to_array(),
        scale: scale.to_array(),
    }
}

// --- 4.2.8 Interpolation ---

pub fn lerp_f32(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

pub fn inverse_lerp_f32(a: f32, b: f32, value: f32) -> f32 {
    let span = b - a;
    if span.abs() <= NORMAL_EPSILON {
        0.0
    } else {
        ((value - a) / span).clamp(0.0, 1.0)
    }
}

pub fn remap_f32(value: f32, in_min: f32, in_max: f32, out_min: f32, out_max: f32) -> f32 {
    let t = inverse_lerp_f32(in_min, in_max, value);
    lerp_f32(out_min, out_max, t)
}

pub fn smoothstep_f32(edge0: f32, edge1: f32, x: f32) -> f32 {
    let t = inverse_lerp_f32(edge0, edge1, x);
    t * t * (3.0 - 2.0 * t)
}

pub fn smootherstep_f32(edge0: f32, edge1: f32, x: f32) -> f32 {
    let t = inverse_lerp_f32(edge0, edge1, x);
    t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}

/// Frame-rate independent exponential smoothing toward `target`.
pub fn damp_f32(current: f32, target: f32, lambda: f32, dt_s: f32) -> f32 {
    if !lambda.is_finite() || !dt_s.is_finite() || dt_s <= 0.0 || lambda <= 0.0 {
        return current;
    }
    lerp_f32(current, target, 1.0 - (-lambda * dt_s).exp())
}

// --- 4.2.9 Spline Utilities ---

/// Uniform Catmull-Rom spline position between `p1` (t=0) and `p2` (t=1).
pub fn catmull_rom_vec3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) -> Vec3 {
    let t2 = t * t;
    let t3 = t2 * t;
    0.5 * ((2.0 * p1)
        + (-p0 + p2) * t
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
}

/// First derivative (normalized tangent) along a uniform Catmull-Rom segment.
pub fn catmull_rom_tangent_vec3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) -> Vec3 {
    let t2 = t * t;
    let raw = 0.5
        * ((-p0 + p2)
            + 2.0 * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t
            + 3.0 * (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t2);
    safe_normalize_vec3(raw)
}

/// Cubic Bezier evaluation at `t` in `[0, 1]`.
pub fn cubic_bezier_vec3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t: f32) -> Vec3 {
    let u = 1.0 - t;
    let u2 = u * u;
    let t2 = t * t;
    u2 * u * p0 + 3.0 * u2 * t * p1 + 3.0 * u * t2 * p2 + t2 * t * p3
}

/// Samples a closed or open Catmull-Rom polyline deterministically.
pub fn sample_catmull_rom_path(control_points: &[Vec3], samples_per_segment: usize) -> Vec<Vec3> {
    if control_points.len() < 2 || samples_per_segment == 0 {
        return control_points.to_vec();
    }
    let last = control_points.len() - 1;
    let mut out = Vec::with_capacity(last * samples_per_segment + 1);
    for i in 0..last {
        let p0 = if i == 0 {
            control_points[0]
        } else {
            control_points[i - 1]
        };
        let p1 = control_points[i];
        let p2 = control_points[i + 1];
        let p3 = if i + 2 <= last {
            control_points[i + 2]
        } else {
            control_points[last]
        };
        for s in 0..samples_per_segment {
            let t = (s as f32) / (samples_per_segment as f32);
            out.push(catmull_rom_vec3(p0, p1, p2, p3, t));
        }
    }
    out.push(control_points[last]);
    out
}

pub fn polyline_arc_length(points: &[Vec3]) -> f32 {
    points.windows(2).map(|w| w[0].distance(w[1])).sum()
}

// --- 4.2.10 Easing Functions ---

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EasingCurve {
    Linear,
    EaseInQuad,
    EaseOutQuad,
    EaseInOutQuad,
    EaseInCubic,
    EaseOutCubic,
    EaseInOutCubic,
    EaseOutBack,
    SmoothStep,
}

pub fn apply_easing(curve: EasingCurve, t: f32) -> f32 {
    let x = t.clamp(0.0, 1.0);
    match curve {
        EasingCurve::Linear => x,
        EasingCurve::EaseInQuad => x * x,
        EasingCurve::EaseOutQuad => 1.0 - (1.0 - x) * (1.0 - x),
        EasingCurve::EaseInOutQuad => {
            if x < 0.5 {
                2.0 * x * x
            } else {
                1.0 - (-2.0 * x + 2.0).powi(2) * 0.5
            }
        }
        EasingCurve::EaseInCubic => x * x * x,
        EasingCurve::EaseOutCubic => 1.0 - (1.0 - x).powi(3),
        EasingCurve::EaseInOutCubic => {
            if x < 0.5 {
                4.0 * x * x * x
            } else {
                1.0 - (-2.0 * x + 2.0).powi(3) * 0.5
            }
        }
        EasingCurve::EaseOutBack => {
            let c1 = 1.70158_f32;
            let c3 = c1 + 1.0;
            1.0 + c3 * (x - 1.0).powi(3) + c1 * (x - 1.0).powi(2)
        }
        EasingCurve::SmoothStep => x * x * (3.0 - 2.0 * x),
    }
}

// --- 4.2.11 Angle & Distance Calculations ---

pub fn angle_between_vec2_rad(a: Vec2, b: Vec2) -> f32 {
    let na = safe_normalize_vec2(a);
    let nb = safe_normalize_vec2(b);
    if na == Vec2::ZERO || nb == Vec2::ZERO {
        return 0.0;
    }
    na.dot(nb).clamp(-1.0, 1.0).acos()
}

pub fn angle_between_vec3_rad(a: Vec3, b: Vec3) -> f32 {
    let na = safe_normalize_vec3(a);
    let nb = safe_normalize_vec3(b);
    if na == Vec3::ZERO || nb == Vec3::ZERO {
        return 0.0;
    }
    na.dot(nb).clamp(-1.0, 1.0).acos()
}

pub fn signed_angle_vec3_rad(from: Vec3, to: Vec3, axis: Vec3) -> f32 {
    let unsigned = angle_between_vec3_rad(from, to);
    let n_axis = safe_normalize_vec3(axis);
    if n_axis == Vec3::ZERO {
        return unsigned;
    }
    let sign = from.cross(to).dot(n_axis);
    if sign < 0.0 {
        -unsigned
    } else {
        unsigned
    }
}

pub fn shortest_angle_delta_rad(from_rad: f32, to_rad: f32) -> f32 {
    normalize_angle_rad(to_rad - from_rad)
}

pub fn distance_point_to_segment(point: Vec3, seg_a: Vec3, seg_b: Vec3) -> f32 {
    let ab = seg_b - seg_a;
    let len_sq = ab.length_squared();
    if len_sq <= NORMAL_EPSILON * NORMAL_EPSILON {
        return point.distance(seg_a);
    }
    let t = ((point - seg_a).dot(ab) / len_sq).clamp(0.0, 1.0);
    point.distance(seg_a + ab * t)
}

/// Signed distance from `point` to plane `(plane_origin, plane_normal)`.
pub fn signed_distance_point_to_plane(point: Vec3, plane_origin: Vec3, plane_normal: Vec3) -> f32 {
    let n = safe_normalize_vec3(plane_normal);
    if n == Vec3::ZERO {
        return 0.0;
    }
    (point - plane_origin).dot(n)
}

/// Machine-readable Phase 4.2 Math Primitives capability contract surfaced via FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MathPrimitivesSpec {
    pub vector_ops: Vec<String>,
    pub rotation_model: String,
    pub euler_boundary_policy: String,
    pub spline_types: Vec<String>,
    pub easing_curves: Vec<String>,
    pub safe_zero_handling: String,
}

impl MathPrimitivesSpec {
    pub fn v1() -> Self {
        Self {
            vector_ops: vec![
                "Vec2/Vec3 add, sub, scale, component_mul, length, distance, clamp_magnitude".into(),
                "dot, cross, project, reflect, angle_between, signed_angle".into(),
                "distance_point_to_segment, signed_distance_point_to_plane".into(),
            ],
            rotation_model: "Unit Quaternion (canonical internal representation)".into(),
            euler_boundary_policy: "YXZ Euler degrees converted strictly at UI/authoring edges via EulerUiDegrees".into(),
            spline_types: vec![
                "Uniform Catmull-Rom (position, tangent, multi-segment sampling)".into(),
                "Cubic Bezier".into(),
            ],
            easing_curves: vec![
                "linear",
                "ease_in_quad",
                "ease_out_quad",
                "ease_in_out_quad",
                "ease_in_cubic",
                "ease_out_cubic",
                "ease_in_out_cubic",
                "ease_out_back",
                "smooth_step",
            ]
            .into_iter()
            .map(str::to_string)
            .collect(),
            safe_zero_handling: "Zero/sub-epsilon/NaN vectors return ZERO; zero/NaN quaternions return IDENTITY; singular Mat4/Transform returns None.".into(),
        }
    }
}
