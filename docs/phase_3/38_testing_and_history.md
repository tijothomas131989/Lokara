# Phase 3.8 — Testing and History

**Status:** `DONE`  
**Core Entrypoints:** `lokara_domain::logic::testing_history::{run_default_scenario_suite, run_custom_scenario_suite, compare_logic_revisions}`, `FileLogicRepository::{list_revisions, compare_revisions, restore_revision, export_active_markdown, import_master_markdown, recover_if_malformed}`, 7 `lokara_*` FFI entrypoints, `LogicTestingHistoryScreen`

## Implemented Sub-Items (`3.8.1`–`3.8.9`)

| Sub-Item | Implementation |
| :--- | :--- |
| **3.8.1** Rule unit tests | Comprehensive domain & integration unit tests verifying all 11 baseline seed rules, AST evaluation, unit conversions, conflict detection, scenario execution, and revision diffing. |
| **3.8.2** Test scenario runner | `run_default_scenario_suite` & `run_custom_scenario_suite` execute schema checks, declared tests, and Phase 3.7 sandbox evaluations (`lokara_run_logic_scenario_suite` FFI). |
| **3.8.3** Keep previous valid rule active until new rule passes | `FileLogicRepository::validate_markdown_strict` runs schema, AST, and declared unit-test evaluation via `evaluate_rule_validation_and_tests` before replacing `WORLD_LOGIC_ACTIVE.md`. |
| **3.8.4** Rule revision history | `FileLogicRepository` persists immutable revision snapshots under `logic_history/revisions/rev_NNNN.md` with SHA-256 checksums indexed in `index.json`. |
| **3.8.5** Compare revisions | `compare_logic_revisions` computes added, removed, and modified rule deltas across any two revisions or `"active"` (`lokara_compare_logic_revisions` FFI). |
| **3.8.6** Restore revision | `restore_revision` validates revision ID safety, verifies SHA-256 integrity, records a pre-restore snapshot, and atomically restores the verified revision (`lokara_restore_logic_revision` FFI). |
| **3.8.7** Import / export master Markdown | `export_active_markdown` exports `WORLD_LOGIC_ACTIVE.md` with SHA-256 checksum; `import_master_markdown` strictly validates before atomic replace (`lokara_export_world_logic_markdown` / `lokara_import_world_logic_markdown` FFI). |
| **3.8.8** Malformed-file recovery | `recover_if_malformed` quarantines corrupted active Markdown to `logic_history/WORLD_LOGIC_ACTIVE.corrupt.md` and recovers from `.bak`, newest checksum-valid revision, or bundled seed (`lokara_recover_world_logic_if_malformed` FFI). |
| **3.8.9** Checksum & atomic-save tests | `phase_3_8_revision_history_checksum_recovery_and_atomic_import_export_work` tests SHA-256 tamper rejection, malformed import preservation, corruption quarantine/recovery, zero orphan `.tmp` files, and C-ABI FFI entrypoints. |
