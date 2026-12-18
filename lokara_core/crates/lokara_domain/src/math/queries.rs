//! Phase 4.3 — Spatial Queries: AABB, OBB (SAT), Bounding Spheres, Ray-Plane,
//! Ray-Triangle, Ground-Height Queries, View Frustum Culling, Overlap Tests,
//! and a Deterministic Spatial Hash Grid Index Prototype.

use super::primitives::{safe_normalize_quat, safe_normalize_vec3};
use super::units::NORMAL_EPSILON;
use super::{Aabb, Mat4, Quat, Ray, Vec3, Vec4};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

// --- 4.3.1 Extended AABB utilities ---

pub fn aabb_from_center_half_extents(center: Vec3, half_extents: Vec3) -> Aabb {
    let he = half_extents.abs();
    Aabb {
        min: (center - he).to_array(),
        max: (center + he).to_array(),
    }
}

pub fn aabb_contains_point(aabb: &Aabb, point: Vec3) -> bool {
    point.x >= aabb.min[0]
        && point.x <= aabb.max[0]
        && point.y >= aabb.min[1]
        && point.y <= aabb.max[1]
        && point.z >= aabb.min[2]
        && point.z <= aabb.max[2]
}

pub fn aabb_merge(a: &Aabb, b: &Aabb) -> Aabb {
    Aabb {
        min: [
            a.min[0].min(b.min[0]),
            a.min[1].min(b.min[1]),
            a.min[2].min(b.min[2]),
        ],
        max: [
            a.max[0].max(b.max[0]),
            a.max[1].max(b.max[1]),
            a.max[2].max(b.max[2]),
        ],
    }
}

pub fn aabb_expand_point(aabb: &Aabb, point: Vec3) -> Aabb {
    Aabb {
        min: [
            aabb.min[0].min(point.x),
            aabb.min[1].min(point.y),
            aabb.min[2].min(point.z),
        ],
        max: [
            aabb.max[0].max(point.x),
            aabb.max[1].max(point.y),
            aabb.max[2].max(point.z),
        ],
    }
}

pub fn aabb_surface_area(aabb: &Aabb) -> f32 {
    let e = aabb.extents();
    2.0 * (e.x * e.y + e.y * e.z + e.z * e.x)
}

/// Slab-method ray-AABB intersection returning entry distance `t >= 0` when hit.
pub fn ray_intersect_aabb(ray: &Ray, aabb: &Aabb) -> Option<f32> {
    let dir = safe_normalize_vec3(ray.direction);
    if dir == Vec3::ZERO {
        return None;
    }
    let mut t_min = 0.0_f32;
    let mut t_max = f32::INFINITY;
    let o = ray.origin.to_array();
    let d = dir.to_array();
    for i in 0..3 {
        if d[i].abs() <= NORMAL_EPSILON {
            if o[i] < aabb.min[i] || o[i] > aabb.max[i] {
                return None;
            }
        } else {
            let inv = 1.0 / d[i];
            let mut t1 = (aabb.min[i] - o[i]) * inv;
            let mut t2 = (aabb.max[i] - o[i]) * inv;
            if t1 > t2 {
                std::mem::swap(&mut t1, &mut t2);
            }
            t_min = t_min.max(t1);
            t_max = t_max.min(t2);
            if t_min > t_max {
                return None;
            }
        }
    }
    Some(t_min)
}

// --- 4.3.2 Oriented Bounding Box (OBB) with 15-axis SAT ---

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Obb {
    pub center: [f32; 3],
    pub half_extents: [f32; 3],
    pub rotation_xyzw: [f32; 4],
}

impl Obb {
    pub fn new(center: Vec3, half_extents: Vec3, rotation: Quat) -> Self {
        Self {
            center: center.to_array(),
            half_extents: half_extents.abs().to_array(),
            rotation_xyzw: safe_normalize_quat(rotation).to_array(),
        }
    }

