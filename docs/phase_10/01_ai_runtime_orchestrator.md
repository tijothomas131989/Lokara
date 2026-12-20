# Phase 10 — AI Runtime Orchestrator

**Status:** `DONE_VERIFIED` (Rust Orchestrator, C-ABI FFI, Dart Bridge & Tests) / `IMPLEMENTED_NOT_VERIFIED` (Opt-in Native `llama.cpp` / `ONNX Runtime` Shared Library Link)

## Implemented Sub-Phases
### 10.1 Runtime Adapters (`lokara_app::runtime_orchestrator`)
- Common `InferenceAdapterPort` trait (preserving `ModelRuntimePort` compatibility).
- Typed `ModelLoadRequest`, `InferenceRequest`, `InferenceStreamChunk`, `InferenceResult`, and `RuntimeErrorKind` taxonomy (`InsufficientMemory`, `ThermalThrottled`, `Timeout`, `Cancelled`, `MalformedOutput`, `RuntimeCrashed`, `ModelLoadFailed`).
- `RuntimeBackendKind`: `LlamaCpp`, `OnnxRuntime`, `SherpaOnnx`, `AudioRuntime`, `OfflineDeterministic`.

### 10.2 Memory-Aware & Thermal-Aware Scheduler (`MemoryAwareRuntimeScheduler`)
- Explicit RAM estimate breakdown (`estimate_model_memory_mb`): weights + KV cache (~64 MB / 1K ctx) + runtime overhead (256 MB) + optional GPU overhead (192 MB) + safety headroom (512 MB).
- Enforces **single-model residency** by default; unloads active model before loading the next specialist.
- Automatic context downgrade (`4096 → 2048 → 1024 → 512`) on tight memory and thermal cap (`Elevated → 2048`, `Critical → reject`).
- Persists `TaskCheckpoint` (`persisted_before_unload: true`) strictly **before** unloading native weights and measures memory recovery after unload.

### 10.3 Reliability & Telemetry
- Safe-only retry policy (`Timeout` / `RuntimeCrashed` only; never blindly retries `InsufficientMemory`, `Cancelled`, or `MalformedOutput`).
- `validate_structured_json_output` rejects malformed outputs without crashing.
- `handle_pause_or_low_memory()` safely unloads active resident model on Android lifecycle callbacks.
- `InferenceTimingRecord` bounded ring buffer (`max 32`) tracks elapsed ms, peak RAM, recovery MB, and retries.

## Acceptance Evidence
- `phase_10_acceptance_runs_two_models_sequentially_with_memory_recovery`: executes `qwen3_5_2b` (persists checkpoint, unloads, recovers 5200 MB) → executes `depth_anything_v2_small` (persists checkpoint, unloads, recovers 5200 MB) with zero dual residency.
- C-ABI FFI: `lokara_get_runtime_orchestrator_spec`, `lokara_estimate_model_memory`, `lokara_run_orchestrator_demo`.

## Known Limitations
- Native `llama.cpp` / `ONNX Runtime` C++ `.so` linking remains opt-in so default APKs stay compact (`~46 MB`) and offline-first.
