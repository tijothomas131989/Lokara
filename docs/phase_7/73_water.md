# Phase 7.3 — Water, River, Waterfall & Flow Animation

## Scope Completed (All 9 Sub-Items)

1. **River path representation (`RiverPath`, `RiverWaypoint`)** — Deterministic sinuous centerline across the valley chunk storing position, tangent, width, flow speed (`m/s`), and waterfall drop zone flags.
2. **Riverbed generation (`sample_valley_with_riverbed`)** — Smooth U-channel carved beneath the water surface elevation with flanking canyon ridges and submerged wet sand vs dry bank gravel coloring.
3. **Water surface mesh** — Curved multi-column river ribbon following the carved valley path with depth-tinted water colors and shoreline foam.
4. **Waterfall geometry** — Parabolic shelf drop connecting the upper highland stream to the widened plunge pool with high-intensity cascade foam.
5. **Water material (`WaterMaterialBaseline`)** — Physical baseline parameters (`shallow_rgb`, `deep_rgb`, `foam_rgb`, `ior = 1.333`, `roughness = 0.08`, `opacity = 0.82`, `fresnel_strength = 0.72`).
6. **Flow direction metadata** — Per-waypoint normalized downhill flow vector (`flow_dir`) and flow speed (`mean_flow_speed_mps`).
7. **Terrain-water intersection checks (`TerrainWaterIntersectionReport`)** — Audits every river vertex against carved riverbed elevation (`submerged_bed_samples`, `dry_floating_samples`, `min_depth_m`, `max_depth_m`, `intersected_cleanly`).
8. **Simplified flow animation** — Travelling sinusoidal ripple height & streak foam phase (`flow_phase`) toggled live via `Animate Flow` (`140ms` step timer cleanly stopped when paused or disposed).
9. **Flooding / water-level approximation** — Adjustable `water_level_offset_m` (`-0.8m` to `+3.2m`) widening the river corridor and raising plunge-pool water depth live in the 3D viewport.

## Cross-Platform Real-Time Experience

- **Rust C-ABI FFI (`lokara_bridge`)**:
  - `lokara_get_water_system_spec`
  - `lokara_generate_water_system_preview`
- **Android Phone (`LokaraFilamentViewportPlugin.kt`)**: Uploads the carved riverbed valley + river ribbon + waterfall cascade mesh directly to the native GLES3 `SurfaceTexture`.
- **Laptop / Desktop / Web (`LokaraSoftware3dPainter`)**: Matching pure-Dart `generateWaterSystem73Preview(...)` + live **River, Waterfall & Flow Animation (7.3)** card (`River & Waterfall (7.3)`, `Animate Flow`, `Back to Terrain`, `Water Level / Flood Offset` slider, and drop/flow/depth/bed telemetry).

## Verification

- Rust unit test: `water::tests::phase_7_3_river_waterfall_intersection_and_flooding_work`
- Rust FFI integration assertions: `c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose`
- Flutter unit & widget tests: `Phase 7.3 WaterSystemSpec parses Rust FFI payload accurately` and `Phase 7.3 WorldEditor switches to River & Waterfall and shows live flow telemetry`
