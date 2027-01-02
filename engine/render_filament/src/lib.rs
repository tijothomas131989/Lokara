//! The Filament adapter: implements `lokara_application::ports::Renderer`.

mod batches;
mod ffi;
mod renderer;
mod samples;
mod wind;

pub use renderer::{Backend, FilamentRenderer, INVISIBLE};

/// Tells Filament about the Android runtime. Call once, when the library loads.
///
/// # Safety
/// `java_vm` must be the `JavaVM*` that Android gave to `JNI_OnLoad`, and the
/// calling thread must belong to it.
#[cfg(target_os = "android")]
pub unsafe fn android_start(java_vm: *mut core::ffi::c_void) {
    // SAFETY: passed on unchanged; see above.
    unsafe { ffi::lk_android_start(java_vm) };
}
