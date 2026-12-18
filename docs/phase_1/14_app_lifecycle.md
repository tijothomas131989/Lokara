# Phase 1.4 — App Lifecycle, Pause/Resume & Low-Memory State Persistence

**Stage:** Phase 1 (`1.4 App lifecycle`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Handle Android and Flutter lifecycle transitions (`paused`, `inactive`, `hidden`, `detached`, `resumed`), OS low-memory signals (`onTrimMemory`, `onLowMemory`, `didHaveMemoryPressure`), and atomic safe UI session persistence (`ui_state.json` + `.bak`) so active project identity and the last safe studio tab survive process recreation without ever assuming indefinite background execution.

---

## Sub-System Coverage (`1.4.1`–`1.4.6`)

- **`1.4.1` Pause/Resume Lifecycle Handling:**
  - `MainActivity` overrides `onPause()` and `onResume()`, notifying `LokaraFilamentViewportPlugin` (`onHostPause` / `onHostResume`) to halt/resume the EGL14/GLES3 render loop cleanly.
  - `_LokaraAppState` mixes in `WidgetsBindingObserver`, persists safe UI state, notifies Rust `lokara_notify_lifecycle_event`, pauses the Filament surface on `paused`/`inactive`/`hidden`/`detached`, and resumes it on `resumed`.
- **`1.4.2` Process Recreation Handling:**
  - `initializeRuntime()` asynchronously restores `UiSessionState` (`lokara_load_ui_state`) after Frame 1 without blocking `main()` or `onCreate()`, restoring active project identity (falling back safely if missing), last valid studio tab (`0..=5`), theme family, Light/Dark mode, and locale.
- **`1.4.3` Low-Memory Callbacks:**
  - `MainActivity` implements `onTrimMemory(level)` and `onLowMemory()`, pausing the GL surface on `TRIM_MEMORY_UI_HIDDEN` and posting `"onMemoryPressure"` over `com.lokara.studio/runtime_env` on `TRIM_MEMORY_RUNNING_LOW`+ to cancel nonessential native tasks and show `Mem: LOW (<level>)` in Settings.
  - `_LokaraAppState.didHaveMemoryPressure()` mirrors Flutter engine memory-pressure warnings into `LokaraStudioController.handleMemoryPressure()`.
- **`1.4.4` Active Project Identity Persistence:**
  - `lokara_domain::lifecycle::UiSessionState` validates `active_project_id` (non-empty, path-traversal-free) alongside `selected_tab_index`, persisted atomically by `FileUiSessionStore` via `atomic_write_with_snapshot` (`ui_state.json` + `.bak`).
- **`1.4.5` Last Safe UI State Restoration:**
  - Tab switches, theme changes, locale updates, and lifecycle pauses write validated `UiSessionState` snapshots so recreated processes resume on the last safe view without stale or invalid routes.
- **`1.4.6` No Assumed Indefinite Background Execution:**
  - `paused`, `detached`, and memory-pressure callbacks explicitly cancel nonessential native Rust tasks via `CancellationToken` (`cancelActiveNativeTask()`) and release GPU frame pacing rather than holding background execution leases.

---

## Phase 1.4 Verification Checklist
- [x] `1.4.1` Handle pause/resume cleanly (`MainActivity` + `LokaraFilamentViewportPlugin` + `WidgetsBindingObserver`).
- [x] `1.4.2` Handle process recreation cleanly (post-frame `lokara_load_ui_state` restoration).
- [x] `1.4.3` Handle low-memory callbacks (`onTrimMemory`, `onLowMemory`, `didHaveMemoryPressure`).
- [x] `1.4.4` Persist active project identity (`UiSessionState` + `FileUiSessionStore` `.bak` atomic snapshots).
- [x] `1.4.5` Restore last safe UI state cleanly (validated tab index, project ID, theme, locale).
- [x] `1.4.6` Never assume indefinite background execution (`paused`/`detached`/memory pressure cancel nonessential tasks).

---

## Phase 1 Acceptance Checklist
- [x] Fresh APK builds and launches in Android (`lokara-ci.yml`).
- [x] Navigation, theme switching (10 families × Light/Dark), localization (`en`/`es`), diagnostics, and lifecycle persistence run cleanly with zero UI freeze.
- [x] Rust ↔ Flutter FFI handles structured errors, task cancellation, progress events, PII-scrubbed logging, and session state across `arm64-v8a` and `x86_64`.
- [x] Release APK artifacts are verified in CI without regressions.
