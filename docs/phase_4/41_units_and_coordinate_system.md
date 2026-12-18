# Phase 4.1 — Units and Coordinate System

**Status:** `DONE`  
**Core Entrypoints:** `lokara_domain::math::units::{Metres, Seconds, Radians, CoordinateHandedness, CoordinateSpace, SpatialPoint, FloatingPointPrecisionPolicy, SpatialCoordinateSpec, verify_canonical_basis, local_to_world_point, world_to_local_point, y_up_to_z_up, z_up_to_y_up, right_handed_to_left_handed_z, requires_floating_origin_shift, validate_world_position}`, `lokara_get_spatial_coordinate_spec` FFI, `SettingsScreen` Spatial & Units modal

## Implemented Sub-Items (`4.1.1`–`4.1.8`)

| Sub-Item | Implementation |
| :--- | :--- |
| **4.1.1** Metres as world distance unit | `WORLD_DISTANCE_UNIT = "metres"` + strongly typed `Metres(f32)` rejecting non-finite values. |
| **4.1.2** Seconds as time unit | `WORLD_TIME_UNIT = "seconds"` + strongly typed `Seconds(f32)` with frame-rate conversions (`to_frames` / `from_frames`). |
| **4.1.3** Radians internally for angular calculations | `WORLD_ANGLE_UNIT = "radians"` + strongly typed `Radians(f32)` with `wrap_pi` / `wrap_tau` and boundary `to_degrees` / `from_degrees`. |
| **4.1.4** Coordinate handedness | `CoordinateHandedness::{RightHanded, LeftHanded}` with canonical `WORLD_HANDEDNESS = "right_handed"`. |
| **4.1.5** Up and forward axes | `+X` Right, `+Y` Up, `-Z` Forward verified algebraically by `verify_canonical_basis()` (`right × up · forward == -1`). |
| **4.1.6** Local and world spaces | `CoordinateSpace::{Local, World}`, `SpatialPoint`, `local_to_world_point`/`world_to_local_point` (guards singular matrices), and `local_to_world_direction`/`world_to_local_direction`. |
| **4.1.7** Conversion functions | `m <-> cm <-> mm <-> km`, `s <-> ms <-> frames(fps)`, `rad <-> deg`, `y_up_to_z_up` / `z_up_to_y_up` (Blender/STL/3MF), and `right_handed_to_left_handed_z`. |
| **4.1.8** Floating-point precision policy | `FloatingPointPrecisionPolicy` (`f32` runtime, `f64` accumulation, `POSITION_EPSILON_M = 1e-4`, `ANGLE_EPSILON_RAD = 1e-5`, `TIME_EPSILON_S = 1e-6`, `NORMAL_EPSILON = 1e-6`, `FLOATING_ORIGIN_SHIFT_THRESHOLD_M = 10_000.0`, `MAX_SAFE_WORLD_COORD_M = 100_000.0`). |
