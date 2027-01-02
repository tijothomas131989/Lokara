//! Real pictures, drawn on the processor by a software graphics driver.
//!
//! They prove that nothing broke, not how fast or how good it looks on a phone.
//! Each run writes its pictures to `target/pictures/` to be looked at.

// A test that cannot go on should stop loudly.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use glam::Vec3;
use lokara_application::ports::{Picture, PictureOrder, RenderError, Renderer, Surface};
use lokara_application::session::{Phase, Session};
use lokara_domain::camera::Camera;
use lokara_domain::quality::DeviceQuality;
use lokara_domain::scene::Scene;
use lokara_domain::weather::{Moment, Wind};
use lokara_render_filament::{Backend, FilamentRenderer, INVISIBLE};
use lokara_world::clearing::{
    ClearingSettings, WALK_SECONDS, clearing, clearing_with_test_pictures, walk,
};
use lokara_world::clouds::CloudSettings;
use lokara_world::kit::{ClearingKit, Plant, Scan};
use std::path::PathBuf;
use std::sync::{Mutex, MutexGuard, PoisonError};

/// One engine at a time: the software driver already uses every core.
static ONE: Mutex<()> = Mutex::new(());

/// Phones use OpenGL, so scripts/test_engine.sh runs these tests with both.
fn backend() -> Backend {
    if opengl() { Backend::OpenGl } else { Backend::Vulkan }
}

fn opengl() -> bool {
    std::env::var("LOKARA_TEST_GRAPHICS").is_ok_and(|v| v == "opengl")
}

fn alone() -> MutexGuard<'static, ()> {
    ONE.lock().unwrap_or_else(PoisonError::into_inner)
}

fn save(name: &str, p: &Picture) {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../target/pictures")
        .join(if opengl() { "opengl" } else { "vulkan" });
    std::fs::create_dir_all(&dir).unwrap();
    let file = std::fs::File::create(dir.join(format!("{name}.png"))).unwrap();
    let mut e = png::Encoder::new(file, p.width, p.height);
    e.set_color(png::ColorType::Rgba);
    e.write_header().unwrap().write_image_data(&p.pixels).unwrap();
}

fn start(scene: Scene) -> Session {
    let create = || -> Result<Box<dyn Renderer>, RenderError> {
        Ok(Box::new(FilamentRenderer::new(backend())?))
    };
    let s = Session::start(create, DeviceQuality::Medium).unwrap();
    s.load(scene).unwrap();
    s
}

/// Without plants and clouds: these tests are about light and passes, and a
/// tree may stand before the sun.
fn place() -> Scene {
    let bare = ClearingSettings { planted: false, clouds: None, ..Default::default() };
    clearing_with_test_pictures(bare)
}

fn at(camera: Camera, seconds: f64) -> Moment {
    Moment { camera, seconds }
}

fn finish(r: &mut FilamentRenderer) -> Picture {
    loop {
        if let Some(p) = r.picture_step().unwrap() {
            break p;
        }
    }
}

fn mean(p: &Picture, rows: std::ops::Range<u32>) -> Vec3 {
    let w = p.width as usize * 4;
    let part = &p.pixels[rows.start as usize * w..rows.end as usize * w];
    let sum = part
        .as_chunks::<4>()
        .0
        .iter()
        .fold(Vec3::ZERO, |s, c| s + Vec3::new(c[0].into(), c[1].into(), c[2].into()));
    sum / (part.len() / 4) as f32
}

fn difference(a: &Picture, b: &Picture) -> f32 {
    let sum: u64 = a.pixels.iter().zip(&b.pixels).map(|(x, y)| u64::from(x.abs_diff(*y))).sum();
    sum as f32 / a.pixels.len() as f32
}

#[test]
fn the_clearing_has_sky_above_land_and_repeats_exactly() {
    let _one = alone();
    let s = start(place());
    let order = PictureOrder { width: 640, height: 360, samples: 4 };
    let first = s.picture(order).unwrap();
    save("clearing", &first);
    let (sky, land) = (mean(&first, 0..40), mean(&first, 260..360));
    assert!(sky.z > sky.x * 1.1, "the sky is not blue: {sky}");
    assert!(land.x > land.z, "the land is not earth-coloured: {land}");
    assert!((25.0..200.0).contains(&land.y), "badly exposed: {land}");
    assert!(first.pixels.as_chunks::<4>().0.iter().all(|c| c[3] == 255));
    // No strip may be lost at any edge.
    for rows in [0..4, 356..360] {
        assert!(mean(&first, rows).max_element() > 10.0, "a black edge");
    }
    let second = s.picture(order).unwrap();
    assert!(difference(&first, &second) < 0.02, "{}", difference(&first, &second));
}

