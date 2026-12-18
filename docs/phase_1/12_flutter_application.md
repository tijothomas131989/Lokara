# Phase 1.2 — Flutter Application Shell

**Stage:** Phase 1 (`1.2 Flutter application`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Establish package metadata, untouched launcher icon pipeline, 20-appearance theme engine, responsive WindowSizeClass navigation, Project/Settings/Diagnostics screens, reusable confirmation/progress/error components, accessibility semantics + scalable text, and connected English/Spanish localization.

---

## Sub-System Coverage (`1.2.1`–`1.2.12`)

- **`1.2.1`–`1.2.3` App Shell, Metadata & Untouched Launcher Assets:**
  - Package `com.lokara.studio` (`minSdk 26`, `targetSdk 35`, `compileSdk 35`) with Leanback Android TV launcher and Play Store `512×512` icon generated losslessly from user artwork via `tools/generate_icons_from_source.py`.
- **`1.2.4`–`1.2.6` Theme, Responsive Layout & Navigation:**
  - 10 Theme Families × Light/Dark = 20 non-AMOLED appearances (`lokara_theme_engine.dart`).
  - `WindowSizeClass` (`Compact` bottom nav, `Medium` rail, `Expanded/TV` drawer + D-pad `FocusTraversalGroup`).
  - Single page title strictly in `LokaraTopBar`.
- **`1.2.7`–`1.2.9` Home, Settings & Diagnostics Screens:**
  - `ProjectsHomeScreen` (with live `LokaraErrorView` recovery), `SettingsScreen` (with Phase `0.1`/`0.2`/`0.3`/`1.1` inspectors, Theme & Language controls), and `DiagnosticsControlCenterScreen` (14-subsystem async audit).
- **`1.2.10` Reusable Dialogs, Progress Indicators & Error Views:**
  - Added [lokara_feedback.dart](../../lokara_ui/lib/core/design_system/widgets/lokara_feedback.dart): `LokaraConfirmDialog`, `LokaraProgressView` (with cancel support), and `LokaraErrorView` (with retry/dismiss).
- **`1.2.11` Accessibility Labels & Scalable Text:**
  - Added `Semantics` button/header/liveRegion/image descriptors across `LokaraCard`, `LokaraPrimaryButton`, `LokaraTopBar`, `LokaraAdaptiveScaffold`, and `ProjectsHomeScreen`.
  - Bounded `MediaQuery.withClampedTextScaling(minScaleFactor: 0.85, maxScaleFactor: 1.65)` in `LokaraApp`, with automatic compact bottom-bar label collapse above `1.45×`.
- **`1.2.12` Connected Localization Foundation (`en` / `es`):**
  - `LokaraStrings.of(context)` wired into `LokaraApp`, `ProjectsHomeScreen`, and live Language switcher in `SettingsScreen`.

---

## Phase 1.2 Verification Checklist
- [x] `1.2.1` Create Flutter app.
- [x] `1.2.2` Set application ID (`com.lokara.studio`) & package metadata.
- [x] `1.2.3` Configure app name (`LOKARA`) and launcher asset pipeline.
- [x] `1.2.4` Create 20-appearance theme system.
- [x] `1.2.5` Create responsive layout foundation.
- [x] `1.2.6` Create navigation structure.
- [x] `1.2.7` Create project home screen.
- [x] `1.2.8` Create settings screen.
- [x] `1.2.9` Create diagnostics screen.
- [x] `1.2.10` Create reusable dialogs, progress indicators & error views.
- [x] `1.2.11` Add accessibility labels & scalable text.
- [x] `1.2.12` Add & connect localisation foundation (`en` / `es`).
