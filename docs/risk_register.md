# LOKARA Risk Register & Decision Log (`0.1.10`)

## 1. Risk Register

| ID | Risk | Severity | Trigger / Root Cause | Mitigation & Verification Gate | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `R-01` | Mobile RAM exhaustion (`OOM` / LMK kill) when LLM + 3D renderer run together | **Critical** | Loading a 1.5B–3B GGUF model while scene meshes/textures remain resident on a `4–6 GB` phone | Enforce `max_resident_models = 1`; load specialist sequentially, persist validated JSON plan, unload & verify RSS drop before procedural world generation or export | Guarded in `lokara_app` |
| `R-02` | GPU driver quirks across Adreno / Mali / Xclipse / PowerVR | **High** | Driver shader/MSAA/Vulkan bugs on specific Android SoCs | Abstract `RendererPort` with **Google Filament**; ship `Simplified` / `Balanced` / `Advanced` quality tiers; test physical hardware matrix | Architecture frozen (`ADR-0002`) |
| `R-03` | Project corruption if Android kills app mid-save | **Critical** | Process termination or storage full during write of `project.json` or `WORLD_LOGIC_MASTER.md` | Atomic temp-write -> flush -> parse validate -> snapshot previous valid file -> atomic rename + SHA-256 check | Implemented in `lokara_adapters` |
| `R-04` | Arbitrary code execution via Markdown rules or downloaded AI files | **Critical** | Unsanitized rule formulas, prompt injection, or malicious model weights | `lokara_domain` enforces `#![forbid(unsafe_code)]`; rules compile only to bounded `ExprNode` AST + allowlisted Rust ops; AI plans pass strict JSON Schema validator | Enforced in Rust domain |
| `R-05` | UI main-thread freeze / Android ANR on startup | **Critical** | Synchronous disk scanning, FFI init, or diagnostics inside `main()` / `onCreate()` | Frame 1 renders immediately; post-first-frame async dispatch initializes `liblokara_bridge.so`, rules, and diagnostics | Enforced in `MainActivity` & Controller |
| `R-06` | Fake/disconnected UI masking unbuilt backend workflows | **High** | UI lists hardcoded Dart state without calling Rust FFI or rendering live 3D surfaces | **Active lesson applied in Phase 0.1:** every subsystem must expose real FFI state & honest feature status; diagnostics clearly report Native FFI vs Staged status | Being fixed phase-by-phase |
| `R-07` | Non-watertight / non-manifold 3D print exports | **High** | Exporting decorative open meshes directly to `.stl`/`.3mf` | Separate print validation gate (`EXPT-001`) requiring `0` open edges, manifold edges, and wall thickness `>= 1.2 mm` | Implemented in Rust |
| `R-08` | Hardware `MediaCodec` H.264 encoder failures across devices | **High** | Unsupported resolution/bitrate/color-format or missing EOS finalization | Restrict profiles (`720p`/`1080p`), run on background executor, detect incomplete files, never promote unfinalized output | Pending real frame loop (Phase `0.2` / `15`) |
| `R-09` | Corrupted or tampered GGUF model downloads | **High** | Interrupted mobile HTTP transfer or MITM alteration | Range-resumable HTTPS download into staging file + mandatory SHA-256 verification before install | Pending Model Hub UI (Phase `9`) |
| `R-10` | Google Play `targetSdk` or Privacy/AI policy rejection | **Medium** | Outdated `targetSdk`, hidden network calls, or misleading Data Safety answers | `targetSdk 35`, zero silent network calls, explicit consent for identifiable reference photos, [PLAY_STORE_DATA_SAFETY.md](../PLAY_STORE_DATA_SAFETY.md) | Documented |

---

## 2. Architecture & Product Decision Log

| Decision ID | Date | Decision | Rationale | Reference |
| :--- | :--- | :--- | :--- | :--- |
| `D-01` | 2026-12-17 | Use Right-Handed, `+Y` Up, `-Z` Forward, metres, seconds, radians | Aligns `glam`, Google Filament, glTF 2.0, and STL/3MF unit conversion | [ADR-0001](../ADR/ADR-0001-coordinate-system-and-units.md) |
| `D-02` | 2026-12-17 | Start 3D rendering with **Google Filament** behind `RendererPort` | Mature Android PBR/Vulkan/GLES3 mobile performance and zero-copy `SurfaceTexture` | [ADR-0002](../ADR/ADR-0002-3d-renderer-google-filament.md) |
| `D-03` | 2026-12-17 | Target Android `minSdk 26`, `targetSdk 35`, `compileSdk 35` + multi-form-factor Flutter | Covers modern phones, foldables, tablets, TV + Play Store compliance | [ADR-0003](../ADR/ADR-0003-android-sdk-and-cross-platform-targets.md) |
| `D-04` | 2026-12-17 | Sequential local LLM specialists (`1` resident max) + `0` required for baseline | Guarantees LOKARA remains 100% functional on `4 GB` offline devices | [ADR-0004](../ADR/ADR-0004-local-ai-runtime-strategy.md) |
| `D-05` | 2026-12-17 | Coarse-grained Rust C-ABI JSON bridge + Android `MediaCodec` video encoding | Keeps domain `#![forbid(unsafe_code)]`, avoids per-frame FFI chatter, leverages hardware H.264 | [ADR-0005](../ADR/ADR-0005-flutter-rust-ffi-and-mediacodec.md) |
| `D-06` | 2026-12-18 | Incremental Stage-by-Stage Verification (`0.1` -> `0.2` -> `0.3` -> `1`...) | Ensures every phase genuinely wires Rust backend, native platform, and Flutter UI before moving forward | Master Plan Rule `0.3 #12` |
