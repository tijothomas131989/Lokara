#include "lokara_filament.h"

#include <backend/PixelBufferDescriptor.h>
#include <filament-iblprefilter/IBLPrefilterContext.h>
#include <filament/Camera.h>
#include <filament/ColorGrading.h>
#include <filament/Engine.h>
#include <filament/Fence.h>
#include <filament/IndexBuffer.h>
#include <filament/IndirectLight.h>
#include <filament/InstanceBuffer.h>
#include <filament/LightManager.h>
#include <filament/Material.h>
#include <filament/MaterialInstance.h>
#include <filament/RenderTarget.h>
#include <filament/RenderableManager.h>
#include <filament/Renderer.h>
#include <filament/Scene.h>
#include <filament/SwapChain.h>
#include <filament/Texture.h>
#include <filament/TextureSampler.h>
#include <filament/ToneMapper.h>
#include <filament/VertexBuffer.h>
#include <filament/View.h>
#include <filament/Viewport.h>
#include <geometry/SurfaceOrientation.h>
#include <ktxreader/Ktx2Reader.h>
#include <math/half.h>
#include <math/mat3.h>
#include <math/mat4.h>
#include <math/vec3.h>
#include <math/vec4.h>
#include <utils/EntityManager.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <memory>
#include <vector>

// Compiled materials, embedded by build.rs.
extern "C" {
extern const uint8_t LK_MAT_SURFACE[];
extern const size_t LK_MAT_SURFACE_LEN;
extern const uint8_t LK_MAT_GROUND[];
extern const size_t LK_MAT_GROUND_LEN;
extern const uint8_t LK_MAT_AVERAGE[];
extern const size_t LK_MAT_AVERAGE_LEN;
extern const uint8_t LK_MAT_FOLIAGE[];
extern const size_t LK_MAT_FOLIAGE_LEN;
extern const uint8_t LK_MAT_SKY[];
extern const size_t LK_MAT_SKY_LEN;
extern const uint8_t LK_MAT_DEVELOP[];
extern const size_t LK_MAT_DEVELOP_LEN;
}

#ifdef __ANDROID__
#include <jni.h>
// Filament's own header for this is not part of its download.
namespace filament {
class VirtualMachineEnv {
public:
    static jint JNI_OnLoad(JavaVM* vm);
};
} // namespace filament
void lk_android_start(void* java_vm) {
    filament::VirtualMachineEnv::JNI_OnLoad(static_cast<JavaVM*>(java_vm));
}
#endif

using namespace filament;
using namespace filament::math;
using utils::Entity;
using utils::EntityManager;

namespace {

constexpr double NEAR_PLANE = 0.1;
constexpr double FAR_PLANE = 20000.0;

struct Mesh {
    VertexBuffer* vertices;
    IndexBuffer* indices;
};

// Filament reads buffers later, on its own thread: hand it a copy that frees itself.
template<typename T>
backend::BufferDescriptor own(std::vector<T>&& data) {
    auto* kept = new std::vector<T>(std::move(data));
    return { kept->data(), kept->size() * sizeof(T),
        [](void*, size_t, void* user) { delete static_cast<std::vector<T>*>(user); }, kept };
}

template<typename T>
Texture::PixelBufferDescriptor own_pixels(std::vector<T>&& data, Texture::Format f, Texture::Type t) {
    auto* kept = new std::vector<T>(std::move(data));
    return { kept->data(), kept->size() * sizeof(T), f, t,
        [](void*, size_t, void* user) { delete static_cast<std::vector<T>*>(user); }, kept };
}

uint8_t mip_levels(uint32_t w, uint32_t h) {
    uint8_t n = 1;
    for (uint32_t s = std::max(w, h); s > 1; s >>= 1) n++;
    return n;
}

} // namespace

struct LkEngine {
    Engine* engine = nullptr;
    Renderer* renderer = nullptr;
    Scene* scene = nullptr;
    View* view = nullptr;
    Entity camera_entity;
    Camera* camera = nullptr;
    ColorGrading* film = nullptr; // ACES, applied once at the end
    SwapChain* window = nullptr;

    Material* surface = nullptr;
    Material* ground = nullptr;
    Material* foliage = nullptr;
    Material* behind = nullptr; // sky, sun and clouds
    Material* average = nullptr;
    Material* develop = nullptr;

    std::vector<Texture*> textures;
    std::vector<MaterialInstance*> materials;
    std::vector<Mesh> meshes;
    std::vector<Entity> objects;
    std::vector<InstanceBuffer*> instances;
    Entity sun;
    IndirectLight* ambient = nullptr;
    Texture* sky_clear = nullptr;
    Texture* sky_clouds = nullptr;
    MaterialInstance* sky = nullptr;
    Entity sky_quad;
    float sun_lux = 0;
    Texture* sky_reflections = nullptr;
    LkView settings{ 1.0f, 2048, 3, 0, 1, 0, 1 };

