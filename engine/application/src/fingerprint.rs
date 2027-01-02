//! What a piece of film was made from, as one short number. Same number, same
//! pictures; when anything that shapes the picture changes, so does the number.

use core::fmt;
use lokara_domain::camera::Camera;
use lokara_domain::film::{Piece, Shot};
use lokara_domain::ground::HeightGrid;
use lokara_domain::scene::{ColorSpace, Material, Scene, SurfaceLayer, TextureData};
use lokara_domain::weather::Sway;

/// Raise this when the renderer draws the same scene differently than before.
const LOOK_VERSION: u32 = 3;

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
pub struct Fingerprint([u8; 32]);

impl Fingerprint {
    pub fn from_bytes(bytes: [u8; 32]) -> Self {
        Self(bytes)
    }

    pub fn bytes(&self) -> &[u8; 32] {
        &self.0
    }
}

impl fmt::Display for Fingerprint {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        self.0.iter().try_for_each(|b| write!(f, "{b:02x}"))
    }
}

impl fmt::Debug for Fingerprint {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Display::fmt(self, f)
    }
}

/// Every list is written with its length first, so that two different things
/// never read the same.
struct Ink(blake3::Hasher);

impl Ink {
    fn new(about: &str) -> Self {
        let mut ink = Self(blake3::Hasher::new());
        ink.number(LOOK_VERSION.into());
        ink.bytes(about.as_bytes());
        ink
    }

    fn number(&mut self, n: u64) {
        self.0.update(&n.to_le_bytes());
    }

    fn bytes(&mut self, b: &[u8]) {
        self.number(b.len() as u64);
        self.0.update(b);
    }

    fn floats(&mut self, values: impl ExactSizeIterator<Item = f32>) {
        self.number(values.len() as u64);
        self.stream(values.map(f32::to_le_bytes));
    }

    /// Hashing small bits one at a time is slow, so they are collected.
    fn stream(&mut self, values: impl Iterator<Item = [u8; 4]>) {
        let mut page = [0u8; 4096];
        let mut used = 0;
        for v in values {
            page[used..used + 4].copy_from_slice(&v);
            used += 4;
            if used == page.len() {
                self.0.update(&page);
                used = 0;
            }
        }
        self.0.update(&page[..used]);
    }

    fn rows<const N: usize>(&mut self, rows: &[[f32; N]]) {
        self.number(rows.len() as u64);
        self.stream(rows.iter().flatten().map(|v| v.to_le_bytes()));
    }

    fn camera(&mut self, c: &Camera) {
        let (e, t) = (c.eye, c.target);
        self.floats(
            [
                [e.x, e.y, e.z, t.x],
                [t.y, t.z, c.focal_length_mm, c.aperture],
                [c.shutter_seconds, c.iso, c.focus_distance_m, 0.0],
            ]
            .concat()
            .into_iter(),
        );
    }

    fn layer(&mut self, l: &SurfaceLayer) {
        for i in [l.base_color, l.normal, l.occlusion_roughness_metal] {
            self.number(i as u64);
        }
        self.floats([l.metres_per_repeat].into_iter());
    }

    fn sway(&mut self, s: &Sway) {
        self.floats([s.lean, s.swings_per_second, s.flutter_m].into_iter());
        self.number(u64::from(s.loose));
    }

    fn dry(self) -> Fingerprint {
        Fingerprint(*self.0.finalize().as_bytes())
    }
}

/// Everything in a scene that can be seen. Its name and its starting view are
/// not part of it: they change no pictures of a shot.
pub fn of_scene(scene: &Scene) -> Fingerprint {
    let mut ink = Ink::new("scene");
    ink.number(scene.meshes.len() as u64);
    for m in &scene.meshes {
        ink.rows(&m.positions);
        ink.rows(&m.normals);
        ink.rows(&m.uvs);
        ink.number(m.triangles.len() as u64);
        ink.stream(m.triangles.iter().flatten().map(|i| i.to_le_bytes()));
        ink.floats(m.openness.iter().copied());
    }
    ink.number(scene.textures.len() as u64);
    for t in &scene.textures {
        ink.number(u64::from(t.color_space == ColorSpace::Srgb));
        match &t.data {
            TextureData::Rgba8 { width, height, pixels } => {
                ink.number(1);
                ink.number(u64::from(*width) << 32 | u64::from(*height));
                ink.bytes(pixels);
            }
            TextureData::Ktx2(file) => {
                ink.number(2);
                ink.bytes(file);
            }
        }
    }
    ink.number(scene.materials.len() as u64);
    for m in &scene.materials {
        match m {
            Material::Surface { layer, sway } => {
                ink.number(1);
                ink.layer(layer);
                ink.sway(sway);
            }
            Material::Ground { flat, steep } => {
                ink.number(2);
                ink.layer(flat);
                ink.layer(steep);
            }
            Material::Foliage { layer, sway } => {
                ink.number(3);
                ink.layer(layer);
                ink.sway(sway);
            }
        }
    }
    ink.number(scene.objects.len() as u64);
    for o in &scene.objects {
        ink.floats([o.tile_m].into_iter());
        ink.number(o.levels.len() as u64);
        for l in &o.levels {
            ink.number(l.parts.len() as u64);
            for p in &l.parts {
                ink.number(p.mesh as u64);
                ink.number(p.material as u64);
            }
            ink.floats([l.until_m].into_iter());
            ink.number(u64::from(l.casts_shadow));
        }
        ink.number(o.transforms.len() as u64);
        ink.stream(o.transforms.iter().flat_map(|t| t.to_cols_array()).map(f32::to_le_bytes));
    }
    let (d, c) = (scene.sun.direction, scene.sun.color);
    ink.floats([d.x, d.y, d.z, c.x, c.y, c.z, scene.sun.lux, scene.sky.lux].into_iter());
    ink.number(u64::from(scene.sky.width) << 32 | u64::from(scene.sky.height));
    ink.rows(&scene.sky.radiance);
    ink.number(u64::from(scene.sky.clouds.is_some()));
    if let Some(c) = &scene.sky.clouds {
        ink.number(u64::from(c.width) << 32 | u64::from(c.height));
        ink.floats([c.base_m].into_iter());
        ink.rows(&c.pixels);
    }
    let w = scene.wind;
    ink.floats([w.towards.x, w.towards.y, w.speed].into_iter());
    ink.number(u64::from(scene.haze.is_some()));
    if let Some(h) = &scene.haze {
        ink.floats([h.start_m, h.density, h.height_falloff].into_iter());
    }
    ink.dry()
}

/// A piece is described by the moments of its own frames, not by the whole
/// path: a change near the end of a shot leaves the earlier pieces valid.
pub fn of_piece(
    scene: &Fingerprint,
    codec: &str,
    shot: &Shot,
    piece: Piece,
    ground: Option<&HeightGrid>,
) -> Fingerprint {
    let mut ink = Ink::new("piece");
    ink.bytes(scene.bytes());
    ink.bytes(codec.as_bytes());
    let f = shot.format;
    for n in [
        f.width,
        f.height,
        f.rate.numerator(),
        f.rate.denominator(),
        f.bits_per_second,
        shot.samples,
        piece.frames,
    ] {
        ink.number(n.into());
    }
    for frame in piece.first_frame..piece.first_frame + piece.frames {
        for moment in shot.exposure(frame, ground) {
            ink.camera(&moment.camera);
            ink.number(moment.seconds.to_bits());
        }
    }
    ink.dry()
}
