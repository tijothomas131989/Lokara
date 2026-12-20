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
| **6.1** | Renderer Selection Prototype (`EGL14`/`GLES30` active Android backend + software rasterizer; Filament deferred per ADR-0002 Rev 2) | **`DONE_VERIFIED`** (CI) / **`IMPLEMENTED_NOT_VERIFIED`** (physical device) | [61_renderer_selection_prototype.md](phase_6/61_renderer_selection_prototype.md), [ADR-0002 Rev 2](ADR/ADR-0002-3d-renderer-google-filament.md), `lokara_renderer::RendererCapabilities` |
| **6.2** | Renderer Integration (surface resize/pause/resume/recreate, lights, moods, materials on GLES3 & software rasterizer; Filament hardware IBL deferred) | **`DONE_VERIFIED`** (CI) / **`PARTIALLY_IMPLEMENTED`** (Filament PBR deferred) | [62_renderer_integration.md](phase_6/62_renderer_integration.md), `LokaraFilamentViewportPlugin.kt` (EGL14/GLES30) & `WorldEditorScreen` |
| **6.3** | Viewport Controls (Orbit/Pan/Free-Fly/Zoom/Focus/Reset, RGB gizmo, Grid/Axes, Normals debug view & Dev Perf HUD) | **`DONE_VERIFIED`** (CI) | [63_viewport_controls.md](phase_6/63_viewport_controls.md), `lokara_renderer::controls` & widget tests |
| **6.4** | Visual Quality (ACES/Reinhard/Linear tone mapping, valley AO, exponential fog, Preview/Final presets; cascaded shadows deferred to Filament) | **`DONE_VERIFIED`** (CI) / **`PARTIALLY_IMPLEMENTED`** (hardware CSM deferred) | [64_visual_quality.md](phase_6/64_visual_quality.md), `lokara_renderer::quality` & `WorldEditorScreen` quality card |

## Phase 7 — Procedural World Generation

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **7.1** | Terrain (heightfield, value/fBm/ridged noise, cliff terraces, slopes, collision probe/raycast, 5 material layers & `0.000m` chunk seams) | **`DONE_VERIFIED`** (CI) | [71_terrain.md](phase_7/71_terrain.md), `lokara_engine::terrain`, 3 FFI endpoints & widget test |
| **7.2** | Connected Territories (metadata, biome boundaries, height/tint blending, 4/4 zero-crack validation, **durable `world/territories.json` persistence fixed!**) | **`DONE_VERIFIED`** (CI) | [72_connected_territories.md](phase_7/72_connected_territories.md), `lokara_engine::territories`, `FileProjectRepository::save_territory_identities`, restart recovery test & widget test |
| **7.3** | Water (river path, carved U-channel riverbed, water ribbon, waterfall cascade, flow metadata, intersection check, harmonic ripple anim & flood offset; optical refraction/SSR deferred) | **`DONE_VERIFIED`** (CI) / **`PARTIALLY_IMPLEMENTED`** (optical refraction deferred) | [73_water.md](phase_7/73_water.md), `lokara_engine::water`, 2 FFI endpoints & widget test |
| **7.4** | Vegetation & Natural Props (multi-branch trees, leaf clusters, grass tufts, boulders, slope-aware scatter, density map, 3 biomes, wind sway & 3-tier LOD) | **`DONE_VERIFIED`** (CI) | [74_vegetation.md](phase_7/74_vegetation.md), `lokara_engine::vegetation`, 2 FFI endpoints & widget test |
| **7.5** | Architecture & Props (parametric buildings, walls/roofs, doors/windows, arched bridge, stepping stones, table/bench/crates/lantern, non-overlap constraints, stable IDs & 3 presets) | **`DONE_VERIFIED`** (CI) | [75_architecture.md](phase_7/75_architecture.md), `lokara_engine::architecture`, 2 FFI endpoints & widget test |
| **7.6** | World Streaming (chunk manager, visible selection, priority queue, unload policy, LOD0/1/2 rings, bounded LRU cache & memory-pressure trim) | **`DONE_VERIFIED`** (CI) | [76_world_streaming.md](phase_7/76_world_streaming.md), `lokara_engine::streaming`, 2 FFI endpoints & widget test |
| **7.P0** | Durable World Save/Reopen & Integrated Phase 7 Scene (`world/world_state.json`, `.bak` recovery, `Save World` / `Reopen World` / `Integrated World (7.1–7.6)`) | **`DONE_VERIFIED`** (CI) | `lokara_engine::world_persistence`, `FileProjectRepository::save_world_state`, `p0_world_state_and_territory_identity_persist_recover_and_reopen_across_restart` & Flutter reopen widget test |

