# ADR-0002 (Rev 2): 3D Renderer Architecture — Active EGL14/GLES30 Backend with Google Filament PBR Roadmap

- **Status:** Accepted — **Revised 2026-12-19** (supersedes original Rev 1 claim that Filament was already integrated)
- **Date:** 2026-12-19 (original 2026-12-17)

## Fresh Source Verification (Finding)

Direct inspection of `lokara_ui/android/app/build.gradle.kts` and `lokara_ui/android/app/src/main/kotlin/com/lokara/studio/LokaraFilamentViewportPlugin.kt` confirmed:

- **Zero `com.google.android.filament` Gradle dependencies** are currently linked in `build.gradle.kts` (only ProGuard `-keep` / `-dontwarn` rules exist in `proguard-rules.pro`).
- The **actual active Android renderer** is **custom OpenGL ES 3.0 (`android.opengl.EGL14` + `GLES30`)** with custom GLSL shaders running on a dedicated background thread rendering directly into a Flutter `Texture` / `SurfaceTexture` (`zero per-frame CPU pixel copies`).
- The **actual active desktop / laptop / web / test fallback renderer** is **`LokaraSoftware3dPainter`** (pure-Dart 3D perspective software rasterizer).

## Revised Decision

1. **Standardize on the truth across code and docs:**
   - **Active Android backend:** `android_gles3_egl14` (zero extra native binary bloat, runs API 26+, safe for ~4 GB RAM devices, already passing CI APK builds).
   - **Active Desktop / Web / Test backend:** `flutter_software_raster` (`LokaraSoftware3dPainter`).
   - **Planned Future Production PBR Upgrade (`DEFERRED`):** `google_filament_pbr` behind `lokara_app::RendererPort` and `lokara_renderer::RendererCapabilities`.
2. **Code alignment:**
   - `lokara_renderer::FilamentViewportState::default()` now reports `backend_name: "android_gles3_egl14"` and `planned_pbr_backend: "google_filament_pbr"`.
   - `lokara_renderer::RendererCapabilities::active_android_gles3()` explicitly exposes `supports_gles3: true`, `supports_surface_texture: true`, `supports_hardware_pbr_ibl: false`, `supports_cascaded_shadows: false`.
3. **Why keep GLES3 right now instead of force-adding Filament:**
   - Adding Filament AAR + native C++ libs increases APK size substantially and requires physical Adreno/Mali GPU testing before swapping out a verified working GLES3 viewport.
   - Keeping GLES3 active while preserving `RendererPort` and ProGuard rules allows a clean, feature-flagged Filament upgrade later without rewriting `lokara_domain`, `lokara_engine`, or Flutter UI.
