# LOKARA

**Offline-first AI-directed procedural 3D world and cinematic creation studio.**

LOKARA turns a story, creative brief, or visual reference into a persistent, explorable, editable 3D world—without requiring cloud services or large bundled asset libraries.

## Core Architecture

LOKARA implements a **Dual-Boundary Hexagonal Clean Architecture**:

- **`lokara_core/` (Rust):** Pure deterministic domain (`lokara_domain`), procedural generators/math (`lokara_engine`), application use-cases/orchestration (`lokara_app`), infrastructure adapters (`lokara_adapters`), native renderer abstraction (`lokara_renderer`), and Flutter Rust Bridge FFI (`lokara_bridge`).
- **`lokara_ui/` (Flutter / Dart):** Adaptive multi-form-factor UI (Android Phone, Tablet, Foldable, Android TV / Google TV, iOS, macOS, Windows, Linux, Web) featuring the 10-Family × 2-Mode (20 Appearances) Global Theme Engine, Universal Center Alignment, and the 14-Subsystem Diagnostics & Health Control Center.
- **`lokara_core/assets/WORLD_LOGIC_MASTER.md`:** Authoritative Markdown + YAML/JSON world-logic seed rulebook, copied to writable app storage on first launch and executed safely via a restricted declarative AST sandbox.

## Platforms

- **Primary:** Android (Phone, Tablet, Foldable, Android TV / Google TV) — Google Play ready (`minSdk 26`, `targetSdk 35`)
- **Cross-Platform:** iOS, macOS, Windows, Linux, Web

## Key Engineering Rules

1. **Deterministic Core First:** Every project, procedural generator, viewport, and export works with zero LLMs installed.
2. **AI as Planner, Engine as Executor:** AI outputs validated, versioned JSON using semantic anchors; Rust resolves spatial coordinates and physics.
3. **20-Appearance Theme Engine:** 10 Theme Families × 2 Modes (Light / Dark toggle), Top-Left → Bottom-Right 3-stop gradients, zero hardcoded colors outside `core/design_system/theme/`.
4. **Zero Main-Thread Blocking:** Startup renders frame 1 immediately; diagnostics, recovery, and indexing run asynchronously off the UI thread.
