# Phase 2.3 — Storage Reliability, Checksums & Crash Recovery

**Stage:** Phase 2 (`2.3 Reliability`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Guarantee atomic saves, pre-commit validation, `.bak` snapshot recovery, SHA-256 verification across manifests and scene graphs, incomplete `.tmp` write detection, storage exhaustion handling, and full Phase 2 acceptance test coverage before advancing to Phase 3.

---

## Sub-System Coverage (`2.3.1`–`2.3.10`)

- **`2.3.1` Atomic File Replacement:** `atomic_write_with_snapshot` writes `<file>.tmp`, calls `file.sync_all()`, snapshots `.bak`, executes atomic `fs::rename`, and syncs the parent directory.
- **`2.3.2` Validate Writes Before Committing:** `ProjectManifest::validate()`, `UiSessionState::validate()`, and empty-payload checks (`bytes.is_empty()`) run strictly before `.tmp` creation.
- **`2.3.3` Recovery Snapshots:** Automatic `history/project.json.bak` and `history/scene_graph.json.bak` backups created prior to atomic replacement.
- **`2.3.4` SHA-256 Checksums:** `project.sha256` and `world/scene_graph.sha256` verified via `verify_file_sha256` inside `verify_project_integrity`.
- **`2.3.5` Detect Incomplete Writes:** `collect_orphan_tmp_files` scans recursively for lingering `.tmp` / `.part` artifacts and surfaces `Clean Incomplete .tmp` (`lokara_cleanup_project_tmp`).
- **`2.3.6` Recover Last Valid State:** `lokara_recover_project` restores `.bak` snapshots, rebuilds `scene_graph.json` + `.sha256` deterministically if missing, scaffolds 2.2 paths, and removes orphan `.tmp` files.
- **`2.3.7` Storage Exhaustion Handling:** Maps `ErrorKind::StorageFull` / `ENOSPC` and low-disk preflight (`check_storage_headroom`) using Android `StatFs` telemetry (`availStorageMb`) into recoverable `ERR_INSUFFICIENT_STORAGE`.
- **`2.3.8`–`2.3.10` Crash, Interrupted Save & Upgrade Reopen Tests:** Covered by `phase_2_reliability_and_acceptance_tests` in `lokara_bridge/tests/integration_tests.rs`.

---

## Phase 2 Acceptance Checklist
- [x] Create, close (drop facade), and reopen a project cleanly (`phase_2_reliability_and_acceptance_tests`).
- [x] Duplicate a project without sharing mutable state accidentally (`rel_proj` vs `rel_copy`).
- [x] Recover from a deliberately interrupted write (`project.json.tmp` + truncated `project.json` -> `recover_project` + SHA-256 pass).
- [x] Detect an invalid or future-version manifest without crashing (`ERR_UNSUPPORTED_PROJECT_VERSION` + `NeedsRecovery` inventory handling).