    pub fn axes(&self) -> [Vec3; 3] {
        let q = safe_normalize_quat(Quat::from_array(self.rotation_xyzw));
        [q * Vec3::X, q * Vec3::Y, q * Vec3::Z]
    }

    pub fn contains_point(&self, point: Vec3) -> bool {
        let c = Vec3::from_array(self.center);
        let d = point - c;
        let axes = self.axes();
        for i in 0..3 {
            let proj = d.dot(axes[i]).abs();
            if proj > self.half_extents[i] + NORMAL_EPSILON {
                return false;
            }
        }
        true
    }

    pub fn to_aabb(&self) -> Aabb {
        let c = Vec3::from_array(self.center);
        let axes = self.axes();
        let he = self.half_extents;
        let ex = axes[0].abs() * he[0] + axes[1].abs() * he[1] + axes[2].abs() * he[2];
        aabb_from_center_half_extents(c, ex)
    }

    /// 15-axis Separating Axis Theorem (SAT) overlap test between two OBBs.
    pub fn intersects_obb(&self, other: &Self) -> bool {
        let a_axes = self.axes();
        let b_axes = other.axes();
        let a_e = self.half_extents;
        let b_e = other.half_extents;

        let mut r = [[0.0_f32; 3]; 3];
        let mut abs_r = [[0.0_f32; 3]; 3];
        for i in 0..3 {
            for j in 0..3 {
                r[i][j] = a_axes[i].dot(b_axes[j]);
                abs_r[i][j] = r[i][j].abs() + 1e-5;
            }
        }

        let t_world = Vec3::from_array(other.center) - Vec3::from_array(self.center);
        let t = [
            t_world.dot(a_axes[0]),
            t_world.dot(a_axes[1]),
            t_world.dot(a_axes[2]),
        ];

        // Axes L = A0, A1, A2
        for i in 0..3 {
            let ra = a_e[i];
            let rb = b_e[0] * abs_r[i][0] + b_e[1] * abs_r[i][1] + b_e[2] * abs_r[i][2];
            if t[i].abs() > ra + rb {
                return false;
            }
        }

        // Axes L = B0, B1, B2
        for j in 0..3 {
            let ra = a_e[0] * abs_r[0][j] + a_e[1] * abs_r[1][j] + a_e[2] * abs_r[2][j];
            let rb = b_e[j];
            let proj = (t[0] * r[0][j] + t[1] * r[1][j] + t[2] * r[2][j]).abs();
            if proj > ra + rb {
                return false;
            }
        }

        // Cross-product axes L = Ai × Bj (9 axes)
        let cross_checks = [
            (
                (t[2] * r[1][0] - t[1] * r[2][0]).abs(),
                a_e[1] * abs_r[2][0] + a_e[2] * abs_r[1][0],
                b_e[1] * abs_r[0][2] + b_e[2] * abs_r[0][1],
            ),
            (
                (t[2] * r[1][1] - t[1] * r[2][1]).abs(),
                a_e[1] * abs_r[2][1] + a_e[2] * abs_r[1][1],
                b_e[0] * abs_r[0][2] + b_e[2] * abs_r[0][0],
            ),
            (
                (t[2] * r[1][2] - t[1] * r[2][2]).abs(),
                a_e[1] * abs_r[2][2] + a_e[2] * abs_r[1][2],
                b_e[0] * abs_r[0][1] + b_e[1] * abs_r[0][0],
            ),
            (
                (t[0] * r[2][0] - t[2] * r[0][0]).abs(),
                a_e[0] * abs_r[2][0] + a_e[2] * abs_r[0][0],
                b_e[1] * abs_r[1][2] + b_e[2] * abs_r[1][1],
            ),
            (
                (t[0] * r[2][1] - t[2] * r[0][1]).abs(),
                a_e[0] * abs_r[2][1] + a_e[2] * abs_r[0][1],
                b_e[0] * abs_r[1][2] + b_e[2] * abs_r[1][0],
            ),
            (
                (t[0] * r[2][2] - t[2] * r[0][2]).abs(),
                a_e[0] * abs_r[2][2] + a_e[2] * abs_r[0][2],
                b_e[0] * abs_r[1][1] + b_e[1] * abs_r[1][0],
            ),
            (
                (t[1] * r[0][0] - t[0] * r[1][0]).abs(),
                a_e[0] * abs_r[1][0] + a_e[1] * abs_r[0][0],
                b_e[1] * abs_r[2][2] + b_e[2] * abs_r[2][1],
            ),
            (
                (t[1] * r[0][1] - t[0] * r[1][1]).abs(),
                a_e[0] * abs_r[1][1] + a_e[1] * abs_r[0][1],
                b_e[0] * abs_r[2][2] + b_e[2] * abs_r[2][0],
            ),
            (
                (t[1] * r[0][2] - t[0] * r[1][2]).abs(),
                a_e[0] * abs_r[1][2] + a_e[1] * abs_r[0][2],
                b_e[0] * abs_r[2][1] + b_e[1] * abs_r[2][0],
            ),
        ];

        cross_checks.iter().all(|(proj, ra, rb)| *proj <= *ra + *rb)
    }
}

