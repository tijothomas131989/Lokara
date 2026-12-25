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

/// Lists all discovered projects with health status, schema version, and byte footprint (`2.1`).
#[no_mangle]
pub extern "C" fn lokara_list_projects() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.list_projects())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_list_projects"),
    }
}

/// Creates a versioned project with explicit quality tier (`2.1.1`).
///
/// # Safety
/// All C string pointers must be valid null-terminated UTF-8 strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_create_project_with_tier(
    project_id: *const c_char,
    title: *const c_char,
    description: *const c_char,
    seed: u64,
    quality_tier: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ttl = read_c_str(title)?;
        let desc = read_c_str(description)?;
        let tier = read_c_str(quality_tier)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.create_project_with_tier(&pid, &ttl, &desc, seed, &tier, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_create_project_with_tier"),
    }
}

/// Opens a project, updates `last_opened_utc`, and checks version compatibility (`2.1.2`/`2.1.9`).
///
/// # Safety
/// `project_id` and `timestamp_utc` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_open_project(
    project_id: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.open_project_and_touch(&pid, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_open_project"),
    }
}

/// Renames a project and bumps revision atomically (`2.1.3`).
///
/// # Safety
/// All C string pointers must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_rename_project(
    project_id: *const c_char,
    next_title: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ttl = read_c_str(next_title)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.rename_project(&pid, &ttl, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_rename_project"),
    }
}

/// Duplicates an existing project into a new ID cleanly (`2.1.4`).
///
/// # Safety
/// All C string pointers must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_duplicate_project(
    source_id: *const c_char,
    new_id: *const c_char,
    new_title: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let src = read_c_str(source_id)?;
        let dst = read_c_str(new_id)?;
        let ttl = read_c_str(new_title)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.duplicate_project(&src, &dst, &ttl, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_duplicate_project"),
    }
}

/// Archives or unarchives a project atomically (`2.1.5`).
///
/// # Safety
/// `project_id` and `timestamp_utc` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_set_project_archived(
    project_id: *const c_char,
    archived: bool,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.set_project_archived(&pid, archived, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_set_project_archived"),
    }
}

/// Permanently deletes a project directory (`2.1.6`).
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_delete_project(project_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.delete_project(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_delete_project"),
    }
}

/// Recovers a corrupted project from `.bak` snapshot or deterministic rebuild (`2.1.10`).
///
/// # Safety
/// `project_id` and `timestamp_utc` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_recover_project(
    project_id: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.recover_project(&pid, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_recover_project"),
    }
}

/// Inspects Phase 2.2 project folder layout, classification breakdown & schema metadata.
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_inspect_project_structure(
    project_id: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.inspect_project_structure(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_inspect_project_structure"),
    }
}

/// Purges only `generated/` regenerable cache while preserving all Source Data (`2.2.8`).
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_clear_project_cache(project_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.clear_project_cache(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_clear_project_cache"),
    }
}

/// Runs Phase 2.3 SHA-256 & incomplete `.tmp` integrity audit for `project_id`.
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_verify_project_integrity(
    project_id: *const c_char,
    available_storage_mb: u64,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.verify_project_integrity(&pid, available_storage_mb))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_verify_project_integrity"),
    }
}

/// Removes orphan `.tmp` / `.part` incomplete write files after recovery (`2.3.5`).
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_cleanup_project_tmp(project_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.cleanup_project_tmp(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_cleanup_project_tmp"),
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

/// Returns Phase 3.1 Master World Logic taxonomies, conventions, units & limitations.
#[no_mangle]
pub extern "C" fn lokara_get_master_logic_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.get_master_logic_spec())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_master_logic_spec"),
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

/// Returns Phase 3.2 writable active world logic copy & recovery status.
#[no_mangle]
pub extern "C" fn lokara_get_logic_storage_status() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.get_logic_storage_status())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_logic_storage_status"),
    }
}

/// Reads the full active writable `WORLD_LOGIC_ACTIVE.md` Markdown content.
#[no_mangle]
pub extern "C" fn lokara_read_active_world_logic_markdown() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.read_active_world_logic_markdown())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_read_active_world_logic_markdown"),
    }
}

