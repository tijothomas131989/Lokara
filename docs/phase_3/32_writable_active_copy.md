# Phase 3.2 — Writable Active Copy (`WORLD_LOGIC_ACTIVE.md`)

**Status:** `DONE`  
**Writable Copy Path:** `<app_data_dir>/logic/WORLD_LOGIC_ACTIVE.md`  
**Recovery Snapshot Path:** `<app_data_dir>/logic/logic_history/WORLD_LOGIC_ACTIVE.md.bak`

## Implemented Sub-Items (`3.2.1`–`3.2.7`)

| Sub-Item | Implementation |
| --- | --- |
| **3.2.1** Package seed Markdown as a read-only app asset | Compiled into Rust (`lokara_bridge::WORLD_LOGIC_SEED_MD = include_str!("../../../assets/WORLD_LOGIC_MASTER.md")`) AND synced identically in Flutter's read-only asset bundle ([lokara_ui/assets/logic/WORLD_LOGIC_MASTER.md](../../lokara_ui/assets/logic/WORLD_LOGIC_MASTER.md), declared in [pubspec.yaml](../../lokara_ui/pubspec.yaml)). |
| **3.2.2** Copy seed to writable storage on first launch | `FileLogicRepository::ensure_seed_initialized` atomically writes `WORLD_LOGIC_ACTIVE.md` on first launch using `atomic_write_with_snapshot`, and non-destructively migrates any legacy pre-3.2 `WORLD_LOGIC_MASTER.md` file in `logic/`. |
| **3.2.3** Detect whether active copy already exists | `LogicRepository::active_copy_exists`, `recovery_copy_exists`, and `LogicStorageStatus` DTO exposed via `lokara_get_logic_storage_status` FFI. |
| **3.2.4** Never overwrite existing active file on normal startup | `ensure_seed_initialized` returns early without modification whenever `WORLD_LOGIC_ACTIVE.md` already exists, verified across restart integration tests. |
| **3.2.5** Explicit user action for restore-to-default | `LogicUseCases::restore_default_seed` + `lokara_restore_default_world_logic` FFI + **Restore Default Seed** button guarded by `LokaraConfirmDialog` in `WorldLogicScreen`. |
| **3.2.6** Create recovery copy before committing edits | `atomic_write_with_snapshot(..., Some(&self.history_dir), ...)` copies the prior active file into `logic_history/WORLD_LOGIC_ACTIVE.md.bak` before both normal commits and seed resets, paired with `rollback_to_recovery_copy` (`Restore Recovery (.bak)`). |
| **3.2.7** Validate new file before atomic replacement | `FileLogicRepository::validate_markdown_strict` runs `parse_world_logic_markdown` AND `RuleRegistry::from_rules` before touching `.bak` or renaming `.tmp`, ensuring malformed input leaves both active and backup files untouched. |

## Verification

- **Rust (`integration_tests.rs`):** Tests seed copy initialization, no-overwrite on restart, strict invalid-Markdown rejection without creating or corrupting `.bak`, customized commit + recovery creation, explicit restore-to-default, `.bak` rollback, and all 5 new C-ABI FFI functions (`lokara_get_logic_storage_status`, `lokara_read_active_world_logic_markdown`, `lokara_commit_world_logic_markdown`, `lokara_restore_default_world_logic`, `lokara_rollback_world_logic_recovery`).
- **Flutter (`adaptive_and_diagnostics_test.dart`):** Tests `LokaraLogicStorageStatus.fromRustJson`, custom commit -> `.bak` availability -> **Restore Default Seed** confirmation -> **Restore Recovery (.bak)** rollback inside `WorldLogicScreen`.
