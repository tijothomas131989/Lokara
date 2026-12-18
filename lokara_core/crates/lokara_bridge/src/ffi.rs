//! Audited C-ABI FFI boundary for Dart `dart:ffi` & Flutter Rust Bridge.
//!
//! All domain logic in `lokara_domain` remains `#![forbid(unsafe_code)]`.
//! Every FFI entrypoint catches panics and returns a heap-allocated UTF-8 JSON
//! string freed via `lokara_free_string`.

use crate::LokaraRuntimeFacade;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::{Mutex, OnceLock};

static FACADE: OnceLock<Mutex<Option<LokaraRuntimeFacade>>> = OnceLock::new();

fn store() -> &'static Mutex<Option<LokaraRuntimeFacade>> {
    FACADE.get_or_init(|| Mutex::new(None))
}

unsafe fn read_c_str(ptr: *const c_char) -> Result<String, String> {
    if ptr.is_null() {
        return Err("null C string pointer".into());
    }
    CStr::from_ptr(ptr)
        .to_str()
        .map(|s| s.to_owned())
        .map_err(|e| format!("invalid UTF-8 string: {e}"))
}

fn into_c_json<T: serde::Serialize>(val: &T) -> *mut c_char {
    let json = serde_json::to_string(val)
        .unwrap_or_else(|e| format!(r#"{{"ok":false,"error":"serialization error: {e}"}}"#));
    CString::new(json)
        .unwrap_or_else(|_| CString::new(r#"{"ok":false,"error":"interior nul byte"}"#).unwrap())
        .into_raw()
}

fn error_c_json(msg: &str) -> *mut c_char {
    into_c_json(&crate::BridgeResponse::<()>::failure(msg))
}

/// Initializes the Rust runtime singleton with an app-managed storage root.
///
/// # Safety
/// `app_data_root` must be a valid, null-terminated UTF-8 C string pointer (or null,
/// in which case a JSON error is returned). The returned pointer must be freed with
/// [`lokara_free_string`].
#[no_mangle]
pub unsafe extern "C" fn lokara_init(
    app_data_root: *const c_char,
    free_ram_mb: u64,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let root = read_c_str(app_data_root)?;
        let facade = LokaraRuntimeFacade::initialize(root, free_ram_mb);
        let ping = facade.ping();
        let mut guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        *guard = Some(facade);
        Ok::<_, String>(ping)
    }));
    match res {
        Ok(Ok(ping)) => into_c_json(&ping),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_init"),
    }
}

#[no_mangle]
pub extern "C" fn lokara_ping() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.ping())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_ping"),
    }
}

/// Creates a versioned project manifest and initial deterministic scene.
///
/// # Safety
/// `project_id`, `title`, `description`, and `timestamp_utc` must be valid,
/// null-terminated UTF-8 C strings. The returned pointer must be freed with
/// [`lokara_free_string`].
#[no_mangle]
pub unsafe extern "C" fn lokara_create_project(
    project_id: *const c_char,
    title: *const c_char,
    description: *const c_char,
    seed: u64,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ttl = read_c_str(title)?;
        let desc = read_c_str(description)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.create_project(&pid, &ttl, &desc, seed, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_create_project"),
    }
}

/// Plans a story into a validated `ProductionPlan` JSON DTO.
///
/// # Safety
/// `project_id` and `story_brief` must be valid, null-terminated UTF-8 C strings.
/// The returned pointer must be freed with [`lokara_free_string`].
#[no_mangle]
pub unsafe extern "C" fn lokara_plan_story(
    project_id: *const c_char,
    story_brief: *const c_char,
    seed: u64,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let brief = read_c_str(story_brief)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.plan_story(&pid, &brief, seed))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_plan_story"),
    }
}

/// Runs all 14 live diagnostic subsystem probes and returns a JSON snapshot.
///
/// # Safety
/// `audited_at_utc` must be a valid, null-terminated UTF-8 C string.
/// The returned pointer must be freed with [`lokara_free_string`].
#[no_mangle]
pub unsafe extern "C" fn lokara_run_diagnostics(audited_at_utc: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let ts = read_c_str(audited_at_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(crate::BridgeResponse::success(
            facade.run_full_diagnostics(&ts),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_diagnostics"),
    }
}

#[no_mangle]
pub extern "C" fn lokara_list_world_rules() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.list_world_rules())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_list_world_rules"),
    }
}

/// Returns the frozen Phase 0.1 Product & Scope specification JSON DTO.
#[no_mangle]
pub extern "C" fn lokara_get_product_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let spec = lokara_domain::product_spec::ProductScopeSpec::v1();
        match spec.validate() {
            Ok(()) => crate::BridgeResponse::success(spec),
            Err(e) => crate::BridgeResponse::failure(e),
        }
    }));
    match res {
        Ok(resp) => into_c_json(&resp),
        Err(_) => error_c_json("panic inside lokara_get_product_spec"),
    }
}

