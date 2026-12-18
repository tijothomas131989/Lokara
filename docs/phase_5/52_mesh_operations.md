# Phase 5.2 — Procedural Mesh Operations

**Status:** `DONE`  
**Primary Sources:**
- [operations.rs](../../lokara_core/crates/lokara_domain/src/geometry/operations.rs)
- [mod.rs](../../lokara_core/crates/lokara_domain/src/geometry/mod.rs)

## Implemented Sub-Items (`5.2.1`–`5.2.12`)

1. **Primitives (`5.2.1`–`5.2.5`):** `generate_cube`, `generate_uv_sphere`, `generate_plane`, `generate_cylinder`, `generate_cone`.
2. **Terrain grid (`5.2.6`):** Pure-domain deterministic `generate_terrain_grid()` with layered trigonometric octaves and unit normals.
3. **Recalculate normals (`5.2.7`):** Area-weighted `MeshBuffer::recalculate_normals()`.
4. **Subdivide mesh (`5.2.8`):** Deterministic 1-to-4 midpoint subdivision (`subdivide_mesh()`) using `BTreeMap` edge midpoint caching while preserving material slots & submeshes.
5. **Simplify mesh (`5.2.9`):** Deterministic uniform 3D spatial vertex-clustering simplification (`simplify_mesh_cluster()`) culling degenerate faces.
6. **Merge compatible meshes (`5.2.10`):** `merge_compatible_meshes()` checking topology & tangent compatibility and deduplicating `MaterialSlot` descriptors + shifting `SubmeshRange` offsets.
7. **Split by material or region (`5.2.11`):** `split_mesh_by_material()` and triangle-centroid `Aabb` `split_mesh_by_region()` outputting compacted `MeshBuffer`s.
8. **Index & degenerate validation (`5.2.12`):** `validate_indices_and_degenerates()` returning `MeshIndexValidationReport` (OOB indices, degenerate index tris, zero-area tris, duplicate tris, unused vertices).

## Cross-Layer Wiring

- **Rust Bridge & C-ABI (`lokara_bridge`):** `LokaraRuntimeFacade::get_mesh_operations_spec()` and `lokara_get_mesh_operations_spec()`.
- **Flutter UI (`lokara_ui`):** `LokaraMeshOperationsSpec`, `LokaraStudioController.meshOperationsSpec`, displayed inside **Settings → Inspect Mesh Representation (5.1)** modal sheet.