/// Strictly validates Markdown & rule registry before snapshotting `.bak` recovery and atomically replacing `WORLD_LOGIC_ACTIVE.md`.
///
/// # Safety
/// `next_markdown` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_commit_world_logic_markdown(
    next_markdown: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let md = read_c_str(next_markdown)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.commit_world_logic_markdown(&md))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_commit_world_logic_markdown"),
    }
}

/// Explicitly restores `WORLD_LOGIC_ACTIVE.md` back to the curated read-only master seed (saving `.bak` recovery first).
#[no_mangle]
pub extern "C" fn lokara_restore_default_world_logic() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.restore_default_world_logic())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_restore_default_world_logic"),
    }
}

/// Restores `WORLD_LOGIC_ACTIVE.md` from the pre-edit `.bak` recovery snapshot.
#[no_mangle]
pub extern "C" fn lokara_rollback_world_logic_recovery() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.rollback_world_logic_recovery())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_rollback_world_logic_recovery"),
    }
}

/// Validates Markdown & rule schema cleanly without modifying `WORLD_LOGIC_ACTIVE.md`, returning line + rule ID issues (Phase 3.3).
///
/// # Safety
/// `markdown` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_validate_world_logic_markdown(
    markdown: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let md = read_c_str(markdown)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.validate_world_logic_markdown(&md))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_validate_world_logic_markdown"),
    }
}

/// Executes a bounded indexed query across `RuleRegistry` (categories, tags, keywords, scope, rule_type, dependencies) (Phase 3.4).
///
/// # Safety
/// `query_json` must be a valid, null-terminated UTF-8 JSON string matching `RuleRetrievalQuery`.
#[no_mangle]
pub unsafe extern "C" fn lokara_query_world_logic_registry(
    query_json: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(query_json)?;
        let query: lokara_domain::logic::RuleRetrievalQuery = serde_json::from_str(&raw)
            .map_err(|e| format!("invalid RuleRetrievalQuery JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.query_world_logic_registry(&query))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_query_world_logic_registry"),
    }
}

/// Discards and rebuilds the disposable in-memory `RuleRegistry` index from `WORLD_LOGIC_ACTIVE.md` (Phase 3.4).
#[no_mangle]
pub extern "C" fn lokara_rebuild_world_logic_index() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.rebuild_world_logic_index())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_rebuild_world_logic_index"),
    }
}

/// Looks up direct, transitive, and reverse dependent rule IDs for a rule (Phase 3.4).
///
/// # Safety
/// `rule_id` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_lookup_rule_dependencies(rule_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let rid = read_c_str(rule_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.lookup_rule_dependencies(&rid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_lookup_rule_dependencies"),
    }
}

/// Runs Phase 3.5 structured conflict analysis for an incoming `WorldRule` JSON payload.
///
/// # Safety
/// `rule_json` must be a valid, null-terminated UTF-8 JSON string matching `WorldRule`.
#[no_mangle]
pub unsafe extern "C" fn lokara_analyze_rule_conflicts(rule_json: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(rule_json)?;
        let rule: lokara_domain::logic::WorldRule =
            serde_json::from_str(&raw).map_err(|e| format!("invalid WorldRule JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.analyze_rule_conflicts(&rule))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_analyze_rule_conflicts"),
    }
}

/// Phase 3.6.10 generates the lowest unused unique `PREFIX-NNN` rule ID for a category.
///
/// # Safety
/// `category` must be a valid, null-terminated UTF-8 string.
#[no_mangle]
pub unsafe extern "C" fn lokara_generate_rule_id(category: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let cat = read_c_str(category)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.generate_rule_id(&cat))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_rule_id"),
    }
}

/// Phase 3.6.13–3.6.14 validates a single `WorldRule` and runs its declared test cases.
///
/// # Safety
/// `rule_json` must be a valid, null-terminated UTF-8 JSON string matching `WorldRule`.
#[no_mangle]
pub unsafe extern "C" fn lokara_evaluate_rule_tests(rule_json: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(rule_json)?;
        let rule: lokara_domain::logic::WorldRule =
            serde_json::from_str(&raw).map_err(|e| format!("invalid WorldRule JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.evaluate_rule_tests(&rule))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_evaluate_rule_tests"),
    }
}