    // Final picture
    struct Picture {
        uint32_t width = 0, height = 0;
        uint32_t passes = 0;
        bool first = true;
        Texture* pass_color = nullptr;
        Texture* pass_depth = nullptr;
        Texture* sum = nullptr;
        Texture* out = nullptr;
        RenderTarget* pass_target = nullptr;
        RenderTarget* sum_target = nullptr;
        RenderTarget* out_target = nullptr;
        View* pass_view = nullptr;
        View* sum_view = nullptr;
        View* out_view = nullptr;
        MaterialInstance* average = nullptr;
        MaterialInstance* develop = nullptr;
        Entity average_quad, develop_quad;
        Scene* sum_scene = nullptr;
        Scene* out_scene = nullptr;
        float3 sun_direction;
    };
    std::unique_ptr<Picture> picture;
    VertexBuffer* quad_vertices = nullptr;
    IndexBuffer* quad_indices = nullptr;
};

namespace {

TextureSampler surface_sampler() {
    TextureSampler s(TextureSampler::MinFilter::LINEAR_MIPMAP_LINEAR,
            TextureSampler::MagFilter::LINEAR, TextureSampler::WrapMode::REPEAT);
    s.setAnisotropy(8.0f);
    return s;
}

LightManager::ShadowOptions shadow_options(LkView const& v) {
    LightManager::ShadowOptions o;
    o.mapSize = v.shadow_map_size;
    o.shadowCascades = uint8_t(std::clamp(v.shadow_cascades, 1u, 4u));
    o.cascadeSplitPositions[0] = 0.06f;
    o.cascadeSplitPositions[1] = 0.20f;
    o.cascadeSplitPositions[2] = 0.50f;
    o.shadowFar = 120.0f;
    o.normalBias = 1.0f;
    o.constantBias = 0.002f;
    return o;
}

void aim(Camera* camera, LkCamera const& c, uint32_t width, uint32_t height) {
    double const aspect = double(width) / double(height);
    camera->setLensProjection(c.focal_length_mm, aspect, NEAR_PLANE, FAR_PLANE);
    float3 const eye{ c.eye[0], c.eye[1], c.eye[2] };
    float3 const target{ c.target[0], c.target[1], c.target[2] };
    float3 const forward = normalize(target - eye);
    float3 const up = std::abs(forward.y) > 0.999f ? float3{ 0, 0, -1 } : float3{ 0, 1, 0 };
    float3 const right = normalize(cross(forward, up));
    float3 const over = cross(right, forward);
    // A point on the lens: everything at the focus distance stays in place.
    float3 const move = right * c.lens_offset_m[0] + over * c.lens_offset_m[1];
    camera->lookAt(eye + move, eye + move + forward, up);
    double const half_height = 12.0 / c.focal_length_mm; // 24 mm sensor
    double const focus = std::max(c.focus_distance_m, 0.01f);
    camera->setShift({
            c.lens_offset_m[0] / (focus * half_height * aspect) + 2.0 * c.pixel_offset[0] / width,
            c.lens_offset_m[1] / (focus * half_height) + 2.0 * c.pixel_offset[1] / height });
    camera->setExposure(c.aperture, c.shutter_seconds, c.iso);
}

void set_haze(View* view, LkLight const& l) {
    View::FogOptions fog;
    fog.enabled = l.haze != 0;
    fog.distance = l.haze_start_m;
    fog.density = l.haze_density;
    fog.heightFalloff = l.haze_height_falloff;
    fog.fogColorFromIbl = true;
    fog.cutOffDistance = float(FAR_PLANE); // the sky has its own haze
    fog.inScatteringStart = 100.0f;
    fog.inScatteringSize = 12.0f;
    view->setFogOptions(fog);
}

void set_occlusion(View* view, bool on, View::QualityLevel quality) {
    View::AmbientOcclusionOptions ao;
    ao.enabled = on;
    ao.radius = 0.5f;
    ao.intensity = 1.2f;
    ao.bentNormals = quality >= View::QualityLevel::HIGH;
    ao.quality = quality;
    ao.lowPassFilter = View::QualityLevel::MEDIUM;
    ao.upsampling = View::QualityLevel::HIGH;
    view->setAmbientOcclusionOptions(ao);
}

void set_bloom(View* view, bool on) {
    View::BloomOptions b;
    b.enabled = on;
    b.strength = 0.06f;
    b.threshold = false;
    view->setBloomOptions(b);
}

Material* load_material(Engine& e, uint8_t const* data, size_t size) {
    return Material::Builder().package(data, size).build(e);
}

Texture* target_texture(Engine& e, uint32_t w, uint32_t h, Texture::InternalFormat f, Texture::Usage u) {
    return Texture::Builder().width(w).height(h).levels(1).format(f).usage(u).build(e);
}

Entity full_screen(LkEngine* e, MaterialInstance* m) {
    Entity const entity = EntityManager::get().create();
    RenderableManager::Builder(1)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, e->quad_vertices, e->quad_indices)
            .material(0, m)
            .culling(false)
            .castShadows(false)
            .receiveShadows(false)
            .build(*e->engine, entity);
    return entity;
}

