# Phase 0.2 — Technical Investigations & Prototypes

**Stage:** Phase 0 (`0.2 Technical investigations`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Validate Flutter↔Rust FFI overhead, build a working native 3D surface inside Flutter, probe Android GPU & `MediaCodec` hardware encoders, evaluate local LLM/physics/export formats, and audit 100% of dependency licences before freezing final v1 schemas (`0.3`).

---

## 0.2.1 Prototype Flutter-to-Rust Communication
- **Implementation:** Coarse-grained C-ABI FFI in `lokara_core/crates/lokara_bridge/src/ffi.rs` (`liblokara_bridge.so`) called from `LokaraNativeBridge` (`dart:ffi`).
- **Live Probe (`lokara_benchmark_ffi`):** Benchmarks iterative deterministic math + procedural mesh generation inside Rust across the FFI boundary (`iterations = 200`), reporting total elapsed microseconds and JSON serialization cost directly in Settings.
- **Finding:** Keep high-frequency pointer/vertex arrays coarse-grained (transfer mesh buffers on scene/node change rather than per-frame UI ticks) so FFI stays `< 1 ms` per call.

---

## 0.2.2 Compare Flutter Rust Bridge (`frb`) vs Direct C-ABI FFI
| Criterion | Direct C-ABI `dart:ffi` + `serde_json` | `flutter_rust_bridge` (`v2.x`) |
| :--- | :--- | :--- |
| Codegen / Android Termux Build Friction | Zero build-time codegen step; works anywhere with `cargo-ndk` | Requires `flutter_rust_bridge_codegen` matching Dart & Rust versions |
| Binary Size & Crate Footprint | Minimal (~1.2 MB release `.so` for `arm64-v8a`) | Adds runtime async executor + macro crates |
| Zero-Copy / Async Streams | Manual FFI wrappers needed for typed binary arrays | Built-in `StreamSink`, Rust-opaque handles, automated codecs |
| **Decision** | **Start with clean audited C-ABI boundary (`0.2`–`Phase 2`),** keeping `LokaraRuntimeFacade` DTOs decoupled so FRB v2 can generate typed bindings later if needed |

---

## 0.2.3 Prototype a Native 3D Surface Inside Flutter
- **Implementation:** Connected `TextureRegistry.SurfaceTextureEntry` + `Surface` in `LokaraFilamentViewportPlugin.kt` to a background **EGL14 + OpenGL ES 3.0** render thread (`LokaraGlViewportThread`), mounted in Flutter's `WorldEditorScreen` via `Texture(textureId: _textureId!)`.
- **Rust→GPU Data Flow:** `lokara_get_probe_mesh(seed)` synthesizes a 3D terrain + procedural cube mesh in Rust, passes positions/colors/indices over FFI, uploads them to GLES 3.0 VBO/IBO buffers, and responds live to touch drag orbit and grid toggles.
- **Lifecycle Safety:** Surface pauses rendering on `onPause()` and tears down EGL/Surface cleanly in `onDestroy()` / `disposeSurface()`.

---

## 0.2.4 Compare Google Filament vs `wgpu` on Target Mobile Devices
| Criterion | Google Filament | `wgpu` (Rust WebGPU) |
| :--- | :--- | :--- |
| Mobile PBR / Shadows / Tone Mapping | Production-proven Android mobile PBR, IBL, MSAA, Vulkan & GLES 3.x | Requires writing full PBR lighting, shadow maps, and tone-mapping pipeline from scratch |
| Android Driver Maturity | Extensively battle-tested on Adreno, Mali, PowerVR, Xclipse | Good Vulkan backend, thinner GLES3 fallback on older midrange GPUs |
| Rust Ownership Fit | Wrapped behind `RendererPort` adapter | Pure Rust API |
| **Decision (`ADR-0002`)** | **Use GLES 3.0 `SurfaceTexture` for lightweight Stage 0 probe, then adopt Google Filament behind `RendererPort`** | Keep `RendererPort` renderer-agnostic |

---

## 0.2.5 Test Android GPU Vendors & Driver Behaviour
- Built a live **`getGpuProbeInfo`** inspection method inside `LokaraFilamentViewportPlugin.kt` querying:
  - `GL_VENDOR` (e.g., Qualcomm, ARM, Samsung, Imagination)
  - `GL_RENDERER` (exact Adreno / Mali / Xclipse / PowerVR SKU)
  - `GL_VERSION` & GLSL ES version
  - System Vulkan availability (`FEATURE_VULKAN_HARDWARE_LEVEL` / `VERSION`)
- Surfacing live GPU strings in Settings & World 3D Diagnostics detects driver quirks cleanly before production rendering.

---

## 0.2.6 Test Hardware Video Encoding (`MediaCodec`)
- Upgraded `LokaraMediaCodecExporter.kt` with two real capabilities:
  1. `probeCapabilities`: queries `MediaCodecList(MediaCodecList.REGULAR_CODECS)` for `video/avc` (H.264) & `video/hevc` hardware vs software encoders, `COLOR_FormatSurface` support, and supported resolution/bitrate ranges.
  2. `runProbeEncode`: renders real EGL/GLES test frames into `codec.createInputSurface()` and drains `MediaCodec` + `MediaMuxer` on a background executor thread to verify a non-empty, playable `.mp4` file is generated on device without stalling the UI thread.

---

## 0.2.7 Investigate Local LLM Runtimes & Model Licences
| Runtime | Licence | Android ARM64 Suitability | Notes |
| :--- | :--- | :--- | :--- |
| **`llama.cpp`** | **MIT** | Excellent (`NEON`, `dotprod`, `i8mm`, OpenCL/Vulkan optional) | Clean C/C++ FFI into Rust, native GGUF support, explicit mmap & unload control |
| MLC-LLM | Apache-2.0 | Good (OpenCL TVM) | Heavier TVM toolchain/APK overhead |
| MediaPipe LLM Inference | Apache-2.0 | Good (Pixel/Qualcomm delegates) | Less flexible model/quantization catalogue |
| ONNX Runtime GenAI | MIT | Good | Larger runtime footprint than minimal `llama.cpp` |

Open-weight candidate licences audited for Model Hub (`<= 3` choices/purpose):
- **Qwen 2.5 (1.5B / 3B):** Apache-2.0 (commercial/Play Store friendly with attribution)
- **Phi-3.5-mini / SmolLM2:** MIT / Apache-2.0
- **Gemma 2 / 3 (2B):** Gemma Terms of Use (permitted with attribution & acceptable-use compliance)
- **Llama 3.2 (1B / 3B):** Llama 3.2 Community License (attribution + user terms disclosure)

---

## 0.2.8 Investigate Model File Formats & Quantisation
- **Standard Format:** **GGUF** (single self-contained file with tensor shapes, tokenizer vocab, chat template metadata, and quantization blocks).
- **Recommended Mobile Quantisations:**
  - `Q4_K_M`: Best quality/RAM ratio (~0.65–0.75 bytes/param + ~350–600 MB KV cache @ 4k ctx).
  - `Q4_0`: Minimum-RAM (`4 GB` devices) fallback.
  - `Q5_K_M` / `Q8_0`: Optional only for `12 GB+` Pro tier.
- **Safety Policy:** Parse header sizes + estimate total RSS `(file_size * 1.15 + kv_cache_mb + 250 MB headroom)` BEFORE loading; reject load if free RAM telemetry is insufficient.

---

## 0.2.9 Evaluate Physics Library (`Rapier3D` vs Custom Fixed-Step)
- **`rapier3d` (Apache-2.0):** Pure Rust, supports `enhanced-determinism` feature, capsules/boxes/heightfields, zero C++ FFI issues.
- **Custom `lokara_engine` solver (Active baseline):** Zero external compile bloat, deterministic terrain-height + slope/friction/restitution stepping already tested.
- **Decision:** Keep lightweight fixed-timestep solver in `lokara_engine` for `4 GB` builds, and add `rapier3d` behind a modular crate feature in Phase 8 when multi-body/prop collisions require broadphase/narrowphase joints.

---

## 0.2.10 Evaluate Project Storage & Migration Approach
- **Selected Approach:** Versioned human-inspectable directory layout (`project.json`, `story/`, `world/`, `camera/`, `history/`) with atomic write (`temp -> sync -> validate -> snapshot .bak -> rename`) over SQLite/Isar.
- **Migration:** Monotonic integer `schema_version` in `ProjectManifest`; unsupported newer versions refuse cleanly with clear UI error instead of silently overwriting user work; older supported versions migrate sequentially (`v1 -> v2`) with pre-migration snapshot backup.

---

## 0.2.11 Review STL & 3MF Libraries & Licences
- **Binary STL:** Zero-dependency pure-Rust exporter & reader implemented (`lokara_adapters::export_binary_stl`), metric->mm transform (`1000.0x`), strictly gated behind `EXPT-001` manifold/watertight check.
- **3MF (`.3mf`):** Pure-Rust XML + Open Packaging Convention ZIP (`quick-xml` MIT + `zip` MIT), zero C++ `lib3mf` build complexity on Android/iOS/WASM.

---

## 0.2.12 Dependency Licence Inventory
Complete Cargo + Flutter SPDX audit recorded in [../../LICENSE-THIRD-PARTY.md](../../LICENSE-THIRD-PARTY.md) and embedded in `lokara_domain::tech_investigations`: **all resolved dependencies use permissive licences (`MIT`, `Apache-2.0`, `BSD-3-Clause`, `Unlicense`, `Unicode-3.0`) with zero GPL/AGPL copyleft crates.**

---

## Phase 0.2 Verification Checklist
- [x] `0.2.1` Prototype Flutter-to-Rust communication (`lokara_benchmark_ffi` + `lokara_get_probe_mesh`).
- [x] `0.2.2` Compare Flutter Rust Bridge options & maintenance status.
- [x] `0.2.3` Prototype native 3D surface inside Flutter (`Texture` + EGL14/GLES3 renderer + live Rust mesh).
- [x] `0.2.4` Compare Google Filament and `wgpu` on target devices.
- [x] `0.2.5` Test Android GPU vendors & driver behaviour (`getGpuProbeInfo`).
- [x] `0.2.6` Test hardware video encoding (`MediaCodecList` probe + real surface MP4 encode probe).
- [x] `0.2.7` Investigate local LLM runtimes & model licences.
- [x] `0.2.8` Investigate model file formats & supported quantisation.
- [x] `0.2.9` Evaluate Rapier3D vs custom physics solver.
- [x] `0.2.10` Evaluate project storage & migration approach.
- [x] `0.2.11` Review STL and 3MF libraries & licences.
- [x] `0.2.12` Create dependency licence inventory.
