# Phase 4.4 — Spatial & Mathematics Validation

**Status:** `DONE`  
**Phase Milestone:** Completes **Phase 4 — Mathematics and Spatial Foundation** (`4.1`–`4.4`).  
**Primary Source:** [validation.rs](../../lokara_core/crates/lokara_domain/src/math/validation.rs)

## Validation Suite Coverage (`run_spatial_validation_suite`)

| Check ID | Scope | Verified Properties |
| :--- | :--- | :--- |
| `4.4.1_vector_and_matrix_ops` | Vector & matrix ops | `Vec2`/`Vec3` dot & cross products, TRS `Mat4` inverse round-trip, singular zero-scale matrix rejection |
| `4.4.2_coordinate_conversions` | Coordinate conversions | Canonical right-handed `+Y` Up / `-Z` Forward basis, `Y-up <-> Z-up`, `RH <-> LH`, and `local <-> world` point round-trips |
| `4.4.3_quaternion_edge_cases` | Quaternion edge cases | Parallel vectors, anti-parallel `180°` alignment, zero-length axis rejection, and antipodal shortest-path `slerp` |
| `4.4.4_large_and_small_world_values` | Extreme world scales | `1 mm` micro-scale allowed, `15 km` triggers floating-origin rebase (`> 10 km`), `120 km` rejected (`> 100 km` safe envelope) |
| `4.4.5_invalid_float_guards` | Non-finite float guards | `NaN`/`±Infinity` rejected by `Metres`, `Seconds`, `Radians`, and `validate_world_position`; `safe_normalize_*` outputs zero / identity without NaN propagation |
| `4.4.6_deterministic_spatial_queries` | Determinism | Opposite insertion orders into `SpatialHashGrid` produce identical `query_aabb`, `query_sphere`, and `query_ray` results |

## Cross-Layer Wiring

- **Rust Domain (`lokara_domain`):** `SpatialValidationCheck`, `SpatialValidationReport`, and `run_spatial_validation_suite()` (zero `unsafe` code).
- **Rust Bridge & C-ABI (`lokara_bridge`):** `LokaraRuntimeFacade::run_spatial_validation_suite()` and `lokara_run_spatial_validation_suite()`.
- **Flutter UI (`lokara_ui`):** `LokaraSpatialValidationCheck`, `LokaraSpatialValidationReport`, `LokaraStudioController.runSpatialValidationSuite()`, and interactive `_SpatialSelfTestCard` inside **Settings → Spatial & Units Spec**.

## Phase 4 Acceptance Check

- All spatial unit and integration tests pass in CI (`rust_and_constitution_checks`, `flutter_ui_checks`).
- All engine systems share the canonical right-handed `+Y` up / `-Z` forward / metres / seconds / radians convention documented in [41_units_and_coordinate_system.md](41_units_and_coordinate_system.md), [42_math_primitives.md](42_math_primitives.md), and [43_spatial_queries.md](43_spatial_queries.md).
