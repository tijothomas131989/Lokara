# Phase 5.4 — Geometry Performance & Seed Reproducibility

**Status:** `DONE`  
**Phase Milestone:** Completes **Phase 5 — Procedural Geometry Core** (`5.1`–`5.4`).  
**Primary Source:** [performance.rs](../../lokara_core/crates/lokara_domain/src/geometry/performance.rs)

## Implemented Sub-Items (`5.4.1`–`5.4.5`)

1. **Batch repeated geometry (`5.4.1`):** `batch_repeated_geometry()` transforms repeated placements (`MeshInstanceItem`) into a single `StaticBatchGroup` draw-call mesh with inverse-transpose normalized normals.
2. **Prototype GPU instancing (`5.4.2`):** `build_gpu_instance_batch()` packs compact `80 B/instance` buffers (`Mat4` + RGBA tint) while keeping only one prototype mesh in VRAM and reporting `memory_savings_ratio`.
3. **Mesh LOD generation (`5.4.3`):** `generate_mesh_lod_chain()` generates `LOD0` + monotonically simplified `LOD1..N` levels using `simplify_mesh_cluster()` with doubling cell sizes and screen-coverage thresholds.
4. **Mesh cache limits (`5.4.4`):** `MeshCacheLimits::for_available_ram_mb()` selects bounded `SafeGeneratorCache` capacities (`low_ram`: 32 entries / 16 MiB, `balanced`: 96 / 48 MiB, `high_ram`: 192 / 96 MiB).
5. **Generation time & peak memory benchmark (`5.4.5`):** `run_geometry_performance_benchmark()` measures elapsed microseconds, estimates peak bytes, exercises batching + instancing + 3-level LODs, and regenerates terrain from the same seed to verify `reproducible_from_seed == true`.

## Cross-Layer Wiring

- **Rust Bridge & C-ABI (`lokara_bridge`):** `LokaraRuntimeFacade::run_geometry_perf_benchmark()` and `lokara_run_geometry_perf_benchmark(seed)`.
- **Flutter UI (`lokara_ui`):** `LokaraGeometryPerfReport`, `LokaraStudioController.runGeometryPerfBenchmark()`, and live `_GeometryPerfCard` inside **Settings → Inspect Mesh Representation (5.1)**.
