# Phase 8 — Physics and Environmental Simulation

**Status:** `DONE_VERIFIED` (Rust Engine, C-ABI FFI, Dart Bridge & Widget Tests) / `IMPLEMENTED_NOT_VERIFIED` (Physical Android Device)
**Backend:** `lokara_deterministic_fixed_step_v1` (pure Rust, zero new C++ dependencies, Apache-2.0 clean; optional `rapier3d` multi-joint feature deferred per Phase 0.2.9).

## Coordinate & Unit Contract (`ADR-0001`)
- Right-handed `+Y` Up / `-Z` Forward, metres (`m`), seconds (`s`), radians (`rad`), terrestrial gravity `g = -9.80665 m/s²`.

## Implemented Sub-Phases

### 8.1 Rigid-Body Foundation (`lokara_engine::physics`)
- `BodyType` (`Static`, `Kinematic`, `Dynamic`), mass & density calculation.
- `CollisionShape` (`Sphere`, `Box`, `Capsule`, `Heightfield`) with analytical volumes and bounding radii.
- `PhysicsMaterial` (`friction`, `restitution`, `density_kg_m3`).
- `CollisionFilter` bitflag `layer` / `mask` filtering.
- `PhysicsWorld` fixed-timestep accumulator with bounded substeps, terrain heightfield bounce/rolling/friction resolution, pairwise bounding-sphere broadphase/narrowphase separation & impulse response (enabled in `Balanced` and `Advanced`), and automatic sleeping.

### 8.2 Movement & Grounding
- `CharacterCapsule` controller (`step_character_controller`) reusing `TerrainCollisionField` probes.
- Walking, sprinting, jumping, slope-limit blocking (`max_slope_deg`), step-height handling (`max_step_height_m`), AABB obstacle push-out, and world-extent clamping.
- `compute_camera_follow_position` enforcing smooth damping and `CAM-001` ground clearance.

### 8.3 Environmental Effects
- `WindField` (spatial/temporal gusting + height-weighted `sample_vegetation_sway`).
- `PrecipitationSystem` (`Clear`, `Rain`, `Snow`, `Storm`) with bounded particle pools sized per fidelity tier (`64` / `192` / `384`).
- `FogConfig` exponential visibility curve per weather preset.
- `TemperatureField` altitude lapse rate & weather adjustment.
- `sample_water_flow` reusing `lokara_engine::water` river math + `compute_buoyancy_force_y` Archimedes approximation.
- `retrieve_environmental_rules(&RuleRegistry)` safely bridging Phase 3 `WORLD_LOGIC_MASTER.md` rules.

### 8.4 Fidelity, Diagnostics & Honest Approximation Warnings
- `SimulationFidelity` tiers:
  - `Simplified`: `30 Hz`, max `2` substeps, `64` particles, `2.0 ms` budget, body-vs-body disabled for `4 GB` RAM safety.
  - `Balanced`: `60 Hz`, max `4` substeps, `192` particles, `4.0 ms` budget, body-vs-body enabled.
  - `Advanced`: `60 Hz`, max `6` substeps, `384` particles, `6.5 ms` budget, body-vs-body enabled.
- Every `SimulationDiagnostics` payload includes explicit approximation warnings (analytical buoyancy, bounded mobile particles, deferred `rapier3d`).

## FFI & UI Integration
- C-ABI FFI: `lokara_get_physics_system_spec`, `lokara_run_physics_simulation_preview`.
- Dart bridge: `LokaraPhysicsSystemSpec`, `LokaraPhysicsPreviewData`, `LokaraStudioController.tryRunPhysicsSimulationPreview`.
- UI: `Phase8PhysicsPanel` inside `WorldEditorScreen` (20-theme adaptive, zero hardcoded colors).
- Diagnostics Subsystem 7 (`physics_sim`) updated to report live Phase 8 solver availability.

## Known Limitations
- Analytical buoyancy and bounded precipitation are real-time mobile approximations (not CFD/FEA).
- Multi-joint constraints (`hinge`/`ball`/`slider`) are deferred behind the optional `rapier3d` crate feature (`0.2.9`).
- Physical Android thermal/GPU frame-time profiling remains pending on real hardware.
