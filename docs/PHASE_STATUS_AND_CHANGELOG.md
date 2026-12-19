# LOKARA Phase Status & Engineering Changelog

> [!IMPORTANT]
> Per **Master Plan Section 0.3 Rule 11** (*"Record known limitations rather than hiding them"*), this tracker distinguishes between **complete end-to-end connected features** (`DONE`), **Rust-only core prototypes** (`BACKEND_ONLY`), and **UI/Android scaffolds awaiting wiring** (`UI_STAGED` / `IN_PROGRESS`).

## Phase 0 — Product Definition, Research & Technical Risk Reduction

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **0.1** | Product & Scope (10 sub-items: statement, workflow, non-goals, device/RAM/API matrix, export limits, offline boundary, feature register, risk/decision log) | **`DONE`** | [01_product_and_scope.md](phase_0/01_product_and_scope.md), Rust `lokara_domain::product_spec` + `lokara_get_product_spec` FFI + connected live in Flutter `Settings` & `LokaraStudioController` |
| **0.2** | Technical Investigations & Prototypes (12 sub-items: FFI latency, FRB check, live Flutter GLES3 Texture surface + GPU/MediaCodec probes, Filament vs wgpu, LLM quantisation, physics, storage, STL/3MF, licence inventory) | **`DONE`** | [02_technical_investigations.md](phase_0/02_technical_investigations.md), [LICENSE-THIRD-PARTY.md](../LICENSE-THIRD-PARTY.md), `lokara_benchmark_ffi` + `lokara_get_probe_mesh`, Android EGL14/GLES3 `Texture` viewport & `MediaCodec` probe |
| **0.3** | Architecture Decisions & Frozen Schemas (11 sub-items: coordinates, units, manifest schema, agent protocol, logic Markdown schema, generator registry, seed policy, resource budgets, error/diagnostic format) | **`DONE`** | [03_architecture_decisions.md](phase_0/03_architecture_decisions.md), `lokara_domain::architecture_spec`, generator registry validation in `plan_story`, `lokara_get_architecture_decisions` FFI, and Settings Inspector UI |

## Phase 1 — Repository, Build & Application Foundation

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **1.1** | Repository Foundation (8 sub-items: repo layout, README/CONTRIBUTING, Apache-2.0 LICENSE + SPDX notices, `.gitignore`, `rustfmt`/`.editorconfig`/`analysis_options`, Debug & Release build guide, CI gates, Versioning Convention & `lokara_get_build_info` FFI) | **`DONE`** | [11_repository_foundation.md](phase_1/11_repository_foundation.md), [LICENSE](../LICENSE), `lokara_domain::versioning`, `lokara_get_build_info` FFI + Settings Build Identity badge |
| **1.2** | Flutter Application Shell (12 sub-items: metadata, launcher pipeline, 20-theme engine, responsive chrome, reusable dialogs/progress/error views, accessibility semantics + clamped text scaling, & live `en`/`es` l10n) | **`DONE`** | [12_flutter_application.md](phase_1/12_flutter_application.md), `lokara_feedback.dart` (`LokaraConfirmDialog`, `LokaraProgressView`, `LokaraErrorView`), `LokaraStrings` l10n switcher, widget tests |
| **1.3** | Rust Integration & Error/Progress/Cancellation Bridge (10 sub-items: workspace, C-ABI FFI, typed `BridgeResponse` error codes, `CancellationToken` task registry, progress polling, Android ABIs, debug/release PII-scrubbed logging policy, crate unit tests) | **`DONE`** | [13_rust_integration.md](phase_1/13_rust_integration.md), `lokara_bridge::task_bridge`, `lokara_begin_task`/`cancel_task`/`poll_task_progress`/`get_logging_policy` FFI, `LokaraBridgeError`/`LokaraProgressEvent` |
| **1.4** | App Lifecycle, Pause/Resume & Low-Memory State Persistence (6 sub-items: pause/resume GL & Rust, process recreation, `onTrimMemory`/`onLowMemory`/`didHaveMemoryPressure`, active project persistence, safe UI state restore, nonessential task cancellation) | **`DONE`** | [14_app_lifecycle.md](phase_1/14_app_lifecycle.md), `lokara_domain::lifecycle::UiSessionState`, `FileUiSessionStore`, `lokara_save_ui_state`/`load_ui_state`/`notify_lifecycle_event` FFI, `MainActivity` memory handlers & `_LokaraAppState` observer |

