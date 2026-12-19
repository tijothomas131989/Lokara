# Phase 7.4 — Vegetation and Natural Props

## Scope Completed (All 11 Sub-Items)

1. **Tree generator** — Tapered procedural trunk & layered conical canopy sized by biome `canopy_scale` and per-instance seed jitter.
2. **Branch structure** — Angled secondary branch struts extending from the upper trunk on `LOD0` full-detail trees.
3. **Leaf clusters** — 3-tier (`LOD0`), 2-tier (`LOD1`), and 1-tier (`LOD2`) shaded foliage crowns.
4. **Grass and small plants** — Radiating 3-blade grass tufts grounded across meadow and forest slopes.
5. **Rocks and boulders** — Displaced 5-sided faceted boulders seeded across talus slopes and canyon terraces.
6. **Scatter distribution** — Deterministic jittered grid scatter (`cell_hash`) guaranteeing identical placement from the same seed.
7. **Slope-aware placement** — Rejects trees on steep cliffs (`> max_tree_slope_deg`), grass on sheer faces (`> max_grass_slope_deg`), and falls back to boulders on rocky slopes.
8. **Density maps (`sample_density_map`)** — Two-octave continuous fBm noise driving natural forest clustering and clearings.
9. **Biome-specific generator parameters (`BiomeVegetationParams`)** — `AlpineForest`, `ValleyMeadow`, and `RockyCanyon` presets adjusting tree/grass/rock ratios, slope tolerances, canopy scale, and linear RGB palettes.
10. **Wind response prototype** — Height-weighted sinusoidal sway (`wind_strength`, `wind_phase`) pinning roots/trunks to the ground while bending branches, leaf tiers, and grass blades live (`Animate Wind` toggle).
11. **Instancing and LOD** — Distance-based 3-tier LOD (`Lod0Full`, `Lod1Reduced`, `Lod2Billboard`) batched into 3 instanced draw groups reporting `draw_calls_saved`.

## Cross-Platform Real-Time Experience

- **Rust C-ABI FFI (`lokara_bridge`)**:
  - `lokara_get_vegetation_system_spec`
  - `lokara_generate_vegetation_preview`
- **Android Phone (`LokaraFilamentViewportPlugin.kt`)**: Uploads the Rust terrain + 3D multi-branch forest + grass + boulder mesh directly to GLES3 `SurfaceTexture`.
- **Laptop / Desktop / Web (`LokaraSoftware3dPainter`)**: Matching pure-Dart `generateVegetation74Preview(...)` + live **Vegetation, Props, Wind & LOD (7.4)** card (`Forest & Props (7.4)`, `Animate Wind`, `Alpine Forest` / `Valley Meadow` / `Rocky Canyon`, `Wind Strength` slider, and live instance/LOD/draw-calls-saved telemetry).

## Verification

- Rust unit test: `vegetation::tests::phase_7_4_vegetation_scatter_biomes_wind_and_lod_work`
- Rust FFI integration assertions: `c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose`
- Flutter unit & widget tests: `Phase 7.4 VegetationSystemSpec parses Rust FFI payload accurately` and `Phase 7.4 WorldEditor switches to Forest & Props and shows LOD & draw-call savings`
