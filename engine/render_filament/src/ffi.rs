//! Hand-written mirror of `shim/lokara_filament.h`. Keep both in step.

use core::ffi::{c_char, c_int, c_void};

#[repr(C)]
pub struct LkEngine {
    _private: [u8; 0],
}

#[repr(C)]
pub struct LkView {
    pub resolution_scale: f32,
    pub shadow_map_size: u32,
    pub shadow_cascades: u32,
    pub soft_shadows: u32,
    pub ambient_occlusion: u32,
    pub temporal_antialiasing: u32,
    pub bloom: u32,
}

#[repr(C)]
pub struct LkCamera {
    pub eye: [f32; 3],
    pub target: [f32; 3],
    pub focal_length_mm: f32,
    pub aperture: f32,
    pub shutter_seconds: f32,
    pub iso: f32,
    pub lens_offset_m: [f32; 2],
    pub focus_distance_m: f32,
    pub pixel_offset: [f32; 2],
}

#[repr(C)]
pub struct LkLight {
    pub sun_direction: [f32; 3],
    pub sun_color: [f32; 3],
    pub sun_lux: f32,
    pub sky_lux: f32,
    pub haze: u32,
    pub haze_start_m: f32,
    pub haze_density: f32,
    pub haze_height_falloff: f32,
}

#[repr(C)]
pub struct LkMaterial {
    pub kind: i32,
    pub flat: [i32; 3],
    pub steep: [i32; 3],
    pub flat_repeats: f32,
    pub steep_repeats: f32,
}

#[repr(C)]
pub struct LkSky {
    pub width: u32,
    pub height: u32,
    pub clouds_width: u32,
    pub clouds_height: u32,
}

#[repr(C)]
pub struct LkWind {
    pub wind: [f32; 4],
    pub beat: [f32; 4],
    pub sway: [f32; 2],
}

pub const LK_SURFACE: i32 = 0;
pub const LK_GROUND: i32 = 1;
pub const LK_FOLIAGE: i32 = 2;

pub const LK_BACKEND_DEFAULT: c_int = 0;
pub const LK_BACKEND_OPENGL: c_int = 1;
pub const LK_BACKEND_VULKAN: c_int = 2;

unsafe extern "C" {
    #[cfg(target_os = "android")]
    pub fn lk_android_start(java_vm: *mut c_void);
    pub fn lk_create(backend: c_int) -> *mut LkEngine;
    pub fn lk_destroy(e: *mut LkEngine);
    pub fn lk_backend_name(e: *mut LkEngine) -> *const c_char;
    pub fn lk_scene_clear(e: *mut LkEngine);
    pub fn lk_texture_rgba8(
        e: *mut LkEngine,
        pixels: *const u8,
        width: u32,
        height: u32,
        srgb: c_int,
    ) -> c_int;
    pub fn lk_texture_ktx2(e: *mut LkEngine, bytes: *const u8, size: usize, srgb: c_int) -> c_int;
    pub fn lk_material(e: *mut LkEngine, m: *const LkMaterial) -> c_int;
    pub fn lk_mesh(
        e: *mut LkEngine,
        positions: *const f32,
        normals: *const f32,
        uvs: *const f32,
        openness: *const f32,
        vertices: u32,
        triangles: *const u32,
        triangle_count: u32,
    ) -> c_int;
    pub fn lk_max_instances(e: *mut LkEngine) -> u32;
    pub fn lk_object(
        e: *mut LkEngine,
        mesh: c_int,
        material: c_int,
        transforms: *const f32,
        count: u32,
        bounds: *const f32,
        casts_shadow: c_int,
    ) -> c_int;
    pub fn lk_show(e: *mut LkEngine, object: c_int, visible: c_int);
    pub fn lk_light(
        e: *mut LkEngine,
        light: *const LkLight,
        radiance: *const f32,
        width: u32,
        height: u32,
    ) -> c_int;
    pub fn lk_sky(
        e: *mut LkEngine,
        light: *const LkLight,
        sky: *const LkSky,
        clear: *const f32,
        clouds: *const f32,
    ) -> c_int;
    pub fn lk_wind(e: *mut LkEngine, material: c_int, wind: *const LkWind);
    pub fn lk_sky_moment(e: *mut LkEngine, drift: *const f32, sunshine: f32);
    pub fn lk_view(e: *mut LkEngine, view: *const LkView);
    pub fn lk_attach(e: *mut LkEngine, window: *mut c_void, width: u32, height: u32) -> c_int;
    pub fn lk_detach(e: *mut LkEngine);
    pub fn lk_draw(e: *mut LkEngine, camera: *const LkCamera, time_ns: u64) -> c_int;
    pub fn lk_picture_start(e: *mut LkEngine, width: u32, height: u32, passes: u32) -> c_int;
    pub fn lk_picture_pass(
        e: *mut LkEngine,
        camera: *const LkCamera,
        sun_direction: *const f32,
    ) -> c_int;
    pub fn lk_picture_finish(e: *mut LkEngine, out: *mut u8, size: usize) -> c_int;
    pub fn lk_picture_cancel(e: *mut LkEngine);
}
