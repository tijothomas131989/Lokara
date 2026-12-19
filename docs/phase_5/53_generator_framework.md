# Phase 5.3 — Procedural Generator Framework

**Status:** `DONE`  
**Primary Sources:**
- [generator.rs](../../lokara_core/crates/lokara_domain/src/geometry/generator.rs)
- [mod.rs](../../lokara_core/crates/lokara_domain/src/geometry/mod.rs)

## Implemented Sub-Items (`5.3.1`–`5.3.10`)

1. **Generator interface (`5.3.1`):** `ProceduralMeshGenerator` trait (`descriptor`, `estimate_memory`, `generate_mesh`).
2. **Parameter schema (`5.3.2`):** `GeneratorParamSchema` (`Float`/`Integer`, unit, default, min, max, description).
3. **Range validation (`5.3.3`):** `GeneratorParams::normalize_and_validate()` rejecting unknown keys, non-finite values, non-integers for integer fields, and out-of-range scalars.
4. **Deterministic seed input (`5.3.4`):** `GeneratorSeed { seed, stream_salt }` with `splitmix64` `derive_sub_seed()` and canonical `build_generator_cache_key()`.
5. **Output metadata (`5.3.5`):** `GeneratorOutput` bundling `MeshBuffer`, `MeshMetadata`, `cache_key`, `cache_hit`, `memory_estimate`, and `generation_us`.
6. **Cancellation support (`5.3.6`):** Cooperative `GeneratorCancelToken(Arc<AtomicBool>)` checked before & between generation stages.
7. **Progress events (`5.3.7`):** `GeneratorProgress { generator_id, stage, fraction, message }` emitted via callback.
8. **Memory estimates (`5.3.8`):** Pre-flight `GeneratorMemoryEstimate::from_counts()` enforced against `GeneratorContext::max_peak_bytes` (32 MiB mobile default).
9. **Built-in registry (`5.3.9`):** `GeneratorRegistry::with_builtins()` registering all 6 built-in generators (`primitive.cube.v1`, `primitive.sphere.v1`, `primitive.plane.v1`, `primitive.cylinder.v1`, `primitive.cone.v1`, `terrain.grid.v1`).
10. **Safe bounded cache (`5.3.10`):** `SafeGeneratorCache` validating meshes before insertion and enforcing both entry-count and byte-budget LRU eviction.

## Cross-Layer Wiring

- **Rust Bridge & C-ABI (`lokara_bridge`):** `LokaraRuntimeFacade::get_generator_framework_spec()` and `lokara_get_generator_framework_spec()`.
- **Flutter UI (`lokara_ui`):** `LokaraGeneratorFrameworkSpec`, `LokaraStudioController.generatorFrameworkSpec`, displayed inside **Settings → Inspect Mesh Representation (5.1)** modal sheet.