void drop(LkEngine* e, Entity entity) {
    if (entity) {
        e->engine->destroy(entity);
        EntityManager::get().destroy(entity);
    }
}

} // namespace

LkEngine* lk_create(int backend) {
    Engine::Backend const kind = backend == LK_BACKEND_VULKAN ? Engine::Backend::VULKAN
            : backend == LK_BACKEND_OPENGL                    ? Engine::Backend::OPENGL
                                                              : Engine::Backend::DEFAULT;
    Engine* engine = Engine::Builder().backend(kind).build();
    if (!engine) return nullptr;
    auto* e = new LkEngine;
    e->engine = engine;
    e->renderer = engine->createRenderer();
    e->scene = engine->createScene();
    e->view = engine->createView();
    e->camera_entity = EntityManager::get().create();
    e->camera = engine->createCamera(e->camera_entity);
    e->view->setScene(e->scene);
    e->view->setCamera(e->camera);

    // ACES with the brightness meant for ordinary screens. The plain version is
    // calibrated for a dark cinema and looks underexposed on a phone.
    ACESLegacyToneMapper const aces;
    e->film = ColorGrading::Builder().toneMapper(&aces).quality(ColorGrading::QualityLevel::HIGH).build(*engine);
    e->view->setColorGrading(e->film);

    e->surface = load_material(*engine, LK_MAT_SURFACE, LK_MAT_SURFACE_LEN);
    e->ground = load_material(*engine, LK_MAT_GROUND, LK_MAT_GROUND_LEN);
    e->foliage = load_material(*engine, LK_MAT_FOLIAGE, LK_MAT_FOLIAGE_LEN);
    e->behind = load_material(*engine, LK_MAT_SKY, LK_MAT_SKY_LEN);
    e->average = load_material(*engine, LK_MAT_AVERAGE, LK_MAT_AVERAGE_LEN);
    e->develop = load_material(*engine, LK_MAT_DEVELOP, LK_MAT_DEVELOP_LEN);

    // One triangle larger than the screen.
    e->quad_vertices = VertexBuffer::Builder()
            .vertexCount(3).bufferCount(1)
            .attribute(VertexAttribute::POSITION, 0, VertexBuffer::AttributeType::FLOAT4, 0, 16)
            .build(*engine);
    e->quad_vertices->setBufferAt(*engine, 0, own(std::vector<float4>{
            { -1, -1, 1, 1 }, { 3, -1, 1, 1 }, { -1, 3, 1, 1 } }));
    e->quad_indices = IndexBuffer::Builder()
            .indexCount(3).bufferType(IndexBuffer::IndexType::USHORT).build(*engine);
    e->quad_indices->setBuffer(*engine, own(std::vector<uint16_t>{ 0, 1, 2 }));

    if (!e->surface || !e->ground || !e->foliage || !e->behind || !e->average || !e->develop) {
        lk_destroy(e);
        return nullptr;
    }
    lk_view(e, &e->settings);
    return e;
}

void lk_destroy(LkEngine* e) {
    if (!e) return;
    lk_detach(e);
    lk_scene_clear(e);
    Engine& g = *e->engine;
    g.destroy(e->quad_vertices);
    g.destroy(e->quad_indices);
    for (Material* m : { e->surface, e->ground, e->foliage, e->behind, e->average, e->develop }) g.destroy(m);
    g.destroy(e->view);
    g.destroy(e->film);
    g.destroy(e->scene);
    g.destroyCameraComponent(e->camera_entity);
    EntityManager::get().destroy(e->camera_entity);
    g.destroy(e->renderer);
    Engine::destroy(&e->engine);
    delete e;
}

const char* lk_backend_name(LkEngine* e) {
    switch (e->engine->getBackend()) {
        case Engine::Backend::OPENGL: return "OpenGL ES";
        case Engine::Backend::VULKAN: return "Vulkan";
        default: return "other";
    }
}

// ------------------------------------------------------------------ scene

