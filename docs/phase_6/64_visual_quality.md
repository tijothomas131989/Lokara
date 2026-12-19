# Phase 6.4 — Visual Quality Baseline

**Status:** `DONE`  
**Phase Milestone:** Completes **Phase 6 — Renderer and Interactive 3D Viewport** (`6.1`–`6.4`).  
**Primary Sources:**
- [quality.rs](../../lokara_core/crates/lokara_renderer/src/quality.rs)
- [LokaraFilamentViewportPlugin.kt](../../lokara_ui/android/app/src/main/kotlin/com/lokara/studio/LokaraFilamentViewportPlugin.kt)
- [software_viewport_painter.dart](../../lokara_ui/lib/features/world_editor/software_viewport_painter.dart)
- [world_editor_screen.dart](../../lokara_ui/lib/features/world_editor/world_editor_screen.dart)

## Implemented Sub-Items (`6.4.1`–`6.4.8`)

- **PBR material & environment lighting (`6.4.1`, `6.4.5`):** Metallic-roughness / Blinn-Phong specular baseline + hemispheric sky-zenith and ground-bounce ambient lighting matched to active mood.
- **Shadow baseline (`6.4.2`):** Toggleable height & slope ambient-occlusion valley shadow attenuation on both Android GLES3 and laptop/web software rasterizer.
- **Tone mapping (`6.4.3`):** Real **ACES Filmic**, **Reinhard**, and **Linear** display tone-mapping modes in GLSL and Dart.
- **Anti-aliasing strategy (`6.4.4`):** Preset-driven AA policy (`none` in Preview, `msaa_4x` / anti-aliased rasterization in Final).
- **Fog baseline (`6.4.6`):** Exponential distance fog blended seamlessly into the mood sky color, density clamped `0.05–0.55` per `WEAT-001`.
- **Preview & Final quality presets (`6.4.7`, `6.4.8`):** Instant one-tap switching between **Preview Quality** (Reinhard, shadows off, light fog `0.14`) and **Final Quality** (ACES Filmic, shadows on, AA on, fog `0.22`).
