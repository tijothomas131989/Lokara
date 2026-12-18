# LOKARA

Make sophisticated 3D world creation and cinematic production accessible on ordinary mobile devices, including devices with limited memory, without requiring a permanent internet connection, a desktop workstation or a large preinstalled asset library.

**LOKARA** is an offline-first AI-directed procedural 3D world and cinematic creation studio built with a **Dual-Boundary Hexagonal Clean Architecture** (`lokara_ui` in Flutter/Dart + `lokara_core` in Rust + Google Filament 3D rendering).

## Key Documentation

- [ADR-0001: Coordinate System & Units](docs/ADR/ADR-0001-coordinate-system-and-units.md)
- [ADR-0002: 3D Renderer (Google Filament)](docs/ADR/ADR-0002-3d-renderer-google-filament.md)
- [ADR-0003: Cross-Platform & Android SDK Targets](docs/ADR/ADR-0003-android-sdk-and-cross-platform-targets.md)
- [ADR-0004: Local AI Specialist Strategy](docs/ADR/ADR-0004-local-ai-runtime-strategy.md)
- [Phase Status & Changelog](docs/PHASE_STATUS_AND_CHANGELOG.md)
- [Cross-Platform Build Guide](docs/CROSS_PLATFORM_BUILD_GUIDE.md)
- [Contributing & Clean Architecture Rules](docs/CONTRIBUTING.md)
- [Risk Register](docs/risk_register.md) & [Security Threat Model](docs/security_threat_model.md)
- [Privacy Policy Draft](docs/PRIVACY_POLICY_DRAFT.md)
- [Master World Logic Seed (`WORLD_LOGIC_MASTER.md`)](lokara_core/assets/WORLD_LOGIC_MASTER.md)

## Quick Verification

```bash
bash tools/verify_all.sh
```
