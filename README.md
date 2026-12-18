# LOKARA

> **Make sophisticated 3D world creation and cinematic production accessible on ordinary mobile devices (`4 GB` RAM+), without requiring a permanent internet connection, a desktop workstation, or a large preinstalled asset library.**

**LOKARA** is an offline-first, AI-directed procedural 3D world and cinematic creation studio built with a **Dual-Boundary Hexagonal Clean Architecture** (`lokara_ui` in Flutter/Dart + `lokara_core` in Rust + Android GLES3 / Google Filament rendering + hardware `MediaCodec`).

---

## Repository Structure (`1.1.1`)

- `lokara_core/` — Pure Rust workspace (`lokara_domain`, `lokara_engine`, `lokara_app`, `lokara_adapters`, `lokara_renderer`, `lokara_bridge`)
- `lokara_ui/` — Cross-platform Flutter app (`android`, `ios`, `macos`, `windows`, `linux`, `web`) with 20-appearance theme engine & live native 3D viewport
- `docs/` — Phase-by-phase specs (`phase_0/`, `phase_1/`), ADRs (`docs/ADR/`), Security & Play Data Safety docs
- `tools/` — Unified verification (`verify_all.sh`), hardcoded color lint, and untouched cross-platform icon pipeline
- `.github/workflows/` — Continuous integration, Rust/Flutter test gates, and release Android `.apk` builds

## Key Documentation

- [Stage 0: Product Scope (`0.1`)](docs/phase_0/01_product_and_scope.md) | [Tech Investigations (`0.2`)](docs/phase_0/02_technical_investigations.md) | [Architecture Contracts (`0.3`)](docs/phase_0/03_architecture_decisions.md)
- [Phase 1.1: Repository, Build & Versioning](docs/phase_1/11_repository_foundation.md)
- [Cross-Platform Debug & Release Build Guide](docs/CROSS_PLATFORM_BUILD_GUIDE.md)
- [Contributing & Clean Architecture Rules](docs/CONTRIBUTING.md)
- [Phase Status & Changelog](docs/PHASE_STATUS_AND_CHANGELOG.md)
- [Risk Register](docs/risk_register.md) & [Security Threat Model](docs/security_threat_model.md)
- [Licence (Apache-2.0)](LICENSE) & [Third-Party SPDX Inventory](LICENSE-THIRD-PARTY.md)

## Quick Verification (`1.1.5`)

```bash
bash tools/verify_all.sh
```
