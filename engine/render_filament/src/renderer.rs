use crate::batches::group;
use crate::ffi::{self, LkCamera, LkEngine, LkLight, LkMaterial, LkView};
use crate::samples::{Sample, sample, sun_direction};
use core::ffi::{CStr, c_int, c_void};
use core::num::NonZeroUsize;
use core::ptr::NonNull;
use glam::Vec3;
use lokara_application::ports::{Drawn, Picture, PictureOrder, RenderError, Renderer, Surface};
use lokara_domain::camera::Camera;
use lokara_domain::quality::{ViewSettings, film_detail};
use lokara_domain::scene::{ColorSpace, Material, ObjectBatch, Scene, SurfaceLayer, TextureData};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Backend {
    /// What Filament considers best for the device.
    Default,
    OpenGl,
    Vulkan,
}

/// A surface handle that means "no window": used by tests.
pub const INVISIBLE: NonZeroUsize = NonZeroUsize::MAX;

struct Work {
    exposure: [Camera; 2],
    order: PictureOrder,
    done: u32,
}

/// Copies close together, which change their level of detail as one.
struct ShownGroup {
    middle: Vec3,
    half_size: Vec3,
    /// Distance up to which each level is shown, and its objects in the engine.
    levels: Vec<(f32, Vec<c_int>)>,
    shown: Option<usize>,
}

/// Distances in a scene are meant for this lens.
const NORMAL_LENS_MM: f32 = 35.0;

/// Owns the C++ engine. The pointer makes this type stay on its thread.
pub struct FilamentRenderer {
    engine: NonNull<LkEngine>,
    backend: String,
    sun: Vec3,
    work: Option<Work>,
    groups: Vec<ShownGroup>,
    detail: f32,
}

fn error(what: impl Into<String>) -> RenderError {
    RenderError(what.into())
}

/// The camera part of the way through the exposure. Within one frame it moves
/// so little that a straight line is exact enough.
fn camera_within([open, close]: &[Camera; 2], t: f32) -> Camera {
    let mix = |a: f32, b: f32| a + (b - a) * t;
    Camera {
        eye: open.eye.lerp(close.eye, t),
        target: open.target.lerp(close.target, t),
        focal_length_mm: mix(open.focal_length_mm, close.focal_length_mm),
        focus_distance_m: mix(open.focus_distance_m, close.focus_distance_m),
        ..*open
    }
}

fn camera_for(camera: &Camera, s: Sample) -> LkCamera {
    // The aperture is the focal length divided by the f-number.
    let lens_radius = camera.focal_length_mm / 1000.0 / camera.aperture / 2.0;
    LkCamera {
        eye: camera.eye.to_array(),
        target: camera.target.to_array(),
        focal_length_mm: camera.focal_length_mm,
        aperture: camera.aperture,
        shutter_seconds: camera.shutter_seconds,
        iso: camera.iso,
        lens_offset_m: s.lens.map(|v| v * lens_radius),
        focus_distance_m: camera.focus_distance_m,
        pixel_offset: s.pixel,
    }
}

impl FilamentRenderer {
    pub fn new(backend: Backend) -> Result<Self, RenderError> {
        let kind = match backend {
            Backend::Default => ffi::LK_BACKEND_DEFAULT,
            Backend::OpenGl => ffi::LK_BACKEND_OPENGL,
            Backend::Vulkan => ffi::LK_BACKEND_VULKAN,
        };
        // SAFETY: no arguments to get wrong; null means failure.
        let engine = NonNull::new(unsafe { ffi::lk_create(kind) })
            .ok_or_else(|| error("This device's graphics could not be started."))?;
        // SAFETY: the engine is alive and the name is a constant C string.
        let name = unsafe { CStr::from_ptr(ffi::lk_backend_name(engine.as_ptr())) };
        let backend = name.to_string_lossy().into_owned();
        Ok(Self { engine, backend, sun: Vec3::NEG_Y, work: None, groups: Vec::new(), detail: 1.0 })
    }

    fn e(&self) -> *mut LkEngine {
        self.engine.as_ptr()
    }

