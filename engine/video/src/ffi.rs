//! The part of Android's `NdkMediaCodec.h`, `NdkMediaFormat.h` and
//! `NdkMediaMuxer.h` that we use. Everything here exists since Android 9.

use core::ffi::{c_char, c_int, c_void};

macro_rules! opaque {
    ($($name:ident),*) => { $(
        #[repr(C)]
        pub struct $name {
            _private: [u8; 0],
        }
    )* };
}
opaque!(AMediaCodec, AMediaFormat, AMediaMuxer);

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct BufferInfo {
    pub offset: i32,
    pub size: i32,
    pub time_us: i64,
    pub flags: u32,
}

pub const OK: c_int = 0;
pub const CONFIGURE_ENCODE: u32 = 1;
pub const FLAG_WHOLE: u32 = 1;
pub const FLAG_SETUP: u32 = 2;
pub const FLAG_END: u32 = 4;
pub const FLAG_PARTIAL: u32 = 8;
pub const TRY_LATER: isize = -1;
pub const FORMAT_CHANGED: isize = -2;
pub const BUFFERS_CHANGED: isize = -3;
pub const MPEG4: c_int = 0;

#[link(name = "mediandk")]
unsafe extern "C" {
    pub fn AMediaCodec_createEncoderByType(mime: *const c_char) -> *mut AMediaCodec;
    pub fn AMediaCodec_delete(codec: *mut AMediaCodec) -> c_int;
    pub fn AMediaCodec_configure(
        codec: *mut AMediaCodec,
        format: *const AMediaFormat,
        surface: *mut c_void,
        crypto: *mut c_void,
        flags: u32,
    ) -> c_int;
    pub fn AMediaCodec_start(codec: *mut AMediaCodec) -> c_int;
    pub fn AMediaCodec_stop(codec: *mut AMediaCodec) -> c_int;
    pub fn AMediaCodec_getInputBuffer(c: *mut AMediaCodec, i: usize, size: *mut usize) -> *mut u8;
    pub fn AMediaCodec_getOutputBuffer(c: *mut AMediaCodec, i: usize, size: *mut usize) -> *mut u8;
    pub fn AMediaCodec_dequeueInputBuffer(codec: *mut AMediaCodec, timeout_us: i64) -> isize;
    pub fn AMediaCodec_queueInputBuffer(
        codec: *mut AMediaCodec,
        index: usize,
        offset: core::ffi::c_long,
        size: usize,
        time_us: u64,
        flags: u32,
    ) -> c_int;
    pub fn AMediaCodec_dequeueOutputBuffer(
        codec: *mut AMediaCodec,
        info: *mut BufferInfo,
        timeout_us: i64,
    ) -> isize;
    pub fn AMediaCodec_getOutputFormat(codec: *mut AMediaCodec) -> *mut AMediaFormat;
    pub fn AMediaCodec_getInputFormat(codec: *mut AMediaCodec) -> *mut AMediaFormat;
    pub fn AMediaCodec_releaseOutputBuffer(c: *mut AMediaCodec, i: usize, render: bool) -> c_int;
    pub fn AMediaCodec_getName(codec: *mut AMediaCodec, name: *mut *mut c_char) -> c_int;
    pub fn AMediaCodec_releaseName(codec: *mut AMediaCodec, name: *mut c_char);

    pub fn AMediaFormat_new() -> *mut AMediaFormat;
    pub fn AMediaFormat_delete(format: *mut AMediaFormat) -> c_int;
    pub fn AMediaFormat_setInt32(format: *mut AMediaFormat, name: *const c_char, value: i32);
    pub fn AMediaFormat_setFloat(format: *mut AMediaFormat, name: *const c_char, value: f32);
    pub fn AMediaFormat_setString(f: *mut AMediaFormat, name: *const c_char, v: *const c_char);
    pub fn AMediaFormat_setBuffer(
        format: *mut AMediaFormat,
        name: *const c_char,
        data: *const c_void,
        size: usize,
    );
    pub fn AMediaFormat_getInt32(f: *mut AMediaFormat, name: *const c_char, v: *mut i32) -> bool;
    pub fn AMediaFormat_getBuffer(
        format: *mut AMediaFormat,
        name: *const c_char,
        data: *mut *mut c_void,
        size: *mut usize,
    ) -> bool;

    pub fn AMediaMuxer_new(fd: c_int, format: c_int) -> *mut AMediaMuxer;
    pub fn AMediaMuxer_delete(muxer: *mut AMediaMuxer) -> c_int;
    pub fn AMediaMuxer_addTrack(muxer: *mut AMediaMuxer, format: *const AMediaFormat) -> isize;
    pub fn AMediaMuxer_start(muxer: *mut AMediaMuxer) -> c_int;
    pub fn AMediaMuxer_stop(muxer: *mut AMediaMuxer) -> c_int;
    pub fn AMediaMuxer_writeSampleData(
        muxer: *mut AMediaMuxer,
        track: usize,
        data: *const u8,
        info: *const BufferInfo,
    ) -> c_int;
}