## Phase 8 — Physics and Environmental Simulation

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **8.1** | Rigid-body foundation (`BodyType`, mass/density, gravity, `Sphere`/`Box`/`Capsule`/`Heightfield`, friction, restitution, linear/angular velocity, fixed timestep, layer/mask filters & deterministic scenarios) | **`DONE_VERIFIED`** (Rust + CI) | [01_physics_and_environment.md](phase_8/01_physics_and_environment.md), `lokara_engine::physics`, 7 unit tests + `phase_8_physics_spec_and_simulation_preview_ffi_work` |
| **8.2** | Movement & grounding (`CharacterCapsule`, slope limits, step height, AABB obstacle push-out, world bounds & damped `CAM-001` follow camera) | **`DONE_VERIFIED`** (Rust + CI) | `step_character_controller`, `compute_camera_follow_position`, grounding/obstacle test |
| **8.3** | Environmental effects (`WindField` + vegetation sway, bounded `Rain`/`Snow`/`Storm` particles, `FogConfig`, `TemperatureField`, river flow, Archimedes buoyancy & `RuleRegistry` retrieval) | **`DONE_VERIFIED`** (Rust + CI) | `lokara_engine::physics` env tests, reuses `lokara_engine::water` & Phase 3 `RuleRegistry` |
| **8.4** | Fidelity & diagnostics (`Simplified`/`Balanced`/`Advanced`, approximation warnings, frame budgets, stress test, FFI + `Phase8PhysicsPanel` UI) | **`DONE_VERIFIED`** (CI) / **`IMPLEMENTED_NOT_VERIFIED`** (physical device) | `lokara_get_physics_system_spec`, `lokara_run_physics_simulation_preview`, `Phase8PhysicsPanel` & 20-theme widget test |

## Phase 9 — Model Hub and Model Storage

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **9.1** | Model metadata schema (exact 21 `ModelHub.dc.html` models across 7 categories, RAM/size/licence/runtime/ABI/limitations/SHA-256 pin status) | **`DONE_VERIFIED`** (Rust + CI) | [01_model_hub_and_storage.md](phase_9/01_model_hub_and_storage.md), `lokara_domain::model_hub`, `official_catalog_matches_all_21_concept_models` |
| **9.2** | Catalogue search/filters & RAM-tier automatic agent model assignment (`4 GB Safe`, `6 GB Balanced`, `8 GB+ Studio`) | **`DONE_VERIFIED`** (Rust + CI) | `filter_model_catalog`, `resolve_agent_auto_plan`, `lokara_resolve_agent_model_plan` FFI & `ModelHubScreen` Agent Plan UI |
| **9.3** | Resumable HTTPS download manager (Range resume, pause/cancel, Wi-Fi/storage/duplicate guards, HTTPS-only, Rust SHA-256 verify; signed manifest URL/hash pinning required — no fake URLs) | **`DONE_VERIFIED`** (unit + CI) / **`IMPLEMENTED_NOT_VERIFIED`** (live mirror URL download) | `LokaraModelManager`, `lokara_verify_model_sha256` FFI, `download_safety_guards_enforce_https_sha256_storage_and_dedupe` |
| **9.4** | Managed model library store (atomic `library_manifest.json` + `.bak` recovery, `last_used_utc`, `ERR_MODEL_IN_USE` lock, live `ModelHubScreen` controls) | **`DONE_VERIFIED`** (Rust + CI) | `FileModelLibraryStore`, `phase_9_model_hub_catalog_auto_plan_and_library_store_work` & `ModelHubScreen` widget test |

## Phase 10 — AI Runtime Orchestrator

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **10.1** | Runtime adapters (`InferenceAdapterPort`, load/infer/stream/cancel/unload DTOs, structured `RuntimeErrorKind` mapping) | **`DONE_VERIFIED`** (Rust + CI) | [01_ai_runtime_orchestrator.md](phase_10/01_ai_runtime_orchestrator.md), `lokara_app::runtime_orchestrator`, `lokara_get_runtime_orchestrator_spec` |
| **10.2** | Memory & thermal-aware scheduler (weights + KV + runtime + GPU + headroom estimate, single-model residency, auto-downgrade ctx, checkpoint-before-unload & memory recovery) | **`DONE_VERIFIED`** (Rust + CI) | `phase_10_acceptance_runs_two_models_sequentially_with_memory_recovery`, `lokara_estimate_model_memory`, `lokara_run_orchestrator_demo` |
| **10.3** | Reliability (safe-only retry policy, malformed JSON guard, pause/low-memory unload & timing telemetry ring buffer) | **`DONE_VERIFIED`** (Rust + CI) / **`IMPLEMENTED_NOT_VERIFIED`** (native `llama.cpp` link opt-in) | `memory_downgrade_thermal_gate_and_safe_retry_work` & `phase_10_runtime_orchestrator_ffi_runs_sequential_handoff` |