    fn fill(&mut self, scene: &Scene) -> Result<(), RenderError> {
        for t in &scene.textures {
            let srgb = c_int::from(t.color_space == ColorSpace::Srgb);
            // SAFETY: Scene::check proved the length matches the size. C++ copies the data.
            let index = unsafe {
                match &t.data {
                    TextureData::Rgba8 { width, height, pixels } => {
                        ffi::lk_texture_rgba8(self.e(), pixels.as_ptr(), *width, *height, srgb)
                    }
                    TextureData::Ktx2(b) => {
                        ffi::lk_texture_ktx2(self.e(), b.as_ptr(), b.len(), srgb)
                    }
                }
            };
            if index < 0 {
                return Err(error(format!("Picture \"{}\" could not be loaded.", t.name)));
            }
        }
        let pictures = |l: &SurfaceLayer| {
            [l.base_color, l.normal, l.occlusion_roughness_metal].map(|i| i as i32)
        };
        let placed_by_mesh = |kind, l| LkMaterial {
            kind,
            flat: pictures(l),
            steep: [-1; 3],
            flat_repeats: 1.0,
            steep_repeats: 1.0,
        };
        for m in &scene.materials {
            let m = match m {
                Material::Surface(l) => placed_by_mesh(ffi::LK_SURFACE, l),
                Material::Foliage(l) => placed_by_mesh(ffi::LK_FOLIAGE, l),
                Material::Ground { flat, steep } => LkMaterial {
                    kind: ffi::LK_GROUND,
                    flat: pictures(flat),
                    steep: pictures(steep),
                    flat_repeats: 1.0 / flat.metres_per_repeat,
                    steep_repeats: 1.0 / steep.metres_per_repeat,
                },
            };
            // SAFETY: picture numbers were checked and all pictures are loaded.
            if unsafe { ffi::lk_material(self.e(), &m) } < 0 {
                return Err(error("A material could not be made."));
            }
        }
        for m in &scene.meshes {
            let openness =
                if m.openness.is_empty() { core::ptr::null() } else { m.openness.as_ptr() };
            // SAFETY: the lists have equal length and triangles name existing
            // points, both checked. C++ copies the data.
            let index = unsafe {
                ffi::lk_mesh(
                    self.e(),
                    m.positions.as_ptr().cast(),
                    m.normals.as_ptr().cast(),
                    m.uvs.as_ptr().cast(),
                    openness,
                    m.positions.len() as u32,
                    m.triangles.as_ptr().cast(),
                    m.triangles.len() as u32,
                )
            };
            if index < 0 {
                return Err(error("A shape could not be loaded."));
            }
        }
        // SAFETY: the engine is alive.
        let largest = unsafe { ffi::lk_max_instances(self.e()) } as usize;
        for o in &scene.objects {
            self.place(scene, o, largest)?;
        }
        self.light(scene)
    }

    fn place(&mut self, scene: &Scene, o: &ObjectBatch, largest: usize) -> Result<(), RenderError> {
        for g in group(&scene.meshes, o, largest) {
            let (c, h) = (g.middle, g.half_size);
            let bounds = [c.x, c.y, c.z, h.x, h.y, h.z];
            let mut levels = Vec::with_capacity(o.levels.len());
            for level in &o.levels {
                let mut objects = Vec::with_capacity(level.parts.len());
                for p in &level.parts {
                    // SAFETY: Mat4 is 16 floats, column by column; indices checked.
                    let object = unsafe {
                        ffi::lk_object(
                            self.e(),
                            p.mesh as c_int,
                            p.material as c_int,
                            g.transforms.as_ptr().cast(),
                            g.transforms.len() as u32,
                            bounds.as_ptr(),
                            c_int::from(level.casts_shadow),
                        )
                    };
                    if object < 0 {
                        return Err(error("An object could not be placed."));
                    }
                    objects.push(object);
                }
                levels.push((level.until_m, objects));
            }
            self.groups.push(ShownGroup { middle: c, half_size: h, levels, shown: None });
        }
        Ok(())
    }

    /// Shows every group at the level of detail this camera needs.
    fn choose_detail(&mut self, camera: &Camera, detail: f32) {
        let engine = self.e();
        // A longer lens brings things closer.
        let closer = camera.focal_length_mm / NORMAL_LENS_MM * detail;
        for g in &mut self.groups {
            let outside = (camera.eye - g.middle).abs() - g.half_size;
            let distance = outside.max(Vec3::ZERO).length() / closer;
            let wanted = g.levels.iter().position(|(until, _)| distance < *until);
            if wanted == g.shown {
                continue;
            }
            for (level, visible) in [(g.shown, 0), (wanted, 1)] {
                for &object in level.iter().flat_map(|l| &g.levels[*l].1) {
                    // SAFETY: the number came from lk_object for this scene.
                    unsafe { ffi::lk_show(engine, object, visible) };
                }
            }
            g.shown = wanted;
        }
    }

    fn light(&mut self, scene: &Scene) -> Result<(), RenderError> {
        let haze = scene.haze;
        self.sun = scene.sun.direction.normalize_or(Vec3::NEG_Y);
        let light = LkLight {
            sun_direction: self.sun.to_array(),
            sun_color: scene.sun.color.to_array(),
            sun_lux: scene.sun.lux,
            sky_lux: scene.sky.lux,
            haze: u32::from(haze.is_some()),
            haze_start_m: haze.map_or(0.0, |h| h.start_m),
            haze_density: haze.map_or(0.0, |h| h.density),
            haze_height_falloff: haze.map_or(0.0, |h| h.height_falloff),
        };
        let sky = &scene.sky;
        // SAFETY: the sky holds width * height colours, as checked.
        let ok = unsafe {
            ffi::lk_light(self.e(), &light, sky.radiance.as_ptr().cast(), sky.width, sky.height)
        };
        if ok == 0 { Err(error("The sky light could not be made.")) } else { Ok(()) }
    }