/// Phase 3.7 returns the safe execution limits, forbidden capabilities, and 11 Rust bindings.
#[no_mangle]
pub extern "C" fn lokara_get_safe_execution_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.get_safe_execution_spec())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_safe_execution_spec"),
    }
}

/// Phase 3.7 executes a rule operation inside the budgeted, reviewed Rust sandbox.
///
/// # Safety
/// `request_json` must be a valid, null-terminated UTF-8 JSON string matching `SafeExecutionRequest`.
#[no_mangle]
pub unsafe extern "C" fn lokara_execute_safe_rule_op(request_json: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(request_json)?;
        let req: lokara_domain::logic::safe_exec::SafeExecutionRequest = serde_json::from_str(&raw)
            .map_err(|e| format!("invalid SafeExecutionRequest JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.execute_safe_rule_op(&req))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_execute_safe_rule_op"),
    }
}

/// Phase 3.8.2 runs the default scenario suite across every active world logic rule.
#[no_mangle]
pub extern "C" fn lokara_run_logic_scenario_suite() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.run_logic_scenario_suite())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_logic_scenario_suite"),
    }
}

/// Phase 3.8.4 lists persisted `WORLD_LOGIC_ACTIVE.md` revision snapshots newest-first.
#[no_mangle]
pub extern "C" fn lokara_list_logic_revisions() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.list_logic_revisions())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_list_logic_revisions"),
    }
}

/// Phase 3.8.5 structurally diffs two persisted revision IDs (or `"active"`).
///
/// # Safety
/// `base_id` and `target_id` must be valid, null-terminated UTF-8 strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_compare_logic_revisions(
    base_id: *const c_char,
    target_id: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let b = read_c_str(base_id)?;
        let t = read_c_str(target_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.compare_logic_revisions(&b, &t))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_compare_logic_revisions"),
    }
}

/// Phase 3.8.6 validates SHA-256 checksum & restores a persisted revision snapshot.
///
/// # Safety
/// `revision_id` must be a valid, null-terminated UTF-8 string.
#[no_mangle]
pub unsafe extern "C" fn lokara_restore_logic_revision(revision_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let id = read_c_str(revision_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.restore_logic_revision(&id))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_restore_logic_revision"),
    }
}

/// Phase 3.8.7 exports the active validated `WORLD_LOGIC_ACTIVE.md` with SHA-256 checksum.
#[no_mangle]
pub extern "C" fn lokara_export_world_logic_markdown() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.export_world_logic_markdown())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_export_world_logic_markdown"),
    }
}

/// Phase 3.8.7 validates & atomically imports master Markdown without losing the active copy on failure.
///
/// # Safety
/// `markdown` must be a valid, null-terminated UTF-8 string.
#[no_mangle]
pub unsafe extern "C" fn lokara_import_world_logic_markdown(
    markdown: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let md = read_c_str(markdown)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.import_world_logic_markdown(&md))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_import_world_logic_markdown"),
    }
}

/// Phase 3.8.8 detects malformed active Markdown and recovers from `.bak`, revision history, or seed.
#[no_mangle]
pub extern "C" fn lokara_recover_world_logic_if_malformed() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.recover_world_logic_if_malformed())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_recover_world_logic_if_malformed"),
    }
}

/// Phase 4.1 returns the canonical units, coordinate handedness, axes, spaces, conversions & precision policy.
#[no_mangle]
pub extern "C" fn lokara_get_spatial_coordinate_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let resp = crate::BridgeResponse::success(lokara_domain::math::SpatialCoordinateSpec::v1());
        Ok::<_, String>(resp)
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_spatial_coordinate_spec"),
    }
}

/// Phase 4.2 returns the Math Primitives capability contract (vectors, quats, splines, easing, safe zero handling).
#[no_mangle]
pub extern "C" fn lokara_get_math_primitives_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::math::MathPrimitivesSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_math_primitives_spec"),
    }
}