// --- 4.3.3 Bounding Sphere ---

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct BoundingSphere {
    pub center: [f32; 3],
    pub radius: f32,
}

impl BoundingSphere {
    pub fn new(center: Vec3, radius: f32) -> Self {
        Self {
            center: center.to_array(),
            radius: radius.max(0.0),
        }
    }

    pub fn from_aabb(aabb: &Aabb) -> Self {
        let c = aabb.center();
        let r = aabb.extents().length() * 0.5;
        Self::new(c, r)
    }

    pub fn from_points(points: &[[f32; 3]]) -> Option<Self> {
        let aabb = Aabb::from_points(points)?;
        let c = aabb.center();
        let max_sq = points
            .iter()
            .map(|p| Vec3::from_array(*p).distance_squared(c))
            .fold(0.0_f32, f32::max);
        Some(Self::new(c, max_sq.sqrt()))
    }

    pub fn contains_point(&self, point: Vec3) -> bool {
        Vec3::from_array(self.center).distance_squared(point) <= self.radius * self.radius
    }

    pub fn intersects_sphere(&self, other: &Self) -> bool {
        let r_sum = self.radius + other.radius;
        Vec3::from_array(self.center).distance_squared(Vec3::from_array(other.center))
            <= r_sum * r_sum
    }

    pub fn intersects_aabb(&self, aabb: &Aabb) -> bool {
        let c = Vec3::from_array(self.center);
        let closest = Vec3::new(
            c.x.clamp(aabb.min[0], aabb.max[0]),
            c.y.clamp(aabb.min[1], aabb.max[1]),
            c.z.clamp(aabb.min[2], aabb.max[2]),
        );
        closest.distance_squared(c) <= self.radius * self.radius
    }

    pub fn intersects_ray(&self, ray: &Ray) -> Option<f32> {
        let dir = safe_normalize_vec3(ray.direction);
        if dir == Vec3::ZERO {
            return None;
        }
        let oc = ray.origin - Vec3::from_array(self.center);
        let b = oc.dot(dir);
        let c = oc.length_squared() - self.radius * self.radius;
        let disc = b * b - c;
        if disc < 0.0 {
            return None;
        }
        let sqrt_d = disc.sqrt();
        let t0 = -b - sqrt_d;
        let t1 = -b + sqrt_d;
        if t0 >= 0.0 {
            Some(t0)
        } else if t1 >= 0.0 {
            Some(t1)
        } else {
            None
        }
    }
}

// --- 4.3.4 Ray-Plane & 4.3.5 Ray-Triangle Intersections ---

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct RayHit {
    pub t: f32,
    pub point: Vec3,
    pub normal: Vec3,
}

