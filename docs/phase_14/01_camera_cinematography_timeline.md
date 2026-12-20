# Phase 14 — Camera, Cinematography and Timeline

**Status:** `DONE_VERIFIED` (Rust Engine, C-ABI FFI, Dart Bridge & Acceptance Tests) / `PARTIALLY_IMPLEMENTED` (Live hardware bokeh DoF pass deferred to Filament/offline path-tracers)

## Implemented Sub-Phases

### 14.1 Camera (`lokara_engine::cinematography`)
- 35mm full-frame focal length ↔ vertical FOV mapping (`focal_length_to_vfov_deg`, `vfov_deg_to_focal_length_mm`).
- `CameraOptics` (near/far clipping planes, DoF metadata for 50mm+ telephoto lenses), `CameraRigMode` (`Orbit`, `Free`, `Follow`, `SplinePath`), uniform Catmull-Rom 3D spline paths (`eval_catmull_rom_spline`), optional deterministic camera shake (`CameraShakeConfig`), and `CAM-001` terrain ground-clearance collision guard (`resolve_camera_terrain_collision`).

### 14.2 Shot Management
- `DirectorShot` extending existing `CameraShot` with `name`, `camera_id`, `rig_mode`, `subject_target_id`, `ShotPurpose`, `TransitionType`, optics, shake, and `continuity_tags`.

### 14.3 Timeline
- `CinematicTimeline`: `fps`, `timebase_hz`, `Camera`/`Animation`/`Audio`/`Event` tracks, `TimelineClip`, `TimelineKeyframe`, `EventMarker`, `move_clip`, `trim_clip`, `upsert_keyframe`, bounded 32-step undo/redo, and `selective_shot_rerender_range`.
- Acceptance sequence (`run_cinematography_acceptance_demo`): Establishing (`24mm`), Tracking (`35mm`), and Close-Up (`85mm`) shots across the same persistent world.

## FFI & Dart Bridge
- `lokara_get_cinematography_spec` → `LokaraNativeBridge.tryGetCinematographySpec()`
- `lokara_run_cinematography_demo` → `LokaraNativeBridge.tryRunCinematographyDemo(seed)`
