# Phase 7.5 — Architecture and Props

## Scope Completed (All 8 Sub-Items)

1. **Parametric building blocks (`BuildingParams`, `MeshSink`)** — Configurable width, depth, wall height, roof pitch, floor count (`1–3`), and palette tokens.
2. **Walls and roofs** — Stone foundation plinth, corner trim pilasters, timber/stone walls, pitched gable roofs (`AlpineCabin`, `BridgeOutpost`), and pyramid tower roofs (`StoneWatchtower`).
3. **Doors and windows** — Framed front doorway and per-floor mullioned glowing windows on front and bridge-facing walls.
4. **Bridges and paths** — 7-segment arched timber stream bridge with side railings spanning the carved water channel plus stepping-stone footpath connecting doorway to far bank.
5. **Simple furniture and props** — Grounded courtyard table, bench, stacked cargo crates, and glowing lantern post.
6. **Object placement constraints (`PlacementConstraintReport`)** — Verifies ground snapping (`all_grounded`) and pairwise footprint non-overlap (`overlap_violations == 0`, `constraints_passed`).
7. **Stable object IDs (`PlacedArchObject::object_id`)** — Deterministic IDs derived from `(seed, preset, role, index)` with FNV-1a checksum (`stable_ids_checksum_hex`).
8. **Reusable generator presets (`ArchitecturePreset`)** — `AlpineCabin`, `StoneWatchtower`, and `BridgeOutpost`.

## Cross-Platform Real-Time Experience

- **Rust C-ABI FFI (`lokara_bridge`)**:
  - `lokara_get_architecture_system_spec`
  - `lokara_generate_architecture_preview`
- **Android Phone (`LokaraFilamentViewportPlugin.kt`)**: Uploads the Rust terrain pad, stream, building, arched bridge, stepping stones, and courtyard props mesh directly to GLES3 `SurfaceTexture`.
- **Laptop / Desktop / Web (`LokaraSoftware3dPainter`)**: Matching pure-Dart `generateArchitecture75Preview(...)` + live **Architecture, Bridge & Props (7.5)** card (`Architecture (7.5)`, `Alpine Cabin` / `Watchtower` / `Bridge Outpost`, `Floors 1–3` slider, and constraint/stable-ID readout).

## Verification

- Rust unit test: `architecture::tests::phase_7_5_architecture_presets_constraints_and_stable_ids_verify`
- Rust FFI integration assertions: `c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose`
- Flutter unit & widget tests: `Phase 7.5 ArchitectureSystemSpec parses Rust FFI payload accurately` and `Phase 7.5 WorldEditor switches to Watchtower architecture and verifies constraints`
