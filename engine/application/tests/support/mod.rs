//! A made-up renderer and a tiny scene, shared by the tests.
// A test that cannot go on should stop loudly; each file uses its own part.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic, dead_code)]

use lokara_application::ports::*;
use lokara_application::session::*;
use lokara_domain::camera::{Camera, OrbitLimits};
use lokara_domain::quality::{DeviceQuality, ViewSettings};
use lokara_domain::scene::*;
use lokara_domain::weather::{Moment, Sway, Wind};
use std::num::NonZeroUsize;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

pub type Log = Arc<Mutex<Vec<String>>>;

pub struct Fake {
    log: Log,
    steps_left: u32,
    order: Option<PictureOrder>,
    slow: Duration,
}

impl Fake {
    fn note(&self, what: impl Into<String>) {
        self.log.lock().unwrap().push(what.into());
    }
}

impl Renderer for Fake {
    fn backend(&self) -> &str {
        "fake"
    }
    fn load(&mut self, scene: &Scene) -> Result<(), RenderError> {
        self.note(format!("load {}", scene.name));
        if scene.name == "bad" { Err(RenderError("no memory".into())) } else { Ok(()) }
    }
    fn attach(&mut self, s: Surface) -> Result<(), RenderError> {
        self.note(format!("attach {}x{}", s.width, s.height));
        Ok(())
    }
    fn detach(&mut self) {
        self.note("detach");
    }
    fn set_view(&mut self, _: &ViewSettings) {
        self.note("view");
    }
    fn draw(&mut self, moment: &Moment, time_ns: u64) -> Result<Drawn, RenderError> {
        assert!(moment.camera.is_valid());
        std::thread::sleep(self.slow);
        if time_ns == 666 {
            panic!("a bug in the renderer");
        }
        if time_ns == 999 {
            return Err(RenderError("graphics lost".into()));
        }
        self.note("draw");
        Ok(Drawn::Yes)
    }
    fn picture_start(
        &mut self,
        exposure: &[Moment; 2],
        order: PictureOrder,
    ) -> Result<(), RenderError> {
        self.note(format!("picture from x = {:.2}", exposure[0].camera.eye.x));
        self.steps_left = order.samples;
        self.order = Some(order);
        Ok(())
    }
    fn picture_step(&mut self) -> Result<Option<Picture>, RenderError> {
        std::thread::sleep(self.slow);
        self.steps_left -= 1;
        let o = self.order.unwrap();
        Ok((self.steps_left == 0).then(|| Picture {
            width: o.width,
            height: o.height,
            pixels: vec![0; (o.width * o.height * 4) as usize],
        }))
    }
    fn picture_cancel(&mut self) {
        self.note("cancel");
    }
}

pub fn session(slow_ms: u64) -> (Arc<Session>, Log) {
    let log = Log::default();
    let l = log.clone();
    let create = move || -> Result<Box<dyn Renderer>, RenderError> {
        let slow = Duration::from_millis(slow_ms);
        Ok(Box::new(Fake { log: l, steps_left: 0, order: None, slow }))
    };
    (Arc::new(Session::start(create, DeviceQuality::Medium).unwrap()), log)
}

pub fn scene(name: &str) -> Scene {
    let picture = |color_space| Texture {
        name: "p".into(),
        color_space,
        data: TextureData::Rgba8 { width: 1, height: 1, pixels: vec![0; 4] },
    };
    Scene {
        name: name.into(),
        meshes: vec![Mesh {
            positions: vec![[0.0; 3], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]],
            normals: vec![[0.0, 1.0, 0.0]; 3],
            uvs: vec![[0.0; 2]; 3],
            triangles: vec![[0, 2, 1]],
            ..Mesh::default()
        }],
        textures: vec![picture(ColorSpace::Srgb), picture(ColorSpace::Linear)],
        materials: vec![Material::Surface {
            layer: SurfaceLayer {
                base_color: 0,
                normal: 1,
                occlusion_roughness_metal: 1,
                metres_per_repeat: 1.0,
            },
            sway: Sway::STILL,
        }],
        objects: vec![ObjectBatch::fixed(0, 0, vec![glam::Mat4::IDENTITY])],
        sun: Sun { direction: glam::Vec3::NEG_Y, color: glam::Vec3::ONE, lux: 1000.0 },
        sky: Sky { width: 8, height: 4, radiance: vec![[0.3; 3]; 32], clouds: None, lux: 1000.0 },
        wind: Wind::CALM,
        haze: None,
        camera: Camera::daylight(glam::Vec3::ONE, glam::Vec3::ZERO),
        orbit_limits: OrbitLimits { min_distance: 1.0, max_distance: 9.0, max_target_radius: 5.0 },
        ground: None,
    }
}

pub fn surface() -> Surface {
    Surface { handle: NonZeroUsize::new(1).unwrap(), width: 100, height: 50 }
}

pub fn wait_for(what: &str, mut done: impl FnMut() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(start.elapsed() < Duration::from_secs(5), "waited too long for {what}");
        std::thread::sleep(Duration::from_millis(1));
    }
}

pub const ORDER: PictureOrder = PictureOrder { width: 32, height: 16, samples: 4 };
