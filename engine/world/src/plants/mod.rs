//! Plants: how their shapes are built, and where they grow.

pub mod fern;
pub mod fir;
pub mod grass;
pub mod planting;

use glam::{Quat, Vec3};
use lokara_domain::scene::Mesh;

/// A part of a picture: left, top, right, bottom, from 0 to 1.
pub(crate) type Window = [f32; 4];

/// A flat piece with a picture of leaves on it.
pub(crate) struct Card {
    /// The middle of its lower edge.
    pub base: Vec3,
    /// From the base to the middle of the upper edge.
    pub up: Vec3,
    /// From the middle to the right edge.
    pub side: Vec3,
    pub window: Window,
}

/// Normal and openness at a point of a plant.
pub(crate) struct Shade {
    pub normal: Vec3,
    pub openness: f32,
}

/// Light on leaves follows the whole plant, so the shade comes from the place
/// of each corner, not from the card.
pub(crate) fn add_card(mesh: &mut Mesh, card: &Card, shade: impl Fn(Vec3) -> Shade) {
    let first = mesh.positions.len() as u32;
    let [left, top, right, bottom] = card.window;
    for (x, y, uv) in [
        (-1.0, 0.0, [left, bottom]),
        (1.0, 0.0, [right, bottom]),
        (1.0, 1.0, [right, top]),
        (-1.0, 1.0, [left, top]),
    ] {
        let at = card.base + card.side * x + card.up * y;
        let s = shade(at);
        mesh.positions.push(at.to_array());
        mesh.normals.push(s.normal.normalize_or(Vec3::Y).to_array());
        mesh.uvs.push(uv);
        mesh.openness.push(s.openness.clamp(0.0, 1.0));
    }
    mesh.triangles.extend([[first, first + 1, first + 2], [first, first + 2, first + 3]]);
}

/// Adds a scanned plant. Its normals lean upwards, as if the plants around it
/// were one soft surface; single blades would glitter.
pub(crate) fn add_plant(mesh: &mut Mesh, plant: &Mesh, at: Vec3, size: f32, turn: Quat, soft: f32) {
    let first = mesh.positions.len() as u32;
    let top = plant.positions.iter().map(|p| p[1]).fold(0.05, f32::max);
    for (p, n) in plant.positions.iter().zip(&plant.normals) {
        mesh.positions.push((at + turn * (Vec3::from(*p) * size)).to_array());
        let normal = (turn * Vec3::from(*n)).lerp(Vec3::Y, soft).normalize_or(Vec3::Y);
        mesh.normals.push(normal.to_array());
        mesh.openness.push((0.3 + 0.9 * p[1] / top).clamp(0.3, 1.0));
    }
    mesh.uvs.extend(&plant.uvs);
    mesh.triangles.extend(plant.triangles.iter().map(|t| t.map(|i| i + first)));
}
