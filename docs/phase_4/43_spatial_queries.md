# Phase 4.3 — Spatial Queries

**Status:** `DONE`  
**Core Entrypoints:** `lokara_domain::math::queries::*`, `lokara_get_spatial_queries_spec` FFI, `LokaraSpatialQueriesSpec`, `SettingsScreen` Spatial & Units inspector

## Implemented Sub-Items (`4.3.1`–`4.3.9`)

| Sub-Item | Implementation |
| :--- | :--- |
| **4.3.1** Axis-aligned bounding boxes | `Aabb` + `aabb_from_center_half_extents`, `aabb_contains_point`, `aabb_merge`, `aabb_expand_point`, `aabb_surface_area`, `ray_intersect_aabb` (slab method). |
| **4.3.2** Oriented bounding boxes | `Obb` with `axes()`, `contains_point()`, `to_aabb()`, and full 15-axis Separating Axis Theorem `intersects_obb()`. |
| **4.3.3** Bounding spheres | `BoundingSphere` with `from_aabb`, `from_points`, `contains_point`, `intersects_sphere`, `intersects_aabb`, and `intersects_ray`. |
| **4.3.4** Ray-plane intersection | `ray_intersect_plane` returning `RayHit { t, point, normal }`. |
| **4.3.5** Ray-triangle intersection | `ray_intersect_triangle` wrapping Möller–Trumbore returning hit distance, point, and unit normal. |
| **4.3.6** Ground-height query | `query_ground_height_triangles` casting a vertical `-Y` probe ray returning `GroundHeightSample { hit, height_y, normal }`. |
| **4.3.7** Frustum tests | `ViewFrustum::from_view_proj` (Gribb–Hartmann 6-plane extraction) with `contains_point`, `intersects_sphere`, and `intersects_aabb`. |
| **4.3.8** Object overlap tests | `find_overlapping_aabb_pairs` returning deterministically sorted overlapping object ID pairs. |
| **4.3.9** Spatial index prototype | `SpatialHashGrid` (`BTreeMap` / `BTreeSet` deterministic cell grid) with `insert`, `remove`, `clear`, `query_aabb`, `query_sphere`, `query_ray`, and `cell_count`. |
