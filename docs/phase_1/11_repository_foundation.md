# Phase 1.1 — Repository, Build & Versioning Foundation

**Stage:** Phase 1 (`1.1 Repository foundation`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Establish clean repository layout, licences, `.gitignore` secret/binary protections, formatting/lint gates (`rustfmt`, `clippy`, `flutter_lints`, `lint_hardcoded_colors.sh`), debug/release build instructions, CI workflows, and unified versioning conventions.

---

## 1.1.1 Repository Structure
```text
lokara/
├── .editorconfig                 # Repo-wide UTF-8, LF, indentation policy
├── .gitignore                    # Ignores build artifacts, jniLibs/*.so, keystores, .gguf weights
├── LICENSE                       # Apache License 2.0
├── LICENSE-THIRD-PARTY.md        # SPDX audit of Cargo, Flutter & Android dependencies
├── README.md                     # Architecture overview & quickstart
├── docs/                         # ADRs, Phase 0 & Phase 1 specs, privacy, Play Data Safety
├── lokara_core/                  # Multi-crate Rust workspace + rustfmt.toml
│   └── crates/
│       ├── lokara_domain/        # #![forbid(unsafe_code)] pure domain models & contracts
│       ├── lokara_engine/        # Procedural world, physics, animation, camera, audio
│       ├── lokara_app/           # Use cases & trait ports
│       ├── lokara_adapters/      # Atomic file repo, STL/3MF/glTF/PPM exporters, Model Hub
│       ├── lokara_renderer/      # FilamentRendererAdapter
│       └── lokara_bridge/        # C-ABI FFI facade (liblokara_bridge.so)
├── lokara_ui/                    # Cross-platform Flutter app (Android/iOS/Desktop/Web/TV)
│   ├── analysis_options.yaml     # Strict Dart types & flutter_lints
│   └── android/                  # Kotlin EGL/GLES3 surface + MediaCodec + runtime env channels
├── tools/                        # verify_all.sh, lint_hardcoded_colors.sh, icon generator
└── .github/workflows/            # lokara-ci.yml (Rust + Flutter + NDK APK artifact pipeline)
```

---

## 1.1.8 Versioning Convention
LOKARA uses aligned **Semantic Versioning + Android Build Code (`MAJOR.MINOR.PATCH+BUILD_NUMBER`)**:
- **App / Workspace Version (`0.1.0`):** Synchronized across `lokara_core/Cargo.toml` (`[workspace.package].version`) and `lokara_ui/pubspec.yaml` (`version: 0.1.0+1`).
  - `MAJOR`: incompatible platform architecture / major public generation release.
  - `MINOR`: new production phase or vertical capability milestone (backwards-compatible migrations provided).
  - `PATCH`: bug fixes, UI/driver compatibility patches, CI adjustments.
  - `+BUILD_NUMBER`: monotonically increasing Android `versionCode` for Google Play / APK updates.
- **Schema Versions (Independent of App UI Version):**
  - `project_schema_version = 1` (`ProjectManifest`)
  - `logic_schema_version = 1` (`WORLD_LOGIC_MASTER.md`)
  - `director_schema_version = 1` (`ProductionPlan`)

---

## Phase 1.1 Verification Checklist
- [x] `1.1.1` Create repository structure.
- [x] `1.1.2` Add README and contribution/development notes ([../../README.md](../../README.md), [../CONTRIBUTING.md](../CONTRIBUTING.md)).
- [x] `1.1.3` Add licence and third-party notices ([../../LICENSE](../../LICENSE), [../../LICENSE-THIRD-PARTY.md](../../LICENSE-THIRD-PARTY.md)).
- [x] `1.1.4` Add `.gitignore` (protecting `.jks`, `key.properties`, `jniLibs/*.so`, `.gguf`, `target/`).
- [x] `1.1.5` Add formatting and lint configuration (`rustfmt.toml`, `.editorconfig`, `analysis_options.yaml`, `lint_hardcoded_colors.sh`).
- [x] `1.1.6` Add debug and release build instructions ([../CROSS_PLATFORM_BUILD_GUIDE.md](../CROSS_PLATFORM_BUILD_GUIDE.md)).
- [x] `1.1.7` Add CI build checks ([../../.github/workflows/lokara-ci.yml](../../.github/workflows/lokara-ci.yml)).
- [x] `1.1.8` Add versioning convention (documented here & exposed via `lokara_domain::versioning` + `lokara_get_build_info()` FFI).
