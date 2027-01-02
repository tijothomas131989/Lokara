// The whole surface between Rust and Filament.
//
// Kept deliberately small: no decisions are made in C++. Everything arriving
// here has been checked in Rust (lokara_domain::scene). All calls must come
// from the thread that called lk_create.
//
// Functions returning int give 1 for success. Functions returning a pointer or
// an index give null or -1 on failure.
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct LkEngine LkEngine;

enum { LK_BACKEND_DEFAULT = 0, LK_BACKEND_OPENGL = 1, LK_BACKEND_VULKAN = 2 };

typedef struct {
    float resolution_scale;
    uint32_t shadow_map_size;
    uint32_t shadow_cascades;
    uint32_t soft_shadows;
    uint32_t ambient_occlusion;
    uint32_t temporal_antialiasing;
    uint32_t bloom;
} LkView;

typedef struct {
    float eye[3];
    float target[3];
    float focal_length_mm;
    float aperture;
    float shutter_seconds;
    float iso;
    // Used by final pictures only; zero in the live view.
    float lens_offset_m[2];
    float focus_distance_m;
    float pixel_offset[2];
} LkCamera;

typedef struct {
    float sun_direction[3];
    float sun_color[3];
    float sun_lux;
    float sky_lux;
    uint32_t haze;
    float haze_start_m;
    float haze_density;
    float haze_height_falloff;
} LkLight;

enum { LK_SURFACE = 0, LK_GROUND = 1, LK_FOLIAGE = 2 };

typedef struct {
    int32_t kind;
    int32_t flat[3];
    int32_t steep[3]; // LK_GROUND only
    float flat_repeats;
    float steep_repeats;
} LkMaterial;

#ifdef __ANDROID__
// Once, before lk_create: Filament asks Android for clock and sync services.
void lk_android_start(void* java_vm);
#endif

LkEngine* lk_create(int backend);
void lk_destroy(LkEngine* e);
const char* lk_backend_name(LkEngine* e);

// --- Scene. lk_scene_clear removes everything the other calls added.
void lk_scene_clear(LkEngine* e);
int lk_texture_rgba8(LkEngine* e, const uint8_t* pixels, uint32_t width, uint32_t height, int srgb);
int lk_texture_ktx2(LkEngine* e, const uint8_t* bytes, size_t size, int srgb);
int lk_material(LkEngine* e, const LkMaterial* m);
// openness: one number per vertex, or null when no leaves use the mesh.
int lk_mesh(LkEngine* e, const float* positions, const float* normals, const float* uvs,
        const float* openness, uint32_t vertices, const uint32_t* triangles, uint32_t triangle_count);
uint32_t lk_max_instances(LkEngine* e);
// transforms: 16 floats each, column by column. bounds: middle and half size.
// Gives the object's number, or -1. It stays hidden until lk_show.
int lk_object(LkEngine* e, int mesh, int material, const float* transforms, uint32_t count,
        const float bounds[6], int casts_shadow);
void lk_show(LkEngine* e, int object, int visible);
// radiance: RGB floats, twice as wide as high, top row straight up.
int lk_light(LkEngine* e, const LkLight* light, const float* radiance, uint32_t width, uint32_t height);

// --- Live view.
void lk_view(LkEngine* e, const LkView* view);
int lk_attach(LkEngine* e, void* native_window, uint32_t width, uint32_t height);
void lk_detach(LkEngine* e);
// 1 drawn, 0 skipped.
int lk_draw(LkEngine* e, const LkCamera* camera, uint64_t time_ns);

// --- Final pictures: start, several passes, finish.
int lk_picture_start(LkEngine* e, uint32_t width, uint32_t height, uint32_t passes);
int lk_picture_pass(LkEngine* e, const LkCamera* camera, const float sun_direction[3]);
// out: width * height * 4 bytes, top row first.
int lk_picture_finish(LkEngine* e, uint8_t* out, size_t size);
void lk_picture_cancel(LkEngine* e);

#ifdef __cplusplus
}
#endif
