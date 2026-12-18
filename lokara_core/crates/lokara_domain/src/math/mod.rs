//! LOKARA Spatial & Math Foundation (ADR-0001).
//!
//! Conventions:
//! - Distance: Metres (`1.0` = `1 m`)
//! - Time: Seconds (`s`)
//! - Angles: Radians internally
//! - Coordinates: Right-Handed, `+Y` Up, `-Z` Forward, `+X` Right

pub mod primitives;
pub mod queries;
pub mod units;
pub mod validation;
pub use glam::{Mat4, Quat, Vec2, Vec3, Vec4};
pub use primitives::*;
pub use queries::*;
use serde::{Deserialize, Serialize};
pub use units::*;
pub use validation::*;

/// Frozen ADR-0001 / Phase 0.3 coordinate & unit constants.
pub const WORLD_DISTANCE_UNIT: &str = "metres";
pub const WORLD_TIME_UNIT: &str = "seconds";
pub const WORLD_ANGLE_UNIT: &str = "radians";
pub const WORLD_HANDEDNESS: &str = "right_handed";
pub const WORLD_UP_AXIS: [f32; 3] = [0.0, 1.0, 0.0];
pub const WORLD_FORWARD_AXIS: [f32; 3] = [0.0, 0.0, -1.0];
pub const WORLD_RIGHT_AXIS: [f32; 3] = [1.0, 0.0, 0.0];
pub const METRES_TO_MILLIMETRES: f32 = 1000.0;

/// Derives a deterministic child seed from a project master seed and stable object ID (Phase 0.3.9).
pub fn derive_child_seed(master_seed: u64, object_id: &str) -> u64 {
    let mut hash: u64 = 0xcbf29ce484222325;
    for b in object_id.as_bytes() {
        hash ^= *b as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }
    let mut rng = DeterministicRng::from_seed(master_seed ^ hash);
    rng.next_u64()
}

/// Axis-aligned bounding box in metres.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Aabb {
    pub min: [f32; 3],
    pub max: [f32; 3],
}

impl Aabb {
    pub fn from_points(points: &[[f32; 3]]) -> Option<Self> {
        let first = points.first()?;
        let mut min = *first;
        let mut max = *first;
        for p in points.iter().skip(1) {
            for i in 0..3 {
                if p[i] < min[i] {
                    min[i] = p[i];
                }
                if p[i] > max[i] {
                    max[i] = p[i];
                }
            }
        }
        Some(Self { min, max })
    }

    pub fn center(&self) -> Vec3 {
        Vec3::new(
            (self.min[0] + self.max[0]) * 0.5,
            (self.min[1] + self.max[1]) * 0.5,
            (self.min[2] + self.max[2]) * 0.5,
        )
    }

    pub fn extents(&self) -> Vec3 {
        Vec3::new(
            self.max[0] - self.min[0],
            self.max[1] - self.min[1],
            self.max[2] - self.min[2],
        )
    }

    pub fn intersects(&self, other: &Self) -> bool {
        self.min[0] <= other.max[0]
            && self.max[0] >= other.min[0]
            && self.min[1] <= other.max[1]
            && self.max[1] >= other.min[1]
            && self.min[2] <= other.max[2]
            && self.max[2] >= other.min[2]
    }
}

/// Transform in local or world space.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Transform {
    pub position: [f32; 3],
    pub rotation_xyzw: [f32; 4],
    pub scale: [f32; 3],
}

impl Default for Transform {
    fn default() -> Self {
        Self {
            position: [0.0, 0.0, 0.0],
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            scale: [1.0, 1.0, 1.0],
        }
    }
}

impl Transform {
    pub fn to_mat4(&self) -> Mat4 {
        let t = Vec3::from_array(self.position);
        let q = Quat::from_array(self.rotation_xyzw).normalize();
        let s = Vec3::from_array(self.scale);
        Mat4::from_scale_rotation_translation(s, q, t)
    }

    pub fn is_finite(&self) -> bool {
        self.position.iter().all(|v| v.is_finite())
            && self.rotation_xyzw.iter().all(|v| v.is_finite())
            && self.scale.iter().all(|v| v.is_finite() && *v > 0.0)
    }
}

/// Ray in 3D space (origin and normalized direction).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Ray {
    pub origin: Vec3,
    pub direction: Vec3,
}

impl Ray {
    pub fn new(origin: Vec3, direction: Vec3) -> Option<Self> {
        let len_sq = direction.length_squared();
        if !len_sq.is_finite() || len_sq < 1e-12 {
            return None;
        }
        Some(Self {
            origin,
            direction: direction / len_sq.sqrt(),
        })
    }

    /// Möller–Trumbore ray-triangle intersection returning distance `t >= 0`.
    pub fn intersect_triangle(&self, v0: Vec3, v1: Vec3, v2: Vec3) -> Option<f32> {
        const EPS: f32 = 1e-6;
        let edge1 = v1 - v0;
        let edge2 = v2 - v0;
        let h = self.direction.cross(edge2);
        let a = edge1.dot(h);
        if a.abs() < EPS {
            return None;
        }
        let f = 1.0 / a;
        let s = self.origin - v0;
        let u = f * s.dot(h);
        if !(0.0..=1.0).contains(&u) {
            return None;
        }
        let q = s.cross(edge1);
        let v = f * self.direction.dot(q);
        if v < 0.0 || u + v > 1.0 {
            return None;
        }
        let t = f * edge2.dot(q);
        if t > EPS {
            Some(t)
        } else {
            None
        }
    }

    /// Ray-plane intersection where plane is `(point, normal)`.
    pub fn intersect_plane(&self, plane_point: Vec3, plane_normal: Vec3) -> Option<f32> {
        let denom = plane_normal.dot(self.direction);
        if denom.abs() < 1e-6 {
            return None;
        }
        let t = (plane_point - self.origin).dot(plane_normal) / denom;
        if t >= 0.0 {
            Some(t)
        } else {
            None
        }
    }
}

/// Deterministic SplitMix64 PRNG for reproducible procedural worlds across platforms.
#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
pub struct DeterministicRng {
    state: u64,
}

impl DeterministicRng {
    pub fn from_seed(seed: u64) -> Self {
        Self {
            state: seed ^ 0x9E37_79B9_7F4A_7C15,
        }
    }

    pub fn next_u64(&mut self) -> u64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.state;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    pub fn next_f32(&mut self) -> f32 {
        ((self.next_u64() >> 40) as f32) / ((1u64 << 24) as f32)
    }

    pub fn range_f32(&mut self, min: f32, max: f32) -> f32 {
        min + (max - min) * self.next_f32()
    }
}
