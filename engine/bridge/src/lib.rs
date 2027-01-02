//! The edge of the engine: `api` for Flutter, `android` for the 3D view.
//! Both share the one running engine in `running`.

#[cfg(target_os = "android")]
mod android;
pub mod api;
#[allow(clippy::all, clippy::unwrap_used, clippy::undocumented_unsafe_blocks)]
#[rustfmt::skip]
mod frb_generated;
mod running;
