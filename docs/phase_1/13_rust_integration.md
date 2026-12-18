# Phase 1.3 — Rust Integration, Error Mapping, Cancellation & Logging

**Stage:** Phase 1 (`1.3 Rust integration`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Establish a panic-safe, typed Flutter ↔ Rust C-ABI integration with stable error codes, cancellable task tokens, progress event polling, Android ABI compilation (`arm64-v8a`, `x86_64`), debug/release PII-scrubbed logging policy, and dedicated unit/integration tests.

---

## Sub-System Coverage (`1.3.1`–`1.3.10`)

- **`1.3.1`–`1.3.4` Workspace, Library & Typed C-ABI Requests/Responses:**
  - Multi-crate workspace `lokara_core` compiling to `liblokara_bridge.so` (`arm64-v8a`, `x86_64`) via `cargo-ndk`.
  - Every FFI entrypoint uses `catch_unwind` + `BridgeResponse<T>` JSON DTOs (`ok`, `data`, `error`, `error_code`, `recoverable`).
- **`1.3.5` Error Mapping:**
  - `AppError` in `lokara_app` exposes stable machine-readable codes (`ERR_PROJECT`, `ERR_LOGIC`, `ERR_AI_ORCHESTRATOR`, `ERR_INSUFFICIENT_MEMORY`, `ERR_CANCELLED`, `ERR_UNREGISTERED_GENERATOR`) and `is_recoverable()`.
  - Mapped directly into Dart `LokaraBridgeError` and rendered cleanly inside `LokaraErrorView`.
- **`1.3.6`–`1.3.7` Cancellation Token Strategy & Event/Progress Bridge:**
  - `BridgeTaskRegistry` in `lokara_bridge::task_bridge` pairs monotonic `task_id` handles with `CancellationToken`s and `BridgeProgressEvent` snapshots (`lokara_begin_task`, `lokara_poll_task_progress`, `lokara_cancel_task`).
- **`1.3.8` Native Android ABI Builds:**
  - CI builds both `arm64-v8a` and `x86_64` via `cargo ndk -t arm64-v8a -t x86_64 -o ../lokara_ui/android/app/src/main/jniLibs build --release -p lokara_bridge`.
- **`1.3.9` Debug vs Release Logging Policy:**
  - `LogRingBuffer` in `lokara_bridge::task_bridge` suppresses `DEBUG` entries in release builds, scrubs filesystem paths (`<REDACTED_PATH>`), and exposes `lokara_get_logging_policy()` to Flutter UI.
- **`1.3.10` Rust Unit & Integration Test Targets:**
  - Dedicated `#[cfg(test)] mod tests` unit targets inside `lokara_app` and `lokara_bridge`, plus `domain_tests` (`14` tests) and `integration_tests` (`6` tests).

---

## Phase 1.3 Verification Checklist
- [x] `1.3.1` Create Rust workspace (`lokara_core`).
- [x] `1.3.2` Add minimal Rust FFI library (`lokara_bridge`).
- [x] `1.3.3` Connect Flutter and Rust via `dart:ffi`.
- [x] `1.3.4` Add typed request/response models (`BridgeResponse<T>` + Dart DTOs).
- [x] `1.3.5` Add typed error mapping (`AppError::error_code()` -> `LokaraBridgeError`).
- [x] `1.3.6` Add cancellation token strategy (`lokara_begin_task` / `lokara_cancel_task`).
- [x] `1.3.7` Add event/progress bridge (`lokara_poll_task_progress` + `BridgeProgressEvent`).
- [x] `1.3.8` Add native library build for Android ABIs (`arm64-v8a`, `x86_64`).
- [x] `1.3.9` Add debug logging & release PII-scrubbed logging policy (`LogRingBuffer` + `lokara_get_logging_policy`).
- [x] `1.3.10` Add Rust unit-test targets inside crates (`lokara_app`, `lokara_bridge`).