/// Phase 4.3 returns the Spatial Queries capability contract (AABB, OBB SAT, sphere, frustum, grid index).
#[no_mangle]
pub extern "C" fn lokara_get_spatial_queries_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::math::SpatialQueriesSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_spatial_queries_spec"),
    }
}

/// Phase 4.4 executes the 6 deterministic spatial & mathematics validation suites.
#[no_mangle]
pub extern "C" fn lokara_run_spatial_validation_suite() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::math::run_spatial_validation_suite(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_spatial_validation_suite"),
    }
}

/// Phase 5.1 returns the canonical Mesh Representation contract (vertex layout, topology, tangents, slots, metadata).
#[no_mangle]
pub extern "C" fn lokara_get_mesh_representation_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::geometry::MeshRepresentationSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_mesh_representation_spec"),
    }
}

/// Phase 5.2 returns the Procedural Mesh Operations contract (primitives, terrain grid, subdivide, simplify, merge, split, validate).
#[no_mangle]
pub extern "C" fn lokara_get_mesh_operations_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::geometry::MeshOperationsSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_mesh_operations_spec"),
    }
}

/// Phase 5.3 returns the Procedural Generator Framework contract (interface, schemas, seed, cancel, progress, budget, cache).
#[no_mangle]
pub extern "C" fn lokara_get_generator_framework_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::geometry::GeneratorFrameworkSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_generator_framework_spec"),
    }
}

/// Phase 5.4 runs batching, GPU instancing, LOD generation, cache budget & seed-reproducibility benchmark.
#[no_mangle]
pub extern "C" fn lokara_run_geometry_perf_benchmark(seed: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::geometry::run_geometry_performance_benchmark(seed, 4096),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_geometry_perf_benchmark"),
    }
}

/// Phase 6.1 returns the Filament vs wgpu vs software preview renderer selection prototype report.
#[no_mangle]
pub extern "C" fn lokara_get_renderer_selection_report() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_renderer::RendererSelectionReport::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_renderer_selection_report"),
    }
}

/// Phase 6.2 returns the renderer integration contract (lights, moods, materials, lifecycle, copy policy).
#[no_mangle]
pub extern "C" fn lokara_get_renderer_integration_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_renderer::RendererIntegrationSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_renderer_integration_spec"),
    }
}

/// Phase 6.3 returns the viewport controls contract (orbit, pan, free-fly, gizmos, axes, debug views, overlays).
#[no_mangle]
pub extern "C" fn lokara_get_viewport_controls_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_renderer::ViewportControlsSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_viewport_controls_spec"),
    }
}

/// Phase 6.4 returns the visual quality contract (PBR, shadows, ACES/Reinhard tone mapping, AA, fog, presets).
#[no_mangle]
pub extern "C" fn lokara_get_visual_quality_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_renderer::VisualQualitySpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_visual_quality_spec"),
    }
}

/// Phase 7.1 returns the deterministic terrain system capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_terrain_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::terrain::TerrainSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_terrain_system_spec"),
    }
}

/// Phase 7.1 generates a deterministic chunk mesh with material-layer colors and seam audit stats.
///
/// # Safety
/// `profile_slug` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_generate_terrain_preview(
    seed: u64,
    profile_slug: *const c_char,
    mountain_height_m: f32,
    cliff_steps: u32,
    resolution: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let slug = read_c_str(profile_slug)?;
        let payload = lokara_engine::terrain::build_terrain_preview_payload(
            seed,
            &slug,
            mountain_height_m,
            cliff_steps,
            resolution,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_terrain_preview"),
    }
}

/// Phase 7.1 queries the terrain collision field at `(world_x, world_z)`.
///
/// # Safety
/// `profile_slug` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_probe_terrain_ground(
    seed: u64,
    profile_slug: *const c_char,
    mountain_height_m: f32,
    cliff_steps: u32,
    world_x: f32,
    world_z: f32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let slug = read_c_str(profile_slug)?;
        let profile = lokara_engine::terrain::TerrainProfileId::from_slug(&slug);
        let mut cfg = lokara_engine::terrain::TerrainProfileConfig::from_profile(profile);
        cfg.mountain_height_m = mountain_height_m;
        cfg.cliff_steps = cliff_steps;
        cfg.cliff_strength = if cliff_steps == 0 {
            0.0
        } else if profile == lokara_engine::terrain::TerrainProfileId::TerracedCanyons {
            0.78
        } else {
            0.42
        };
        let collider = lokara_engine::terrain::TerrainCollisionField::new(seed, cfg, 38.0);
        Ok::<_, String>(crate::BridgeResponse::success(
            collider.probe(world_x, world_z),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_probe_terrain_ground"),
    }
}