    fn step(&mut self) -> Result<Option<Picture>, RenderError> {
        let engine = self.e();
        // By the camera in the middle of the exposure, so that all passes of a
        // picture show the same things.
        let middle = |w: &Work| (camera_within(&w.exposure, 0.5), film_detail(w.order.height));
        if let Some((camera, detail)) = self.work.as_ref().map(middle) {
            self.choose_detail(&camera, detail);
        }
        let Some(work) = &mut self.work else {
            return Err(error("No picture was started."));
        };
        let PictureOrder { width, height, samples } = work.order;
        if work.done < samples {
            let s = sample(work.done);
            let sun = sun_direction(self.sun, s.sun).to_array();
            let camera = camera_within(&work.exposure, s.moment);
            // SAFETY: a picture is started and both pointers live through the call.
            let ok = unsafe { ffi::lk_picture_pass(engine, &camera_for(&camera, s), sun.as_ptr()) };
            if ok == 0 {
                return Err(error("A pass of the picture failed."));
            }
            work.done += 1;
            if work.done < samples {
                return Ok(None);
            }
        }
        let mut pixels = vec![0u8; width as usize * height as usize * 4];
        // SAFETY: the buffer has exactly the size passed.
        let ok = unsafe { ffi::lk_picture_finish(engine, pixels.as_mut_ptr(), pixels.len()) };
        if ok == 0 {
            return Err(error("The finished picture could not be read."));
        }
        Ok(Some(Picture { width, height, pixels }))
    }
}

impl Renderer for FilamentRenderer {
    fn backend(&self) -> &str {
        &self.backend
    }

    fn load(&mut self, scene: &Scene) -> Result<(), RenderError> {
        self.picture_cancel();
        self.groups.clear();
        // SAFETY: the engine is alive.
        unsafe { ffi::lk_scene_clear(self.e()) };
        let result = self.fill(scene);
        if result.is_err() {
            // SAFETY: as above; half a scene is worse than none.
            unsafe { ffi::lk_scene_clear(self.e()) };
            self.groups.clear();
        }
        result
    }

    fn attach(&mut self, surface: Surface) -> Result<(), RenderError> {
        let window = if surface.handle == INVISIBLE {
            core::ptr::null_mut()
        } else {
            surface.handle.get() as *mut c_void
        };
        // SAFETY: the platform keeps the window alive until detach returns.
        let ok = unsafe { ffi::lk_attach(self.e(), window, surface.width, surface.height) };
        if ok == 0 { Err(error("The 3D view could not be opened.")) } else { Ok(()) }
    }

    fn detach(&mut self) {
        // SAFETY: harmless without a window.
        unsafe { ffi::lk_detach(self.e()) };
    }

    fn set_view(&mut self, s: &ViewSettings) {
        self.detail = s.detail;
        let view = LkView {
            resolution_scale: s.resolution_scale,
            shadow_map_size: s.shadow_map_size,
            shadow_cascades: u32::from(s.shadow_cascades),
            soft_shadows: u32::from(s.soft_shadows),
            ambient_occlusion: u32::from(s.ambient_occlusion),
            temporal_antialiasing: u32::from(s.temporal_antialiasing),
            bloom: u32::from(s.bloom),
        };
        // SAFETY: the settings live through the call.
        unsafe { ffi::lk_view(self.e(), &view) };
    }

    fn draw(&mut self, camera: &Camera, time_ns: u64) -> Result<Drawn, RenderError> {
        self.choose_detail(camera, self.detail);
        // SAFETY: the camera lives through the call; no window means "skipped".
        let drawn = unsafe { ffi::lk_draw(self.e(), &camera_for(camera, sample(0)), time_ns) };
        Ok(if drawn == 1 { Drawn::Yes } else { Drawn::Skipped })
    }

    fn picture_start(
        &mut self,
        exposure: &[Camera; 2],
        order: PictureOrder,
    ) -> Result<(), RenderError> {
        self.picture_cancel();
        // SAFETY: the engine is alive; the size was checked by the session.
        let ok =
            unsafe { ffi::lk_picture_start(self.e(), order.width, order.height, order.samples) };
        if ok == 0 {
            return Err(error("There is not enough graphics memory for this picture."));
        }
        self.work = Some(Work { exposure: *exposure, order, done: 0 });
        Ok(())
    }

    fn picture_step(&mut self) -> Result<Option<Picture>, RenderError> {
        let result = self.step();
        if !matches!(result, Ok(None)) {
            self.picture_cancel();
        }
        result
    }

    fn picture_cancel(&mut self) {
        self.work = None;
        // SAFETY: harmless when nothing was started.
        unsafe { ffi::lk_picture_cancel(self.e()) };
    }
}

impl Drop for FilamentRenderer {
    fn drop(&mut self) {
        // SAFETY: created by lk_create, destroyed once, on the same thread.
        unsafe { ffi::lk_destroy(self.e()) };
    }
}
