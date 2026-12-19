# Phase 6.1 — Renderer Selection Prototype

**Status:** `DONE`  
**Primary Sources:**
- [selection.rs](../../lokara_core/crates/lokara_renderer/src/selection.rs)
- [LokaraFilamentViewportPlugin.kt](../../lokara_ui/android/app/src/main/kotlin/com/lokara/studio/LokaraFilamentViewportPlugin.kt)
- [software_viewport_painter.dart](../../lokara_ui/lib/features/world_editor/software_viewport_painter.dart)
- [world_editor_screen.dart](../../lokara_ui/lib/features/world_editor/world_editor_screen.dart)

## Real User Experience on Phone & Laptop

- **Android Phone:** Live zero-copy `EGL14` + `GLES3` `SurfaceTexture` viewport rendering the Rust-generated Mountain Valley terrain + golden marker cube with **single-finger orbit, two-finger pinch-to-zoom, Grid & Wireframe toggles, live Reseed, and real measured FPS / frame-time / vertex / triangle telemetry**.
- **Laptop / Desktop / Web:** Real interactive **3D perspective software rasterizer (`CustomPainter`)** rendering the exact same scene geometry with **drag-to-orbit, mouse-wheel & pinch zoom, Grid & Wireframe toggles, live Reseed, and live frame-time readout** (zero static placeholder icons).
- **In-App Evaluation Modal:** Tap **Compare 6.1** inside the 3D Viewport HUD bar to inspect the live Rust `RendererSelectionReport` comparing Google Filament, `wgpu`, and the Flutter preview rasterizer.

## Evaluation Matrix (`6.1.1`–`6.1.8`)

- **Selected Primary Backend:** `google_filament_pbr` (Apache-2.0) behind `RendererPort`.
- **Active Mobile Prototype:** `android_egl14_gles3_surfacetexture` with live FPS/frame-time/wireframe telemetry.
- **`wgpu` Viability:** Evaluated & deferred due to custom WGSL PBR/shadow shader scope and Android binary size; compatible Apache-2.0/MIT licence for future compute passes.
- **Cross-Platform Preview Fallback:** `flutter_perspective_software_rasterizer` (`< 4 MB`, zero driver requirements, runs identically on Linux/macOS/Windows/Web/Android fallback).
