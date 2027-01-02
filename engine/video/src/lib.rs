//! The phone's own video encoder (MediaCodec), called from Rust.

#[cfg(target_os = "android")]
mod android;
#[cfg(target_os = "android")]
mod ffi;

// Used on Android only, but tested everywhere.
#[cfg_attr(not(target_os = "android"), allow(dead_code))]
mod colour;

use lokara_application::ports::{CodecError, VideoCodec};

/// The encoder of this device.
pub fn device_codec() -> Result<Box<dyn VideoCodec>, CodecError> {
    #[cfg(target_os = "android")]
    return Ok(Box::new(android::MediaCodec::find()?));
    #[cfg(not(target_os = "android"))]
    Err(CodecError("Videos can be made on Android only.".into()))
}