/// Phase 7.2 returns the connected territories capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_connected_territories_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::territories::ConnectedTerritoriesSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_connected_territories_spec"),
    }
}

/// Phase 7.2 generates a stitched 2×2 multi-biome world with zero-crack seam audit & identity checksum.
#[no_mangle]
pub extern "C" fn lokara_generate_connected_territories_preview(
    seed: u64,
    blend_width_m: f32,
    per_chunk_res: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let payload = lokara_engine::territories::build_connected_territories_preview(
            seed,
            blend_width_m,
            per_chunk_res,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_connected_territories_preview"),
    }
}

/// Phase 7.3 returns the procedural water, river & waterfall capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_water_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::water::WaterSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_water_system_spec"),
    }
}

/// Phase 7.3 generates a carved riverbed valley + flowing water ribbon + waterfall cascade with intersection checks.
#[no_mangle]
pub extern "C" fn lokara_generate_water_system_preview(
    seed: u64,
    water_level_offset_m: f32,
    flow_phase: f32,
    grid_res: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let payload = lokara_engine::water::build_water_system_preview(
            seed,
            water_level_offset_m,
            flow_phase,
            grid_res,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_water_system_preview"),
    }
}

/// Phase 7.4 returns the vegetation & natural props capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_vegetation_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::vegetation::VegetationSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_vegetation_system_spec"),
    }
}

/// Phase 7.4 generates slope-aware trees (trunk/branches/leaf clusters), grass tufts, boulders & wind sway.
///
/// # Safety
/// `biome_slug` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_generate_vegetation_preview(
    seed: u64,
    biome_slug: *const c_char,
    wind_strength: f32,
    wind_phase: f32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let biome = read_c_str(biome_slug)?;
        let payload = lokara_engine::vegetation::build_vegetation_preview(
            seed,
            &biome,
            wind_strength,
            wind_phase,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_vegetation_preview"),
    }
}

/// Phase 7.5 returns the parametric architecture & props capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_architecture_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::architecture::ArchitectureSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_architecture_system_spec"),
    }
}

/// Phase 7.5 generates walls/roof/doors/windows, arched bridge, stepping stones, furniture & constraint checks.
///
/// # Safety
/// `preset_slug` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_generate_architecture_preview(
    seed: u64,
    preset_slug: *const c_char,
    floors: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let preset = read_c_str(preset_slug)?;
        let payload =
            lokara_engine::architecture::build_architecture_preview(seed, &preset, floors);
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_architecture_preview"),
    }
}

/// Phase 7.6 returns the world streaming capability contract (completes Phase 7).
#[no_mangle]
pub extern "C" fn lokara_get_world_streaming_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::streaming::WorldStreamingSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_world_streaming_spec"),
    }
}

/// Phase 7.6 builds a priority-streamed chunk world mesh around `(cam_x, cam_z)` under `pressure_slug`.
///
/// # Safety
/// `pressure_slug` must be a valid, null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_generate_world_streaming_preview(
    seed: u64,
    cam_x: f32,
    cam_z: f32,
    pressure_slug: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pressure = read_c_str(pressure_slug)?;
        let payload =
            lokara_engine::streaming::build_world_streaming_preview(seed, cam_x, cam_z, &pressure);
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_world_streaming_preview"),
    }
}

/// Persists durable generated-world state (`world/world_state.json`) atomically with backup & checksum.
///
/// # Safety
/// `project_id` and `world_state_json` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_save_world_state(
    project_id: *const c_char,
    world_state_json: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let raw = read_c_str(world_state_json)?;
        let state: lokara_engine::world_persistence::SavedWorldState =
            serde_json::from_str(&raw).map_err(|e| format!("invalid SavedWorldState JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.save_world_state(&pid, &state))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_save_world_state"),
    }
}

