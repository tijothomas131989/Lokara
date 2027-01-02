//! A complete scene as plain data, ready for any renderer.
//!
//! [`Scene::check`] is the gate: a renderer may assume every index and number
//! in a checked scene is usable, and never sees anything else.

use crate::camera::{Camera, OrbitLimits};
use crate::ground::HeightGrid;
use crate::weather::{Clouds, Sway, Wind};
use core::fmt;
use glam::{Mat4, Vec3};

const PI: f32 = core::f32::consts::PI;

pub const MAX_TEXTURE_SIZE: u32 = 4096;
pub const MAX_VERTICES: usize = 4_000_000;
pub const MAX_OBJECTS: usize = 200_000;

#[derive(Clone, Debug, Default)]
pub struct Mesh {
    pub positions: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub uvs: Vec<[f32; 2]>,
    pub triangles: Vec<[u32; 3]>,
    /// How much open sky each point sees, 0 to 1. Leaves need it: the inside
    /// of a tree is dark. Empty for other meshes.
    pub openness: Vec<f32>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ColorSpace {
    /// Colours: base colour pictures.
    Srgb,
    /// Measurements: normals, roughness, occlusion.
    Linear,
}

#[derive(Clone, Debug)]
pub enum TextureData {
    /// Uncompressed, 4 bytes a pixel, top row first.
    Rgba8 { width: u32, height: u32, pixels: Vec<u8> },
    /// A KTX2 file with Basis compression, turned into the phone's own format.
    Ktx2(Vec<u8>),
}

#[derive(Clone, Debug)]
pub struct Texture {
    pub name: String,
    pub color_space: ColorSpace,
    pub data: TextureData,
}

/// Three pictures that together describe a real surface.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SurfaceLayer {
    pub base_color: usize,
    pub normal: usize,
    /// Red: occlusion, green: roughness, blue: metal (the glTF order).
    pub occlusion_roughness_metal: usize,
    /// How many metres one repeat of the pictures covers.
    pub metres_per_repeat: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Material {
    /// Pictures placed by the mesh's own coordinates.
    Surface { layer: SurfaceLayer, sway: Sway },
    /// Two pictures sets placed by position in the world: `flat` on level
    /// ground, `steep` on slopes, mixed without a visible line.
    Ground { flat: SurfaceLayer, steep: SurfaceLayer },
    /// Leaves and grass, placed by the mesh's coordinates: cut out by the alpha
    /// of the colour picture, seen from both sides, lit through by the sun.
    Foliage { layer: SurfaceLayer, sway: Sway },
}

/// A mesh with its material. A tree, for example, has bark and leaves.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Part {
    pub mesh: usize,
    pub material: usize,
}

/// How a thing is drawn up to some distance from the camera.
#[derive(Clone, Debug, PartialEq)]
pub struct DetailLevel {
    pub parts: Vec<Part>,
    /// Metres, for a 35 mm lens at normal detail. May be infinite.
    pub until_m: f32,
    pub casts_shadow: bool,
}

/// One thing shown at many places, simpler the further away it is. Past the
/// last level it is not drawn.
#[derive(Clone, Debug)]
pub struct ObjectBatch {
    /// From near to far.
    pub levels: Vec<DetailLevel>,
    pub transforms: Vec<Mat4>,
    /// Copies within one square of this size change level together. Far from
    /// the middle of the world the squares grow.
    pub tile_m: f32,
}

impl ObjectBatch {
    /// Something that looks the same from everywhere.
    pub fn fixed(mesh: usize, material: usize, transforms: Vec<Mat4>) -> Self {
        let parts = vec![Part { mesh, material }];
        let level = DetailLevel { parts, until_m: f32::INFINITY, casts_shadow: true };
        Self { levels: vec![level], transforms, tile_m: 24.0 }
    }