## Phase 2 — Project Management & Deterministic Storage

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **2.1** | Project Lifecycle, Health Detection & Recovery (10 sub-items: create, open, rename, duplicate, archive, confirmed delete, last-opened time, storage usage, unsupported version detection, backup & seed recovery flow) | **`DONE`** | [21_project_lifecycle.md](phase_2/21_project_lifecycle.md), `lokara_domain::project::ProjectInventoryItem`, `FileProjectRepository` health/size/recovery, 8 new `lokara_*` project FFI APIs & upgraded `ProjectsHomeScreen` |
| **2.2** | Project Structure & Schema Contracts (`project.json`, `story/`, `world/`, `characters/`, `animation/`, `camera/`, `materials/`, `references/`, `generated/`, `exports/`, `history/`, stable object IDs, relative asset paths, cache vs source separation & migration policy) | **`DONE`** | [22_project_structure.md](phase_2/22_project_structure.md), `lokara_domain::project::structure`, non-destructive scaffolding + `lokara_inspect_project_structure` / `lokara_clear_project_cache` FFI & Structure Inspector sheet |
| **2.3** | Storage Reliability & Integrity Auditing (10 sub-items: atomic replace, pre-commit validation, `.bak` snapshots, manifest + scene SHA-256 sidecars, orphan `.tmp` detection, recovery, `StatFs` storage exhaustion handling & crash/upgrade tests) | **`DONE`** | [23_storage_reliability.md](phase_2/23_storage_reliability.md), `ProjectIntegrityReport`, `ERR_INSUFFICIENT_STORAGE`, `lokara_verify_project_integrity` / `lokara_cleanup_project_tmp`, Android `StatFs` & Structure Sheet Audit UI |

## Phase 3 — Master World Logic System (`WORLD_LOGIC_MASTER.md`)

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **3.1** | Master Logic File Specification (`WORLD_LOGIC_MASTER.md` schema `1.0.0`, `PREFIX-NNN` rule ID convention, 10-category taxonomy, 4 rule types, 6 scope tiers, priority/override rules, metadata block syntax, formulas/units, dependencies, test cases, 11 curated baseline rules, & limitations) | **`DONE`** | [31_master_world_logic_file.md](phase_3/31_master_world_logic_file.md), `lokara_core/assets/WORLD_LOGIC_MASTER.md`, `LogicMasterSpec::v1` + `lokara_get_master_logic_spec` FFI + `WorldLogicScreen` Spec Inspector & category filters |
| **3.2** | Writable Active Copy (`WORLD_LOGIC_ACTIVE.md` first-launch seed copy, no-overwrite guard, strict pre-commit validation, `.bak` recovery snapshot before edits/resets, & explicit Restore Default Seed + Rollback UI) | **`DONE`** | [32_writable_active_copy.md](phase_3/32_writable_active_copy.md), `FileLogicRepository`, `LogicStorageStatus`, 5 `lokara_*_world_logic*` FFI APIs & `_ActiveCopyStatusCard` confirmation dialogs |
| **3.3** | Parser and Schema Validation (Markdown headings, YAML/JSON fenced blocks, required fields, typed variables/units, recursive-descent `ExprNode::parse`, cycle-checked dependencies, line+rule-ID diagnostics & non-destructive rejection) | **`DONE`** | [33_parser_and_schema.md](phase_3/33_parser_and_schema.md), `validate_world_logic_markdown`, `ExprNode::parse`, `LogicValidationReport` + `lokara_validate_world_logic_markdown` FFI & `_MarkdownValidatorDialog` UI |
| **3.4** | Registry and Retrieval (in-memory rule registry, ID/category/tag/keyword/scope/type indexing, BFS transitive & reverse dependency lookup, bounded task retrieval wired into `plan_story`, automatic & disposable index rebuild) | **`DONE`** | [34_registry_and_retrieval.md](phase_3/34_registry_and_retrieval.md), `RuleRegistry` secondary indexes, `LogicUseCases::query_registry`/`rebuild_index`/`lookup_dependencies`, 3 `lokara_*` FFI APIs & `WorldLogicScreen` Task Retrieval / Deps Graph UI |
| **3.5** | Conflict Detection (exact/ID duplicates, non-blocking Jaccard similarity advisories, interval/Eq/Neq condition solver, AST outcome comparison, scope/priority/override & dependency cycle analysis, & plain-language explanations) | **`DONE`** | [35_conflict_detection.md](phase_3/35_conflict_detection.md), `RuleRegistry::analyze_conflicts` -> `ConflictAnalysisReport`, `lokara_analyze_rule_conflicts` FFI & `_AddWorldRuleDialog` structured report UI |
| **3.6** | Rule Editor and Conflict UI (15 sub-items: rule list, 10-category browser, `RuleDetailScreen`, full-screen `WorldLogicMarkdownEditorScreen`, structured Add/Edit popup with conditions & unique `PREFIX-NNN` IDs, conflict comparison, Keep/Replace/Keep Both/Merge/Cancel, live validation & test runner, confirmation gates) | **`DONE`** | [36_rule_editor_and_conflict_ui.md](phase_3/36_rule_editor_and_conflict_ui.md), `evaluate_rule_validation_and_tests`, `generate_unique_rule_id`, `merge_rules`, `lokara_generate_rule_id` / `lokara_evaluate_rule_tests` FFI & Flutter Phase 3.6 screens |
| **3.7** | Safe Execution Model (9 sub-items: declarative AST metrics, 11-op allowlist registry, typed I/O ports, unit conversions, depth/node/step/byte/var limits, 2 ms timeout budget, shell/FS/native-code prohibition, reviewed Rust `exec_*` bindings, config-vs-algorithm classifier) | **`DONE`** | [37_safe_execution_model.md](phase_3/37_safe_execution_model.md), `lokara_domain::logic::safe_exec`, `lokara_get_safe_execution_spec` / `lokara_execute_safe_rule_op` FFI & `SafeExecutionScreen` |
| **3.8** | Testing and History (9 sub-items: rule unit tests, scenario runner, keep previous valid active, revision history/SHA-256 index, compare revisions, restore revision, import/export master Markdown, malformed-file recovery & checksum/atomic-save tests) | **`DONE`** | [38_testing_and_history.md](phase_3/38_testing_and_history.md), `lokara_domain::logic::testing_history`, `FileLogicRepository` revisions/recovery, 7 `lokara_*` FFI entrypoints & `LogicTestingHistoryScreen` |

