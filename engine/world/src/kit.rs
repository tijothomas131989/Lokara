//! What a place is made of: scanned surfaces and plant shapes.

use crate::shape_file::{self, DamagedFile};
use lokara_domain::scene::{ColorSpace, Mesh, SurfaceLayer, Texture, TextureData};

/// Three pictures of a surface: colour, normal, occlusion-roughness-metal.
pub struct Surface {
    pub pictures: [Texture; 3],
    /// How many metres of the real surface the pictures show.
    pub metres: f32,
}

/// One scanned surface: three KTX2 files.
pub struct Scan {
    pub color: Vec<u8>,
    pub normal: Vec<u8>,
    pub occlusion_roughness_metal: Vec<u8>,
}

impl Scan {
    pub fn surface(self, name: &str, metres: f32) -> Surface {
        let texture = |kind: &str, color_space, file| Texture {
            name: format!("{name} {kind}"),
            color_space,
            data: TextureData::Ktx2(file),
        };
        let pictures = [
            texture("colour", ColorSpace::Srgb, self.color),
            texture("normal", ColorSpace::Linear, self.normal),
            texture("roughness", ColorSpace::Linear, self.occlusion_roughness_metal),
        ];
        Surface { pictures, metres }
    }
}

/// The shapes of one kind of plant and the pictures they use.
pub struct Plant {
    pub surface: Surface,
    pub shapes: Vec<Mesh>,
}

impl Plant {
    pub fn from_files(name: &str, scan: Scan, shapes: &[u8]) -> Result<Self, DamagedFile> {
        Ok(Self { surface: scan.surface(name, 1.0), shapes: shape_file::read(shapes)? })
    }
}

/// Everything the Stage 0 place needs.
pub struct ClearingKit {
    pub ground: Surface,
    pub stone: Surface,
    pub bark: Surface,
    /// Four twigs, each upright in its own quarter, stem in the middle below.
    pub twigs: Surface,
    /// Left half: eight blades side by side, tip up. Right half: four tufts.
    pub grass: Surface,
    pub fern: Plant,
}

/// Collects pictures and hands out the numbers that name them in a scene.
#[derive(Default)]
pub(crate) struct Pictures(pub Vec<Texture>);

impl Pictures {
    pub fn layer(&mut self, surface: Surface) -> SurfaceLayer {
        let first = self.0.len();
        self.0.extend(surface.pictures);
        SurfaceLayer {
            base_color: first,
            normal: first + 1,
            occlusion_roughness_metal: first + 2,
            metres_per_repeat: surface.metres,
        }
    }
}
