//! A camera with real lens settings, and the orbit control that moves it.

use crate::ground::HeightGrid;
use core::f32::consts::{PI, TAU};
use glam::{Vec2, Vec3};

/// Full-frame sensor height in millimetres. Focal lengths are quoted for it.
pub const SENSOR_HEIGHT_MM: f32 = 24.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Camera {
    pub eye: Vec3,
    pub target: Vec3,
    pub focal_length_mm: f32,
    /// f-number, for example 8.0 for f/8.
    pub aperture: f32,
    pub shutter_seconds: f32,
    pub iso: f32,
    pub focus_distance_m: f32,
}

impl Camera {
    /// Correct exposure for full sunlight ("sunny 16").
    pub fn daylight(eye: Vec3, target: Vec3) -> Self {
        Self {
            eye,
            target,
            focal_length_mm: 28.0,
            aperture: 16.0,
            shutter_seconds: 1.0 / 125.0,
            iso: 150.0,
            focus_distance_m: eye.distance(target).max(0.1),
        }
    }

    /// Lifts the eye when it would be in the ground.
    pub fn keep_above(&mut self, ground: &HeightGrid) {
        let lowest = ground.at(Vec2::new(self.eye.x, self.eye.z)) + EYE_CLEARANCE_M;
        self.eye.y = self.eye.y.max(lowest);
    }

    pub fn is_valid(&self) -> bool {
        self.eye.is_finite()
            && self.target.is_finite()
            && self.eye.distance_squared(self.target) > 1e-6
            && (8.0..=800.0).contains(&self.focal_length_mm)
            && (0.5..=64.0).contains(&self.aperture)
            && (1.0 / 25_000.0..=60.0).contains(&self.shutter_seconds)
            && (10.0..=204_800.0).contains(&self.iso)
            && (0.01..=100_000.0).contains(&self.focus_distance_m)
    }
}

/// Turn, zoom and slide around a point. Inputs are shares of the view's
/// height, so the feel is the same on every screen size.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Orbit {
    target: Vec3,
    /// How far the target floats above the ground, kept while sliding.
    target_clearance: f32,
    yaw: f32,
    pitch: f32,
    distance: f32,
    limits: OrbitLimits,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct OrbitLimits {
    pub min_distance: f32,
    pub max_distance: f32,
    /// The point of interest stays inside this radius of the scene centre.
    pub max_target_radius: f32,
}

/// The eye never comes closer to the ground than this.
const EYE_CLEARANCE_M: f32 = 0.4;
const MIN_PITCH: f32 = -0.15;
const MAX_PITCH: f32 = 1.5;

impl Orbit {
    pub fn looking_at(camera: &Camera, limits: OrbitLimits, ground: Option<&HeightGrid>) -> Self {
        let offset = camera.eye - camera.target;
        let distance = offset.length().clamp(limits.min_distance, limits.max_distance);
        let direction = offset.normalize_or(Vec3::Z);
        Self {
            target: camera.target,
            target_clearance: ground.map_or(0.0, |g| {
                camera.target.y - g.at(Vec2::new(camera.target.x, camera.target.z))
            }),
            yaw: libm::atan2f(direction.x, direction.z),
            pitch: libm::asinf(direction.y.clamp(-1.0, 1.0)).clamp(MIN_PITCH, MAX_PITCH),
            distance,
            limits,
        }
    }

    pub fn turn(&mut self, dx: f32, dy: f32) {
        if !(dx.is_finite() && dy.is_finite()) {
            return;
        }
        self.yaw = libm::fmodf(self.yaw - dx * PI, TAU);
        self.pitch = (self.pitch + dy * PI).clamp(MIN_PITCH, MAX_PITCH);
    }

    /// `factor` above 1 moves closer, as with a two-finger spread.
    pub fn zoom(&mut self, factor: f32) {
        if factor.is_finite() && factor > 0.0 {
            self.distance =
                (self.distance / factor).clamp(self.limits.min_distance, self.limits.max_distance);
        }
    }

