# Phase 2.2 — Project Structure, Versioned Contracts & Cache vs Source Separation

**Stage:** Phase 2 (`2.2 Project structure`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Enforce a deterministic, self-contained per-project folder layout, validate stable scene object IDs and relative asset paths, explicitly separate Source Data from Regenerable Cache, and define non-destructive schema migration rules.

---

## Standard On-Disk Project Layout

```text
<ProjectId>/
  project.json
  project.sha256
  story/
    brief.json
    story_plan.json
  world/
    world.json
    regions/
    scene_graph.json
  characters/
  animation/
  camera/
    shots.json
    timeline.json
  materials/
  references/
  generated/
  exports/
  history/
```

---

## Sub-System Coverage (`2.2.1`–`2.2.9`)

- **`2.2.1` Project Manifest:** `ProjectManifest` (`project.json` + SHA-256 sidecar) synced cleanly with `StoryBriefFile`, `WorldMetadataFile`, and `CameraShotsFile`.
- **`2.2.2` Stable Object IDs:** `validate_stable_object_id` and `verify_unique_object_ids` enforce `[A-Za-z0-9_-]` (`1..=64` chars, strictly unique) across every `SceneGraph` node.
- **`2.2.3` Schema Version:** Explicit `CURRENT_PROJECT_SCHEMA_VERSION` and `CURRENT_ARTIFACT_SCHEMA_VERSION` stamped on `project.json`, `story/brief.json`, `story_plan.json`, `world.json`, `camera/shots.json`, and `camera/timeline.json`.
- **`2.2.4` Project Revision:** Monotonic `revision: u64` incremented across renames, archiving, and edits.
- **`2.2.5` Deterministic Seed Storage:** `deterministic_seed: u64` stored in `project.json`, `story/story_plan.json`, and `world/world.json`.
- **`2.2.6` Generator & Engine Version Metadata:** `generator_version` and `engine_version` preserved in `project.json`, `story_plan.json`, and `world.json`, with `generator_id` per `SceneNode`.
- **`2.2.7` Relative Asset Paths:** `RelativeAssetRef` + `validate_project_relative_asset` reject absolute paths and `..` traversal while classifying every relative asset path cleanly.
- **`2.2.8` Cache vs Source-Data Distinction:** `DataClassification` (`SourceData`, `RegenerableCache`, `UserExport`, `RecoverySnapshot`) tracks exact byte totals and enables `lokara_clear_project_cache` to purge `generated/` safely without touching `story/`, `world/`, `camera/`, or `references/`.
- **`2.2.9` Migration Policy:** `ProjectMigrationPolicy::v1()` forbids silent opening of newer schemas (`schema_version > 1`), requires pre-migration `.bak` snapshots, and repairs legacy folders via non-destructive additive scaffolding (`FileProjectRepository::scaffold_project_structure`).

---

## Phase 2.2 Verification Checklist
- [x] `2.2.1` Define project manifest (`project.json` + sidecar SHA-256).
- [x] `2.2.2` Define stable object IDs (`validate_stable_object_id` + `verify_unique_object_ids`).
- [x] `2.2.3` Define schema version (`schema_version` across manifest and sub-files).
- [x] `2.2.4` Define project revision (`revision: u64`).
- [x] `2.2.5` Define deterministic seed storage (`deterministic_seed` across manifest/world/story).
- [x] `2.2.6` Define generator version metadata (`generator_version`, `engine_version`, `generator_id`).
- [x] `2.2.7` Define relative asset paths (`RelativeAssetRef` + traversal guards).
- [x] `2.2.8` Define cache versus source-data distinction (`DataClassification` + `lokara_clear_project_cache`).
- [x] `2.2.9` Define migration policy (`ProjectMigrationPolicy::v1` + non-destructive folder scaffolding).
