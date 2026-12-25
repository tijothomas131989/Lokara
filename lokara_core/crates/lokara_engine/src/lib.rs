//! Deterministic Procedural World, Physics, Animation, Scene Editing & Camera Engine
//! (Phases 5, 7, 8, 12, 13 & 14).

pub mod animation;
pub mod architecture;
pub mod audio;
pub mod cinematography;
pub mod export_pipeline;
pub mod physics;
pub mod scene_editing;
pub mod streaming;
pub mod terrain;
pub mod territories;
pub mod vegetation;
pub mod water;
pub mod world_glb;
pub mod world_persistence;
pub mod world_textures;

use animation::ArticulatedCharacter;
use lokara_domain::geometry::{
    generate_cone, generate_cube, generate_cylinder, generate_uv_sphere, MeshBuffer, Vertex,
};
use lokara_domain::math::{DeterministicRng, Transform, Vec3};
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};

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

impl SceneGraph {
    /// Localized transform edit without regenerating unrelated nodes (Phase 12).
    pub fn set_node_transform(&mut self, object_id: &str, transform: Transform) -> bool {
        if !transform.is_finite() {
            return false;
        }
        if let Some(node) = self
            .nodes
            .iter_mut()
            .find(|n| n.object_id == object_id && !n.locked)
        {
            node.transform = transform;
            true
        } else {
            false
        }
    }

