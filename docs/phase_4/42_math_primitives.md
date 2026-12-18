# Phase 4.2 — Math Primitives

**Status:** `DONE`  
**Core Entrypoints:** `lokara_domain::math::primitives::*`, `lokara_get_math_primitives_spec` FFI, `LokaraMathPrimitivesSpec`, `SettingsScreen` Spatial & Units inspector

## Implemented Sub-Items (`4.2.1`–`4.2.11`)

| Sub-Item | Implementation |
| :--- | :--- |
| **4.2.1** Vector2 & Vector3 operations | `vec2_*` / `vec3_*` (`add`, `sub`, `scale`, `component_mul`, `length`, `distance`, `clamp_magnitude`, `vec3_project`, `vec3_reflect`). |
| **4.2.2** Dot & cross products | `vec2_dot`, `vec2_cross_z`, `vec3_dot`, `vec3_cross`. |
| **4.2.3** Normalization & safe zero handling | `safe_normalize_vec2`, `safe_normalize_vec3`, `safe_normalize_quat` (zero/sub-epsilon/NaN return `ZERO` or `IDENTITY`). |
| **4.2.4** Matrix transformations | `mat4_from_trs`, `mat4_look_at_rh`, `mat4_perspective_rh`, `mat4_inverse_safe`, `mat4_transform_point`, `mat4_transform_direction`. |
| **4.2.5** Quaternion rotation | `quat_from_axis_angle_safe`, `quat_between_vectors_safe` (handles parallel & anti-parallel vectors), `quat_slerp_shortest`, `quat_rotate_vec3`. |
| **4.2.6** Euler conversion at UI boundaries only | `EulerUiDegrees` (`YXZ` order) with explicit `ui_euler_deg_to_quat` / `quat_to_ui_euler_deg`. |
| **4.2.7** Transform composition | `compose_transforms`, `inverse_transform_safe`, `interpolate_transforms`. |
| **4.2.8** Interpolation | `lerp_f32`, `inverse_lerp_f32`, `remap_f32`, `smoothstep_f32`, `smootherstep_f32`, `damp_f32`. |
| **4.2.9** Spline utilities | `catmull_rom_vec3`, `catmull_rom_tangent_vec3`, `cubic_bezier_vec3`, `sample_catmull_rom_path`, `polyline_arc_length`. |
| **4.2.10** Easing functions | `EasingCurve` (`Linear`, `EaseInQuad`, `EaseOutQuad`, `EaseInOutQuad`, `EaseInCubic`, `EaseOutCubic`, `EaseInOutCubic`, `EaseOutBack`, `SmoothStep`) + `apply_easing`. |
| **4.2.11** Angle & distance calculations | `angle_between_vec2_rad`, `angle_between_vec3_rad`, `signed_angle_vec3_rad`, `shortest_angle_delta_rad`, `distance_point_to_segment`, `signed_distance_point_to_plane`. |
