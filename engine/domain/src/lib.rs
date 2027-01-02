//! The innermost layer: what LOKARA's world is made of.
//!
//! Units everywhere: metres, radians, seconds, Y up, right-handed (as in glTF).
//! Nothing here reads a file, asks the time or knows that a GPU exists.

pub mod camera;
pub mod camera_path;
pub mod film;
pub mod frame_rate;
pub mod frame_stats;
pub mod ground;
pub mod quality;
pub mod scene;
pub mod weather;
