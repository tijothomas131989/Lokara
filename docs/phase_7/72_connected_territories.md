# Phase 7.2 — Connected Territories

## Scope Completed (All 8 Sub-Items)

1. **Territory metadata (`TerritoryMetadata`, `TerritoryBiome`)** — Stable `territory_id`, display name, biome (`AlpineRidge`, `CanyonTerrace`, `ForestValley`, `MeadowBasin`), chunk coordinates, world bounds, and neighbor adjacency list.
2. **Biome boundaries (`biome_blend_weights_2x2`)** — Smoothstep bilinear weight transition across configurable `blend_width_m` (`2.0–12.0m`) between neighboring biomes.
3. **Blend adjacent terrain heights (`sample_connected_2x2_point`)** — Evaluates each biome's Phase 7.1 `TerrainProfileConfig` weighted smoothly near shared boundaries so mountain ridges, terraced canyons, rolling forests, and meadow basins meet organically.
4. **Blend materials across boundaries** — Cross-blends biome tint multipliers (`AlpineRidge` cool slate/snow, `CanyonTerrace` terracotta sandstone, `ForestValley` emerald pine, `MeadowBasin` sunlit meadow) over Phase 7.1 elevation+slope material splats.
5. **Preserve shared edge samples (`SharedEdgeSamples`)** — Captures shared height strips along all 4 internal borders (`east_west` and `north_south`).
6. **Validate no visible cracks (`TerritoryStitchReport`)** — Audits all 4 internal borders of the 2×2 patch (`seams_checked = 4`, `neighbor_links = 8`, `max_crack_error_m = 0.000m`, `zero_cracks = true`).
7. **Support neighbouring chunks (`build_connected_territories_preview`)** — Stitches 4 neighboring biome chunks into one continuous world-space mesh uploaded identically to Android GLES3 and desktop/web software rasterizer.
8. **Save territory identity (`TerritoryIdentityRecord`)** — Schema-versioned identity record with deterministic FNV-1a 64-bit checksum hex string (`identity_checksum_hex`) and full neighbor links.

## Cross-Platform Real-Time Experience

- **Rust C-ABI FFI (`lokara_bridge`)**:
  - `lokara_get_connected_territories_spec`
  - `lokara_generate_connected_territories_preview`
- **Android Phone (`LokaraFilamentViewportPlugin.kt`)**: Uploads the stitched 2×2 Rust mesh & blended biome colors directly to GLES3 `SurfaceTexture`; `setShowChunkSeam(true, isMultiTerritory = true)` highlights the internal `+` shared boundary cross-hair across all 4 biomes.
- **Laptop / Desktop / Web (`LokaraSoftware3dPainter`)**: Matching pure-Dart `generateConnectedTerritories72Preview(...)` + live **Connected Territories (7.2)** controls card (`Single Chunk (7.1)` / `2×2 Territories (7.2)`, `Biome Blend Width` slider `2.0–12.0m`, `Boundary Lines` toggle, `Save Identity`, and live seam/checksum readout).

## Verification

- Rust unit test: `territories::tests::phase_7_2_connected_territories_blend_and_stitch_with_zero_cracks`
- Rust FFI integration assertions: `c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose`
- Flutter unit & widget tests: `Phase 7.2 ConnectedTerritoriesSpec parses Rust FFI payload accurately` and `Phase 7.2 WorldEditor switches to 2x2 Territories and displays crack-free identity`
