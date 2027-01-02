//! Called by `EngineView.kt`. The names must match its package and class.

use crate::running;
use core::ffi::{c_int, c_void};
use core::num::NonZeroUsize;
use lokara_application::ports::Surface;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::{Mutex, PoisonError};

const JNI_VERSION_1_6: c_int = 0x0001_0006;

#[link(name = "android")]
unsafe extern "C" {
    fn ANativeWindow_fromSurface(env: *mut c_void, surface: *mut c_void) -> *mut c_void;
    fn ANativeWindow_release(window: *mut c_void);
}

/// A window we hold a share of; given back when dropped.
struct Window(NonZeroUsize);

impl Drop for Window {
    fn drop(&mut self) {
        // SAFETY: taken once in `attach`; the engine has let go of it by now.
        unsafe { ANativeWindow_release(self.0.get() as *mut c_void) };
    }
}

static WINDOW: Mutex<Option<Window>> = Mutex::new(None);

/// Takes the window from the engine first, and only then gives it back.
fn let_go(slot: &mut Option<Window>) {
    if slot.is_some() {
        if let Some(e) = running::engine() {
            e.detach();
        }
        *slot = None;
    }
}

/// A Rust panic must not travel into Java.
fn guarded(f: impl FnOnce() -> bool) -> u8 {
    u8::from(catch_unwind(AssertUnwindSafe(f)).unwrap_or(false))
}

#[unsafe(no_mangle)]
extern "system" fn JNI_OnLoad(vm: *mut c_void, _reserved: *mut c_void) -> c_int {
    // SAFETY: Android passes its own JavaVM here, on a Java thread.
    unsafe { lokara_render_filament::android_start(vm) };
    JNI_VERSION_1_6
}

#[unsafe(no_mangle)]
extern "system" fn Java_app_lokara_studio_engine_EngineView_attach(
    env: *mut c_void,
    _this: *mut c_void,
    surface: *mut c_void,
    width: c_int,
    height: c_int,
) -> u8 {
    guarded(|| {
        let mut slot = WINDOW.lock().unwrap_or_else(PoisonError::into_inner);
        let_go(&mut slot);
        let (Some(engine), Ok(width), Ok(height)) =
            (running::engine(), u32::try_from(width), u32::try_from(height))
        else {
            return false;
        };
        if surface.is_null() {
            return false;
        }
        // SAFETY: env and surface come straight from this JNI call.
        let window = unsafe { ANativeWindow_fromSurface(env, surface) };
        let Some(handle) = NonZeroUsize::new(window as usize) else {
            return false;
        };
        *slot = Some(Window(handle));
        let attached = engine.attach(Surface { handle, width, height }).is_ok();
        if !attached {
            let_go(&mut slot);
        }
        attached
    })
}

/// Returns only when the surface is no longer used.
#[unsafe(no_mangle)]
extern "system" fn Java_app_lokara_studio_engine_EngineView_detach(
    _env: *mut c_void,
    _this: *mut c_void,
) {
    guarded(|| {
        let_go(&mut WINDOW.lock().unwrap_or_else(PoisonError::into_inner));
        true
    });
}

#[unsafe(no_mangle)]
extern "system" fn Java_app_lokara_studio_engine_EngineView_tick(
    _env: *mut c_void,
    _this: *mut c_void,
    time_ns: i64,
) {
    guarded(|| {
        if let (Some(e), Ok(t)) = (running::engine(), u64::try_from(time_ns)) {
            e.tick(t);
        }
        true
    });
}
