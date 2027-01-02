//! Stand-in surface pictures, so the engine can be tested without any
//! downloaded asset. They are named "test ..." and never shown as finished.

use crate::kit::{ClearingKit, Plant, Surface};
use crate::noise::layered3;
use glam::{Vec2, Vec3};
use lokara_domain::scene::{ColorSpace, Mesh, Texture, TextureData};

#[derive(Clone, Copy, Debug)]
pub struct Look {
    pub seed: u64,
    pub dark: Vec3,
    pub light: Vec3,
    pub features: f32,
    pub depth: f32,
    pub roughness: f32,
}

pub const TEST_SOIL: Look = Look {
    seed: 31,
    dark: Vec3::new(0.16, 0.12, 0.08),
    light: Vec3::new(0.42, 0.36, 0.24),
    features: 9.0,
    depth: 1.6,
    roughness: 0.92,
};

pub const TEST_STONE: Look = Look {
    seed: 77,
    dark: Vec3::new(0.22, 0.21, 0.20),
    light: Vec3::new(0.58, 0.56, 0.52),
    features: 5.0,
    depth: 2.4,
    roughness: 0.78,
};

/// Noise on a torus in 4 samples, so the picture repeats without a seam.
fn repeating(look: &Look, uv: Vec2) -> f32 {
    let f = look.features;
    let at =
        |dx: f32, dy: f32| layered3(look.seed, Vec3::new((uv.x - dx) * f, 0.7, (uv.y - dy) * f), 6);
    let top = at(0.0, 0.0) * (1.0 - uv.x) + at(1.0, 0.0) * uv.x;
    let bottom = at(0.0, 1.0) * (1.0 - uv.x) + at(1.0, 1.0) * uv.x;
    top * (1.0 - uv.y) + bottom * uv.y
}

/// Base colour, normal, and occlusion-roughness-metal pictures.
pub fn surface_pictures(name: &str, look: Look, size: u32) -> [Texture; 3] {
    let n = size as usize;
    let heights: Vec<f32> = (0..n * n)
        .map(|i| repeating(&look, Vec2::new((i % n) as f32, (i / n) as f32) / size as f32))
        .collect();
    let (mut color, mut normal, mut orm) = (
        Vec::with_capacity(n * n * 4),
        Vec::with_capacity(n * n * 4),
        Vec::with_capacity(n * n * 4),
    );
    let byte = |v: f32| (v.clamp(0.0, 1.0) * 255.0 + 0.5) as u8;
    for y in 0..n {
        for x in 0..n {
            let h = |dx: usize, dy: usize| heights[(y + dy) % n * n + (x + dx) % n];
            let here = h(0, 0);
            let tone = (here * 1.4 + 0.5).clamp(0.0, 1.0);
            let c = look.dark.lerp(look.light, tone);
            color.extend([byte(c.x), byte(c.y), byte(c.z), 255]);
            let slope = look.depth * size as f32 / 64.0;
            let nrm =
                Vec3::new((h(n - 1, 0) - h(1, 0)) * slope, (h(0, 1) - h(0, n - 1)) * slope, 1.0)
                    .normalize();
            normal.extend([
                byte(nrm.x * 0.5 + 0.5),
                byte(nrm.y * 0.5 + 0.5),
                byte(nrm.z * 0.5 + 0.5),
                255,
            ]);
            orm.extend([byte(0.55 + tone * 0.45), byte(look.roughness - tone * 0.1), 0, 255]);
        }
    }
    let texture = |part: &str, color_space, pixels| Texture {
        name: format!("test {name} {part}"),
        color_space,
        data: TextureData::Rgba8 { width: size, height: size, pixels },
    };
    [
        texture("colour", ColorSpace::Srgb, color),
        texture("normal", ColorSpace::Linear, normal),
        texture("roughness", ColorSpace::Linear, orm),
    ]
}

const TEST_LEAF: Look = Look {
    seed: 5,
    dark: Vec3::new(0.05, 0.12, 0.03),
    light: Vec3::new(0.20, 0.34, 0.10),
    features: 12.0,
    depth: 1.0,
    roughness: 0.8,
};

/// A kit without any downloaded file. Plants are single blades.
pub fn test_kit() -> ClearingKit {
    let surface =
        |name, look, size, metres| Surface { pictures: surface_pictures(name, look, size), metres };
    let plant = |name| Plant {
        surface: surface(name, TEST_LEAF, 64, 1.0),
        shapes: vec![Mesh {
            positions: vec![[-0.02, 0.0, 0.0], [0.02, 0.0, 0.0], [0.0, 0.25, 0.03]],
            normals: vec![[0.0, 0.0, 1.0]; 3],
            uvs: vec![[0.0, 1.0], [1.0, 1.0], [0.5, 0.0]],
            triangles: vec![[0, 1, 2]],
            ..Mesh::default()
        }],
    };
    ClearingKit {
        ground: surface("soil", TEST_SOIL, 512, 2.0),
        stone: surface("stone", TEST_STONE, 512, 2.5),
        bark: surface("bark", TEST_STONE, 64, 1.0),
        twigs: surface("twigs", TEST_LEAF, 64, 1.0),
        grass: surface("grass", TEST_LEAF, 64, 1.0),
        fern: plant("fern"),
    }
}