/// Intersects a ray with an infinite plane `(plane_origin, plane_normal)` returning hit distance `t >= 0`.
pub fn ray_intersect_plane(ray: &Ray, plane_origin: Vec3, plane_normal: Vec3) -> Option<RayHit> {
    let n = safe_normalize_vec3(plane_normal);
    let d = safe_normalize_vec3(ray.direction);
    if n == Vec3::ZERO || d == Vec3::ZERO {
        return None;
    }
    let denom = d.dot(n);
    if denom.abs() <= NORMAL_EPSILON {
        return None;
    }
    let t = (plane_origin - ray.origin).dot(n) / denom;
    if t < 0.0 {
        return None;
    }
    let point = ray.origin + d * t;
    let normal = if denom < 0.0 { n } else { -n };
    Some(RayHit { t, point, normal })
}

/// Möller-Trumbore ray-triangle intersection returning distance `t`, world hit point, and unit normal.
pub fn ray_intersect_triangle(ray: &Ray, v0: Vec3, v1: Vec3, v2: Vec3) -> Option<RayHit> {
    let t = ray.intersect_triangle(v0, v1, v2)?;
    let d = safe_normalize_vec3(ray.direction);
    let point = ray.origin + d * t;
    let raw_n = (v1 - v0).cross(v2 - v0);
    let n = safe_normalize_vec3(raw_n);
    let normal = if n.dot(d) < 0.0 { n } else { -n };
    Some(RayHit { t, point, normal })
}

// --- 4.3.6 Ground-Height Query ---

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct GroundHeightSample {
    pub hit: bool,
    pub height_y: f32,
    pub normal: [f32; 3],
}

/// Casts a vertical `-Y` probe ray onto a triangle mesh to find the highest ground surface at `(x, z)`.
pub fn query_ground_height_triangles(
    x: f32,
    z: f32,
    positions: &[[f32; 3]],
    indices: &[u32],
    max_probe_y: f32,
) -> GroundHeightSample {
    let ray = Ray {
        origin: Vec3::new(x, max_probe_y, z),
        direction: Vec3::NEG_Y,
    };
    let mut best_y = f32::NEG_INFINITY;
    let mut best_n = Vec3::Y;
    let mut found = false;

    for tri in indices.as_chunks::<3>().0 {
        let Some(p0) = positions.get(tri[0] as usize) else {
            continue;
        };
        let Some(p1) = positions.get(tri[1] as usize) else {
            continue;
        };
        let Some(p2) = positions.get(tri[2] as usize) else {
            continue;
        };
        let v0 = Vec3::from_array(*p0);
        let v1 = Vec3::from_array(*p1);
        let v2 = Vec3::from_array(*p2);
        if let Some(hit) = ray_intersect_triangle(&ray, v0, v1, v2) {
            if hit.point.y > best_y {
                best_y = hit.point.y;
                best_n = if hit.normal.y >= 0.0 {
                    hit.normal
                } else {
                    -hit.normal
                };
                found = true;
            }
        }
    }

    if found {
        GroundHeightSample {
            hit: true,
            height_y: best_y,
            normal: best_n.to_array(),
        }
    } else {
        GroundHeightSample {
            hit: false,
            height_y: 0.0,
            normal: [0.0, 1.0, 0.0],
        }
    }
}

// --- 4.3.7 Frustum Tests ---

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct FrustumPlane {
    pub normal: Vec3,
    pub d: f32,
}

impl FrustumPlane {
    fn from_vec4(v: Vec4) -> Self {
        let raw_n = Vec3::new(v.x, v.y, v.z);
        let len = raw_n.length();
        if len <= NORMAL_EPSILON {
            Self {
                normal: Vec3::ZERO,
                d: 0.0,
            }
        } else {
            Self {
                normal: raw_n / len,
                d: v.w / len,
            }
        }
    }

    pub fn signed_distance(&self, point: Vec3) -> f32 {
        self.normal.dot(point) + self.d
    }
}

/// Six-plane view frustum extracted via Gribb-Hartmann from a view-projection matrix.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ViewFrustum {
    pub planes: [FrustumPlane; 6],
}

