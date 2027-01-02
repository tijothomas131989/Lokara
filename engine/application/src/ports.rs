//! What the application needs from the outside. Adapters implement these.

use crate::fingerprint::Fingerprint;
use core::fmt;
use core::num::NonZeroUsize;
use lokara_domain::film::VideoFormat;
use lokara_domain::quality::ViewSettings;
use lokara_domain::scene::Scene;
use lokara_domain::weather::Moment;
use std::path::Path;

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
    /// `time_ns` is the screen's clock, for even frames; what is shown depends
    /// on the moment only.
    fn draw(&mut self, moment: &Moment, time_ns: u64) -> Result<Drawn, RenderError>;
    /// Begins a picture drawn apart from the screen, averaged from many passes.
    /// The passes travel from the first moment to the second, which gives
    /// motion blur; two equal moments make a still.
    fn picture_start(
        &mut self,
        exposure: &[Moment; 2],
        order: PictureOrder,
    ) -> Result<(), RenderError>;
    /// Draws one pass. Gives the picture after the last one. Passes are
    /// separate calls so the owner can answer the system in between.
    fn picture_step(&mut self) -> Result<Option<Picture>, RenderError>;
    /// Gives up an unfinished picture. Harmless when there is none.
    fn picture_cancel(&mut self);
}

/// One encoded frame.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Packet {
    pub data: Vec<u8>,
    /// A complete picture that needs no other frame.
    pub whole: bool,
}

/// A finished piece of film, as the video encoder gave it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct EncodedPiece {
    /// What a decoder must know before the first frame. Pieces can be joined
    /// only when this is equal.
    pub setup: Vec<Vec<u8>>,
    /// One for each frame, in the order they are shown.
    pub packets: Vec<Packet>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CodecError(pub String);

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StoreError(pub String);

/// The device's video encoder and film file writer.
pub trait VideoCodec: Send + Sync {
    /// Names encoder and settings: a different encoder makes different pieces.
    fn identity(&self) -> String;
    /// Every piece gets a fresh encoder, so no piece depends on another.
    fn encoder(&self, format: &VideoFormat) -> Result<Box<dyn PieceEncoder>, CodecError>;
    /// `setup` comes from the pieces. The file appears only when it is finished.
    fn film(
        &self,
        file: &Path,
        format: &VideoFormat,
        setup: &[Vec<u8>],
    ) -> Result<Box<dyn FilmFile>, CodecError>;
}

pub trait PieceEncoder {
    fn push(&mut self, picture: &Picture) -> Result<(), CodecError>;
    fn finish(self: Box<Self>) -> Result<EncodedPiece, CodecError>;
}

pub trait FilmFile {
    fn add(&mut self, piece: &EncodedPiece) -> Result<(), CodecError>;
    /// Dropping it without this leaves no file behind.
    fn finish(self: Box<Self>) -> Result<(), CodecError>;
}

/// Finished pieces, kept until they are deleted. Losing one costs time, never
/// work: it can be drawn again.
pub trait PieceStore: Send + Sync {
    /// The piece, or nothing when it is missing or damaged.
    fn load(&self, id: &Fingerprint) -> Option<EncodedPiece>;
    /// After this returns the piece survives a crash or an empty battery.
    fn save(&self, id: &Fingerprint, piece: &EncodedPiece) -> Result<(), StoreError>;
}