#[test]
fn the_sun_in_the_sky_is_where_the_light_comes_from() {
    let _one = alone();
    let mut scene = place();
    let to_sun = -scene.sun.direction.normalize();
    scene.camera.target = scene.camera.eye + to_sun * 10.0;
    // Straight to the renderer: the orbit control does not look this far up.
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    r.picture_start(
        &[at(scene.camera, 0.0); 2],
        PictureOrder { width: 320, height: 180, samples: 1 },
    )
    .unwrap();
    let p = r.picture_step().unwrap().unwrap();
    save("towards_sun", &p);
    let light = |x0: u32, x1: u32, y0: u32, y1: u32| {
        let mut sum = 0u64;
        for y in y0..y1 {
            for x in x0..x1 {
                let i = ((y * p.width + x) * 4) as usize;
                sum += p.pixels[i..i + 3].iter().map(|v| u64::from(*v)).sum::<u64>();
            }
        }
        sum as f32 / ((x1 - x0) * (y1 - y0)) as f32
    };
    let middle = light(150, 170, 80, 100);
    assert!(middle > light(0, 20, 80, 100) + 40.0);
    assert!(middle > light(300, 320, 80, 100) + 40.0);
}

#[test]
fn more_passes_change_edges_not_the_light() {
    let _one = alone();
    let s = start(place());
    let order = PictureOrder { width: 320, height: 180, samples: 1 };
    let one = s.picture(order).unwrap();
    let many = s.picture(PictureOrder { samples: 16, ..order }).unwrap();
    save("one_pass", &one);
    save("sixteen_passes", &many);
    let change = (mean(&one, 0..180) - mean(&many, 0..180)).abs().max_element();
    assert!(change < 3.0, "the light changed by {change}");
    assert!(difference(&one, &many) > 0.5, "passes make no difference");
}

#[test]
fn a_moving_camera_blurs_and_a_resting_one_does_not() {
    let _one = alone();
    let scene = place();
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    let mut draw = |exposure: [Moment; 2]| {
        r.picture_start(&exposure, PictureOrder { width: 320, height: 180, samples: 16 }).unwrap();
        finish(&mut r)
    };
    let here = at(scene.camera, 0.0);
    let mut there = here;
    there.camera.target += Vec3::new(0.35, 0.0, -0.25);
    let (still, moving) = (draw([here; 2]), draw([here, there]));
    save("motion_blur", &moving);
    // Blur takes away the difference between neighbours on a line.
    let detail = |p: &Picture| {
        p.pixels
            .as_chunks::<4>()
            .0
            .windows(2)
            .map(|w| u64::from(w[0][1].abs_diff(w[1][1])))
            .sum::<u64>()
    };
    let (sharp, soft) = (detail(&still), detail(&moving));
    assert!(soft * 10 < sharp * 8, "still {sharp}, moving {soft}");
}

#[test]
fn the_whole_walk_shows_sky_land_and_rock() {
    let _one = alone();
    let settings = ClearingSettings::default();
    let (scene, walk) = (place(), walk(settings).unwrap());
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    for i in 0..5u8 {
        let camera = walk.at(f32::from(i) / 4.0 * WALK_SECONDS, scene.ground.as_ref());
        r.picture_start(
            &[at(camera, 3.0); 2],
            PictureOrder { width: 320, height: 180, samples: 1 },
        )
        .unwrap();
        let p = r.picture_step().unwrap().unwrap();
        save(&format!("walk_{i}"), &p);
        let (sky, land) = (mean(&p, 0..8), mean(&p, 120..180));
        assert!(sky.z > sky.x, "no blue sky in part {i}: {sky}");
        assert!(land.x > land.z, "no land in part {i}: {land}");
    }
}

#[test]
fn wind_and_clouds_belong_to_the_moment() {
    let _one = alone();
    let small = CloudSettings { width: 512, ..CloudSettings::fair(6) };
    let wind = Wind { speed: 8.0, ..ClearingSettings::default().wind };
    let settings = ClearingSettings { clouds: Some(small), wind, ..Default::default() };
    let scene = clearing_with_test_pictures(settings);
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    let mut camera = scene.camera;
    camera.target.y += 2.5;
    let mut draw = |name: &str, from: f64, to: f64| {
        let order = PictureOrder { width: 320, height: 180, samples: 4 };
        r.picture_start(&[at(camera, from), at(camera, to)], order).unwrap();
        let p = finish(&mut r);
        save(name, &p);
        p
    };
    let first = draw("wind_first", 3.0, 3.0);
    let later = draw("wind_later", 9.0, 9.0);
    let again = draw("wind_again", 3.0, 3.0);
    assert!(difference(&first, &again) < 0.02, "the same moment looks different");
    assert!(difference(&first, &later) > 1.0, "nothing moves: {}", difference(&first, &later));
    // Clouds are white: somewhere above, red is nearly as strong as blue.
    let top = &first.pixels[..320 * 60 * 4];
    let white = top.as_chunks::<4>().0.iter().filter(|c| c[0] > 150 && c[2] - c[0].min(c[2]) < 40);
    assert!(white.count() > 200, "no clouds in the sky");
}