impl ViewFrustum {
    pub fn from_view_proj(vp: Mat4) -> Self {
        let r0 = vp.row(0);
        let r1 = vp.row(1);
        let r2 = vp.row(2);
        let r3 = vp.row(3);
        Self {
            planes: [
                FrustumPlane::from_vec4(r3 + r0), // Left
                FrustumPlane::from_vec4(r3 - r0), // Right
                FrustumPlane::from_vec4(r3 + r1), // Bottom
                FrustumPlane::from_vec4(r3 - r1), // Top
                FrustumPlane::from_vec4(r3 + r2), // Near (GL [-1, 1] / conservative)
                FrustumPlane::from_vec4(r3 - r2), // Far
            ],
        }
    }

    pub fn contains_point(&self, point: Vec3) -> bool {
        self.planes
            .iter()
            .all(|p| p.signed_distance(point) >= -NORMAL_EPSILON)
    }

    pub fn intersects_sphere(&self, sphere: &BoundingSphere) -> bool {
        let c = Vec3::from_array(sphere.center);
        self.planes
            .iter()
            .all(|p| p.signed_distance(c) >= -sphere.radius)
    }

    pub fn intersects_aabb(&self, aabb: &Aabb) -> bool {
        for plane in &self.planes {
            let positive = Vec3::new(
                if plane.normal.x >= 0.0 {
                    aabb.max[0]
                } else {
                    aabb.min[0]
                },
                if plane.normal.y >= 0.0 {
                    aabb.max[1]
                } else {
                    aabb.min[1]
                },
                if plane.normal.z >= 0.0 {
                    aabb.max[2]
                } else {
                    aabb.min[2]
                },
            );
            if plane.signed_distance(positive) < 0.0 {
                return false;
            }
        }
        true
    }
}

// --- 4.3.8 Object Overlap Tests ---

/// Returns deterministic sorted pairs of overlapping object IDs using AABB tests.
pub fn find_overlapping_aabb_pairs(items: &[(String, Aabb)]) -> Vec<(String, String)> {
    let mut pairs = Vec::new();
    for i in 0..items.len() {
        for j in (i + 1)..items.len() {
            if items[i].1.intersects(&items[j].1) {
                let mut a = items[i].0.clone();
                let mut b = items[j].0.clone();
                if a > b {
                    std::mem::swap(&mut a, &mut b);
                }
                pairs.push((a, b));
            }
        }
    }
    pairs.sort();
    pairs
}

// --- 4.3.9 Deterministic Spatial Hash Grid Index Prototype ---

/// Lightweight, deterministic uniform 3D spatial hash grid for broad-phase mobile queries.
#[derive(Debug, Clone)]
pub struct SpatialHashGrid {
    cell_size_m: f32,
    entries: BTreeMap<String, Aabb>,
    cells: BTreeMap<(i32, i32, i32), BTreeSet<String>>,
}

impl SpatialHashGrid {
    pub fn new(cell_size_m: f32) -> Self {
        Self {
            cell_size_m: cell_size_m.max(0.25),
            entries: BTreeMap::new(),
            cells: BTreeMap::new(),
        }
    }

    fn cell_coord(&self, v: f32) -> i32 {
        (v / self.cell_size_m).floor() as i32
    }

