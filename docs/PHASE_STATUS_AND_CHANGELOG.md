# LOKARA Phase Status & Engineering Changelog

> [!IMPORTANT]
> Per **Master Plan Section 0.3 Rule 11** (*"Record known limitations rather than hiding them"*), this tracker distinguishes between **complete end-to-end connected features** (`DONE`), **Rust-only core prototypes** (`BACKEND_ONLY`), and **UI/Android scaffolds awaiting wiring** (`UI_STAGED` / `IN_PROGRESS`).

## Phase 0 — Product Definition, Research & Technical Risk Reduction

| Sub-Phase | Scope | Status | Verification Evidence |
| :--- | :--- | :--- | :--- |
| **0.1** | Product & Scope (10 sub-items: statement, workflow, non-goals, device/RAM/API matrix, export limits, offline boundary, feature register, risk/decision log) | **`DONE`** | [01_product_and_scope.md](phase_0/01_product_and_scope.md), Rust `lokara_domain::product_spec` + `lokara_get_product_spec` FFI + connected live in Flutter `Settings` & `LokaraStudioController` |
| **0.2** | Technical Investigations & Prototypes (12 sub-items: FFI latency, FRB check, live Flutter 3D Texture surface, Filament vs wgpu, GPU drivers, MediaCodec test, LLM formats, physics, storage, STL/3MF, licence inventory) | `NEXT` | Next incremental step after user reviews `0.1` |
| **0.3** | Architecture Decisions & Frozen Schemas (11 sub-items: coordinates, units, manifest schema, agent protocol, logic Markdown schema, generator registry, seed policy, resource budgets, error/diagnostic format) | `PENDING` | Queued immediately after `0.2` |

## Honest Status of Later Master Plan Phases

| Gate / Scope | Honest Current State | Notes |
| :--- | :--- | :--- |
| **Core Rust Libraries (`lokara_domain`, `lokara_engine`, `lokara_app`, `lokara_adapters`)** | `BACKEND_ONLY` | Verified by `16` Rust unit/integration tests and `cargo clippy`; most use cases still need FFI + UI wiring step by step |
| **Flutter UI & 20-Theme Adaptive Design System** | `CONNECTED` (`0.1` FFI) + `UI_STAGED` (Workflow) | FFI bootstrap (`lokara_init`, `lokara_ping`, `lokara_get_product_spec`, `lokara_run_diagnostics`, `lokara_list_world_rules`, `lokara_create_project`) connected; 3D viewport rendering, model downloader, agent runner & MP4 frame encoding still need phase-by-phase wiring |
| **GitHub Actions CI & Android APK Build** | `PASSING` | Compiles `liblokara_bridge.so` (`arm64-v8a`, `x86_64`) via `cargo-ndk` and packages debug-signed release APKs |
