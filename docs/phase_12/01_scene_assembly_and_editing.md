# Phase 12 — Scene Assembly, Editing, Local Regeneration & World Inspection

**Status:** `DONE_VERIFIED` (Rust `SceneEditor`, provenance/region regen, atomic undo/redo & C-ABI FFI) / `PARTIALLY_IMPLEMENTED` (interactive per-node Flutter gizmo binding) / `IMPLEMENTED_NOT_VERIFIED` (physical Android device verification)

## Implemented Sub-Phases

### 12.1 Scene Graph (`lokara_engine::scene_editing::SceneEditor`)
- **Stable object identity:** Preserves `object_id` across edits, regeneration, and undo/redo; allocates unique IDs (`group_###`, `dup_###`) with collision checking.
- **Hierarchy & grouping:** Cycle-safe `reparent(object_id, new_parent_id)` (rejects self-parenting and ancestor cycles), `group_objects`, and subtree `select_hierarchy`.
- **Editing controls:** `set_transform` (rejects non-finite transforms), `set_visibility`, `set_locked` (blocks rename/delete/transform/reparent/regen when locked), `rename_object`, `duplicate_object`, `delete_object` (cleanly detaches direct children), and case-insensitive `search_objects`.
- **Bounded atomic undo/redo:** 32-step `undo_stack` / `redo_stack` snapshotting both `SceneGraph` and `BTreeMap<String, GeneratorProvenance>` so undoing edits or local regenerations restores mesh data, hierarchy, and `local_seed`/dependency metadata together.

### 12.2 Local Regeneration
- **Provenance & dependencies:** Tracks `GeneratorProvenance` (`object_id`, `generator_id`, `local_seed`, `region_id`, `depends_on`) and resolves transitive dependents via `downstream_dependents`.
- **Single-object regeneration:** Non-destructive `preview_regenerate_object` (reports `affected_ids`, `downstream_invalidated_ids`, `preserved_unrelated_ids`, vertex counts before/after) and undoable `commit_regenerate_object`.
- **Region/chunk-scoped regeneration:** `assign_region`, `preview_regenerate_region`, and `commit_regenerate_region` regenerate only unlocked nodes in the targeted region/chunk while preserving every node in other regions byte-for-byte.

### 12.3 World Inspection
- `InspectionOverlayConfig` flags: `camera_mode_free_fly`, `show_terrain_seams`, `show_collision_shapes`, `show_lighting_vectors`, `show_object_scale`, `show_camera_visibility`.
- `inspect_world()` emits `SceneInspectionReport` with node counts (`total_nodes`, `visible_nodes`, `locked_nodes`, `group_nodes`), detected `landmark_ids`, extreme-scale `scale_warnings`, and active overlay configuration.
- `terrain_seams_ok` currently defaults to `true` in `inspect_world()`; full live GPU edge-crack inspection overlay rendering remains queued alongside the live viewport integration.

## FFI & Dart Bridge
- `lokara_get_scene_editing_spec` → `LokaraNativeBridge.tryGetSceneEditingSpec()`
- `lokara_run_scene_edit_acceptance_demo` → `LokaraNativeBridge.tryRunSceneEditAcceptanceDemo(projectId, seed)`
- Diagnostics subsystem `world_engine` updated in `lokara_studio_controller.dart` (preserving all 14 subsystem IDs).

## Verification
- Rust unit tests:
  - `scene_editing::tests::phase_12_acceptance_local_regen_preserves_unrelated_nodes_and_undo_works`
  - `scene_editing::tests::hierarchy_cycle_guard_and_lock_protection_hold`
  - `scene_editing::tests::region_scoped_regeneration_preserves_other_regions_and_reports_downstream`
- FFI integration test:
  - `phase_12_scene_editing_and_local_regen_ffi_work`
- Honesty note: Active Android live viewport continues to render via custom `EGL14`/`GLES30` (`ADR-0002 Rev 2`). Per-node interactive viewport gizmo picking and physical device testing remain pending.
