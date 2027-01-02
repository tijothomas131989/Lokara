//! The Stage 0 place: a clearing with boulders, below mountains.

use crate::clouds::CloudSettings;
use crate::kit::{ClearingKit, Pictures};
use crate::noise::Random;
use crate::plants::fir::{self, Fir};
use crate::plants::{fern, grass, planting};
use crate::rock::boulder;
use crate::sky::{SkySettings, sky};
use crate::terrain::{Terrain, TerrainSettings};
use glam::{Mat4, Quat, Vec2, Vec3};
use lokara_domain::camera::{Camera, OrbitLimits};
use lokara_domain::camera_path::{CameraKey, CameraPath};
use lokara_domain::ground::HeightGrid;
use lokara_domain::scene::{DetailLevel, Haze, Material, Mesh, ObjectBatch, Part, Scene};
use lokara_domain::weather::Wind;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct ClearingSettings {
    pub seed: u64,
    pub sun_height: f32,
    pub sun_heading: f32,
    /// Grass, ferns and trees; without them only ground and stones.
    pub planted: bool,
    pub clouds: Option<CloudSettings>,
    pub wind: Wind,
}

impl Default for ClearingSettings {
    fn default() -> Self {
        let seed = 48_213;
        Self {
            seed,
            sun_height: 0.62,
            sun_heading: 1.25,
            planted: true,
            clouds: Some(CloudSettings::fair(6)),
            wind: Wind { towards: Vec2::new(0.8, -0.6), speed: 4.0 },
        }
    }
}

const SHAPES: usize = 5;
/// Small, middle and large stones: how finely each is drawn up to which
/// distance. Every step has four times the triangles of the one before.
const STONES: [&[(u32, f32)]; 3] =
    [&[(2, 48.0)], &[(3, 14.0), (2, f32::INFINITY)], &[(5, 7.0), (4, 20.0), (3, f32::INFINITY)]];

fn detail_for(size: f32) -> usize {
    if size < 0.3 {
        0
    } else if size < 1.0 {
        1
    } else {
        2
    }
}

pub fn terrain(seed: u64) -> Terrain {
    Terrain::new(TerrainSettings {
        seed,
        reach_m: 900.0,
        clearing_radius_m: 26.0,
        mountain_height_m: 260.0,
        squares: 288,
    })
}

const PATCHES: usize = 4;
const FIRS: usize = 4;
const FERNS: usize = 4;

