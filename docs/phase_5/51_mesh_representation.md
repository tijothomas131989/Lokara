# Phase 5.1 — Mesh Representation

**Status:** `DONE`  
**Primary Sources:**
- [representation.rs](../../lokara_core/crates/lokara_domain/src/geometry/representation.rs)
- [mod.rs](../../lokara_core/crates/lokara_domain/src/geometry/mod.rs)

## Implemented Sub-Items (`5.1.1`–`5.1.10`)

1. **Vertex data structure (`5.1.1`):** `Vertex { position: [f32; 3], normal: [f32; 3], uv: [f32; 2] }` (32-byte tightly packed base stride, metres, local space).
2. **Index buffer structure (`5.1.2`):** `IndexBuffer` with `IndexFormat::U16` (<= 65,535 vertices) / `IndexFormat::U32`, `as_u16_if_fits()`, and `byte_size()`.
3. **Triangle topology (`5.1.3`):** `TriangleTopology::TriangleList` (CCW outward) and `TriangleTopology::TriangleStrip` with alternating-winding `decode_triangles()`.
4. **Normals (`5.1.4`):** Area-weighted unit vertex normals via `recalculate_normals()`.
5. **Tangents where required (`5.1.5`):** Optional `tangents: Vec<[f32; 4]>` attribute stream computed via Lengyel Gram-Schmidt orthogonalization (`compute_mesh_tangents()`) with bitangent handedness `w ∈ {-1.0, +1.0}`.
6. **UV coordinates (`5.1.6`):** Primary UV0 channel validated with `compute_uv_bounds()` (`UvBounds { min_u, min_v, max_u, max_v, is_unit_range }`).
7. **Material slots (`5.1.7`):** `MaterialSlot` descriptors and contiguous `SubmeshRange { material_slot_index, index_offset, index_count }` slices.
8. **Local transforms (`5.1.8`):** `local_transform: Transform` in canonical right-handed `+Y` up / `-Z` forward local space.
9. **Bounding volumes (`5.1.9`):** `MeshBounds { aabb: Aabb, sphere: BoundingSphere }` reusing Phase 4.3 spatial primitives.
10. **Mesh metadata & generator ID (`5.1.10`):** `MeshMetadata` (`mesh_id`, `label`, `generator_id`, `generator_version`, `seed`, topology/index format, attribute flags, `estimated_gpu_bytes`, `coordinate_space`, `bounds`).

## Cross-Layer Wiring

- **Rust Bridge & C-ABI (`lokara_bridge`):** `LokaraRuntimeFacade::get_mesh_representation_spec()` and `lokara_get_mesh_representation_spec()`.
- **Flutter UI (`lokara_ui`):** `LokaraMeshRepresentationSpec`, `LokaraStudioController.meshRepresentationSpec`, and **Settings → Inspect Mesh Representation (5.1)** modal sheet.
- **Validation:** `MeshBuffer::validate_representation()` checks vertex finiteness, tangent alignment, triangle-list divisibility, index bounds, and submesh/material-slot ranges (`MeshRepresentationError`).
