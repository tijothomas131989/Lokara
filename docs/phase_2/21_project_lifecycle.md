# Phase 2.1 — Project Lifecycle, Health Detection & Recovery

**Stage:** Phase 2 (`2.1 Project lifecycle`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Make local offline-first LOKARA projects completely reliable across creation, opening, renaming, duplicating, archiving, confirmed deletion, storage tracking, unsupported version detection, and atomic `.bak` / deterministic seed recovery before deeper world-generation workflows run on top.

---

## Sub-System Coverage (`2.1.1`–`2.1.10`)

- **`2.1.1` Create Project:**
  - `lokara_create_project_with_tier` persists `project.json` (with chosen `QualityTier`), `project.sha256`, initial `world/scene_graph.json`, and seeds default `mountain_valley_01` once via `projects/.seeded` marker.
- **`2.1.2` Open Project:**
  - `lokara_open_project` loads and validates manifest + `SceneGraph`, updates `last_opened_utc` atomically, submits scene geometry to `FilamentRendererAdapter`, and surfaces typed errors if unsupported or corrupted.
- **`2.1.3` Rename Project:**
  - `ProjectManifest::rename` validates non-empty titles (`1..=120` chars), increments `revision`, and saves atomically (`lokara_rename_project` + AlertDialog in `ProjectsHomeScreen`).
- **`2.1.4` Duplicate Project:**
  - `ProjectManifest::duplicate_as` + `FileProjectRepository::duplicate_project_files` clones manifest and `SceneGraph` into a new validated `project_id` with `revision = 1` and `archived = false` (`lokara_duplicate_project`).
- **`2.1.5` Archive Project:**
  - `lokara_set_project_archived` toggles `archived: bool` atomically while `ProjectsHomeScreen` filters active worlds by default with a `Show Archived` `FilterChip`.
- **`2.1.6` Delete with Confirmation:**
  - `ProjectsHomeScreen` gates `lokara_delete_project` behind `LokaraConfirmDialog(destructive: true)` displaying exact folder size and safely switches `activeProjectId` if active project was deleted.
- **`2.1.7` Show Last-Opened Time:**
  - `LokaraProjectSummary.formattedLastOpened` displays UTC last-opened timestamps on both the active Folio hero card and each project card.
- **`2.1.8` Show Storage Use:**
  - `FileProjectRepository::compute_storage_bytes` recursively sums real project directory disk usage (`B` / `KB` / `MB`) and exposes `storage_bytes` in `ProjectInventoryItem` + Flutter UI.
- **`2.1.9` Detect Unsupported Project Versions:**
  - `FileProjectRepository::peek_schema_version` checks `schema_version` before fallback so newer schema versions (`schema_version > 1` or `0`) report `ProjectHealthStatus::UnsupportedVersion` (`ERR_UNSUPPORTED_PROJECT_VERSION`) rather than silently downgrading or restoring `.bak`.
- **`2.1.10` Create Project Recovery Flow:**
  - `FileProjectRepository::recover_project` (`lokara_recover_project`) restores damaged manifests from `history/project.json.bak`, repairs missing `scene_graph.json` from backup or deterministic seed generation, and surfaces a one-tap **Recover Project** button in `ProjectsHomeScreen`.

---

## Phase 2.1 Verification Checklist
- [x] `2.1.1` Create project (`lokara_create_project_with_tier` + `CreateStudioScreen`).
- [x] `2.1.2` Open project (`lokara_open_project` + updates `last_opened_utc`).
- [x] `2.1.3` Rename project (`lokara_rename_project` + `ProjectsHomeScreen` dialog).
- [x] `2.1.4` Duplicate project (`lokara_duplicate_project` + card menu).
- [x] `2.1.5` Archive project (`lokara_set_project_archived` + `Show Archived` filter chip).
- [x] `2.1.6` Delete with confirmation (`LokaraConfirmDialog` + `lokara_delete_project`).
- [x] `2.1.7` Show last-opened time (`formattedLastOpened` pills & cards).
- [x] `2.1.8` Show storage use (`compute_storage_bytes` + `formattedStorageSize`).
- [x] `2.1.9` Detect unsupported project versions (`ERR_UNSUPPORTED_PROJECT_VERSION` + warning card).
- [x] `2.1.10` Create project recovery flow (`lokara_recover_project` + **Recover Project** action).
