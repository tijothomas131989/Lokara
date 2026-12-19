# Phase 7.6 — World Streaming

## Scope Completed (All 8 Sub-Items — Completes Phase 7!)

1. **Chunk manager (`WorldChunkManager`)** — Tracks cached chunks in a deterministic `BTreeMap<(i32, i32), StreamedChunkEntry>` with access ticks and byte estimates.
2. **Visible chunk selection** — Evaluates active square window centered on camera chunk `(center_cx, center_cz)` scaled by `MemoryPressureLevel`.
3. **Background chunk generation (`GenerationQueueItem`)** — Emits missing chunks ordered for async generation without blocking the UI thread.
4. **Chunk unload policy** — Evicts chunks outside `view_radius_chunks + 1` automatically when panning away.
5. **LOD transitions (`ChunkLodTier`)** — Smooth Chebyshev ring transitions (`Lod0Near` 8×8, `Lod1Mid` 5×5, `Lod2Far` 3×3) tinted distinctly in preview mode so users can verify live LOD downgrades.
6. **Bounded cache** — Hard `max_cached_chunks` cap (`25` Normal / `13` Elevated / `9` Critical) with LRU + distance eviction.
7. **Camera-distance priority** — Generation queue sorted ascending by Euclidean distance from camera focus.
8. **Memory-pressure response (`MemoryPressureLevel`)** — `Normal`, `Elevated`, and `Critical` (`Low RAM Trim`) dynamically trim outer rings and downgrade LOD1 chunks to LOD2.

## Cross-Platform Real-Time Experience

- **Rust C-ABI FFI (`lokara_bridge`)**:
  - `lokara_get_world_streaming_spec`
  - `lokara_generate_world_streaming_preview`
- **Android Phone (`LokaraFilamentViewportPlugin.kt`)**: Streams the prioritized multi-chunk LOD world directly to GLES3 `SurfaceTexture`.
- **Laptop / Desktop / Web (`LokaraSoftware3dPainter`)**: Matching pure-Dart `generateWorldStreaming76Preview(...)` + live **World Streaming & Memory Pressure (7.6)** card (`World Stream (7.6)`, `Normal RAM` / `Elevated` / `Low RAM Trim`, `Pan N/S/W/E/Center`, and live chunk/LOD/KB telemetry).

## Verification

- Rust unit test: `streaming::tests::phase_7_6_streaming_manager_prioritizes_unloads_and_responds_to_pressure`
- Rust FFI integration assertions: `c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose`
- Flutter unit & widget tests: `Phase 7.6 WorldStreamingSpec parses Rust FFI payload accurately` and `Phase 7.6 WorldEditor streams chunks and trims cache under Low RAM Trim`