void lk_scene_clear(LkEngine* e) {
    lk_picture_cancel(e);
    Engine& g = *e->engine;
    for (Entity const o : e->objects) {
        e->scene->remove(o);
        drop(e, o);
    }
    for (InstanceBuffer* i : e->instances) g.destroy(i);
    for (MaterialInstance* m : e->materials) g.destroy(m);
    for (Mesh const& m : e->meshes) {
        g.destroy(m.vertices);
        g.destroy(m.indices);
    }
    for (Texture* t : e->textures) g.destroy(t);
    e->objects.clear();
    e->instances.clear();
    e->materials.clear();
    e->meshes.clear();
    e->textures.clear();
    if (e->sun) {
        e->scene->remove(e->sun);
        drop(e, e->sun);
        e->sun = {};
    }
    e->scene->setIndirectLight(nullptr);
    g.destroy(e->ambient);
    g.destroy(e->sky_reflections);
    e->ambient = nullptr;
    e->sky_reflections = nullptr;
    if (e->sky_quad) {
        e->scene->remove(e->sky_quad);
        drop(e, e->sky_quad);
        e->sky_quad = {};
    }
    g.destroy(e->sky);
    g.destroy(e->sky_clear);
    g.destroy(e->sky_clouds);
    e->sky = nullptr;
    e->sky_clear = nullptr;
    e->sky_clouds = nullptr;
}

int lk_texture_rgba8(LkEngine* e, const uint8_t* pixels, uint32_t width, uint32_t height, int srgb) {
    Engine& g = *e->engine;
    Texture* t = Texture::Builder()
            .width(width).height(height).levels(mip_levels(width, height))
            .format(srgb ? Texture::InternalFormat::SRGB8_A8 : Texture::InternalFormat::RGBA8)
            .usage(Texture::Usage::DEFAULT | Texture::Usage::GEN_MIPMAPPABLE)
            .build(g);
    if (!t) return -1;
    t->setImage(g, 0, own_pixels(std::vector<uint8_t>(pixels, pixels + size_t(width) * height * 4),
            Texture::Format::RGBA, Texture::Type::UBYTE));
    t->generateMipmaps(g);
    e->textures.push_back(t);
    return int(e->textures.size()) - 1;
}

int lk_texture_ktx2(LkEngine* e, const uint8_t* bytes, size_t size, int srgb) {
    using Format = Texture::InternalFormat;
    ktxreader::Ktx2Reader reader(*e->engine, true);
    // Phones first, then computers, then uncompressed.
    for (Format const f : { Format::SRGB8_ALPHA8_ASTC_4x4, Format::RGBA_ASTC_4x4,
                 Format::ETC2_EAC_SRGBA8, Format::ETC2_EAC_RGBA8, Format::DXT5_SRGBA,
                 Format::DXT5_RGBA, Format::SRGB8_A8, Format::RGBA8 }) {
        (void) reader.requestFormat(f);
    }
    Texture* t = reader.load(bytes, size, srgb ? ktxreader::Ktx2Reader::TransferFunction::sRGB
                                               : ktxreader::Ktx2Reader::TransferFunction::LINEAR);
    if (!t) return -1;
    e->textures.push_back(t);
    return int(e->textures.size()) - 1;
}

int lk_material(LkEngine* e, const LkMaterial* m) {
    auto const s = surface_sampler();
    auto picture = [&](int32_t i) { return e->textures[size_t(i)]; };
    MaterialInstance* i;
    if (m->kind != LK_GROUND) {
        i = (m->kind == LK_FOLIAGE ? e->foliage : e->surface)->createInstance();
        i->setParameter("color", picture(m->flat[0]), s);
        i->setParameter("normal", picture(m->flat[1]), s);
        i->setParameter("orm", picture(m->flat[2]), s);
        if (m->kind == LK_SURFACE) i->setParameter("repeats", m->flat_repeats);
    } else {
        i = e->ground->createInstance();
        i->setParameter("flatColor", picture(m->flat[0]), s);
        i->setParameter("flatNormal", picture(m->flat[1]), s);
        i->setParameter("flatOrm", picture(m->flat[2]), s);
        i->setParameter("steepColor", picture(m->steep[0]), s);
        i->setParameter("steepNormal", picture(m->steep[1]), s);
        i->setParameter("steepOrm", picture(m->steep[2]), s);
        i->setParameter("flatRepeats", m->flat_repeats);
        i->setParameter("steepRepeats", m->steep_repeats);
    }
    e->materials.push_back(i);
    return int(e->materials.size()) - 1;
}