/// The place with a meadow, boulders and a fir forest below the mountains.
pub fn clearing(settings: ClearingSettings, kit: ClearingKit) -> Scene {
    let seed = settings.seed;
    let land = terrain(seed);
    let drawn = land.drawn();
    let light = sky(
        SkySettings {
            sun_height: settings.sun_height,
            sun_heading: settings.sun_heading,
            dust: 1.6,
        },
        settings.clouds,
        256,
    );

    let mut pictures = Pictures::default();
    let (meadow, stone) = (pictures.layer(kit.ground), pictures.layer(kit.stone));
    let materials = vec![
        Material::Ground { flat: meadow, steep: stone },
        Material::Ground { flat: stone, steep: stone },
        Material::Surface { layer: pictures.layer(kit.bark), sway: fir::TRUNK },
        Material::Foliage { layer: pictures.layer(kit.twigs), sway: fir::TWIGS },
        Material::Foliage { layer: pictures.layer(kit.grass), sway: grass::SWAY },
        Material::Foliage { layer: pictures.layer(kit.fern.surface), sway: fern::SWAY },
    ];
    let [land_look, rock_look, bark, twigs, grass_look, fern_look] = [0, 1, 2, 3, 4, 5];

    let mut meshes = vec![land.mesh()];
    let mut objects = vec![ObjectBatch::fixed(0, land_look, vec![Mat4::IDENTITY])];
    let mut add = |mesh: Mesh| {
        meshes.push(mesh);
        meshes.len() - 1
    };

    for (i, transforms) in place_boulders(seed, &land).into_iter().enumerate() {
        let (stone, shape) = (STONES[i / SHAPES], (i % SHAPES) as u64);
        let levels = stone.iter().map(|&(detail, until_m)| {
            let mesh = add(boulder(seed ^ (shape * 101), detail));
            let parts = vec![Part { mesh, material: rock_look }];
            DetailLevel { parts, until_m, casts_shadow: true }
        });
        objects.push(ObjectBatch { levels: levels.collect(), transforms, tile_m: 8.0 });
    }

    if settings.planted {
        let patches = planting::grass::<PATCHES>(seed, &drawn);
        for (i, transforms) in patches.into_iter().enumerate() {
            let meshes = grass::patch(seed ^ (i as u64 + 1));
            let levels =
                meshes.into_iter().zip(grass::UNTIL_M).enumerate().map(|(n, (m, until_m))| {
                    let parts = vec![Part { mesh: add(m), material: grass_look }];
                    DetailLevel { parts, until_m, casts_shadow: n == 0 }
                });
            objects.push(ObjectBatch { levels: levels.collect(), transforms, tile_m: 3.0 });
        }

        for (i, transforms) in planting::firs::<FIRS>(seed, &drawn).into_iter().enumerate() {
            let tree = Fir::grow(seed ^ (0xF1 + i as u64), 11.0 + i as f32);
            let levels = tree.levels().into_iter().zip(fir::UNTIL_M).map(|(l, until_m)| {
                let bark = l.bark.map(|m| Part { mesh: add(m), material: bark });
                let leaves = Part { mesh: add(l.twigs), material: twigs };
                let parts = bark.into_iter().chain([leaves]).collect();
                DetailLevel { parts, until_m, casts_shadow: until_m.is_finite() }
            });
            objects.push(ObjectBatch { levels: levels.collect(), transforms, tile_m: 12.0 });
        }

        for (shape, transforms) in
            kit.fern.shapes.iter().zip(planting::ferns::<FERNS>(seed, &drawn))
        {
            let levels = fern::levels(seed, shape).into_iter().zip(fern::UNTIL_M).enumerate().map(
                |(n, (m, until_m))| {
                    let parts = vec![Part { mesh: add(m), material: fern_look }];
                    DetailLevel { parts, until_m, casts_shadow: n == 0 }
                },
            );
            objects.push(ObjectBatch { levels: levels.collect(), transforms, tile_m: 6.0 });
        }
    }
    objects.retain(|o| !o.transforms.is_empty());

    // A little wider than the camera can ever travel.
    let ground = HeightGrid::sample(40.0, 161, |p| land.height(p));
    let eye_at = Vec2::new(6.5, 9.0);
    let eye = Vec3::new(eye_at.x, land.height(eye_at) + 1.7, eye_at.y);
    let target = Vec3::new(0.0, land.height(Vec2::ZERO) + 0.9, 0.0);
    Scene {
        name: "Clearing".into(),
        meshes,
        textures: pictures.0,
        materials,
        objects,
        sun: light.sun,
        sky: light.sky,
        wind: settings.wind,
        haze: Some(Haze { start_m: 20.0, density: 0.0016, height_falloff: 0.006 }),
        camera: Camera::daylight(eye, target),
        // Inside the ring of trees.
        orbit_limits: OrbitLimits { min_distance: 2.0, max_distance: 14.0, max_target_radius: 5.0 },
        ground,
    }
}

pub const WALK_SECONDS: f32 = 10.0;

/// A slow walk around the large rock at eye height, for the Stage 0 film.
/// Nothing when the land would leave no possible camera.
pub fn walk(settings: ClearingSettings) -> Option<CameraPath> {
    let land = terrain(settings.seed);
    let on_land = |x: f32, z: f32, above: f32| {
        let at = Vec2::new(x, z);
        Vec3::new(x, land.height(at) + above, z)
    };
    let keys = WALK
        .iter()
        .map(|&(seconds, [x, z], above)| {
            let (eye, target) = (on_land(x, z, above), on_land(0.0, 0.0, 0.9));
            // Three stops wider than full sunlight needs, for a soft distance,
            // and a shutter that is shorter to match.
            let lens = Camera::daylight(eye, target);
            let camera = Camera { aperture: 5.6, shutter_seconds: 1.0 / 1000.0, ..lens };
            CameraKey { seconds, camera }
        })
        .collect();
    CameraPath::new(keys)
}

/// Second, place, and height above the ground there.
const WALK: [(f32, [f32; 2], f32); 4] = [
    (0.0, [7.5, 10.5], 1.7),
    (3.5, [4.6, 8.6], 1.8),
    (7.0, [0.6, 7.2], 2.0),
    (WALK_SECONDS, [-3.0, 6.4], 2.2),
];

