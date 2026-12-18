# ADR-0005: Flutter-Rust C-ABI FFI & Native MediaCodec Video Export

- **Status:** Accepted (Phase 1.3 / Phase 6 / Phase 15)
- **Date:** 2026-12-18

## Decision

1. **Audited C-ABI FFI Boundary (`lokara_bridge::ffi`):**
   - `lokara_domain` remains `#![forbid(unsafe_code)]`.
   - `lokara_bridge::ffi` exposes panic-safe `extern "C"` JSON-DTO entrypoints (`lokara_init`, `lokara_ping`, `lokara_create_project`, `lokara_plan_story`, `lokara_run_diagnostics`, `lokara_list_world_rules`, `lokara_free_string`), consumed by `LokaraNativeBridge` (`dart:ffi` on native platforms, safe stub on Web).
2. **Android Native Surface & MediaCodec Channels:**
   - `LokaraFilamentViewportPlugin` registers a zero-copy `TextureRegistry.SurfaceTextureEntry` for Google Filament with pause/destroy lifecycle safety.
   - `LokaraMediaCodecExporter` executes `MediaCodec` (`video/avc`) + `MediaMuxer` (`.mp4`) encoding strictly on a background executor with atomic cancellation and `finally` resource cleanup.