int lk_mesh(LkEngine* e, const float* positions, const float* normals, const float* uvs,
        const float* openness, uint32_t vertices, const uint32_t* triangles, uint32_t triangle_count) {
    Engine& g = *e->engine;
    auto const* p = reinterpret_cast<float3 const*>(positions);
    auto const* n = reinterpret_cast<float3 const*>(normals);
    auto const* t = reinterpret_cast<float2 const*>(uvs);

    std::unique_ptr<geometry::SurfaceOrientation> orientation(
            geometry::SurfaceOrientation::Builder()
                    .vertexCount(vertices).positions(p).normals(n).uvs(t)
                    .triangleCount(triangle_count).triangles(reinterpret_cast<uint3 const*>(triangles))
                    .build());
    if (!orientation) return -1;
    std::vector<short4> frames(vertices);
    orientation->getQuats(frames.data(), vertices);

    VertexBuffer::Builder layout;
    layout.vertexCount(vertices).bufferCount(openness ? 4 : 3)
            .attribute(VertexAttribute::POSITION, 0, VertexBuffer::AttributeType::FLOAT3)
            .attribute(VertexAttribute::TANGENTS, 1, VertexBuffer::AttributeType::SHORT4)
            .normalized(VertexAttribute::TANGENTS)
            .attribute(VertexAttribute::UV0, 2, VertexBuffer::AttributeType::FLOAT2);
    if (openness) {
        layout.attribute(VertexAttribute::COLOR, 3, VertexBuffer::AttributeType::UBYTE4)
                .normalized(VertexAttribute::COLOR);
    }
    VertexBuffer* vb = layout.build(g);
    IndexBuffer* ib = IndexBuffer::Builder()
            .indexCount(triangle_count * 3).bufferType(IndexBuffer::IndexType::UINT).build(g);
    if (!vb || !ib) {
        g.destroy(vb);
        g.destroy(ib);
        return -1;
    }
    vb->setBufferAt(g, 0, own(std::vector<float3>(p, p + vertices)));
    vb->setBufferAt(g, 1, own(std::move(frames)));
    vb->setBufferAt(g, 2, own(std::vector<float2>(t, t + vertices)));
    if (openness) {
        std::vector<ubyte4> shades(vertices);
        for (uint32_t i = 0; i < vertices; i++) {
            shades[i] = ubyte4{ uint8_t(openness[i] * 255.0f + 0.5f) };
        }
        vb->setBufferAt(g, 3, own(std::move(shades)));
    }
    ib->setBuffer(g, own(std::vector<uint32_t>(triangles, triangles + size_t(triangle_count) * 3)));
    e->meshes.push_back({ vb, ib });
    return int(e->meshes.size()) - 1;
}

uint32_t lk_max_instances(LkEngine* e) {
    return uint32_t(e->engine->getMaxAutomaticInstances());
}

int lk_object(LkEngine* e, int mesh, int material, const float* transforms, uint32_t count,
        const float bounds[6], int casts_shadow) {
    Engine& g = *e->engine;
    std::vector<mat4f> places(count);
    std::memcpy(places.data(), transforms, count * sizeof(mat4f));
    InstanceBuffer* ib = InstanceBuffer::Builder(count).localTransforms(places.data()).build(g);
    if (!ib) return -1;
    e->instances.push_back(ib);
    Mesh const& m = e->meshes[size_t(mesh)];
    Entity const entity = EntityManager::get().create();
    auto const result = RenderableManager::Builder(1)
            .boundingBox({ { bounds[0], bounds[1], bounds[2] }, { bounds[3], bounds[4], bounds[5] } })
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, m.vertices, m.indices)
            .material(0, e->materials[size_t(material)])
            .instances(count, ib)
            .castShadows(casts_shadow != 0)
            .receiveShadows(true)
            .layerMask(0xff, 0) // hidden
            .build(g, entity);
    if (result != RenderableManager::Builder::Result::Success) {
        EntityManager::get().destroy(entity);
        return -1;
    }
    e->scene->addEntity(entity);
    e->objects.push_back(entity);
    return int(e->objects.size()) - 1;
}

void lk_show(LkEngine* e, int object, int visible) {
    auto& all = e->engine->getRenderableManager();
    all.setLayerMask(all.getInstance(e->objects[size_t(object)]), 0xff, visible ? 1 : 0);
}

int lk_light(LkEngine* e, const LkLight* l, const float* radiance, uint32_t width, uint32_t height) {
    Engine& g = *e->engine;
    e->sun = EntityManager::get().create();
    LightManager::Builder(LightManager::Type::DIRECTIONAL) // sky.mat shows its disc
            .direction({ l->sun_direction[0], l->sun_direction[1], l->sun_direction[2] })
            .color({ l->sun_color[0], l->sun_color[1], l->sun_color[2] })
            .intensity(l->sun_lux)
            .castShadows(true)
            .shadowOptions(shadow_options(e->settings))
            .build(g, e->sun);
    e->scene->addEntity(e->sun);
    e->sun_lux = l->sun_lux;

    Texture* flat = Texture::Builder()
            .width(width).height(height).levels(mip_levels(width, height))
            .format(Texture::InternalFormat::R11F_G11F_B10F)
            .usage(Texture::Usage::DEFAULT | Texture::Usage::GEN_MIPMAPPABLE)
            .build(g);
    if (!flat) return 0;
    flat->setImage(g, 0, own_pixels(std::vector<float>(radiance, radiance + size_t(width) * height * 3),
            Texture::Format::RGB, Texture::Type::FLOAT));
    {
        IBLPrefilterContext context(g);
        IBLPrefilterContext::EquirectangularToCubemap to_cube(context);
        IBLPrefilterContext::SpecularFilter filter(context);
        uint32_t const side = std::clamp(height, 64u, 1024u);
        Texture* cube = Texture::Builder()
                .sampler(Texture::Sampler::SAMPLER_CUBEMAP)
                .width(side).height(side).levels(mip_levels(side, side))
                .format(Texture::InternalFormat::R11F_G11F_B10F)
                .usage(Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE
                        | Texture::Usage::GEN_MIPMAPPABLE)
                .build(g);
        e->sky_reflections = cube ? filter(to_cube(flat, cube)) : nullptr;
        g.destroy(cube);
    }
    g.destroy(flat);
    if (!e->sky_reflections) return 0;
    e->ambient = IndirectLight::Builder().reflections(e->sky_reflections).intensity(l->sky_lux).build(g);
    e->scene->setIndirectLight(e->ambient);
    set_haze(e->view, *l);
    return 1;
}