/// Returns the audited Phase 0.2 Technical Investigations & Licence Inventory JSON DTO.
#[no_mangle]
pub extern "C" fn lokara_get_tech_investigations() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let spec = lokara_domain::tech_investigations::TechInvestigationSpec::v1();
        match spec.validate() {
            Ok(()) => crate::BridgeResponse::success(spec),
            Err(e) => crate::BridgeResponse::failure(e),
        }
    }));
    match res {
        Ok(resp) => into_c_json(&resp),
        Err(_) => error_c_json("panic inside lokara_get_tech_investigations"),
    }
}

/// Benchmarks deterministic Rust terrain/math work across the FFI boundary.
#[no_mangle]
pub extern "C" fn lokara_benchmark_ffi(iterations: u32) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.benchmark_ffi(iterations))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_benchmark_ffi"),
    }
}

/// Generates a 3D terrain + marker cube probe mesh JSON DTO from `seed` for the viewport.
#[no_mangle]
pub extern "C" fn lokara_get_probe_mesh(seed: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        crate::BridgeResponse::success(LokaraRuntimeFacade::build_probe_mesh(seed))
    }));
    match res {
        Ok(resp) => into_c_json(&resp),
        Err(_) => error_c_json("panic inside lokara_get_probe_mesh"),
    }
}

/// Returns the frozen Phase 0.3 Architecture Decisions & Contracts JSON DTO.
#[no_mangle]
pub extern "C" fn lokara_get_architecture_decisions() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let spec = lokara_domain::architecture_spec::ArchitectureSpec::v1();
        match spec.validate() {
            Ok(()) => crate::BridgeResponse::success(spec),
            Err(e) => crate::BridgeResponse::failure(e),
        }
    }));
    match res {
        Ok(resp) => into_c_json(&resp),
        Err(_) => error_c_json("panic inside lokara_get_architecture_decisions"),
    }
}

/// Returns Phase 1.1 build version, target arch/OS, build profile, and licence identity JSON DTO.
#[no_mangle]
pub extern "C" fn lokara_get_build_info() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let info = lokara_domain::versioning::BuildVersioningSpec::current();
        match info.validate() {
            Ok(()) => crate::BridgeResponse::success(info),
            Err(e) => crate::BridgeResponse::failure(e),
        }
    }));
    match res {
        Ok(resp) => into_c_json(&resp),
        Err(_) => error_c_json("panic inside lokara_get_build_info"),
    }
}

/// Starts a tracked cancellable FFI task and returns its initial `BridgeProgressEvent` (`1.3.6`/`1.3.7`).
///
/// # Safety
/// `operation` must be a valid, null-terminated UTF-8 C string pointer.
/// The returned pointer must be freed with [`lokara_free_string`].
#[no_mangle]
pub unsafe extern "C" fn lokara_begin_task(operation: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let op = read_c_str(operation)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.begin_task(&op))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_begin_task"),
    }
}

/// Cancels an active task token by `task_id` (`1.3.6`).
#[no_mangle]
pub extern "C" fn lokara_cancel_task(task_id: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.cancel_task(task_id))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_cancel_task"),
    }
}

/// Polls current progress snapshot for `task_id` (`1.3.7`).
#[no_mangle]
pub extern "C" fn lokara_poll_task_progress(task_id: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.poll_task_progress(task_id))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_poll_task_progress"),
    }
}

/// Returns debug/release logging policy & recent PII-scrubbed bridge logs (`1.3.9`).
#[no_mangle]
pub extern "C" fn lokara_get_logging_policy() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.logging_policy())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_logging_policy"),
    }
}

/// Atomically persists the last safe UI session state & active project ID (`1.4.4`/`1.4.5`).
///
/// # Safety
/// `state_json` must be a valid, null-terminated UTF-8 JSON C string matching `UiSessionState`.
#[no_mangle]
pub unsafe extern "C" fn lokara_save_ui_state(state_json: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(state_json)?;
        let parsed: lokara_domain::lifecycle::UiSessionState =
            serde_json::from_str(&raw).map_err(|e| format!("invalid UiSessionState JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.save_ui_state(&parsed))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_save_ui_state"),
    }
}

/// Restores the last safe UI session state (recovering from `.bak` snapshot if corrupt) (`1.4.2`/`1.4.5`).
#[no_mangle]
pub extern "C" fn lokara_load_ui_state() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.load_ui_state())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_load_ui_state"),
    }
}

/// Notifies native runtime of host pause/resume/detached/low-memory transitions (`1.4.1`/`1.4.3`).
///
/// # Safety
/// `event` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_notify_lifecycle_event(
    event: *const c_char,
    memory_pressure: bool,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let ev = read_c_str(event)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.notify_lifecycle_event(&ev, memory_pressure))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_notify_lifecycle_event"),
    }
}

/// Frees a UTF-8 JSON string returned by any `lokara_*` FFI entrypoint.
///
/// # Safety
/// `ptr` must be either null or a pointer previously returned by a `lokara_*`
/// FFI function in this library that has not yet been freed.
#[no_mangle]
pub unsafe extern "C" fn lokara_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}
