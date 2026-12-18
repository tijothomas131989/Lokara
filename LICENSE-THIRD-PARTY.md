# Third-Party Notices & Dependency Licence Inventory (`0.2.12`)

Audited from `cargo metadata --format-version 1` (`lokara_core/Cargo.lock`), `lokara_ui/pubspec.yaml`, and Android platform SDK integrations. **Zero GPL/AGPL/SSPL copyleft dependencies exist in LOKARA.**

## 1. Flutter & Native Platform Dependencies

| Component | Version / Source | SPDX Licence | Purpose |
| :--- | :--- | :--- | :--- |
| Flutter SDK (`flutter`, `flutter_localizations`, `flutter_test`) | `stable` | `BSD-3-Clause` | Cross-platform UI & widget tests |
| `intl` | `any` (`0.20.x`) | `BSD-3-Clause` | Localization & formatting |
| `flutter_lints` | `6.0.0` (dev-only) | `BSD-3-Clause` | Static Dart lint rules |
| Android `MediaCodec` / `MediaMuxer` / `EGL14` / `GLES30` | Android Framework (`API >= 26`) | `Apache-2.0` | Hardware video encoding & Phase 0.2 native 3D surface prototype |
| Google Filament | Planned native backend (`ADR-0002`) | `Apache-2.0` | Primary mobile PBR 3D renderer |

## 2. Rust Workspace Third-Party Crates (`Cargo.lock`)

| Crate | Version | SPDX Licence | Category |
| :--- | :--- | :--- | :--- |
| `glam` | `0.29.3` | `MIT OR Apache-2.0` | Spatial math (`Vec3`, `Mat4`, `Quat`) |
| `serde` / `serde_core` / `serde_derive` | `1.0.230` | `MIT OR Apache-2.0` | Schema & FFI serialization |
| `serde_json` | `1.0.157` | `MIT OR Apache-2.0` | JSON parsing & serialization |
| `thiserror` / `thiserror-impl` | `2.0.21` | `MIT OR Apache-2.0` | Typed error definitions |
| `sha2` | `0.10.9` | `MIT OR Apache-2.0` | Streaming SHA-256 verification |
| `digest` | `0.10.7` | `MIT OR Apache-2.0` | Hash digest traits |
| `block-buffer` | `0.10.4` | `MIT OR Apache-2.0` | SHA-2 block buffer |
| `crypto-common` | `0.1.7` | `MIT OR Apache-2.0` | Crypto common traits |
| `cpufeatures` | `0.2.17` | `MIT OR Apache-2.0` | ARMv8/x86 crypto CPU feature detection |
| `generic-array` | `0.14.7` | `MIT` | Fixed digest arrays |
| `typenum` | `1.20.1` | `MIT OR Apache-2.0` | Type-level array lengths |
| `libc` | `0.2.191` | `MIT OR Apache-2.0` | Standard C types for FFI |
| `cfg-if` | `1.0.5` | `MIT OR Apache-2.0` | Platform conditional compilation |
| `memchr` | `2.8.4` | `Unlicense OR MIT` | Fast byte search |
| `itoa` | `1.0.19` | `MIT OR Apache-2.0` | Fast integer formatting |
| `zmij` | `1.0.23` | `MIT` | Fast float-to-string (`serde_json`) |
| `proc-macro2` | `1.0.107` | `MIT OR Apache-2.0` | Derive macro support |
| `quote` | `1.0.47` | `MIT OR Apache-2.0` | Macro token quoting |
| `syn` | `3.0.10` | `MIT OR Apache-2.0` | Derive macro AST parsing |
| `unicode-ident` | `1.0.27` | `(MIT OR Apache-2.0) AND Unicode-3.0` | Identifier parsing (`syn`) |
| `version_check` | `0.9.5` | `MIT/Apache-2.0` | Rustc build-script helper |

## 3. Planned Phase 8–10 Optional/Modular Dependencies (Evaluated in Phase 0.2)

| Component | Planned Phase | SPDX Licence | Justification |
| :--- | :--- | :--- | :--- |
| `rapier3d` | Phase 8 | `Apache-2.0` | Optional multi-body deterministic physics |
| `llama.cpp` | Phase 10 | `MIT` | Local quantized GGUF inference runtime |
| `quick-xml` / `zip` | Phase 17 | `MIT` / `Apache-2.0` | Pure-Rust 3MF packaging |