/// Loads durable generated-world state (`world/world_state.json`) with `.bak` recovery.
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_load_world_state(project_id: *const c_char) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.load_world_state(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_load_world_state"),
    }
}

/// Persists durable territory identities (`world/territories.json`) atomically with backup & checksum.
///
/// # Safety
/// `project_id` and `territories_json` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_save_territory_identities(
    project_id: *const c_char,
    territories_json: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let raw = read_c_str(territories_json)?;
        let records: Vec<lokara_engine::world_persistence::SavedTerritoryIdentity> =
            serde_json::from_str(&raw)
                .map_err(|e| format!("invalid SavedTerritoryIdentity list JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.save_territory_identities(&pid, &records))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_save_territory_identities"),
    }
}

/// Loads durable territory identities (`world/territories.json`) with `.bak` recovery.
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_load_territory_identities(
    project_id: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.load_territory_identities(&pid))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_load_territory_identities"),
    }
}

/// Builds a single coherent integrated Phase 7 world uniting terrain, biomes, river/waterfall,
/// vegetation, boulders, and Alpine Cabin settlement in shared world coordinates.
#[no_mangle]
pub extern "C" fn lokara_generate_integrated_world_preview(
    seed: u64,
    water_level_offset_m: f32,
    wind_strength: f32,
    architecture_floors: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let payload = lokara_engine::world_persistence::build_integrated_world_preview(
            seed,
            water_level_offset_m,
            wind_strength,
            architecture_floors,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_generate_integrated_world_preview"),
    }
}

/// Phase 8 returns the Physics & Environmental Simulation capability contract (`8.1–8.4`).
#[no_mangle]
pub extern "C" fn lokara_get_physics_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::physics::PhysicsSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_physics_system_spec"),
    }
}

/// Phase 8 runs a deterministic fixed-timestep rigid-body, capsule grounding, and
/// environmental effects verification preview (`8.1–8.4`).
#[no_mangle]
pub extern "C" fn lokara_run_physics_simulation_preview(
    seed: u64,
    fidelity_code: u32,
    weather_code: u32,
    wind_speed_m_s: f32,
    body_count: u32,
    steps: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let fidelity = lokara_engine::physics::SimulationFidelity::from_code(fidelity_code);
        let weather = lokara_engine::physics::WeatherKind::from_code(weather_code);
        let payload = lokara_engine::physics::run_physics_simulation_preview(
            seed,
            fidelity,
            weather,
            wind_speed_m_s,
            body_count as usize,
            steps,
        );
        Ok::<_, String>(crate::BridgeResponse::success(payload))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_physics_simulation_preview"),
    }
}

/// Phase 9 returns the complete 21-model Model Hub capability contract & catalog (`9.1–9.4`).
#[no_mangle]
pub extern "C" fn lokara_get_model_hub_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::model_hub::ModelHubSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_model_hub_spec"),
    }
}

/// Phase 9 computes the automatic RAM-tier specialist model plan across all agent roles.
#[no_mangle]
pub extern "C" fn lokara_resolve_agent_model_plan(
    total_ram_mb: u32,
    avail_ram_mb: u32,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::model_hub::resolve_agent_auto_plan(total_ram_mb, avail_ram_mb),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_resolve_agent_model_plan"),
    }
}

/// Phase 9 lists installed managed models from `models/library_manifest.json`.
#[no_mangle]
pub extern "C" fn lokara_list_installed_models() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.list_installed_models())
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_list_installed_models"),
    }
}

/// Phase 9 streaming SHA-256 verification of a downloaded model file before installation.
///
/// # Safety
/// `file_path` and `expected_sha256` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_verify_model_sha256(
    file_path: *const c_char,
    expected_sha256: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let p = read_c_str(file_path)?;
        let expected = read_c_str(expected_sha256)?;
        lokara_domain::model_hub::validate_sha256_hex(&expected)?;
        let verified = lokara_adapters::verify_file_sha256(std::path::Path::new(&p), &expected)
            .map_err(|e| e.to_string())?;
        Ok::<_, String>(crate::BridgeResponse::success(serde_json::json!({
            "verified": verified,
            "path": p,
        })))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_verify_model_sha256"),
    }
}