## Phase 4 — Mathematics and Spatial Foundation

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **4.1** | Units and Coordinate System (8 sub-items: `Metres`/`Seconds`/`Radians`, right-handed `+Y` Up / `-Z` Forward verified basis, `Local`/`World` space transforms, length/time/angle/Z-up/LH conversions & `f32`/`f64` floating-origin precision policy) | **`DONE`** | [41_units_and_coordinate_system.md](phase_4/41_units_and_coordinate_system.md), `lokara_domain::math::units`, `lokara_get_spatial_coordinate_spec` FFI & `SettingsScreen` modal |
| **4.2** | Math Primitives (11 sub-items: `Vec2`/`Vec3`, dot/cross, safe zero/NaN normalization, `Mat4`, `Quat`, boundary `EulerUiDegrees`, transform composition, interpolation, Catmull-Rom/Bezier splines, 9 easing curves, angles & distances) | **`DONE`** | [42_math_primitives.md](phase_4/42_math_primitives.md), `lokara_domain::math::primitives`, `lokara_get_math_primitives_spec` FFI & `SettingsScreen` sheet |
| **4.3** | Spatial Queries (9 sub-items: extended `Aabb`, 15-axis SAT `Obb`, `BoundingSphere`, ray-plane, ray-triangle, ground-height probe, 6-plane `ViewFrustum`, overlap pairs & deterministic `SpatialHashGrid` index) | **`DONE`** | [43_spatial_queries.md](phase_4/43_spatial_queries.md), `lokara_domain::math::queries`, `lokara_get_spatial_queries_spec` FFI & `SettingsScreen` sheet |
| **4.4** | Validation (vector/matrix tests, coordinate conversions, quaternion edge cases, large/small world values, invalid NaN/Inf floats & deterministic spatial queries) | **`DONE`** | [44_validation.md](phase_4/44_validation.md), `lokara_domain::math::validation`, `lokara_run_spatial_validation_suite` FFI & Settings live self-test UI |

## Phase 5 — Procedural Geometry Core

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **5.1** | Mesh Representation (10 sub-items: `Vertex`, `IndexBuffer` U16/U32, `TriangleTopology` list/strip, normals, optional Gram-Schmidt tangents, UV bounds, `MaterialSlot`/`SubmeshRange`, local `Transform`, `MeshBounds` AABB+sphere, `MeshMetadata` & generator ID) | **`DONE`** | [51_mesh_representation.md](phase_5/51_mesh_representation.md), `lokara_domain::geometry::representation`, `lokara_get_mesh_representation_spec` FFI & `SettingsScreen` modal |
| **5.2** | Mesh Operations (12 sub-items: 5 primitives, terrain grid, recalculate normals, midpoint subdivide, spatial-cluster simplify, compatible merge, split by material/region & index/degenerate validation) | **`DONE`** | [52_mesh_operations.md](phase_5/52_mesh_operations.md), `lokara_domain::geometry::operations`, `lokara_get_mesh_operations_spec` FFI & `SettingsScreen` modal |
| **5.3** | Generator Framework (10 sub-items: trait interface, parameter schema & range validation, deterministic `GeneratorSeed`, output metadata, `GeneratorCancelToken`, progress events, memory estimates, 6-generator registry & bounded `SafeGeneratorCache`) | **`DONE`** | [53_generator_framework.md](phase_5/53_generator_framework.md), `lokara_domain::geometry::generator`, `lokara_get_generator_framework_spec` FFI & `SettingsScreen` modal |
| **5.4** | Performance (5 sub-items: static batching, 80B/inst GPU instancing prototype, deterministic LOD chain, RAM-tier mesh cache limits, elapsed/peak benchmark & seed reproducibility) | **`DONE`** | [54_geometry_performance.md](phase_5/54_geometry_performance.md), `lokara_domain::geometry::performance`, `lokara_run_geometry_perf_benchmark` FFI & live Settings benchmark UI |

