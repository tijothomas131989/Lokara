//! The Stage 0 place: a clearing with boulders, below mountains.

use crate::noise::Random;
use crate::rock::boulder;
use crate::sky::{SkySettings, clear_sky};
use crate::terrain::{Terrain, TerrainSettings};
use glam::{Mat4, Quat, Vec2, Vec3};
use lokara_domain::camera::{Camera, OrbitLimits};
use lokara_domain::camera_path::{CameraKey, CameraPath};
use lokara_domain::ground::HeightGrid;
use lokara_domain::scene::{
    ColorSpace, Haze, Material, ObjectBatch, Scene, SurfaceLayer, Texture, TextureData,
};

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct ClearingSettings {
    pub seed: u64,
    pub sun_height: f32,
    pub sun_heading: f32,
}

impl Default for ClearingSettings {
    fn default() -> Self {
        Self { seed: 48_213, sun_height: 0.62, sun_heading: 1.25 }
    }
}

/// Pictures for the two surfaces: colour, normal, occlusion-roughness-metal.
pub struct Pictures {
    pub ground: [Texture; 3],
    pub ground_metres: f32,
    pub stone: [Texture; 3],
    pub stone_metres: f32,
}

/// One scanned surface: three KTX2 files.
pub struct Scan {
    pub color: Vec<u8>,
    pub normal: Vec<u8>,
    pub occlusion_roughness_metal: Vec<u8>,
}

impl Scan {
    fn textures(self, name: &str) -> [Texture; 3] {
        let texture = |kind: &str, color_space, file| Texture {
            name: format!("{name} {kind}"),
            color_space,
            data: TextureData::Ktx2(file),
        };
        [
            texture("colour", ColorSpace::Srgb, self.color),
            texture("normal", ColorSpace::Linear, self.normal),
            texture("roughness", ColorSpace::Linear, self.occlusion_roughness_metal),
        ]
    }
}

/// The place with its scanned surfaces, each at the size it was scanned:
/// stony forest soil (3.15 m) and weathered boulder (1.8 m).
pub fn clearing_with_scans(settings: ClearingSettings, soil: Scan, stone: Scan) -> Scene {
    let pictures = Pictures {
        ground: soil.textures("soil"),
        ground_metres: 3.15,
        stone: stone.textures("stone"),
        stone_metres: 1.8,
    };
    clearing(settings, pictures)
}

const SHAPES: usize = 5;
/// Every shape exists in three levels of detail. Stones never move towards the
/// camera's minimum distance, so their size alone decides the level.
const DETAILS: [u32; 3] = [2, 3, 5];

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

pub fn clearing(settings: ClearingSettings, pictures: Pictures) -> Scene {
    let land = terrain(settings.seed);
    let light = clear_sky(
        SkySettings {
            sun_height: settings.sun_height,
            sun_heading: settings.sun_heading,
            dust: 1.6,
        },
        256,
    );
    let layer = |first: usize, metres_per_repeat| SurfaceLayer {
        base_color: first,
        normal: first + 1,
        occlusion_roughness_metal: first + 2,
        metres_per_repeat,
    };
    let (soil, stone) = (layer(0, pictures.ground_metres), layer(3, pictures.stone_metres));

    let mut meshes = vec![land.mesh()];
    for detail in DETAILS {
        meshes.extend((0..SHAPES as u64).map(|i| boulder(settings.seed ^ (i * 101), detail)));
    }
    let mut objects = vec![ObjectBatch {
        mesh: 0,
        material: 0,
        transforms: vec![Mat4::IDENTITY],
        casts_shadow: true,
    }];
    for (i, transforms) in place_boulders(settings.seed, &land).into_iter().enumerate() {
        if !transforms.is_empty() {
            objects.push(ObjectBatch { mesh: i + 1, material: 1, transforms, casts_shadow: true });
        }
    }

    // A little wider than the camera can ever travel.
    let ground = HeightGrid::sample(110.0, 221, |p| land.height(p));
    let eye_at = Vec2::new(6.5, 9.0);
    let eye = Vec3::new(eye_at.x, land.height(eye_at) + 1.7, eye_at.y);
    let target = Vec3::new(0.0, land.height(Vec2::ZERO) + 0.9, 0.0);
    Scene {
        name: "Clearing".into(),
        meshes,
        textures: pictures.ground.into_iter().chain(pictures.stone).collect(),
        materials: vec![
            Material::Ground { flat: soil, steep: stone },
            Material::Ground { flat: stone, steep: stone },
        ],
        objects,
        sun: light.sun,
        sky: light.sky,
        haze: Some(Haze { start_m: 30.0, density: 0.0011, height_falloff: 0.006 }),
        camera: Camera::daylight(eye, target),
        orbit_limits: OrbitLimits {
            min_distance: 2.0,
            max_distance: 60.0,
            max_target_radius: 40.0,
        },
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
    let mut shapes = vec![Vec::new(); SHAPES * DETAILS.len()];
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
    use crate::test_pictures::{TEST_SOIL, TEST_STONE, surface_pictures};
    let pictures = Pictures {
        ground: surface_pictures("soil", TEST_SOIL, 512),
        ground_metres: 2.0,
        stone: surface_pictures("stone", TEST_STONE, 512),
        stone_metres: 2.5,
    };
    clearing(settings, pictures)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn is_a_valid_scene_within_the_medium_budget() {
        let size = clearing_with_test_pictures(ClearingSettings::default()).check().unwrap();
        assert!(size.objects > 150, "{size:?}");
        assert!(size.triangles_drawn < 1_000_000, "{size:?}");
    }

    #[test]
    fn same_seed_same_place_other_seed_other_place() {
        let make =
            |seed| clearing_with_test_pictures(ClearingSettings { seed, ..Default::default() });
        let (a, b, c) = (make(1), make(1), make(2));
        assert_eq!(a.meshes[0].positions, b.meshes[0].positions);
        assert_eq!(a.objects[1].transforms, b.objects[1].transforms);
        assert_eq!(a.sky.radiance, b.sky.radiance);
        assert_ne!(a.meshes[0].positions, c.meshes[0].positions);
    }

    #[test]
    fn the_walk_goes_through_no_rock() {
        let settings = ClearingSettings::default();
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