/// One large rock in the middle, a few companions, many small ones further out.
fn place_boulders(seed: u64, land: &Terrain) -> Vec<Vec<Mat4>> {
    let mut random = Random::new(seed ^ 0xB0_1D);
    let mut taken: Vec<(Vec2, f32)> = vec![(Vec2::new(6.5, 9.0), 1.5)]; // keep the camera free
    let mut shapes = vec![Vec::new(); SHAPES * STONES.len()];
    let mut put = |at: Vec2, size: f32, random: &mut Random, taken: &mut Vec<(Vec2, f32)>| {
        if taken.iter().any(|(p, r)| p.distance(at) < (r + size) * 0.85) {
            return;
        }
        taken.push((at, size));
        let up = Vec3::Y.lerp(land.normal(at), 0.7).normalize_or(Vec3::Y);
        let turn = Quat::from_rotation_arc(Vec3::Y, up)
            * Quat::from_rotation_y(random.between(0.0, core::f32::consts::TAU));
        let position = Vec3::new(at.x, land.height(at) + size * 0.18, at.y);
        let shape = (random.next_u64() % SHAPES as u64) as usize;
        shapes[detail_for(size) * SHAPES + shape].push(Mat4::from_scale_rotation_translation(
            Vec3::splat(size),
            turn,
            position,
        ));
    };
    put(Vec2::ZERO, 1.7, &mut random, &mut taken);
    for _ in 0..420 {
        let angle = random.between(0.0, core::f32::consts::TAU);
        let distance = 2.5 + 70.0 * random.unit() * random.unit();
        let chance = random.unit();
        let size = 0.06 + 1.6 * chance * chance * chance * chance * chance;
        let at = Vec2::new(libm::cosf(angle), libm::sinf(angle)) * distance;
        put(at, size, &mut random, &mut taken);
    }
    shapes
}

/// The same place with stand-in pictures, for tests without assets.
pub fn clearing_with_test_pictures(settings: ClearingSettings) -> Scene {
    use crate::test_pictures::test_kit;
    clearing(settings, test_kit())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A small cloud picture: these tests do not look at the sky.
    fn settings() -> ClearingSettings {
        let small = CloudSettings { width: 48, ..CloudSettings::fair(6) };
        ClearingSettings { clouds: Some(small), ..Default::default() }
    }

    #[test]
    fn is_a_valid_scene_within_the_medium_budget() {
        let size = clearing_with_test_pictures(settings()).check().unwrap();
        assert!(size.objects > 150, "{size:?}");
        assert!(size.triangles_drawn < 1_000_000, "{size:?}");
    }

    #[test]
    fn same_seed_same_place_other_seed_other_place() {
        let make = |seed| clearing_with_test_pictures(ClearingSettings { seed, ..settings() });
        let (a, b, c) = (make(1), make(1), make(2));
        assert_eq!(a.meshes[0].positions, b.meshes[0].positions);
        assert_eq!(a.objects[1].transforms, b.objects[1].transforms);
        assert_eq!(a.sky.radiance, b.sky.radiance);
        assert_ne!(a.meshes[0].positions, c.meshes[0].positions);
    }

    #[test]
    fn the_walk_goes_through_no_rock() {
        let settings = settings();
        let land = terrain(settings.seed);
        let walk = walk(settings).unwrap();
        let rocks: Vec<Mat4> = place_boulders(settings.seed, &land).concat();
        for i in 0..=100 {
            let eye = walk.at(i as f32 / 100.0 * WALK_SECONDS, None).eye;
            assert!(eye.y - land.height(Vec2::new(eye.x, eye.z)) > 1.2);
            for m in &rocks {
                let (scale, _, p) = m.to_scale_rotation_translation();
                let gap = eye.distance(p) - scale.x * 1.3;
                assert!(
                    gap > 0.3,
                    "second {}: {gap} m from a rock of {}",
                    i as f32 / 10.0,
                    scale.x
                );
            }
        }
    }

    #[test]
    fn rocks_rest_on_the_ground() {
        let land = terrain(9);
        for m in place_boulders(9, &land).into_iter().flatten() {
            let (scale, _, p) = m.to_scale_rotation_translation();
            let gap = p.y - land.height(Vec2::new(p.x, p.z));
            assert!(gap > 0.0 && gap < scale.x * 0.25);
        }
    }
}