int lk_sky(LkEngine* e, const LkLight* l, const LkSky* k, const float* clear, const float* clouds) {
    Engine& g = *e->engine;
    auto picture = [&](uint32_t width, uint32_t height, std::vector<half4>&& pixels) {
        Texture* t = Texture::Builder().width(width).height(height).levels(1)
                .format(Texture::InternalFormat::RGBA16F).build(g);
        if (t) t->setImage(g, 0, own_pixels(std::move(pixels), Texture::Format::RGBA, Texture::Type::HALF));
        return t;
    };
    auto const* c = reinterpret_cast<float3 const*>(clear);
    std::vector<half4> pixels;
    size_t const count = size_t(k->width) * k->height;
    pixels.reserve(count);
    for (size_t i = 0; i < count; i++) pixels.emplace_back(float4(c[i], 1.0f));
    e->sky_clear = picture(k->width, k->height, std::move(pixels));

    bool const cloudy = k->clouds_width > 0;
    float4 const none{ 0.0f };
    auto const* v = cloudy ? reinterpret_cast<float4 const*>(clouds) : &none;
    uint32_t const width = cloudy ? k->clouds_width : 1, height = cloudy ? k->clouds_height : 1;
    std::vector<half4> veil;
    veil.reserve(size_t(width) * height);
    for (size_t i = 0; i < size_t(width) * height; i++) veil.emplace_back(v[i]);
    e->sky_clouds = picture(width, height, std::move(veil));
    if (!e->sky_clear || !e->sky_clouds) return 0;

    // Round and round sideways, but not from the ground to straight up.
    TextureSampler s(TextureSampler::MinFilter::LINEAR, TextureSampler::MagFilter::LINEAR,
            TextureSampler::WrapMode::REPEAT);
    s.setWrapModeT(TextureSampler::WrapMode::CLAMP_TO_EDGE);
    e->sky = e->behind->createInstance();
    e->sky->setParameter("clear", e->sky_clear, s);
    e->sky->setParameter("clouds", e->sky_clouds, s);
    e->sky->setParameter("lux", l->sky_lux);
    e->sky->setParameter("drift", float2{ 0, 0 });
    e->sky->setParameter("toSun",
            -normalize(float3{ l->sun_direction[0], l->sun_direction[1], l->sun_direction[2] }));
    // The sun's disc is 6.97e-5 of a full turn of sight (steradian).
    e->sky->setParameter("sunLight",
            float3{ l->sun_color[0], l->sun_color[1], l->sun_color[2] } * (l->sun_lux / 6.97e-5f));
    e->sky_quad = EntityManager::get().create();
    RenderableManager::Builder(1)
            .geometry(0, RenderableManager::PrimitiveType::TRIANGLES, e->quad_vertices, e->quad_indices)
            .material(0, e->sky)
            .culling(false)
            .castShadows(false)
            .receiveShadows(false)
            .fog(false) // the sky has its own haze
            .priority(7) // last, so that nothing hidden is calculated
            .build(g, e->sky_quad);
    e->scene->addEntity(e->sky_quad);
    return 1;
}

void lk_wind(LkEngine* e, int material, const LkWind* w) {
    MaterialInstance* m = e->materials[size_t(material)];
    m->setParameter("wind", float4{ w->wind[0], w->wind[1], w->wind[2], w->wind[3] });
    m->setParameter("beat", float4{ w->beat[0], w->beat[1], w->beat[2], w->beat[3] });
    m->setParameter("sway", float2{ w->sway[0], w->sway[1] });
}

void lk_sky_moment(LkEngine* e, const float drift[2], float sunshine) {
    if (!e->sky || !e->sun) return;
    e->sky->setParameter("drift", float2{ drift[0], drift[1] });
    auto& lights = e->engine->getLightManager();
    lights.setIntensity(lights.getInstance(e->sun), e->sun_lux * sunshine);
}

// -------------------------------------------------------------- live view

