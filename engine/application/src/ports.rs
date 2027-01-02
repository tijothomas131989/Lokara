//! What the application needs from the outside. Adapters implement these.

use core::fmt;
use core::num::NonZeroUsize;
use lokara_domain::camera::Camera;
use lokara_domain::quality::ViewSettings;
use lokara_domain::scene::Scene;

/// A place on the screen to draw into. The number is the platform's own window
/// handle; only the renderer adapter gives it a meaning.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Surface {
    pub handle: NonZeroUsize,
    pub width: u32,
    pub height: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PictureOrder {
    pub width: u32,
    pub height: u32,
    pub samples: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Picture {
    pub width: u32,
    pub height: u32,
    /// RGBA, 8 bits each, sRGB, top row first.
    pub pixels: Vec<u8>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Drawn {
    Yes,
    /// The screen was not ready for another frame.
    Skipped,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RenderError(pub String);

impl fmt::Display for RenderError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for RenderError {}

/// Draws scenes. It lives on one thread from creation to the end.
pub trait Renderer {
    /// The graphics system in use, for diagnostics.
    fn backend(&self) -> &str;
    fn load(&mut self, scene: &Scene) -> Result<(), RenderError>;
    /// After `detach` returns, the platform may destroy the old surface.
    fn attach(&mut self, surface: Surface) -> Result<(), RenderError>;
    fn detach(&mut self);
    fn set_view(&mut self, settings: &ViewSettings);
    fn draw(&mut self, camera: &Camera, time_ns: u64) -> Result<Drawn, RenderError>;
    /// Begins a picture drawn apart from the screen, averaged from many passes.
    fn picture_start(&mut self, camera: &Camera, order: PictureOrder) -> Result<(), RenderError>;
    /// Draws one pass. Gives the picture after the last one. Passes are
    /// separate calls so the owner can answer the system in between.
    fn picture_step(&mut self) -> Result<Option<Picture>, RenderError>;
    /// Gives up an unfinished picture. Harmless when there is none.
    fn picture_cancel(&mut self);
}