## Phase 6 — Renderer and Interactive 3D Viewport

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **6.1** | Renderer Selection Prototype (8 sub-items: live Android GLES3/Filament prototype + FPS/wireframe, `wgpu` evaluation, GPU support, memory/frame time, Flutter surface integration, lighting, decision & licences, plus real laptop/web interactive 3D rasterizer!) | **`DONE`** | [61_renderer_selection_prototype.md](phase_6/61_renderer_selection_prototype.md), `lokara_renderer::selection`, `LokaraFilamentViewportPlugin.kt` FPS/wireframe, `LokaraSoftware3dPainter` & **Compare 6.1** modal |
| **6.2** | Renderer Integration (12 sub-items: resize/pause/resume/recreate surface, scene/camera, dirty-version zero-copy uploads, smooth normals, directional/point/spot lights, 4 environment moods & 3 basic material presets live on phone & laptop) | **`DONE`** | [62_renderer_integration.md](phase_6/62_renderer_integration.md), `lokara_renderer::integration`, GLES3 lighting shaders & `WorldEditorScreen` controls |
| **6.3** | Viewport Controls (12 sub-items: Orbit/Pan/Free-Fly/Zoom/Focus/Reset, object selection, 3D RGB Move/Rotate/Scale gizmo, Grid & XYZ Axes toggles, Shaded/Wireframe/Normals debug views, generation progress overlay & Dev Perf HUD) | **`DONE`** | [63_viewport_controls.md](phase_6/63_viewport_controls.md), `lokara_renderer::controls`, Android GLES3 gizmo/axes/normals & `WorldEditorScreen` controls |
| **6.4** | Visual Quality (8 sub-items: PBR/Blinn-Phong baseline, valley shadow AO, ACES Filmic/Reinhard/Linear tone mapping, AA strategy, hemispheric env lighting, WEAT-001 distance fog & Preview/Final presets live on phone & laptop) | **`DONE`** | [64_visual_quality.md](phase_6/64_visual_quality.md), `lokara_renderer::quality`, Android GLES3 ACES/fog shader & `WorldEditorScreen` quality card |

## Phase 7 — Procedural World Generation

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **7.1** | Terrain (10 sub-items: heightfield, value/fBm/ridged noise, mesh generation, mountain forms, hills & valleys, cliff terraces, slope calc, collision grounding & raycast, 5 material layers & `0.000m` chunk seam boundaries live on phone & laptop) | **`DONE`** | [71_terrain.md](phase_7/71_terrain.md), `lokara_engine::terrain`, 3 FFI endpoints, Android GLES3 chunk seam overlay & `WorldEditorScreen` terrain card |

## Honest Status of Later Master Plan Phases

| Gate / Scope | Honest Current State | Notes |
| :--- | :--- | :--- |
| **Core Rust Libraries (`lokara_domain`, `lokara_engine`, `lokara_app`, `lokara_adapters`, `lokara_renderer`)** | `BACKEND_ONLY` (Specs, Lifecycle, Phases 2–6 & 7.1 `DONE`) | Verified by Rust tests and `cargo clippy`; Phase 7.2 Connected Territories is next |
| **Flutter UI & 20-Theme Adaptive Design System** | `CONNECTED` (`0.1`–`7.1` FFI) + `LIVE_3D_VIEWPORT` | Complete Phase 6 viewport + Phase 7.1 live procedural terrain (`Alpine Peaks`, `Terraced Canyons`, `Rolling Valley`, height slider, chunk seam highlight & ground collision probe) on Android GLES3 & laptop/web |
| **GitHub Actions CI & Android APK Build** | `PASSING` | Compiles `liblokara_bridge.so` (`arm64-v8a`, `x86_64`) via `cargo-ndk` and packages debug-signed release APKs |
