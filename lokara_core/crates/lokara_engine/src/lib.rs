//! Deterministic Procedural World, Physics, Animation & Camera Engine.

use lokara_domain::geometry::{generate_cube, MeshBuffer, Vertex};
use lokara_domain::math::{DeterministicRng, Transform, Vec3};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SceneNode {
    pub object_id: String,
    pub name: String,
    pub generator_id: String,
    pub parent_id: Option<String>,
    pub transform: Transform,
    pub visible: bool,
    pub locked: bool,
    pub mesh: MeshBuffer,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SceneGraph {
    pub project_id: String,
    pub seed: u64,
    pub nodes: Vec<SceneNode>,
}

/// Generates a deterministic procedural mountain-valley heightfield terrain mesh.
pub fn generate_mountain_valley_terrain(
    seed: u64,
    size_m: f32,
    grid_resolution: u32,
) -> MeshBuffer {
    let res = grid_resolution.max(4);
    let mut rng = DeterministicRng::from_seed(seed);
    let phase_x = rng.range_f32(0.0, std::f32::consts::TAU);
    let phase_z = rng.range_f32(0.0, std::f32::consts::TAU);

    let mut vertices = Vec::with_capacity(((res + 1) * (res + 1)) as usize);
    let mut indices = Vec::with_capacity((res * res * 6) as usize);

    for iz in 0..=res {
        let v = iz as f32 / res as f32;
        let z = (v - 0.5) * size_m;
        for ix in 0..=res {
            let u = ix as f32 / res as f32;
            let x = (u - 0.5) * size_m;

            // Valley channel near x = 0 with rising mountain ridges on sides and waterfall cliff at z < 0
            let valley_profile = (x / (size_m * 0.35)).powi(2) * 8.0;
            let cliff_step = if z < -size_m * 0.12 { 6.5 } else { 0.0 };
            let detail = ((x * 0.15 + phase_x).sin() * (z * 0.15 + phase_z).cos()) * 1.8;
            let y = (valley_profile + cliff_step + detail).max(-1.0);

            vertices.push(Vertex {
                position: [x, y, z],
                normal: [0.0, 1.0, 0.0],
                uv: [u, v],
            });
        }
    }

    let stride = res + 1;
    for iz in 0..res {
        for ix in 0..res {
            let a = iz * stride + ix;
            let b = a + 1;
            let c = a + stride;
            let d = c + 1;
            indices.extend_from_slice(&[a, c, b, b, c, d]);
        }
    }

    let mut mesh = MeshBuffer {
        generator_id: "terrain.mountain_valley.v1".into(),
        vertices,
        indices,
        material_slot: "terrain_mountain_forest".into(),
    };
    mesh.recalculate_normals();
    mesh
}

/// Evaluates terrain height at `(x, z)` deterministically using the same valley function.
pub fn sample_terrain_height(seed: u64, size_m: f32, x: f32, z: f32) -> f32 {
    let mut rng = DeterministicRng::from_seed(seed);
    let phase_x = rng.range_f32(0.0, std::f32::consts::TAU);
    let phase_z = rng.range_f32(0.0, std::f32::consts::TAU);
    let valley_profile = (x / (size_m * 0.35)).powi(2) * 8.0;
    let cliff_step = if z < -size_m * 0.12 { 6.5 } else { 0.0 };
    let detail = ((x * 0.15 + phase_x).sin() * (z * 0.15 + phase_z).cos()) * 1.8;
    (valley_profile + cliff_step + detail).max(-1.0)
}

/// Builds the Phase 22 vertical-slice persistent world deterministically from a seed.
pub fn generate_vertical_slice_scene(project_id: &str, seed: u64) -> SceneGraph {
    let terrain = generate_mountain_valley_terrain(seed, 80.0, 24);
    let mut rng = DeterministicRng::from_seed(seed ^ 0xA5A5);

    let mut nodes = vec![SceneNode {
        object_id: "terrain_main".into(),
        name: "Mountain Valley Terrain".into(),
        generator_id: terrain.generator_id.clone(),
        parent_id: None,
        transform: Transform::default(),
        visible: true,
        locked: false,
        mesh: terrain,
    }];

    // River & waterfall ribbon placeholder
    let waterfall_y = sample_terrain_height(seed, 80.0, 0.0, -10.0);
    nodes.push(SceneNode {
        object_id: "waterfall_main".into(),
        name: "Valley Waterfall".into(),
        generator_id: "water.waterfall.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [0.0, waterfall_y - 2.0, -9.5],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [4.0, 6.0, 1.5],
        },
        visible: true,
        locked: false,
        mesh: generate_cube(1.0),
    });

    // Deterministic forest trees placed away from river center
    for idx in 0..8 {
        let side = if idx % 2 == 0 { -1.0 } else { 1.0 };
        let x = side * rng.range_f32(8.0, 26.0);
        let z = rng.range_f32(-24.0, 24.0);
        let y = sample_terrain_height(seed, 80.0, x, z);
        nodes.push(SceneNode {
            object_id: format!("tree_{idx}"),
            name: format!("Pine Tree {}", idx + 1),
            generator_id: "vegetation.pine_tree.v1".into(),
            parent_id: None,
            transform: Transform {
                position: [x, y + 2.0, z],
                rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
                scale: [1.2, 4.0, 1.2],
            },
            visible: true,
            locked: false,
            mesh: generate_cube(1.0),
        });
    }

    // Traveller placeholder grounded on terrain
    let tx = -3.0;
    let tz = 6.0;
    let ty = sample_terrain_height(seed, 80.0, tx, tz);
    nodes.push(SceneNode {
        object_id: "traveller_01".into(),
        name: "Traveller".into(),
        generator_id: "character.placeholder.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [tx, ty + 0.9, tz],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [0.6, 1.8, 0.4],
        },
        visible: true,
        locked: false,
        mesh: generate_cube(1.0),
    });

    SceneGraph {
        project_id: project_id.into(),
        seed,
        nodes,
    }
}

/// Simple deterministic rigid-body gravity integration check for Phase 8 validation.
pub fn step_vertical_fall(y: f32, vy: f32, gravity_y: f32, dt_s: f32, ground_y: f32) -> (f32, f32) {
    let next_vy = vy + gravity_y * dt_s;
    let next_y = y + next_vy * dt_s;
    if next_y <= ground_y {
        (ground_y, 0.0)
    } else {
        (next_y, next_vy)
    }
}

/// Registered built-in procedural generators metadata.
pub fn registered_generators() -> HashMap<&'static str, &'static str> {
    HashMap::from([
        ("primitive.cube.v1", "Closed watertight cube primitive"),
        ("primitive.plane.v1", "Subdivided horizontal ground plane"),
        ("terrain.mountain_valley.v1", "Deterministic mountain valley heightfield"),
        ("water.waterfall.v1", "Deterministic waterfall and river surface"),
        ("vegetation.pine_tree.v1", "Slope-aware procedural pine tree"),
        ("character.placeholder.v1", "Grounded parametric character placeholder"),
    ])
}

pub fn vec3_distance(a: [f32; 3], b: [f32; 3]) -> f32 {
    Vec3::from_array(a).distance(Vec3::from_array(b))
}