/// The same files the app ships.
fn scanned_place() -> Scene {
    let folder = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../app/assets/world");
    let file = |name: String| std::fs::read(folder.join(name)).unwrap();
    let scan = |name: &str| Scan {
        color: file(format!("{name}_color.ktx2")),
        normal: file(format!("{name}_normal.ktx2")),
        occlusion_roughness_metal: file(format!("{name}_orm.ktx2")),
    };
    let plant =
        |name: &str| Plant::from_files(name, scan(name), &file(format!("{name}.shapes"))).unwrap();
    let kit = ClearingKit {
        ground: scan("meadow").surface("meadow", 2.0),
        stone: scan("stone").surface("stone", 1.8),
        bark: scan("bark").surface("bark", 1.0),
        twigs: scan("twig").surface("twig", 1.0),
        grass: scan("grass").surface("grass", 1.0),
        fern: plant("fern"),
    };
    clearing(ClearingSettings::default(), kit)
}

#[test]
fn scanned_surfaces_are_drawn() {
    let _one = alone();
    let scene = scanned_place();
    println!("{:?}", scene.check().unwrap());
    let walk = walk(ClearingSettings::default()).unwrap();
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    let start = walk.at(0.0, scene.ground.as_ref());
    // Over the trees to the mountains, through a long lens.
    let eye = start.eye + Vec3::Y * 25.0;
    let far = Camera { eye, target: eye + Vec3::new(-0.3, 0.02, -1.0), ..start };
    let far = Camera { focal_length_mm: 70.0, focus_distance_m: 300.0, ..far };
    for (name, camera) in [("scans_start", start), ("scans_far", far)] {
        r.picture_start(
            &[at(camera, 3.0); 2],
            PictureOrder { width: 640, height: 360, samples: 4 },
        )
        .unwrap();
        let p = finish(&mut r);
        save(name, &p);
        let land = mean(&p, 250..360);
        assert!(land.min_element() > 8.0 && land.max_element() < 200.0, "{name}: {land}");
    }
}

/// For people to look at, not a check; takes minutes:
/// `cargo test -p lokara_render_filament --test pictures large -- --ignored`
#[test]
#[ignore = "slow, and only for looking"]
fn large_picture() {
    let _one = alone();
    let scene = scanned_place();
    let walk = walk(ClearingSettings::default()).unwrap();
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    println!("{:?}", scene.check().unwrap());
    let camera = walk.at(3.0, scene.ground.as_ref());
    r.picture_start(&[at(camera, 3.0); 2], PictureOrder { width: 1600, height: 900, samples: 8 })
        .unwrap();
    let p = finish(&mut r);
    save("large", &p);
}

/// Five seconds of wind and clouds, 12 pictures each, also only for looking.
#[test]
#[ignore = "slow, and only for looking"]
fn short_clip() {
    let _one = alone();
    let scene = scanned_place();
    let mut r = FilamentRenderer::new(backend()).unwrap();
    r.load(&scene).unwrap();
    let mut camera = walk(ClearingSettings::default()).unwrap().at(1.5, scene.ground.as_ref());
    camera.target.y += 1.9;
    for i in 0..60u32 {
        let open = f64::from(i) / 12.0;
        let shutter = [at(camera, open), at(camera, open + 0.02)];
        let order = PictureOrder { width: 640, height: 360, samples: 2 };
        r.picture_start(&shutter, order).unwrap();
        save(&format!("clip_{i:03}"), &finish(&mut r));
    }
}

#[test]
fn live_view_survives_being_closed_reopened_and_refilled() {
    let _one = alone();
    let s = start(place());
    let mut time = 0;
    for round in 1..=3u64 {
        s.attach(Surface { handle: INVISIBLE, width: 160, height: 90 * round as u32 }).unwrap();
        let goal = s.status().frames + 2;
        let begun = std::time::Instant::now();
        while s.status().frames < goal {
            assert!(begun.elapsed().as_secs() < 30, "{:?}", s.status());
            time += 16_000_000;
            s.tick(time);
            std::thread::sleep(std::time::Duration::from_millis(5));
        }
        s.detach();
        assert!(!s.status().visible);
        if round == 2 {
            s.load(place()).unwrap();
            s.set_quality(DeviceQuality::High);
        }
    }
    assert_eq!(s.status().phase, Phase::Ready);
}