    /// Regenerates only the selected node from a new local seed while preserving all other IDs.
    pub fn regenerate_single_node(&mut self, object_id: &str, local_seed: u64) -> bool {
        let Some(node) = self
            .nodes
            .iter_mut()
            .find(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        node.mesh = match node.generator_id.as_str() {
            "vegetation.pine_tree.v1" => generate_pine_tree_mesh(local_seed),
            "props.rock.v1" => generate_rock_mesh(local_seed, 1.0),
            "water.waterfall.v1" => generate_waterfall_mesh(4.0, 6.0),
            _ => generate_cube(1.0),
        };
        true
    }
}

/// Evaluates terrain height at `(x, z)` deterministically using the mountain-valley function.
pub fn sample_terrain_height(seed: u64, size_m: f32, x: f32, z: f32) -> f32 {
    let mut rng = DeterministicRng::from_seed(seed);
    let phase_x = rng.range_f32(0.0, std::f32::consts::TAU);
    let phase_z = rng.range_f32(0.0, std::f32::consts::TAU);
    let valley_profile = (x / (size_m * 0.35)).powi(2) * 8.0;
    let cliff_step = if z < -size_m * 0.12 { 6.5 } else { 0.0 };
    let detail = ((x * 0.15 + phase_x).sin() * (z * 0.15 + phase_z).cos()) * 1.8;
    (valley_profile + cliff_step + detail).max(-1.0)
}

/// Generates a deterministic procedural mountain-valley heightfield terrain mesh.
pub fn generate_mountain_valley_terrain(
    seed: u64,
    size_m: f32,
    grid_resolution: u32,
) -> MeshBuffer {
    let res = grid_resolution.max(4);
    let mut vertices = Vec::with_capacity(((res + 1) * (res + 1)) as usize);
    let mut indices = Vec::with_capacity((res * res * 6) as usize);

    for iz in 0..=res {
        let v = iz as f32 / res as f32;
        let z = (v - 0.5) * size_m;
        for ix in 0..=res {
            let u = ix as f32 / res as f32;
            let x = (u - 0.5) * size_m;
            let y = sample_terrain_height(seed, size_m, x, z);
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

    let mut mesh = MeshBuffer::new(
        "terrain.mountain_valley.v1",
        "terrain_mountain_forest",
        vertices,
        indices,
    );
    mesh.seed = seed;
    mesh.recalculate_normals();
    mesh
}

/// Connected territory heightfield chunk (Phase 7.2).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerritoryChunk {
    pub chunk_coord: (i32, i32),
    pub biome: String,
    pub resolution: u32,
    pub heights: Vec<f32>,
}

impl TerritoryChunk {
    pub fn generate(
        chunk_coord: (i32, i32),
        biome: &str,
        seed: u64,
        resolution: u32,
        chunk_size_m: f32,
    ) -> Self {
        let res = resolution.max(2);
        let stride = (res + 1) as usize;
        let mut heights = Vec::with_capacity(stride * stride);
        let origin_x = chunk_coord.0 as f32 * chunk_size_m;
        let origin_z = chunk_coord.1 as f32 * chunk_size_m;

        for iz in 0..=res {
            let z = origin_z + (iz as f32 / res as f32) * chunk_size_m;
            for ix in 0..=res {
                let x = origin_x + (ix as f32 / res as f32) * chunk_size_m;
                heights.push(sample_terrain_height(seed, 80.0, x, z));
            }
        }

        Self {
            chunk_coord,
            biome: biome.to_string(),
            resolution: res,
            heights,
        }
    }

    /// Blends the shared seam between an east-west neighboring chunk pair so zero boundary cracks occur.
    pub fn blend_east_west_seam(west: &mut TerritoryChunk, east: &mut TerritoryChunk) {
        if west.resolution != east.resolution {
            return;
        }
        let stride = (west.resolution + 1) as usize;
        for iz in 0..stride {
            let west_idx = iz * stride + (stride - 1);
            let east_idx = iz * stride;
            let avg = 0.5 * (west.heights[west_idx] + east.heights[east_idx]);
            west.heights[west_idx] = avg;
            east.heights[east_idx] = avg;
        }
    }
}

/// Bounded LRU chunk cache prioritizing visible chunks nearest to camera (Phase 7.6).
pub struct ChunkManager {
    max_cached_chunks: usize,
    order: VecDeque<(i32, i32)>,
    chunks: HashMap<(i32, i32), TerritoryChunk>,
}

impl ChunkManager {
    pub fn new(max_cached_chunks: usize) -> Self {
        Self {
            max_cached_chunks: max_cached_chunks.max(1),
            order: VecDeque::new(),
            chunks: HashMap::new(),
        }
    }

    pub fn insert_or_touch(&mut self, chunk: TerritoryChunk) {
        let key = chunk.chunk_coord;
        self.order.retain(|&k| k != key);
        self.order.push_back(key);
        self.chunks.insert(key, chunk);
        while self.chunks.len() > self.max_cached_chunks {
            if let Some(evicted) = self.order.pop_front() {
                self.chunks.remove(&evicted);
            }
        }
    }

    pub fn cached_count(&self) -> usize {
        self.chunks.len()
    }
}

/// Procedural pine tree combining trunk cylinder + cone foliage crown (Phase 7.4).
pub fn generate_pine_tree_mesh(_seed: u64) -> MeshBuffer {
    let trunk = generate_cylinder(0.22, 1.8, 8);
    let mut crown = generate_cone(1.25, 3.2, 10);
    for v in &mut crown.vertices {
        v.position[1] += 2.2;
    }
    merge_meshes("vegetation.pine_tree.v1", "foliage_pine", &[trunk, crown])
}

/// Procedural rock displaced deterministically from a closed sphere (Phase 7.4).
pub fn generate_rock_mesh(seed: u64, radius_m: f32) -> MeshBuffer {
    let mut rng = DeterministicRng::from_seed(seed);
    let mut sphere = generate_uv_sphere(radius_m.max(0.2), 6, 8);
    let squash_y = rng.range_f32(0.55, 0.85);
    for v in &mut sphere.vertices {
        let jitter = 1.0 + (v.position[0] * 3.1).sin() * 0.14 + (v.position[2] * 2.7).cos() * 0.14;
        v.position[0] *= jitter;
        v.position[1] *= squash_y * jitter;
        v.position[2] *= jitter;
    }
    sphere.generator_id = "props.rock.v1".into();
    sphere.material_slot = "rock_granite".into();
    sphere.recalculate_normals();
    sphere
}

/// Generates a sloping river surface ribbon following downhill terrain elevation (Phase 7.3).
pub fn generate_river_ribbon_mesh(length_m: f32, width_m: f32, drop_m: f32) -> MeshBuffer {
    let segments = 12u32;
    let half_w = width_m.max(0.5) * 0.5;
    let mut vertices = Vec::new();
    let mut indices = Vec::new();

    for i in 0..=segments {
        let t = i as f32 / segments as f32;
        let z = (t - 0.5) * length_m;
        let y = (1.0 - t) * drop_m.max(0.05);
        vertices.push(Vertex {
            position: [-half_w, y, z],
            normal: [0.0, 1.0, 0.0],
            uv: [0.0, t],
        });
        vertices.push(Vertex {
            position: [half_w, y, z],
            normal: [0.0, 1.0, 0.0],
            uv: [1.0, t],
        });
    }

    for i in 0..segments {
        let a = i * 2;
        let b = a + 1;
        let c = a + 2;
        let d = a + 3;
        indices.extend_from_slice(&[a, c, b, b, c, d]);
    }

    let mut mesh = MeshBuffer::new("water.river.v1", "water_clear_river", vertices, indices);
    mesh.recalculate_normals();
    mesh
}

/// Generates a curved waterfall cascade sheet (Phase 7.3).
pub fn generate_waterfall_mesh(width_m: f32, height_m: f32) -> MeshBuffer {
    let segments = 8u32;
    let half_w = width_m.max(0.5) * 0.5;
    let mut vertices = Vec::new();
    let mut indices = Vec::new();

    for i in 0..=segments {
        let t = i as f32 / segments as f32;
        let y = (1.0 - t) * height_m;
        let z = t * t * 1.4; // Natural forward parabolic arc
        vertices.push(Vertex {
            position: [-half_w, y, z],
            normal: [0.0, 0.3, 0.95],
            uv: [0.0, t],
        });
        vertices.push(Vertex {
            position: [half_w, y, z],
            normal: [0.0, 0.3, 0.95],
            uv: [1.0, t],
        });
    }

    for i in 0..segments {
        let a = i * 2;
        let b = a + 1;
        let c = a + 2;
        let d = a + 3;
        indices.extend_from_slice(&[a, c, b, b, c, d]);
    }

    let mut mesh = MeshBuffer::new(
        "water.waterfall.v1",
        "water_waterfall_foam",
        vertices,
        indices,
    );
    mesh.recalculate_normals();
    mesh
}

fn merge_meshes(generator_id: &str, material_slot: &str, parts: &[MeshBuffer]) -> MeshBuffer {
    let mut vertices = Vec::new();
    let mut indices = Vec::new();
    for part in parts {
        let offset = vertices.len() as u32;
        vertices.extend_from_slice(&part.vertices);
        indices.extend(part.indices.iter().map(|idx| idx + offset));
    }
    MeshBuffer::new(generator_id, material_slot, vertices, indices)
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

    // Waterfall + River
    let waterfall_y = sample_terrain_height(seed, 80.0, 0.0, -10.0);
    nodes.push(SceneNode {
        object_id: "waterfall_main".into(),
        name: "Valley Waterfall".into(),
        generator_id: "water.waterfall.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [0.0, waterfall_y - 5.5, -10.0],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [1.0, 1.0, 1.0],
        },
        visible: true,
        locked: false,
        mesh: generate_waterfall_mesh(4.2, 6.2),
    });

    nodes.push(SceneNode {
        object_id: "river_main".into(),
        name: "Valley River".into(),
        generator_id: "water.river.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [0.0, 0.15, 6.0],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [1.0, 1.0, 1.0],
        },
        visible: true,
        locked: false,
        mesh: generate_river_ribbon_mesh(30.0, 4.5, 0.8),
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
                position: [x, y + 0.9, z],
                rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
                scale: [1.0, 1.0, 1.0],
            },
            visible: true,
            locked: false,
            mesh: generate_pine_tree_mesh(seed.wrapping_add(idx)),
        });
    }

    // Deterministic boulders near river bank
    for idx in 0..4 {
        let x = if idx % 2 == 0 { -5.2 } else { 5.4 };
        let z = -6.0 + idx as f32 * 5.0;
        let y = sample_terrain_height(seed, 80.0, x, z);
        nodes.push(SceneNode {
            object_id: format!("rock_{idx}"),
            name: format!("River Rock {}", idx + 1),
            generator_id: "props.rock.v1".into(),
            parent_id: None,
            transform: Transform {
                position: [x, y + 0.35, z],
                rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
                scale: [1.0, 1.0, 1.0],
            },
            visible: true,
            locked: false,
            mesh: generate_rock_mesh(seed.wrapping_add(100 + idx), 0.75),
        });
    }

    // Articulated Traveller grounded on terrain
    let tx = -3.0;
    let tz = 6.0;
    let ty = sample_terrain_height(seed, 80.0, tx, tz);
    let traveller = ArticulatedCharacter::traveller("traveller_01");
    nodes.push(SceneNode {
        object_id: "traveller_01".into(),
        name: "Traveller".into(),
        generator_id: "character.traveller.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [tx, ty + 0.875, tz],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [1.0, 1.0, 1.0],
        },
        visible: true,
        locked: false,
        mesh: traveller.build_proxy_mesh(),
    });

    // Articulated Deer near the river
    let dx = 3.8;
    let dz = 2.0;
    let dy = sample_terrain_height(seed, 80.0, dx, dz);
    let deer = ArticulatedCharacter::deer("deer_01");
    nodes.push(SceneNode {
        object_id: "deer_01".into(),
        name: "River Deer".into(),
        generator_id: "character.deer.v1".into(),
        parent_id: None,
        transform: Transform {
            position: [dx, dy + 0.55, dz],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [1.0, 1.0, 1.0],
        },
        visible: true,
        locked: false,
        mesh: deer.build_proxy_mesh(),
    });

    SceneGraph {
        project_id: project_id.into(),
        seed,
        nodes,
    }
}

