# ADR-0002: 3D Renderer Selection — Google Filament First with Abstract `RendererPort`

- **Status:** Accepted (Phase 0)
- **Date:** 2026-12-17

## Decision

Start LOKARA's 3D viewport integration with **Google Filament** as the primary native PBR rendering backend, accessed strictly behind the `lokara_app::ports::RendererPort` trait.

## Platform Mapping

- **Android (Phone, Tablet, Foldable, TV):** Filament Vulkan / OpenGL ES 3.x rendering directly to an Android `Surface` / `SurfaceTexture` registered with Flutter's `Texture` widget (`zero CPU-per-frame pixel copies`).
- **iOS / macOS:** Filament Metal backend via `CVPixelBuffer` / `CAMetalLayer` Flutter texture integration.
- **Windows / Linux:** Filament Vulkan / OpenGL desktop surface integration.
- **Web:** Filament WebGL2 / WASM module or abstract viewport preview canvas via `RendererPort`.

## Rationale & Risk Mitigation

- Google Filament provides production-proven mobile PBR, cascaded shadows, tone mapping, environment IBL, and instancing tuned for Adreno, Mali, and Apple GPUs.
- Keeping `RendererPort` decoupled from Filament types in `lokara_domain` and `lokara_app` preserves the option to evaluate or swap in `wgpu` for specific desktop/web targets without altering scene graphs, generators, or UI.