/// Phase 9 atomically inserts or updates an installed verified model entry in the library ledger.
///
/// # Safety
/// `record_json` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_install_model_manifest_entry(
    record_json: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(record_json)?;
        let record: lokara_domain::model_hub::InstalledModelRecord =
            serde_json::from_str(&raw).map_err(|e| format!("invalid model record JSON: {e}"))?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.install_model_manifest_entry(record))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_install_model_manifest_entry"),
    }
}

/// Phase 9 deletes an installed model unless `in_use` is true (`ERR_MODEL_IN_USE`).
///
/// # Safety
/// `model_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_delete_installed_model(
    model_id: *const c_char,
    in_use: bool,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let id = read_c_str(model_id)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.delete_installed_model(&id, in_use))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_delete_installed_model"),
    }
}

/// Phase 9 updates `last_used_utc` for an installed specialist model.
///
/// # Safety
/// `model_id` and `timestamp_utc` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_set_model_last_used(
    model_id: *const c_char,
    timestamp_utc: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let id = read_c_str(model_id)?;
        let ts = read_c_str(timestamp_utc)?;
        let guard = store()
            .lock()
            .map_err(|_| "runtime state lock poisoned".to_string())?;
        let facade = guard
            .as_ref()
            .ok_or_else(|| "lokara_init has not been called".to_string())?;
        Ok::<_, String>(facade.mark_model_last_used(&id, &ts))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_set_model_last_used"),
    }
}

/// Phase 10 returns the AI Runtime Orchestrator capability contract (`10.1–10.3`).
#[no_mangle]
pub extern "C" fn lokara_get_runtime_orchestrator_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_app::runtime_orchestrator::RuntimeOrchestratorSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_runtime_orchestrator_spec"),
    }
}

/// Phase 10 computes memory breakdown (weights + KV cache + runtime + GPU + safety headroom).
#[no_mangle]
pub extern "C" fn lokara_estimate_model_memory(
    weights_mb: u64,
    context_tokens: u32,
    gpu_offload: bool,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_app::runtime_orchestrator::estimate_model_memory_mb(
                weights_mb,
                context_tokens,
                gpu_offload,
            ),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_estimate_model_memory"),
    }
}

/// Phase 10 runs the sequential two-specialist handoff acceptance demo (`10.2–10.3`).
#[no_mangle]
pub extern "C" fn lokara_run_orchestrator_demo(free_ram_mb: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let reports = lokara_app::runtime_orchestrator::run_sequential_handoff_demo(free_ram_mb)
            .map_err(|e| e.to_string())?;
        Ok::<_, String>(crate::BridgeResponse::success(reports))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_orchestrator_demo"),
    }
}

/// Phase 11 returns the AI Director & Agent Protocol capability contract (`11.1–11.6`).
#[no_mangle]
pub extern "C" fn lokara_get_director_protocol_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_domain::director_contract::agent_protocol::DirectorProtocolSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_director_protocol_spec"),
    }
}

/// Phase 11 runs the multi-agent AI Director pipeline with automatic sequential model load/unload
/// and emits validated Story/World/Character/Cinematic plans plus PBR micro-detail specs.
///
/// # Safety
/// `project_id` and `brief` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_run_ai_director_pipeline(
    project_id: *const c_char,
    brief: *const c_char,
    seed: u64,
    total_ram_mb: u32,
    avail_ram_mb: u32,
    has_references: bool,
    include_audio: bool,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        let brief_s = read_c_str(brief)?;
        let run = lokara_app::director_pipeline::run_ai_director_pipeline(
            &pid,
            &brief_s,
            seed,
            total_ram_mb,
            avail_ram_mb,
            has_references,
            include_audio,
        )
        .map_err(|e| e.to_string())?;
        Ok::<_, String>(crate::BridgeResponse::success(run))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_ai_director_pipeline"),
    }
}