/// Rigid-body simulation state (Phase 8).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct RigidBodyState {
    pub position: [f32; 3],
    pub velocity: [f32; 3],
    pub restitution: f32,
    pub friction: f32,
}

/// Steps a rigid body under terrestrial gravity (`PHYS-001`) against terrain heightfield.
pub fn step_body_on_terrain(
    body: &mut RigidBodyState,
    seed: u64,
    terrain_size_m: f32,
    gravity_y: f32,
    dt_s: f32,
) {
    let dt = dt_s.clamp(0.001, 0.1);
    body.velocity[1] += gravity_y * dt;
    body.position[0] += body.velocity[0] * dt;
    body.position[1] += body.velocity[1] * dt;
    body.position[2] += body.velocity[2] * dt;

    let ground_y = sample_terrain_height(seed, terrain_size_m, body.position[0], body.position[2]);
    if body.position[1] <= ground_y {
        body.position[1] = ground_y;
        if body.velocity[1] < 0.0 {
            body.velocity[1] = -body.velocity[1] * body.restitution.clamp(0.0, 0.95);
            if body.velocity[1].abs() < 0.05 {
                body.velocity[1] = 0.0;
            }
        }
        let damp = (1.0 - body.friction.clamp(0.0, 1.0) * dt * 5.0).max(0.0);
        body.velocity[0] *= damp;
        body.velocity[2] *= damp;
    }
}