void lk_view(LkEngine* e, const LkView* v) {
    e->settings = *v;
    View* view = e->view;
    View::DynamicResolutionOptions d;
    d.enabled = v->resolution_scale < 0.999f;
    d.homogeneousScaling = true;
    d.minScale = d.maxScale = float2{ v->resolution_scale };
    d.quality = View::QualityLevel::MEDIUM;
    view->setDynamicResolutionOptions(d);
    view->setShadowType(v->soft_shadows ? View::ShadowType::DPCF : View::ShadowType::PCF);
    set_occlusion(view, v->ambient_occlusion != 0, View::QualityLevel::MEDIUM);
    set_bloom(view, v->bloom != 0);
    View::TemporalAntiAliasingOptions t;
    t.enabled = v->temporal_antialiasing != 0;
    view->setTemporalAntiAliasingOptions(t);
    view->setAntiAliasing(t.enabled ? View::AntiAliasing::NONE : View::AntiAliasing::FXAA);
    view->setDithering(View::Dithering::TEMPORAL);
    auto& lights = e->engine->getLightManager();
    if (e->sun) lights.setShadowOptions(lights.getInstance(e->sun), shadow_options(*v));
}

int lk_attach(LkEngine* e, void* native_window, uint32_t width, uint32_t height) {
    lk_detach(e);
    // Without a window there is an invisible screen: the tests use it.
    e->window = native_window
            ? e->engine->createSwapChain(native_window)
            : e->engine->createSwapChain(width, height, SwapChain::CONFIG_READABLE);
    e->view->setViewport({ 0, 0, width, height });
    return e->window != nullptr;
}

void lk_detach(LkEngine* e) {
    if (!e->window) return;
    e->engine->destroy(e->window);
    e->window = nullptr;
    // Android may free the window as soon as this returns.
    e->engine->flushAndWait();
}

int lk_draw(LkEngine* e, const LkCamera* camera, uint64_t time_ns) {
    if (!e->window) return 0;
    Viewport const& v = e->view->getViewport();
    aim(e->camera, *camera, v.width, v.height);
    if (!e->renderer->beginFrame(e->window, time_ns)) return 0;
    e->renderer->render(e->view);
    e->renderer->endFrame();
    return 1;
}

// ---------------------------------------------------------- final pictures

int lk_picture_start(LkEngine* e, uint32_t width, uint32_t height, uint32_t passes) {
    lk_picture_cancel(e);
    if (!e->sun) return 0;
    Engine& g = *e->engine;
    e->picture = std::make_unique<LkEngine::Picture>();
    auto& p = *e->picture;
    p.width = width;
    p.height = height;
    p.passes = passes;
    auto const color = Texture::Usage::COLOR_ATTACHMENT | Texture::Usage::SAMPLEABLE;
    p.pass_color = target_texture(g, width, height, Texture::InternalFormat::RGBA16F, color);
    p.pass_depth = target_texture(g, width, height, Texture::InternalFormat::DEPTH32F,
            Texture::Usage::DEPTH_ATTACHMENT);
    p.sum = target_texture(g, width, height, Texture::InternalFormat::RGBA16F, color);
    p.out = target_texture(g, width, height, Texture::InternalFormat::RGBA8,
            color | Texture::Usage::BLIT_SRC);
    if (!p.pass_color || !p.pass_depth || !p.sum || !p.out) {
        lk_picture_cancel(e);
        return 0;
    }
    using Point = RenderTarget::AttachmentPoint;
    p.pass_target = RenderTarget::Builder().texture(Point::COLOR, p.pass_color)
            .texture(Point::DEPTH, p.pass_depth).build(g);
    p.sum_target = RenderTarget::Builder().texture(Point::COLOR, p.sum).build(g);
    p.out_target = RenderTarget::Builder().texture(Point::COLOR, p.out).build(g);
    if (!p.pass_target || !p.sum_target || !p.out_target) {
        lk_picture_cancel(e);
        return 0;
    }

    Viewport const area{ 0, 0, width, height };
    p.pass_view = g.createView();
    p.pass_view->setScene(e->scene);
    p.pass_view->setCamera(e->camera);
    p.pass_view->setViewport(area);
    p.pass_view->setRenderTarget(p.pass_target);
    p.pass_view->setPostProcessingEnabled(false); // raw light, no tone curve yet
    p.pass_view->setShadowType(View::ShadowType::PCF);
    p.pass_view->setFogOptions(e->view->getFogOptions());
    set_occlusion(p.pass_view, true, View::QualityLevel::HIGH);

    TextureSampler const exact(TextureSampler::MinFilter::NEAREST, TextureSampler::MagFilter::NEAREST);
    p.average = e->average->createInstance();
    p.average->setParameter("picture", p.pass_color, exact);
    p.average->setParameter("share", 1.0f / float(passes));
    p.develop = e->develop->createInstance();
    p.develop->setParameter("picture", p.sum, exact);

    p.average_quad = full_screen(e, p.average);
    p.develop_quad = full_screen(e, p.develop);
    p.sum_scene = g.createScene();
    p.sum_scene->addEntity(p.average_quad);
    p.out_scene = g.createScene();
    p.out_scene->addEntity(p.develop_quad);

    p.sum_view = g.createView();
    p.sum_view->setScene(p.sum_scene);
    p.sum_view->setCamera(e->camera);
    p.sum_view->setViewport(area);
    p.sum_view->setRenderTarget(p.sum_target);
    p.sum_view->setPostProcessingEnabled(false);
    p.sum_view->setShadowingEnabled(false);

    p.out_view = g.createView();
    p.out_view->setScene(p.out_scene);
    p.out_view->setCamera(e->camera);
    p.out_view->setViewport(area);
    p.out_view->setRenderTarget(p.out_target);
    p.out_view->setShadowingEnabled(false);
    p.out_view->setAntiAliasing(View::AntiAliasing::NONE);
    // Filament's own grain is random; equal input must give equal pictures, so
    // develop.mat adds grain that depends on the place only.
    p.out_view->setDithering(View::Dithering::NONE);
    p.out_view->setColorGrading(e->film);
    set_bloom(p.out_view, true);

    auto& lights = g.getLightManager();
    auto const sun = lights.getInstance(e->sun);
    p.sun_direction = lights.getDirection(sun);
    LkView best = e->settings;
    best.shadow_map_size = 4096;
    best.shadow_cascades = 4;
    lights.setShadowOptions(sun, shadow_options(best));
    return 1;
}

