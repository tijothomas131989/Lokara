//! Phase 4.4 — Deterministic Spatial & Mathematics Self-Validation Suite.
//!
//! Runs executable checks covering vector/matrix ops, coordinate conversions,
//! quaternion edge cases, large/small world scales, invalid NaN/Inf floats,
//! and deterministic cross-platform spatial queries.

use super::primitives::{
    mat4_from_trs, mat4_inverse_safe, quat_between_vectors_safe, quat_from_axis_angle_safe,
    quat_slerp_shortest, safe_normalize_quat, safe_normalize_vec2, safe_normalize_vec3, vec2_dot,
    vec3_cross, vec3_dot,
};
use super::queries::{
    aabb_from_center_half_extents, ray_intersect_aabb, BoundingSphere, SpatialHashGrid,
};
use super::units::{
    approx_eq_f32, approx_eq_vec3, local_to_world_point, requires_floating_origin_shift,
    right_handed_to_left_handed_z, validate_world_position, verify_canonical_basis,
    world_to_local_point, y_up_to_z_up, z_up_to_y_up, Metres, Radians, Seconds, POSITION_EPSILON_M,
};
use super::{Quat, Ray, Transform, Vec2, Vec3};
use serde::{Deserialize, Serialize};
use std::f32::consts::PI;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SpatialValidationCheck {
    pub check_id: String,
    pub passed: bool,
    pub detail: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SpatialValidationReport {
    pub total_checks: usize,
    pub passed_count: usize,
    pub failed_count: usize,
    pub all_passed: bool,
    pub checks: Vec<SpatialValidationCheck>,
    pub summary: String,
}

/// Executes all 6 Phase 4.4 validation suites deterministically.
pub fn run_spatial_validation_suite() -> SpatialValidationReport {
    let mut checks = Vec::with_capacity(6);

    // 4.4.1 Vector & Matrix operations
    let m = mat4_from_trs(
        Vec3::new(3.0, -2.0, 7.0),
        Quat::from_rotation_y(PI * 0.25),
        Vec3::new(2.0, 1.5, 3.0),
    );
    let vec_mat_ok = approx_eq_f32(vec2_dot(Vec2::X, Vec2::Y), 0.0, 1e-6)
        && approx_eq_f32(vec3_dot(Vec3::X, Vec3::X), 1.0, 1e-6)
        && approx_eq_vec3(vec3_cross(Vec3::X, Vec3::Y), Vec3::Z, 1e-6)
        && mat4_inverse_safe(m)
            .map(|inv| {
                let p = Vec3::new(1.0, 2.0, -1.0);
                approx_eq_vec3(inv.transform_point3(m.transform_point3(p)), p, 1e-3)
            })
            .unwrap_or(false)
        && mat4_inverse_safe(mat4_from_trs(Vec3::ZERO, Quat::IDENTITY, Vec3::ZERO)).is_none();
    checks.push(SpatialValidationCheck {
        check_id: "4.4.1_vector_and_matrix_ops".into(),
        passed: vec_mat_ok,
        detail: "Vec2/Vec3 dot/cross, TRS Mat4 invert round-trip, singular matrix rejection."
            .into(),
    });

    // 4.4.2 Coordinate conversions
    let sample = Vec3::new(2.5, -1.25, 4.0);
    let tr = Transform {
        position: [12.0, 3.0, -8.0],
        rotation_xyzw: Quat::from_rotation_y(PI / 3.0).to_array(),
        scale: [1.5, 2.0, 1.5],
    };
    let wp = local_to_world_point(sample, &tr);
    let coord_ok = verify_canonical_basis()
        && approx_eq_vec3(
            z_up_to_y_up(y_up_to_z_up(sample)),
            sample,
            POSITION_EPSILON_M,
        )
        && approx_eq_vec3(
            right_handed_to_left_handed_z(right_handed_to_left_handed_z(sample)),
            sample,
            POSITION_EPSILON_M,
        )
        && world_to_local_point(wp, &tr)
            .map(|back| approx_eq_vec3(back, sample, 1e-3))
            .unwrap_or(false);
    checks.push(SpatialValidationCheck {
        check_id: "4.4.2_coordinate_conversions".into(),
        passed: coord_ok,
        detail:
            "Canonical RH Y-up -Z-fwd basis, Y-up<->Z-up, RH<->LH, and local<->world round-trips."
                .into(),
    });

    // 4.4.3 Quaternion edge cases
    let q_same = quat_between_vectors_safe(Vec3::Y, Vec3::Y);
    let q_anti = quat_between_vectors_safe(Vec3::X, Vec3::NEG_X);
    let q_zero = quat_from_axis_angle_safe(Vec3::ZERO, 1.5);
    let q_neg_slerp = quat_slerp_shortest(Quat::IDENTITY, -Quat::IDENTITY, 0.5);
    let quat_ok = approx_eq_vec3(q_same * Vec3::Y, Vec3::Y, 1e-5)
        && approx_eq_vec3(q_anti * Vec3::X, Vec3::NEG_X, 1e-4)
        && q_zero == Quat::IDENTITY
        && (q_neg_slerp.length() - 1.0).abs() < 1e-5
        && q_neg_slerp.dot(Quat::IDENTITY).abs() > 0.999;
    checks.push(SpatialValidationCheck {
        check_id: "4.4.3_quaternion_edge_cases".into(),
        passed: quat_ok,
        detail: "Parallel, anti-parallel 180 deg, zero-axis, and antipodal slerp shortest-path."
            .into(),
    });

    // 4.4.4 Large and small world values
    let tiny = Vec3::new(0.001, 0.002, -0.001); // 1 mm scale
    let far = Vec3::new(15_000.0, 0.0, 0.0); // > 10 km floating origin trigger
    let beyond = Vec3::new(120_000.0, 0.0, 0.0); // > 100 km safe envelope
    let scale_ok = validate_world_position(tiny).is_ok()
        && !requires_floating_origin_shift(tiny)
        && validate_world_position(far).is_ok()
        && requires_floating_origin_shift(far)
        && validate_world_position(beyond).is_err();
    checks.push(SpatialValidationCheck {
        check_id: "4.4.4_large_and_small_world_values".into(),
        passed: scale_ok,
        detail: "1 mm precision allowed, 15 km flags floating-origin rebase, 120 km rejected."
            .into(),
    });

    // 4.4.5 Invalid floating-point values (NaN / Inf)
    let invalid_fp_ok = Metres::new(f32::NAN).is_err()
        && Seconds::new(f32::INFINITY).is_err()
        && Radians::new(f32::NEG_INFINITY).is_err()
        && safe_normalize_vec2(Vec2::new(f32::NAN, 1.0)) == Vec2::ZERO
        && safe_normalize_vec3(Vec3::new(0.0, f32::INFINITY, 0.0)) == Vec3::ZERO
        && safe_normalize_quat(Quat::from_xyzw(f32::NAN, 0.0, 0.0, 1.0)) == Quat::IDENTITY
        && validate_world_position(Vec3::new(f32::NAN, 0.0, 0.0)).is_err();
    checks.push(SpatialValidationCheck {
        check_id: "4.4.5_invalid_float_guards".into(),
        passed: invalid_fp_ok,
        detail: "NaN/Inf rejected in typed units & world positions; safe_normalize prevents NaN propagation.".into(),
    });

    // 4.4.6 Deterministic spatial queries
    let mut g1 = SpatialHashGrid::new(4.0);
    let mut g2 = SpatialHashGrid::new(4.0);
    let b1 = aabb_from_center_half_extents(Vec3::new(0.0, 0.0, 0.0), Vec3::ONE);
    let b2 = aabb_from_center_half_extents(Vec3::new(1.5, 0.0, 0.0), Vec3::ONE);
    let b3 = aabb_from_center_half_extents(Vec3::new(10.0, 0.0, 0.0), Vec3::ONE);
    // Insert in opposite orders to verify order-independent determinism
    g1.insert("obj_c", b3);
    g1.insert("obj_a", b1);
    g1.insert("obj_b", b2);
    g2.insert("obj_b", b2);
    g2.insert("obj_c", b3);
    g2.insert("obj_a", b1);
    let q_sphere = BoundingSphere::new(Vec3::ZERO, 2.0);
    let ray = Ray {
        origin: Vec3::new(-5.0, 0.0, 0.0),
        direction: Vec3::X,
    };
    let det_ok = g1.query_aabb(&b1) == g2.query_aabb(&b1)
        && g1.query_sphere(&q_sphere) == g2.query_sphere(&q_sphere)
        && g1.query_ray(&ray) == g2.query_ray(&ray)
        && ray_intersect_aabb(&ray, &b1).is_some();
    checks.push(SpatialValidationCheck {
        check_id: "4.4.6_deterministic_spatial_queries".into(),
        passed: det_ok,
        detail: "Order-independent SpatialHashGrid AABB, sphere & ray queries match identically."
            .into(),
    });

    let total_checks = checks.len();
    let passed_count = checks.iter().filter(|c| c.passed).count();
    let failed_count = total_checks - passed_count;
    let all_passed = failed_count == 0;
    let summary =
        format!("Spatial validation complete: {passed_count}/{total_checks} checks passed.");

    SpatialValidationReport {
        total_checks,
        passed_count,
        failed_count,
        all_passed,
        checks,
        summary,
    }
}