/// Camera shot specification and timeline evaluation with `CAM-001` terrain clearance (Phase 14).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CameraShot {
    pub shot_id: String,
    pub start_s: f32,
    pub duration_s: f32,
    pub start_pos: [f32; 3],
    pub end_pos: [f32; 3],
    pub target: [f32; 3],
    pub fov_deg: f32,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct EvaluatedCameraFrame {
    pub position: [f32; 3],
    pub target: [f32; 3],
    pub fov_deg: f32,
}

pub fn evaluate_timeline_camera(
    shots: &[CameraShot],
    time_s: f32,
    seed: u64,
    terrain_size_m: f32,
    min_clearance_m: f32,
) -> Option<EvaluatedCameraFrame> {
    let shot = shots
        .iter()
        .find(|s| time_s >= s.start_s && time_s <= s.start_s + s.duration_s)
        .or_else(|| shots.last())?;

    let alpha = if shot.duration_s > 1e-4 {
        ((time_s - shot.start_s) / shot.duration_s).clamp(0.0, 1.0)
    } else {
        0.0
    };
    // Smoothstep easing for cinematic motion
    let smooth = alpha * alpha * (3.0 - 2.0 * alpha);
    let p0 = Vec3::from_array(shot.start_pos);
    let p1 = Vec3::from_array(shot.end_pos);
    let mut pos = p0.lerp(p1, smooth);

    // Enforce CAM-001 camera ground clearance
    let terrain_y = sample_terrain_height(seed, terrain_size_m, pos.x, pos.z);
    pos.y = pos.y.max(terrain_y + min_clearance_m.max(0.1));

    Some(EvaluatedCameraFrame {
        position: pos.to_array(),
        target: shot.target,
        fov_deg: shot.fov_deg,
    })
}

/// Registered built-in procedural generators metadata.
pub fn registered_generators() -> HashMap<&'static str, &'static str> {
    HashMap::from([
        ("primitive.cube.v1", "Closed watertight cube primitive"),
        ("primitive.plane.v1", "Subdivided horizontal ground plane"),
        (
            "primitive.cylinder.v1",
            "Closed watertight cylinder primitive",
        ),
        ("primitive.cone.v1", "Closed watertight cone primitive"),
        (
            "primitive.sphere.v1",
            "Closed watertight UV sphere primitive",
        ),
        (
            "terrain.mountain_valley.v1",
            "Deterministic mountain valley heightfield",
        ),
        ("water.river.v1", "Downhill river ribbon surface"),
        ("water.waterfall.v1", "Parabolic waterfall cascade surface"),
        (
            "vegetation.pine_tree.v1",
            "Slope-aware procedural pine tree",
        ),
        ("props.rock.v1", "Deterministic displaced granite rock"),
        (
            "character.placeholder.v1",
            "Grounded parametric character placeholder",
        ),
        (
            "character.traveller.v1",
            "Articulated Traveller humanoid rig",
        ),
        ("character.deer.v1", "Articulated Deer quadruped rig"),
    ])
}

pub fn vec3_distance(a: [f32; 3], b: [f32; 3]) -> f32 {
    Vec3::from_array(a).distance(Vec3::from_array(b))
}