## Phase 11 — AI Director and Agent Protocol

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **11.1** | Agent protocol (`AgentRequest`/`Response`, capability declarations, approval boundaries, audit log & rule refs) | **`DONE_VERIFIED`** (Rust + CI) | [01_ai_director_and_agent_protocol.md](phase_11/01_ai_director_and_agent_protocol.md), `lokara_domain::director_contract::agent_protocol`, `lokara_get_director_protocol_spec` |
| **11.2–11.5** | Story, World, Character/Asset & Cinematic planning + 8-surface PBR micro-detail specs (`face_skin`, `cloth_fabric`, `mud_soil`, `grass_plants`, `wildflowers`, `house_details`, `water_surface`, `mountain_rock`) | **`DONE_VERIFIED`** (Rust + CI) / **`PARTIALLY_IMPLEMENTED`** (raytraced SSS/Filament PBR deferred) | `phase_11_acceptance_story_creates_valid_bundle_with_pbr_details` |
| **11.6** | Validation & automatic multi-agent load/unload pipeline (RAM-tier assignment, checkpoint-before-unload, zero dual residency, `AIDirectorScreen` trace UI) | **`DONE_VERIFIED`** (Rust + CI) | `director_pipeline_auto_loads_and_unloads_every_agent_sequentially`, `lokara_run_ai_director_pipeline` & `AIDirectorScreen` |

## Phase 12 — Scene Assembly and Editing

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **12.1** | Scene graph (`SceneEditor`: stable IDs, cycle-safe reparenting, transform/visibility/lock/rename, grouping, duplicate, delete, hierarchy selection, search & 32-step undo/redo covering graph + provenance) | **`DONE_VERIFIED`** (Rust + CI) / **`PARTIALLY_IMPLEMENTED`** (per-node Flutter gizmo binding) | [01_scene_assembly_and_editing.md](phase_12/01_scene_assembly_and_editing.md), `lokara_engine::scene_editing`, `hierarchy_cycle_guard_and_lock_protection_hold` |
| **12.2** | Local regeneration (`GeneratorProvenance`, downstream invalidation, preview-before-commit, single-object & region/chunk-scoped regeneration preserving unrelated nodes & atomic undo) | **`DONE_VERIFIED`** (Rust + CI) | `phase_12_acceptance_local_regen_preserves_unrelated_nodes_and_undo_works`, `region_scoped_regeneration_preserves_other_regions_and_reports_downstream` |
| **12.3** | World inspection (`InspectionOverlayConfig`, `SceneInspectionReport`, landmarks, scale warnings, FFI spec & acceptance demo) | **`DONE_VERIFIED`** (Rust + CI) / **`IMPLEMENTED_NOT_VERIFIED`** (live GPU seam overlay & physical device) | `lokara_get_scene_editing_spec`, `lokara_run_scene_edit_acceptance_demo`, `phase_12_scene_editing_and_local_regen_ffi_work` |

## Phase 13 — Character, Animal and Animation Systems

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **13.1** | Character base (`CharacterBodyParams`, skeleton hierarchy, `JointConstraint`, normalized `SkinWeight`, `ClothingSlot` PBR bindings, stable `entity_id` & `RigLodTier`) | **`DONE_VERIFIED`** (Rust + CI) / **`PARTIALLY_IMPLEMENTED`** (live GLES3 vertex skinning) | [01_character_animal_animation.md](phase_13/01_character_animal_animation.md), `lokara_engine::animation`, `pose_blending_skin_normalization_lod_and_herd_separation_work` |
| **13.2** | Animation (`Idle`/`Walk`/`Run`/`HeadLook`/`Turn`/`StopStart`/`Jump`/`HandWave`/`Fly`, `blend_poses`, 2-bone IK prototype, terrain-grounded multi-shot path continuity) | **`DONE_VERIFIED`** (Rust + CI) | `phase_13_acceptance_character_walks_grounded_across_shots`, `lokara_run_character_path_demo` |
| **13.3** | Animals (`Deer` quadruped rig, `Bird` wing-flap flight rig, deterministic `step_herd_separation`) | **`DONE_VERIFIED`** (Rust + CI) | `pose_blending_skin_normalization_lod_and_herd_separation_work` |
| **13.4** | Face & rights-safe reference metadata (`FacialExpressionPreset`, clamped `FacialRigControls`, `ReferenceReconstructionMetadata` with `exact_identity_claimed: false`) | **`DONE_VERIFIED`** (Rust + CI) | `lokara_get_character_system_spec`, `phase_13_character_animal_animation_ffi_work` |