    /// The level to draw at a distance; nothing when it is too far away.
    pub fn level_at(&self, distance_m: f32) -> Option<usize> {
        self.levels.iter().position(|l| distance_m < l.until_m)
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Sun {
    /// From the sky towards the ground.
    pub direction: Vec3,
    pub color: Vec3,
    /// Illuminance on a surface facing the sun; about 100 000 at noon.
    pub lux: f32,
}

/// Light from the whole sky, as an equirectangular picture of brightness.
#[derive(Clone, Debug)]
pub struct Sky {
    pub width: u32,
    pub height: u32,
    /// The sky behind the clouds in linear RGB, scaled so that level ground
    /// receives exactly 1 from sky and clouds together.
    pub radiance: Vec<[f32; 3]>,
    pub clouds: Option<Clouds>,
    /// Illuminance of level ground from sky and clouds, without the sun.
    pub lux: f32,
}

impl Sky {
    /// Direction of a place in a sky picture, both from 0 to 1: the top is
    /// straight up, the middle looks along +Z, and right of it lies -X.
    pub fn direction(x: f32, y: f32) -> Vec3 {
        let (heading, down) = ((x - 0.5) * 2.0 * PI, y * PI);
        let level = libm::sinf(down);
        Vec3::new(-libm::sinf(heading) * level, libm::cosf(down), libm::cosf(heading) * level)
    }

    /// The place in a sky picture where a direction is seen.
    pub fn place(direction: Vec3) -> (f32, f32) {
        let heading = libm::atan2f(-direction.x, direction.z);
        let down = libm::acosf(direction.y.clamp(-1.0, 1.0));
        (heading / (2.0 * PI) + 0.5, down / PI)
    }

    /// The sky with its clouds in front, which is what lights the world.
    pub fn with_clouds(&self) -> Vec<[f32; 3]> {
        let Some(clouds) = &self.clouds else { return self.radiance.clone() };
        // One pixel of sky covers many of the clouds: look at it in 16 places.
        const SIDE: u32 = 4;
        let place = |i: u32, of: u32| (i as f32 + 0.5) / (of * SIDE) as f32;
        let mut seen = Vec::with_capacity(self.radiance.len());
        for (i, clear) in self.radiance.iter().enumerate() {
            let (x, y) = (i as u32 % self.width, i as u32 / self.width);
            let mut sum = [0.0; 3];
            for (dx, dy) in (0..SIDE * SIDE).map(|n| (n % SIDE, n / SIDE)) {
                let d = Self::direction(
                    place(x * SIDE + dx, self.width),
                    place(y * SIDE + dy, self.height),
                );
                let c = clouds.at(d);
                for (sum, (cloud, clear)) in sum.iter_mut().zip(c.iter().zip(clear)) {
                    *sum += (cloud + clear * (1.0 - c[3])) / (SIDE * SIDE) as f32;
                }
            }
            seen.push(sum);
        }
        seen
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Haze {
    /// Metres from the camera before haze begins.
    pub start_m: f32,
    /// Share of light lost per metre at ground height.
    pub density: f32,
    /// Halving speed with height; 0 means the same everywhere.
    pub height_falloff: f32,
}

#[derive(Clone, Debug)]
pub struct Scene {
    pub name: String,
    pub meshes: Vec<Mesh>,
    pub textures: Vec<Texture>,
    pub materials: Vec<Material>,
    pub objects: Vec<ObjectBatch>,
    pub sun: Sun,
    pub sky: Sky,
    pub wind: Wind,
    pub haze: Option<Haze>,
    pub camera: Camera,
    pub orbit_limits: OrbitLimits,
    /// Where the land is, if there is any.
    pub ground: Option<HeightGrid>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SceneError {
    pub part: String,
    pub reason: &'static str,
}

impl fmt::Display for SceneError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}: {}", self.part, self.reason)
    }
}

impl std::error::Error for SceneError {}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SceneSize {
    /// From the scene's own camera in every direction, not only the visible one.
    pub triangles_drawn: u64,
    pub objects: u64,
}

fn ensure(ok: bool, part: impl Into<String>, reason: &'static str) -> Result<(), SceneError> {
    if ok { Ok(()) } else { Err(SceneError { part: part.into(), reason }) }
}

impl Mesh {
    fn check(&self, part: &str) -> Result<(), SceneError> {
        let n = self.positions.len();
        ensure(n >= 3 && !self.triangles.is_empty(), part, "has no triangles")?;
        ensure(n <= MAX_VERTICES, part, "has too many points")?;
        ensure(
            self.normals.len() == n && self.uvs.len() == n,
            part,
            "positions, normals and uvs differ in number",
        )?;
        ensure(
            (self.openness.is_empty() || self.openness.len() == n)
                && self.openness.iter().all(|o| (0.0..=1.0).contains(o)),
            part,
            "its openness is incomplete or outside 0 to 1",
        )?;
        ensure(
            self.triangles.iter().flatten().all(|&i| (i as usize) < n),
            part,
            "a triangle names a point that does not exist",
        )?;
        let finite = self.positions.iter().chain(&self.normals).flatten().all(|v| v.is_finite())
            && self.uvs.iter().flatten().all(|v| v.is_finite());
        ensure(finite, part, "contains a number that is not finite")
    }
}

impl Texture {
    fn check(&self, part: &str) -> Result<(), SceneError> {
        match &self.data {
            TextureData::Rgba8 { width, height, pixels } => {
                ensure(
                    (1..=MAX_TEXTURE_SIZE).contains(width)
                        && (1..=MAX_TEXTURE_SIZE).contains(height),
                    part,
                    "size is outside 1 to 4096",
                )?;
                ensure(
                    pixels.len() == *width as usize * *height as usize * 4,
                    part,
                    "pixel count does not match its size",
                )
            }
            TextureData::Ktx2(bytes) => check_ktx2_header(bytes, part),
        }
    }
}

/// Reads the fixed part of a KTX2 header, so a damaged file is refused here
/// and not inside the graphics library.
fn check_ktx2_header(bytes: &[u8], part: &str) -> Result<(), SceneError> {
    const MAGIC: [u8; 12] =
        [0xAB, b'K', b'T', b'X', b' ', b'2', b'0', 0xBB, 0x0D, 0x0A, 0x1A, 0x0A];
    ensure(bytes.len() > 104 && bytes[..12] == MAGIC, part, "is not a KTX2 file")?;
    let word =
        |at: usize| u32::from_le_bytes([bytes[at], bytes[at + 1], bytes[at + 2], bytes[at + 3]]);
    let (width, height, depth, layers, faces) = (word(20), word(24), word(28), word(32), word(36));
    ensure(
        (4..=MAX_TEXTURE_SIZE).contains(&width) && (4..=MAX_TEXTURE_SIZE).contains(&height),
        part,
        "size is outside 4 to 4096",
    )?;
    ensure(depth == 0 && layers <= 1 && faces == 1, part, "is not a flat picture")?;
    let levels = word(40).max(1) as usize;
    ensure(levels <= 13 && bytes.len() >= 80 + levels * 24, part, "its level list is damaged")?;
    for level in 0..levels {
        let at = 80 + level * 24;
        let long = |o: usize| u64::from(word(o)) | (u64::from(word(o + 4)) << 32);
        let inside =
            long(at).checked_add(long(at + 8)).is_some_and(|end| end <= bytes.len() as u64);
        ensure(inside, part, "is cut off")?;
    }
    Ok(())
}

impl SurfaceLayer {
    fn check(&self, scene: &Scene, part: &str) -> Result<(), SceneError> {
        let space = |i: usize| scene.textures.get(i).map(|t| t.color_space);
        ensure(
            space(self.base_color) == Some(ColorSpace::Srgb),
            part,
            "its colour picture is missing or not marked as colour",
        )?;
        ensure(
            space(self.normal) == Some(ColorSpace::Linear)
                && space(self.occlusion_roughness_metal) == Some(ColorSpace::Linear),
            part,
            "its normal or roughness picture is missing or marked as colour",
        )?;
        ensure(
            (0.01..=1000.0).contains(&self.metres_per_repeat),
            part,
            "repeat size is outside 1 cm to 1 km",
        )
    }
}

impl Scene {
    pub fn check(&self) -> Result<SceneSize, SceneError> {
        for (i, m) in self.meshes.iter().enumerate() {
            m.check(&format!("mesh {i}"))?;
        }
        for t in &self.textures {
            t.check(&format!("picture {}", t.name))?;
        }
        for (i, m) in self.materials.iter().enumerate() {
            let part = format!("material {i}");
            match m {
                Material::Surface { layer, sway } | Material::Foliage { layer, sway } => {
                    layer.check(self, &part)?;
                    ensure(sway.is_valid(), part, "moves as no plant does")?;
                }
                Material::Ground { flat, steep } => {
                    flat.check(self, &part)?;
                    steep.check(self, &part)?;
                }
            }
        }
        let mut size = SceneSize { triangles_drawn: 0, objects: 0 };
        for (i, o) in self.objects.iter().enumerate() {
            let part = format!("object batch {i}");
            self.check_levels(o, &part)?;
            ensure(!o.transforms.is_empty(), part.as_str(), "is placed nowhere")?;
            ensure(
                o.transforms.iter().all(|t| t.is_finite() && t.determinant().abs() > 1e-12),
                part,
                "has a position or size that cannot be used",
            )?;
            size.objects += o.transforms.len() as u64;
            let triangles: Vec<u64> = o.levels.iter().map(|l| self.triangles_of(l)).collect();
            let level_of = |t: &Mat4| o.level_at(t.w_axis.truncate().distance(self.camera.eye));
            size.triangles_drawn +=
                o.transforms.iter().filter_map(level_of).map(|l| triangles[l]).sum::<u64>();
        }
        ensure(size.objects > 0, "scene", "is empty")?;
        ensure(size.objects <= MAX_OBJECTS as u64, "scene", "has too many objects")?;
        self.check_light()?;
        ensure(self.camera.is_valid(), "camera", "has settings no real camera has")?;
        Ok(size)
    }

    fn triangles_of(&self, level: &DetailLevel) -> u64 {
        level.parts.iter().map(|p| self.meshes[p.mesh].triangles.len() as u64).sum()
    }

    fn check_levels(&self, o: &ObjectBatch, part: &str) -> Result<(), SceneError> {
        ensure(!o.levels.is_empty(), part, "has no level of detail")?;
        ensure((1.0..=1000.0).contains(&o.tile_m), part, "tile size is outside 1 m to 1 km")?;
        ensure(
            o.levels[0].until_m > 0.0 && o.levels.windows(2).all(|w| w[0].until_m < w[1].until_m),
            part,
            "its levels of detail are not ordered from near to far",
        )?;
        for p in o.levels.iter().flat_map(|l| &l.parts) {
            let Some(mesh) = self.meshes.get(p.mesh) else {
                return ensure(false, part, "uses a mesh that does not exist");
            };
            let Some(material) = self.materials.get(p.material) else {
                return ensure(false, part, "uses a material that does not exist");
            };
            ensure(
                !matches!(material, Material::Foliage { .. }) || !mesh.openness.is_empty(),
                part,
                "has leaves without openness",
            )?;
        }
        ensure(o.levels.iter().all(|l| !l.parts.is_empty()), part, "has an empty level of detail")
    }

    fn check_light(&self) -> Result<(), SceneError> {
        let s = &self.sun;
        ensure(
            s.direction.is_finite()
                && s.direction.length() > 0.5
                && s.color.is_finite()
                && s.color.min_element() >= 0.0
                && (0.0..=200_000.0).contains(&s.lux),
            "sun",
            "has an impossible direction, colour or strength",
        )?;
        let k = &self.sky;
        ensure(
            k.width >= 8
                && k.width <= MAX_TEXTURE_SIZE
                && k.width == k.height * 2
                && k.radiance.len() == k.width as usize * k.height as usize,
            "sky",
            "picture must be twice as wide as high",
        )?;
        ensure(
            k.radiance.iter().flatten().all(|v| v.is_finite() && *v >= 0.0)
                && (0.0..=200_000.0).contains(&k.lux),
            "sky",
            "contains impossible light",
        )?;
        ensure(k.clouds.as_ref().is_none_or(Clouds::is_valid), "clouds", "cannot be real")?;
        ensure(self.wind.is_valid(), "wind", "has an impossible direction or speed")?;
        if let Some(h) = self.haze {
            ensure(
                h.start_m >= 0.0
                    && (0.0..=1.0).contains(&h.density)
                    && (0.0..=10.0).contains(&h.height_falloff),
                "haze",
                "has impossible settings",
            )?;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scene() -> Scene {
        let picture = |name: &str, color_space| Texture {
            name: name.into(),
            color_space,
            data: TextureData::Rgba8 { width: 1, height: 1, pixels: vec![128; 4] },
        };
        Scene {
            name: "test".into(),
            meshes: vec![Mesh {
                positions: vec![[0.0; 3], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]],
                normals: vec![[0.0, 1.0, 0.0]; 3],
                uvs: vec![[0.0; 2]; 3],
                triangles: vec![[0, 2, 1]],
                ..Mesh::default()
            }],
            textures: vec![picture("c", ColorSpace::Srgb), picture("n", ColorSpace::Linear)],
            materials: vec![Material::Surface {
                layer: SurfaceLayer {
                    base_color: 0,
                    normal: 1,
                    occlusion_roughness_metal: 1,
                    metres_per_repeat: 1.0,
                },
                sway: Sway::STILL,
            }],
            objects: vec![ObjectBatch::fixed(0, 0, vec![Mat4::IDENTITY; 2])],
            sun: Sun { direction: Vec3::NEG_Y, color: Vec3::ONE, lux: 100_000.0 },
            sky: Sky {
                width: 8,
                height: 4,
                radiance: vec![[0.3; 3]; 32],
                clouds: None,
                lux: 20_000.0,
            },
            wind: Wind::CALM,
            haze: None,
            camera: Camera::daylight(Vec3::ONE, Vec3::ZERO),
            orbit_limits: OrbitLimits {
                min_distance: 1.0,
                max_distance: 10.0,
                max_target_radius: 5.0,
            },
            ground: None,
        }
    }

    fn reason(change: impl FnOnce(&mut Scene)) -> &'static str {
        let mut s = scene();
        change(&mut s);
        s.check().unwrap_err().reason
    }

    #[test]
    fn counts_what_will_be_drawn() {
        assert_eq!(scene().check().unwrap(), SceneSize { triangles_drawn: 2, objects: 2 });
    }

    #[test]
    fn refuses_every_kind_of_damage() {
        assert!(reason(|s| s.meshes[0].triangles[0][1] = 9).contains("does not exist"));
        assert!(reason(|s| s.meshes[0].positions[0][0] = f32::NAN).contains("not finite"));
        assert!(reason(|s| s.meshes[0].uvs.clear()).contains("differ"));
        assert!(reason(|s| s.objects[0].levels[0].parts[0].mesh = 4).contains("mesh"));
        assert!(reason(|s| s.objects[0].levels[0].parts[0].material = 4).contains("material"));
        assert!(reason(|s| s.objects[0].transforms[0] = Mat4::ZERO).contains("cannot be used"));
        assert!(reason(|s| s.textures[1].color_space = ColorSpace::Srgb).contains("normal"));
        assert!(reason(|s| s.sky.radiance[3][0] = -1.0).contains("light"));
        assert!(reason(|s| s.sun.lux = f32::NAN).contains("impossible"));
        assert!(reason(|s| s.camera.iso = 0.0).contains("camera"));
        assert!(reason(|s| s.objects.clear()).contains("empty"));
        assert!(reason(|s| s.objects[0].levels.clear()).contains("no level"));
        assert!(reason(|s| s.objects[0].levels[0].until_m = f32::NAN).contains("ordered"));
        assert!(reason(|s| s.meshes[0].openness = vec![1.0]).contains("openness"));
        let leaves = |s: &mut Scene| {
            if let Material::Surface { layer, sway } = s.materials[0] {
                s.materials[0] = Material::Foliage { layer, sway };
            }
        };
        assert!(reason(leaves).contains("leaves without openness"));
        assert!(reason(|s| s.wind.speed = 400.0).contains("speed"));
        let pixels = vec![[0.0, 0.0, 0.0, 2.0]; 64];
        let clouds = Clouds { width: 8, height: 8, pixels, base_m: 900.0 };
        assert!(reason(|s| s.sky.clouds = Some(clouds)).contains("real"));
    }

    #[test]
    fn far_things_are_simpler_and_then_gone() {
        let level = |until_m| DetailLevel { parts: vec![], until_m, casts_shadow: true };
        let batch = ObjectBatch {
            levels: vec![level(5.0), level(20.0)],
            ..ObjectBatch::fixed(0, 0, vec![])
        };
        let seen = [0.0, 4.9, 5.0, 19.0, 20.0].map(|d| batch.level_at(d));
        assert_eq!(seen, [Some(0), Some(0), Some(1), Some(1), None]);
        assert_eq!(ObjectBatch::fixed(0, 0, vec![]).level_at(1e6), Some(0));
    }

    #[test]
    fn refuses_damaged_ktx2_files() {
        let set = |b: Vec<u8>| reason(|s| s.textures[0].data = TextureData::Ktx2(b));
        assert!(set(vec![0; 200]).contains("not a KTX2"));
        let mut file = vec![0u8; 200];
        file[..12].copy_from_slice(b"\xABKTX 20\xBB\r\n\x1A\n");
        file[20] = 64;
        file[24] = 64;
        file[36] = 1;
        file[40] = 1;
        file[80] = 150;
        file[88] = 200; // starts at 150, 200 long, in a file of 200
        assert!(set(file.clone()).contains("cut off"));
        file[40] = 99;
        assert!(set(file).contains("level list"));
    }
}
