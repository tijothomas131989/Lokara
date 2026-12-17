# ADR-0003: Cross-Platform Targets & Modern Android SDK Compatibility

- **Status:** Accepted (Phase 0)
- **Date:** 2026-12-17

## Decision

1. **Android Play Store & Device Coverage:**
   - `compileSdk`: **35** (Android 15)
   - `targetSdk`: **35** (compliant with Google Play target API requirements)
   - `minSdk`: **26** (Android 8.0 Oreo — ensures modern Vulkan/GLES 3.x, `MediaCodec` hardware encoding reliability, scoped storage foundations, and covers maximum active modern devices)
   - ABIs: `arm64-v8a` (primary mobile/tablet/TV), `armeabi-v7a` (legacy fallback where supported by native deps), `x86_64` (emulators/ChromeOS).
2. **Cross-Platform Matrix from Day 1:**
   - Platforms scaffolded in `lokara_ui/`: `android`, `ios`, `macos`, `windows`, `linux`, `web`.
   - Form factors handled via a single responsive codebase using `WindowSizeClass` (`Compact`, `Medium`, `Expanded`, `Large`, `ExtraLarge`), foldable `DisplayFeature` awareness, pointer/keyboard desktop ergonomics, and Android TV / Google TV D-pad `FocusTraversalGroup` + Leanback intent support.
3. **App Icon Preservation:**
   - The user-provided LOKARA icon artwork is preserved **pixel-for-pixel** (no artistic edits or cropping of key elements), formatted cleanly into Play Store (`512x512` PNG), Android mipmaps + TV banner/icon, iOS `AppIcon`, macOS, Windows `.ico`, Linux desktop, and Web PWA icons.