## Phase 14 — Camera, Cinematography and Timeline

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **14.1** | Camera (35mm focal-length ↔ FOV mapping, `CameraOptics`, Orbit/Free/Follow/Spline modes, Catmull-Rom spline, `CAM-001` collision guard, optional shake & DoF metadata) | **`DONE_VERIFIED`** (Rust + CI) / **`PARTIALLY_IMPLEMENTED`** (hardware bokeh DoF deferred) | [01_camera_cinematography_timeline.md](phase_14/01_camera_cinematography_timeline.md), `lokara_engine::cinematography`, `focal_length_roundtrip_spline_and_clip_ops_work` |
| **14.2** | Shot management (`DirectorShot`, `ShotPurpose`, `TransitionType`, subject target, continuity tags & single-frame preview) | **`DONE_VERIFIED`** (Rust + CI) | `phase_14_acceptance_three_shot_sequence_stays_grounded_and_undoable` |
| **14.3** | Timeline (`CinematicTimeline`, `fps`/`timebase_hz`, Camera/Animation/Audio/Event tracks, clip move/trim, keyframes, 32-step undo/redo & selective shot rerender range) | **`DONE_VERIFIED`** (Rust + CI) | `lokara_get_cinematography_spec`, `lokara_run_cinematography_demo`, `phase_14_cinematography_and_timeline_ffi_work` |

## Phase 15 — Video and Still-Image Export

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **15.1** | Render queue (`RenderJobSpec`, `validate_render_job`, project/shot/storage headroom guards, exact bitrate/frame estimate, `RenderStudioScreen` live queue & cancel wiring) | **`DONE_VERIFIED`** (Rust + CI) | [01_video_and_still_export.md](phase_15/01_video_and_still_export.md), `lokara_engine::export_pipeline`, `rejects_unknown_shot_ids_and_empty_project` |
| **15.2** | Encoding (`LokaraMediaCodecExporter.kt` `probeCapabilities` / `startExport` / `cancelExport`, H.264/MP4 profile contract & `.meta.json` sidecar) | **`PARTIALLY_IMPLEMENTED`** (synthetic offscreen clip; live world frames & AAC audio mux pending) / **`IMPLEMENTED_NOT_VERIFIED`** (physical device) | `lokara_get_export_pipeline_spec`, `ExportCenterScreen` + `RenderStudioScreen` live wiring |
| **15.3** | Still image (`StillImageExportSpec`, snapshot PNG copy + reproducibility `.meta.json`, atomic `Scene Plan`/`Backup` JSON export, real `listRealExports()`) | **`DONE_VERIFIED`** (snapshot + JSON + CI) / **`PARTIALLY_IMPLEMENTED`** (arbitrary camera/time offscreen re-render) | `exportProjectMedia`, `Concept ExportCenter` widget test |
| **15.4** | Export recovery (`RenderJobCheckpoint::recover_on_startup`, `finalize_verified` rejecting incomplete frames and `.tmp` paths, low-storage rejection) | **`DONE_VERIFIED`** (Rust + CI) / **`IMPLEMENTED_NOT_VERIFIED`** (physical device interruption test) | `phase_15_acceptance_validates_recovers_and_refuses_incomplete_tmp`, `phase_15_export_pipeline_validation_and_recovery_ffi_work` |

## Honest Status of Later Master Plan Phases

| Gate / Scope | Honest Current State | Notes |
| :--- | :--- | :--- |
| **Physical Android Device Testing** | **`IMPLEMENTED_NOT_VERIFIED`** | CI builds & signs `lokara-android-apks` (`arm64-v8a` + `x86_64`), but no physical Android phone is connected in this container for live GPU/thermal/touch verification |
| **Google Filament PBR Backend** | **`DEFERRED`** | Active Android renderer is custom `EGL14`/`GLES30` (`ADR-0002 Rev 2`); Filament AAR integration stays feature-flagged behind `RendererPort` |
| **Core Rust Libraries (`lokara_domain`, `lokara_engine`, `lokara_app`, `lokara_adapters`, `lokara_renderer`)** | **`DONE_VERIFIED`** (`0.1`–`7.6` + P0 persistence) | Verified by Rust tests, `cargo clippy -D warnings`, and `cargo fmt` |
| **Flutter UI & 20-Theme Adaptive Design System** | **`DONE_VERIFIED`** (CI widget tests) | Verified in GitHub Actions (`flutter analyze` 0 issues + full widget test suite) |
| **GitHub Actions CI & Android APK Build** | **`PASSING`** | Compiles `liblokara_bridge.so` (`arm64-v8a`, `x86_64`) via `cargo-ndk` and packages debug-signed release APKs |