    fn cell_range(&self, aabb: &Aabb) -> ((i32, i32), (i32, i32), (i32, i32)) {
        (
            (self.cell_coord(aabb.min[0]), self.cell_coord(aabb.max[0])),
            (self.cell_coord(aabb.min[1]), self.cell_coord(aabb.max[1])),
            (self.cell_coord(aabb.min[2]), self.cell_coord(aabb.max[2])),
        )
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    pub fn insert(&mut self, object_id: impl Into<String>, aabb: Aabb) {
        let id = object_id.into();
        self.remove(&id);
        let ((x0, x1), (y0, y1), (z0, z1)) = self.cell_range(&aabb);
        for x in x0..=x1 {
            for y in y0..=y1 {
                for z in z0..=z1 {
                    self.cells.entry((x, y, z)).or_default().insert(id.clone());
                }
            }
        }
        self.entries.insert(id, aabb);
    }

    pub fn remove(&mut self, object_id: &str) -> bool {
        let Some(old) = self.entries.remove(object_id) else {
            return false;
        };
        let ((x0, x1), (y0, y1), (z0, z1)) = self.cell_range(&old);
        for x in x0..=x1 {
            for y in y0..=y1 {
                for z in z0..=z1 {
                    if let Some(bucket) = self.cells.get_mut(&(x, y, z)) {
                        bucket.remove(object_id);
                        if bucket.is_empty() {
                            self.cells.remove(&(x, y, z));
                        }
                    }
                }
            }
        }
        true
    }

    pub fn clear(&mut self) {
        self.entries.clear();
        self.cells.clear();
    }

    pub fn query_aabb(&self, region: &Aabb) -> Vec<String> {
        let ((x0, x1), (y0, y1), (z0, z1)) = self.cell_range(region);
        let mut hits = BTreeSet::new();
        for x in x0..=x1 {
            for y in y0..=y1 {
                for z in z0..=z1 {
                    if let Some(bucket) = self.cells.get(&(x, y, z)) {
                        for id in bucket {
                            if let Some(bounds) = self.entries.get(id) {
                                if bounds.intersects(region) {
                                    hits.insert(id.clone());
                                }
                            }
                        }
                    }
                }
            }
        }
        hits.into_iter().collect()
    }

    pub fn query_sphere(&self, sphere: &BoundingSphere) -> Vec<String> {
        let r = Vec3::splat(sphere.radius);
        let box_region = aabb_from_center_half_extents(Vec3::from_array(sphere.center), r);
        self.query_aabb(&box_region)
            .into_iter()
            .filter(|id| {
                self.entries
                    .get(id)
                    .map(|b| sphere.intersects_aabb(b))
                    .unwrap_or(false)
            })
            .collect()
    }

    pub fn query_ray(&self, ray: &Ray) -> Vec<(String, f32)> {
        let mut out: Vec<(String, f32)> = self
            .entries
            .iter()
            .filter_map(|(id, aabb)| ray_intersect_aabb(ray, aabb).map(|t| (id.clone(), t)))
            .collect();
        out.sort_by(|a, b| a.1.total_cmp(&b.1).then_with(|| a.0.cmp(&b.0)));
        out
    }

    pub fn cell_count(&self) -> usize {
        self.cells.len()
    }
}

/// Machine-readable Phase 4.3 Spatial Queries capability contract surfaced via FFI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SpatialQueriesSpec {
    pub bounding_volumes: Vec<String>,
    pub intersection_tests: Vec<String>,
    pub frustum_model: String,
    pub spatial_index: String,
    pub determinism_guarantee: String,
}

impl SpatialQueriesSpec {
    pub fn v1() -> Self {
        Self {
            bounding_volumes: vec![
                "Aabb (merge, expand, contains, surface_area, slab ray test)".into(),
                "Obb (15-axis Separating Axis Theorem overlap & containment)".into(),
                "BoundingSphere (from points/AABB, sphere/AABB/ray overlap)".into(),
            ],
            intersection_tests: vec![
                "ray_intersect_plane".into(),
                "ray_intersect_triangle (Moller-Trumbore)".into(),
                "query_ground_height_triangles".into(),
                "find_overlapping_aabb_pairs".into(),
            ],
            frustum_model: "ViewFrustum (6-plane Gribb-Hartmann extraction, point/sphere/AABB tests)".into(),
            spatial_index: "SpatialHashGrid (deterministic BTreeMap/BTreeSet uniform 3D cell grid)".into(),
            determinism_guarantee: "Sorted BTreeMap/BTreeSet keys & total_cmp ray hit ordering ensure identical results across platforms.".into(),
        }
    }
}
