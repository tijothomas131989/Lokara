//! A camera move: a few key views that the camera glides through.

use crate::camera::Camera;
use crate::ground::HeightGrid;
use glam::Vec3;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CameraKey {
    pub seconds: f32,
    pub camera: Camera,
}

/// At least one key, in order of time, every camera possible. Starts and ends
/// at rest, as a camera operator would.
#[derive(Clone, Debug, PartialEq)]
pub struct CameraPath {
    keys: Vec<CameraKey>,
}

impl CameraPath {
    pub fn new(keys: Vec<CameraKey>) -> Option<Self> {
        let usable = !keys.is_empty()
            && keys.iter().all(|k| k.seconds.is_finite() && k.camera.is_valid())
            && keys.windows(2).all(|k| k[1].seconds - k[0].seconds >= 0.01);
        usable.then_some(Self { keys })
    }

    pub fn keys(&self) -> &[CameraKey] {
        &self.keys
    }

    /// The view at a moment; before the first and after the last key it rests.
    /// Given the ground, the camera stays above it between the keys too.
    pub fn at(&self, seconds: f32, ground: Option<&HeightGrid>) -> Camera {
        let next = self.keys.partition_point(|k| k.seconds <= seconds);
        let mut camera = if next == 0 {
            self.keys[0].camera
        } else if next == self.keys.len() {
            self.keys[next - 1].camera
        } else {
            self.between(next - 1, seconds)
        };
        if let Some(g) = ground {
            camera.keep_above(g);
        }
        camera
    }

    fn between(&self, i: usize, seconds: f32) -> Camera {
        let (a, b) = (&self.keys[i], &self.keys[i + 1]);
        let length = b.seconds - a.seconds;
        let t = ((seconds - a.seconds) / length).clamp(0.0, 1.0);
        let place = |of: fn(&Camera) -> Vec3| {
            let (from, to) = (of(&a.camera), of(&b.camera));
            // A cubic curve through the keys: no jerk when passing one.
            let (v0, v1) = (self.speed(i, of) * length, self.speed(i + 1, of) * length);
            let (t2, t3) = (t * t, t * t * t);
            from * (2.0 * t3 - 3.0 * t2 + 1.0)
                + v0 * (t3 - 2.0 * t2 + t)
                + to * (3.0 * t2 - 2.0 * t3)
                + v1 * (t3 - t2)
        };
        // Lens settings have no direction to overshoot in: eased, always between.
        let eased = t * t * (3.0 - 2.0 * t);
        let lens = |of: fn(&Camera) -> f32| {
            let (from, to) = (of(&a.camera), of(&b.camera));
            from + (to - from) * eased
        };
        Camera {
            eye: place(|c| c.eye),
            target: place(|c| c.target),
            focal_length_mm: lens(|c| c.focal_length_mm),
            aperture: lens(|c| c.aperture),
            shutter_seconds: lens(|c| c.shutter_seconds),
            iso: lens(|c| c.iso),
            focus_distance_m: lens(|c| c.focus_distance_m),
        }
    }

    fn speed(&self, i: usize, of: fn(&Camera) -> Vec3) -> Vec3 {
        if i == 0 || i + 1 == self.keys.len() {
            return Vec3::ZERO;
        }
        let (before, after) = (&self.keys[i - 1], &self.keys[i + 1]);
        (of(&after.camera) - of(&before.camera)) / (after.seconds - before.seconds)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use glam::Vec2;

    fn key(seconds: f32, x: f32) -> CameraKey {
        let eye = Vec3::new(x, 2.0, 5.0);
        CameraKey { seconds, camera: Camera::daylight(eye, Vec3::ZERO) }
    }

    fn path() -> CameraPath {
        CameraPath::new(vec![key(0.0, 0.0), key(2.0, 4.0), key(5.0, 6.0)]).unwrap()
    }

    #[test]
    fn goes_through_every_key_and_rests_outside() {
        let p = path();
        for k in p.keys() {
            assert!(p.at(k.seconds, None).eye.distance(k.camera.eye) < 1e-4);
        }
        assert_eq!(p.at(-3.0, None), p.keys()[0].camera);
        assert_eq!(p.at(99.0, None), p.keys()[2].camera);
    }

    #[test]
    fn moves_smoothly() {
        let p = path();
        let step = 1.0 / 240.0;
        let mut before = 0.0f32;
        for i in 1..1200 {
            let t = i as f32 * step;
            let speed = p.at(t, None).eye.distance(p.at(t - step, None).eye) / step;
            assert!((speed - before).abs() < 0.1, "jerk at {t}: {before} to {speed}");
            before = speed;
        }
        assert!(before < 0.1, "does not come to rest");
    }

    #[test]
    fn stays_above_a_hill_between_its_keys() {
        let hill = HeightGrid::sample(20.0, 81, |p| 6.0 - p.distance(Vec2::new(2.0, 5.0))).unwrap();
        let p = path();
        for i in 0..100 {
            let eye = p.at(i as f32 * 0.05, Some(&hill)).eye;
            assert!(eye.y >= hill.at(Vec2::new(eye.x, eye.z)) + 0.39);
        }
    }

    #[test]
    fn impossible_paths_are_refused() {
        assert!(CameraPath::new(vec![]).is_none());
        assert!(CameraPath::new(vec![key(1.0, 0.0), key(1.0, 1.0)]).is_none());
        assert!(CameraPath::new(vec![key(2.0, 0.0), key(1.0, 1.0)]).is_none());
        assert!(CameraPath::new(vec![key(f32::NAN, 0.0)]).is_none());
    }
}