int lk_picture_pass(LkEngine* e, const LkCamera* camera, const float sun_direction[3]) {
    if (!e->picture) return 0;
    auto& p = *e->picture;
    Renderer::ClearOptions clear;
    clear.clear = true;
    e->renderer->setClearOptions(clear);
    auto& lights = e->engine->getLightManager();
    lights.setDirection(lights.getInstance(e->sun),
            { sun_direction[0], sun_direction[1], sun_direction[2] });
    aim(e->camera, *camera, p.width, p.height);
    e->renderer->renderStandaloneView(p.pass_view);
    // Only the first addition starts from black.
    clear.clear = p.first;
    clear.discard = p.first;
    e->renderer->setClearOptions(clear);
    p.first = false;
    e->renderer->renderStandaloneView(p.sum_view);
    clear = {};
    clear.clear = true;
    e->renderer->setClearOptions(clear);
    // Wait, so work never piles up and the system can interrupt between passes.
    e->engine->flushAndWait();
    return 1;
}

int lk_picture_finish(LkEngine* e, uint8_t* out, size_t size) {
    if (!e->picture) return 0;
    auto& p = *e->picture;
    if (size != size_t(p.width) * p.height * 4) return 0;
    Renderer::ClearOptions clear;
    clear.clear = true;
    e->renderer->setClearOptions(clear);
    e->renderer->renderStandaloneView(p.out_view);
    bool arrived = false;
    std::vector<uint8_t> pixels(size);
    e->renderer->readPixels(p.out_target, 0, 0, p.width, p.height,
            Texture::PixelBufferDescriptor(pixels.data(), pixels.size(), Texture::Format::RGBA,
                    Texture::Type::UBYTE,
                    [](void*, size_t, void* user) { *static_cast<bool*>(user) = true; }, &arrived));
    e->engine->flushAndWait();
    for (int i = 0; i < 100 && !arrived; i++) {
        e->engine->pumpMessageQueues();
        if (!arrived) e->engine->flushAndWait();
    }
    if (arrived) std::memcpy(out, pixels.data(), size); // top row first already
    lk_picture_cancel(e);
    return arrived;
}

void lk_picture_cancel(LkEngine* e) {
    if (!e->picture) return;
    auto& p = *e->picture;
    Engine& g = *e->engine;
    for (View* v : { p.pass_view, p.sum_view, p.out_view }) if (v) g.destroy(v);
    for (Scene* s : { p.sum_scene, p.out_scene }) if (s) g.destroy(s);
    drop(e, p.average_quad);
    drop(e, p.develop_quad);
    for (MaterialInstance* m : { p.average, p.develop }) if (m) g.destroy(m);
    for (RenderTarget* t : { p.pass_target, p.sum_target, p.out_target }) if (t) g.destroy(t);
    for (Texture* t : { p.pass_color, p.pass_depth, p.sum, p.out }) if (t) g.destroy(t);
    bool const moved = p.pass_view != nullptr;
    float3 const direction = p.sun_direction;
    e->picture.reset();
    if (moved && e->sun) {
        auto& lights = g.getLightManager();
        auto const sun = lights.getInstance(e->sun);
        lights.setDirection(sun, direction);
        lights.setShadowOptions(sun, shadow_options(e->settings));
    }
}
