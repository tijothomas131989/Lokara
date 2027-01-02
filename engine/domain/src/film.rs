//! A stretch of film: what it looks like as a video, and how it is cut into
//! pieces that can be drawn, kept and replaced one by one.

use crate::camera_path::CameraPath;
use crate::frame_rate::FrameRate;
use crate::ground::HeightGrid;
use crate::weather::Moment;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct VideoFormat {
    pub width: u32,
    pub height: u32,
    pub rate: FrameRate,
    pub bits_per_second: u32,
}

impl VideoFormat {
    /// Enough for a clean picture: about 0.2 bits for every point of every frame.
    pub fn new(width: u32, height: u32, rate: FrameRate) -> Option<Self> {
        // Video stores colour for 2 x 2 points together, so sides are even.
        let side = |s: u32| (64..=4096).contains(&s) && s.is_multiple_of(2);
        if !side(width) || !side(height) {
            return None;
        }
        let points = f64::from(width) * f64::from(height) * rate.frames_per_second();
        let bits_per_second = (points * 0.2).clamp(1e6, 1e8) as u32;
        Some(Self { width, height, rate, bits_per_second })
    }
}

/// Frames that are drawn and stored together.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Piece {
    pub first_frame: u32,
    pub frames: u32,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Shot {
    pub format: VideoFormat,
    pub frames: u32,
    pub path: CameraPath,
    /// Passes averaged into every frame.
    pub samples: u32,
    /// The part of a frame's time the camera sees: 0.5 is the usual film look,
    /// 0 has no motion blur. Brightness comes from the camera's own shutter.
    pub blur: f32,
}

/// Six hours at 24 frames a second.
pub const MAX_FRAMES: u32 = 6 * 3600 * 24;
pub const PIECE_SECONDS: f64 = 2.0;

impl Shot {
    pub fn check(&self) -> Result<(), &'static str> {
        if !(1..=MAX_FRAMES).contains(&self.frames) {
            return Err("A film needs at least one frame and at most six hours.");
        }
        if !(1..=crate::quality::MAX_SAMPLES).contains(&self.samples) {
            return Err("Use 1 to 256 samples.");
        }
        if !(0.0..=1.0).contains(&self.blur) {
            return Err("Motion blur lies between none and a whole frame.");
        }
        Ok(())
    }

    /// Every piece but the last has the same length, so changing the end of a
    /// shot leaves the pieces before it as they are.
    pub fn pieces(&self) -> impl ExactSizeIterator<Item = Piece> + '_ {
        let length = (self.format.rate.frames_in(PIECE_SECONDS) as u32).max(1);
        (0..self.frames.div_ceil(length)).map(move |i| Piece {
            first_frame: i * length,
            frames: length.min(self.frames - i * length),
        })
    }

    /// The world when the shutter opens and when it closes. Its clock starts
    /// with the shot.
    pub fn exposure(&self, frame: u32, ground: Option<&HeightGrid>) -> [Moment; 2] {
        [0.0, f64::from(self.blur)].map(|within| {
            let t = self.format.rate.frame_seconds(u64::from(frame), within);
            Moment { camera: self.path.at(t as f32, ground), seconds: t }
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::camera::Camera;
    use crate::camera_path::CameraKey;
    use glam::Vec3;

    fn shot(frames: u32) -> Shot {
        let key = |seconds, x| CameraKey {
            seconds,
            camera: Camera::daylight(Vec3::new(x, 1.0, 5.0), Vec3::ZERO),
        };
        Shot {
            format: VideoFormat::new(1280, 720, FrameRate::FPS_24).unwrap(),
            frames,
            path: CameraPath::new(vec![key(0.0, 0.0), key(10.0, 3.0)]).unwrap(),
            samples: 16,
            blur: 0.5,
        }
    }

    #[test]
    fn pieces_cover_every_frame_once() {
        for frames in [1, 47, 48, 49, 240, 1001] {
            let mut next = 0;
            for p in shot(frames).pieces() {
                assert_eq!(p.first_frame, next);
                assert!((1..=48).contains(&p.frames));
                next += p.frames;
            }
            assert_eq!(next, frames);
        }
        assert_eq!(shot(240).pieces().len(), 5);
    }

    #[test]
    fn the_shutter_follows_the_camera() {
        let s = shot(240);
        let [open, close] = s.exposure(100, None);
        let next = s.exposure(101, None)[0];
        let x = |m: Moment| m.camera.eye.x;
        assert!(x(open) < x(close) && x(close) < x(next));
        assert!(open.seconds < close.seconds && close.seconds < next.seconds);
        let still = Shot { blur: 0.0, ..s };
        let [open, close] = still.exposure(100, None);
        assert_eq!(open, close);
    }

    #[test]
    fn nonsense_is_refused() {
        assert!(shot(240).check().is_ok());
        assert!(shot(0).check().is_err());
        assert!(Shot { samples: 0, ..shot(9) }.check().is_err());
        assert!(Shot { blur: f32::NAN, ..shot(9) }.check().is_err());
        assert!(VideoFormat::new(1281, 720, FrameRate::FPS_24).is_none());
        assert!(VideoFormat::new(0, 720, FrameRate::FPS_24).is_none());
    }
}
