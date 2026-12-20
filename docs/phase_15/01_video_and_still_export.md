# Phase 15 — Video and Still-Image Export

**Date:** 2026-12-20  
**Authoritative Module:** `lokara_core/crates/lokara_engine/src/export_pipeline.rs`  
**FFI Entrypoints:** `lokara_get_export_pipeline_spec`, `lokara_validate_export_job`, `lokara_run_export_pipeline_demo`  
**Android Native Handler:** `lokara_ui/android/app/src/main/kotlin/com/lokara/studio/LokaraMediaCodecExporter.kt` (`probeCapabilities`, `startExport`, `runProbeEncode`, `cancelExport`)  
**Flutter UI:** `RenderStudioScreen` & `ExportCenterScreen` via `LokaraStudioController` (`validateExportJob`, `exportProjectMedia`, `cancelActiveExport`, `listRealExports`)

## Scope & Implementation Summary

### 15.1 Render Queue (`DONE_VERIFIED` Rust + CI)
- `RenderJobSpec` validates project ID, non-empty & existing `shot_ids`, finite duration, FPS (`15..=60`), resolution (`Sd480`, `Hd720`, `Fhd1080`, `Uhd4k`), quality (`Draft`, `Balanced`, `Cinematic`), and available storage headroom (`1.5×` estimated output, minimum `32 MB`).
- `validate_render_job` computes exact `total_frames`, `target_video_bitrate_bps`, `audio_bitrate_bps`, `estimated_output_bytes`, `estimated_output_mb`, `required_free_mb_with_headroom`, and H.264 profile (`AVCProfileMain` / `AVCProfileHigh`).
- `RenderStudioScreen` displays an honest empty queue on startup, validates jobs through `validateExportJob(...)` (backed by Rust FFI on Android), enqueues real jobs on `Preview Render` / `Start Final Render`, and exposes `Pause All` / `Resume All` (wired to `cancelActiveExport()`) and `Clear Done`.

### 15.2 Encoding (`PARTIALLY_IMPLEMENTED` — offscreen test-clip encode; live scene & AAC mux pending)
- `LokaraMediaCodecExporter.kt` probes hardware `video/avc` encoders (`COLOR_FormatSurface`, max dimensions), runs H.264/MP4 encoding via `MediaCodec` + `MediaMuxer`, and supports cancellation via `cancelExport`.
- `exportProjectMedia` writes sidecar reproducibility metadata (`<output>.meta.json` with `project_id`, `world_seed`, `generator_version`, `codec`, `profile`, dimensions, FPS, duration, UTC timestamp).
- **Honest gap:** `LokaraMediaCodecExporter.kt` currently invokes `encodeSurfaceTestClip(...)` (synthetic surface clip, without live 3D world frame rendering or AAC audio muxing).

### 15.3 Still Image (`DONE_VERIFIED` snapshot copy + metadata / `PARTIALLY_IMPLEMENTED` arbitrary camera/time render)
- `StillImageExportSpec` defines `project_id`, `camera_id`, `time_s`, dimensions, format, `world_seed`, and `generator_version`.
- `ExportCenterScreen` exports the saved project snapshot PNG (`projects/<id>/cache/thumbnail.png`) into `<runtimeDataDir>/exports/` with optional `.meta.json` sidecar, or atomically exports `Scene Plan` / `Backup` JSON via `.tmp` + rename.
- Lists real files via `listRealExports()` with an honest empty state when no exports exist.

### 15.4 Export Recovery (`DONE_VERIFIED` Rust + CI / `IMPLEMENTED_NOT_VERIFIED` physical device)
- `RenderJobCheckpoint::recover_on_startup()` transitions interrupted `Rendering`/`Queued` states to `IncompleteNeedsRecovery`.
- `RenderJobCheckpoint::finalize_verified()` rejects incomplete frame counts (`ERR_INCOMPLETE_EXPORT`) and refuses to mark `.tmp` paths as final (`ERR_TEMP_NOT_FINAL`).
- Physical-device interrupted export verification remains pending (no physical Android phone connected in this environment).

## Verification Evidence
- Rust unit tests: `phase_15_acceptance_validates_recovers_and_refuses_incomplete_tmp`, `rejects_unknown_shot_ids_and_empty_project`.
- C-ABI FFI integration test: `phase_15_export_pipeline_validation_and_recovery_ffi_work`.
- Flutter widget tests: `Concept RenderStudio` (honest empty queue, computed `~46 MB` 4K estimate, `Pause All`/`Resume All` toggle, MediaCodec preparation row) and `Concept ExportCenter` (honest empty exports state, format switching, 20 themes).