/// Phase 12 returns the Scene Assembly, Editing & Local Regeneration capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_scene_editing_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::scene_editing::SceneEditingSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_scene_editing_spec"),
    }
}

/// Phase 12 executes the localized edit, grouping, duplicate, delete/undo & inspection acceptance demo.
///
/// # Safety
/// `project_id` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_run_scene_edit_acceptance_demo(
    project_id: *const c_char,
    seed: u64,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let pid = read_c_str(project_id)?;
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::scene_editing::run_scene_edit_acceptance_demo(&pid, seed),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_scene_edit_acceptance_demo"),
    }
}

/// Phase 13 returns the Character, Animal & Animation capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_character_system_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::animation::CharacterSystemSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_character_system_spec"),
    }
}

/// Phase 13 executes the grounded multi-shot Traveller path acceptance demo with IK & animal rigs.
#[no_mangle]
pub extern "C" fn lokara_run_character_path_demo(seed: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::animation::run_character_path_acceptance_demo(seed),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_character_path_demo"),
    }
}

/// Phase 14 returns the Camera, Cinematography & Timeline capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_cinematography_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::cinematography::CinematographySpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_cinematography_spec"),
    }
}

/// Phase 14 runs the 3-shot establishing/tracking/close-up cinematography acceptance sequence.
#[no_mangle]
pub extern "C" fn lokara_run_cinematography_demo(seed: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::cinematography::run_cinematography_acceptance_demo(seed),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_cinematography_demo"),
    }
}

/// Phase 15 returns the Video & Still-Image Export capability contract.
#[no_mangle]
pub extern "C" fn lokara_get_export_pipeline_spec() -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::export_pipeline::ExportPipelineSpec::v1(),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_get_export_pipeline_spec"),
    }
}

/// Phase 15 validates a JSON `RenderJobSpec` against available storage MB.
///
/// # Safety
/// `spec_json` must be a valid null-terminated UTF-8 C string.
#[no_mangle]
pub unsafe extern "C" fn lokara_validate_export_job(
    spec_json: *const c_char,
    avail_storage_mb: u64,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(spec_json)?;
        let spec: lokara_engine::export_pipeline::RenderJobSpec =
            serde_json::from_str(&raw).map_err(|e| format!("invalid RenderJobSpec JSON: {e}"))?;
        let est = lokara_engine::export_pipeline::validate_render_job(&spec, &[], avail_storage_mb);
        Ok::<_, String>(crate::BridgeResponse::success(est))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_validate_export_job"),
    }
}

/// Phase 15 executes the render queue validation, low-storage guard, recovery & still demo.
#[no_mangle]
pub extern "C" fn lokara_run_export_pipeline_demo(seed: u64) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        Ok::<_, String>(crate::BridgeResponse::success(
            lokara_engine::export_pipeline::run_export_pipeline_acceptance_demo(seed),
        ))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_run_export_pipeline_demo"),
    }
}

/// Generates and atomically writes a binary glTF 2.0 (`.glb`) 3D world mesh from a JSON `WorldGlbRequest`.
///
/// # Safety
/// `request_json` and `output_glb_path` must be valid null-terminated UTF-8 C strings.
#[no_mangle]
pub unsafe extern "C" fn lokara_export_world_glb(
    request_json: *const c_char,
    output_glb_path: *const c_char,
) -> *mut c_char {
    let res = catch_unwind(AssertUnwindSafe(|| {
        let raw = read_c_str(request_json)?;
        let out_path = read_c_str(output_glb_path)?;
        let req: lokara_engine::world_glb::WorldGlbRequest =
            serde_json::from_str(&raw).map_err(|e| format!("invalid WorldGlbRequest JSON: {e}"))?;
        let exported =
            lokara_engine::world_glb::export_world_glb(&req, std::path::Path::new(&out_path))?;
        Ok::<_, String>(crate::BridgeResponse::success(exported))
    }));
    match res {
        Ok(Ok(resp)) => into_c_json(&resp),
        Ok(Err(e)) => error_c_json(&e),
        Err(_) => error_c_json("panic inside lokara_export_world_glb"),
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
