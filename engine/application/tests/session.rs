//! The session with a made-up renderer: order, safety and honesty of status.

// A test that cannot go on should stop loudly.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use lokara_application::ports::*;
use lokara_application::session::*;
use lokara_domain::camera::{Camera, OrbitLimits};
use lokara_domain::quality::{DeviceQuality, ViewSettings};
use lokara_domain::scene::*;
use std::num::NonZeroUsize;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

type Log = Arc<Mutex<Vec<String>>>;

struct Fake {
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
    fn draw(&mut self, camera: &Camera, time_ns: u64) -> Result<Drawn, RenderError> {
        assert!(camera.is_valid());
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
    fn picture_start(&mut self, _: &Camera, order: PictureOrder) -> Result<(), RenderError> {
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

fn session(slow_ms: u64) -> (Session, Log) {
    let log = Log::default();
    let l = log.clone();
    let create = move || -> Result<Box<dyn Renderer>, RenderError> {
        let slow = Duration::from_millis(slow_ms);
        Ok(Box::new(Fake { log: l, steps_left: 0, order: None, slow }))
    };
    (Session::start(create, DeviceQuality::Medium).unwrap(), log)
}

fn scene(name: &str) -> Scene {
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
        }],
        textures: vec![picture(ColorSpace::Srgb), picture(ColorSpace::Linear)],
        materials: vec![Material::Surface(SurfaceLayer {
            base_color: 0,
            normal: 1,
            occlusion_roughness_metal: 1,
            metres_per_repeat: 1.0,
        })],
        objects: vec![ObjectBatch {
            mesh: 0,
            material: 0,
            transforms: vec![glam::Mat4::IDENTITY],
            casts_shadow: false,
        }],
        sun: Sun { direction: glam::Vec3::NEG_Y, color: glam::Vec3::ONE, lux: 1000.0 },
        sky: Sky { width: 8, height: 4, radiance: vec![[0.3; 3]; 32], lux: 1000.0 },
        haze: None,
        camera: Camera::daylight(glam::Vec3::ONE, glam::Vec3::ZERO),
        orbit_limits: OrbitLimits { min_distance: 1.0, max_distance: 9.0, max_target_radius: 5.0 },
        ground: None,
    }
}

fn surface() -> Surface {
    Surface { handle: NonZeroUsize::new(1).unwrap(), width: 100, height: 50 }
}

fn wait_for(what: &str, mut done: impl FnMut() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(start.elapsed() < Duration::from_secs(5), "waited too long for {what}");
        std::thread::sleep(Duration::from_millis(1));
    }
}

const ORDER: PictureOrder = PictureOrder { width: 32, height: 16, samples: 4 };

#[test]
fn loads_shows_and_measures() {
    let (s, log) = session(0);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    for i in 1..=60u64 {
        s.tick(i * 16_000_000);
        wait_for("a frame", || s.status().frames == i);
    }
    let st = s.status();
    assert_eq!(st.phase, Phase::Ready);
    assert_eq!(st.scene.as_deref(), Some("meadow"));
    assert!((st.speed.unwrap().average_fps - 62.5).abs() < 0.1);
    drop(s);
    assert_eq!(log.lock().unwrap().last().unwrap(), "detach");
}

#[test]
fn draws_nothing_without_a_scene_or_a_surface() {
    let (s, log) = session(0);
    s.attach(surface()).unwrap();
    s.tick(1);
    s.detach();
    s.load(scene("meadow")).unwrap();
    s.tick(2);
    s.detach();
    assert!(!log.lock().unwrap().iter().any(|l| l == "draw"));
}

#[test]
fn ticks_do_not_pile_up_behind_a_slow_phone() {
    let (s, log) = session(20);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    for i in 0..500 {
        s.tick(1000 + i);
    }
    s.detach();
    let drawn = log.lock().unwrap().iter().filter(|l| *l == "draw").count();
    assert!((1..=3).contains(&drawn), "{drawn}");
}

#[test]
fn the_surface_is_released_quickly_during_a_long_picture() {
    let (s, _) = session(10);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    std::thread::scope(|scope| {
        let long = scope.spawn(|| s.picture(PictureOrder { samples: 200, ..ORDER }));
        std::thread::sleep(Duration::from_millis(50));
        let start = Instant::now();
        s.detach();
        assert!(start.elapsed() < Duration::from_millis(500), "{:?}", start.elapsed());
        s.load(scene("next")).unwrap(); // a new scene gives the picture up
        assert_eq!(long.join().unwrap(), Err(SessionError::Cancelled));
    });
}

#[test]
fn pictures_have_the_size_asked_for_and_bad_orders_are_refused() {
    let (s, _) = session(0);
    assert!(matches!(s.picture(ORDER), Err(SessionError::BadRequest(_))));
    s.load(scene("meadow")).unwrap();
    assert_eq!(s.picture(ORDER).unwrap().pixels.len(), 32 * 16 * 4);
    for bad in [
        PictureOrder { width: 0, ..ORDER },
        PictureOrder { height: 9000, ..ORDER },
        PictureOrder { samples: 0, ..ORDER },
    ] {
        assert!(matches!(s.picture(bad), Err(SessionError::BadRequest(_))));
    }
}

#[test]
fn a_broken_scene_never_reaches_the_renderer() {
    let (s, log) = session(0);
    let mut broken = scene("broken");
    broken.objects[0].mesh = 7;
    assert!(matches!(s.load(broken), Err(SessionError::Scene(_))));
    s.detach();
    assert!(!log.lock().unwrap().iter().any(|l| l.starts_with("load")));
}

#[test]
fn every_failure_is_told_and_never_freezes_the_caller() {
    let (s, _) = session(0);
    assert!(matches!(s.load(scene("bad")), Err(SessionError::Render(_))));
    assert_eq!(s.status().phase, Phase::Failed { reason: "no memory".into() });

    for (time, said) in [(999, "graphics lost"), (666, "stopped unexpectedly")] {
        let (s, _) = session(0);
        s.load(scene("meadow")).unwrap();
        s.attach(surface()).unwrap();
        s.tick(time);
        wait_for("the failure", || matches!(s.status().phase, Phase::Failed { .. }));
        let Phase::Failed { reason } = s.status().phase else { unreachable!() };
        assert!(reason.contains(said), "{reason}");
        s.detach(); // must return, although nobody is listening
        wait_for("the end", || s.picture(ORDER) == Err(SessionError::Closed));
    }

    let none = Session::start(|| Err(RenderError("no Vulkan".into())), DeviceQuality::Low).unwrap();
    wait_for("the reason", || none.status().phase == Phase::Failed { reason: "no Vulkan".into() });
}