    /// Slide along the ground, in the direction the fingers move.
    pub fn slide(&mut self, dx: f32, dy: f32, ground: Option<&HeightGrid>) {
        if !(dx.is_finite() && dy.is_finite()) {
            return;
        }
        let (sin, cos) = (libm::sinf(self.yaw), libm::cosf(self.yaw));
        let right = Vec3::new(cos, 0.0, -sin);
        let forward = Vec3::new(-sin, 0.0, -cos);
        let mut target = self.target + (forward * dy - right * dx) * self.distance;
        let radius = libm::hypotf(target.x, target.z);
        if radius > self.limits.max_target_radius {
            let back = self.limits.max_target_radius / radius;
            target.x *= back;
            target.z *= back;
        }
        if let Some(g) = ground {
            target.y = g.at(Vec2::new(target.x, target.z)) + self.target_clearance;
        }
        self.target = target;
    }

    pub fn target(&self) -> Vec3 {
        self.target
    }

    /// The camera for this view, keeping the lens of `lens` and staying
    /// above the ground.
    pub fn apply_to(&self, lens: &Camera, ground: Option<&HeightGrid>) -> Camera {
        let (sin_p, cos_p) = (libm::sinf(self.pitch), libm::cosf(self.pitch));
        let offset = Vec3::new(libm::sinf(self.yaw) * cos_p, sin_p, libm::cosf(self.yaw) * cos_p);
        let eye = self.target + offset * self.distance;
        let mut camera = Camera { eye, target: self.target, ..*lens };
        if let Some(g) = ground {
            camera.keep_above(g);
        }
        camera.focus_distance_m = camera.eye.distance(camera.target).max(0.1);
        camera
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn orbit() -> (Orbit, Camera) {
        let c = Camera::daylight(Vec3::new(3.0, 4.0, 5.0), Vec3::new(0.0, 1.0, 0.0));
        let limits = OrbitLimits { min_distance: 1.0, max_distance: 50.0, max_target_radius: 20.0 };
        (Orbit::looking_at(&c, limits, None), c)
    }

    #[test]
    fn starts_exactly_where_the_camera_was() {
        let (o, c) = orbit();
        assert!(o.apply_to(&c, None).eye.distance(c.eye) < 1e-4);
    }

    #[test]
    fn never_turns_upside_down_or_leaves_its_limits() {
        let (mut o, c) = orbit();
        for _ in 0..100 {
            o.turn(0.4, 0.9);
            o.zoom(0.5);
            o.slide(0.8, 0.8, None);
        }
        let v = o.apply_to(&c, None);
        assert!(v.is_valid());
        assert!(v.eye.distance(v.target) <= 50.001);
        assert!(libm::hypotf(v.target.x, v.target.z) <= 20.001);
        assert!(v.eye.y > v.target.y);
    }

    #[test]
    fn hills_lift_the_camera_and_what_it_looks_at() {
        let hill = HeightGrid::sample(60.0, 61, |p| p.length() * 0.8).unwrap();
        let (_, c) = orbit();
        let limits = OrbitLimits { min_distance: 1.0, max_distance: 50.0, max_target_radius: 20.0 };
        let mut o = Orbit::looking_at(&c, limits, Some(&hill));
        o.turn(0.0, -2.0);
        o.zoom(0.1);
        let v = o.apply_to(&c, Some(&hill));
        assert!(v.eye.y >= hill.at(Vec2::new(v.eye.x, v.eye.z)) + 0.39);
        o.slide(0.0, 0.3, Some(&hill));
        let t = o.target();
        assert!((t.y - hill.at(Vec2::new(t.x, t.z)) - 1.0).abs() < 0.02);
    }

    #[test]
    fn broken_input_changes_nothing() {
        let (mut o, _) = orbit();
        let before = o;
        o.turn(f32::NAN, 0.0);
        o.zoom(0.0);
        o.zoom(f32::INFINITY);
        o.slide(f32::INFINITY, 0.0, None);
        assert_eq!(o, before);
    }

    #[test]
    fn impossible_lenses_are_refused() {
        let (_, mut c) = orbit();
        assert!(c.is_valid());
        c.focal_length_mm = 0.0;
        assert!(!c.is_valid());
        c.focal_length_mm = 35.0;
        c.target = c.eye;
        assert!(!c.is_valid());
    }
}
