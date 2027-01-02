//! Making the Stage 0 film: ten seconds through the clearing.

use crate::api::engine::EngineProblem;
use crate::running;
use flutter_rust_bridge::frb;
use lokara_application::film::{FilmError, FilmPhase};
use lokara_domain::film::{Shot, VideoFormat};
use lokara_domain::frame_rate::FrameRate;
use lokara_world::clearing::{ClearingSettings, WALK_SECONDS, walk};
use std::path::Path;

pub struct FilmOrder {
    /// The app's own folder; the engine keeps pieces and films in it.
    pub folder: String,
    pub width: u32,
    pub height: u32,
    /// Passes averaged into every frame.
    pub samples: u32,
    /// From the start of the walk; at most the whole of it is made.
    pub seconds: f64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FilmStep {
    Checking,
    Drawing,
    Joining,
    Done,
    Stopped,
    Failed,
}

#[derive(Clone, Debug)]
pub struct FilmProgress {
    pub step: FilmStep,
    /// Why it failed, in words for people.
    pub problem: Option<String>,
    pub frames: u32,
    pub frames_ready: u32,
    pub frames_drawn: u32,
    pub pieces: u32,
    pub pieces_reused: u32,
    /// Spent on the frames drawn this time.
    pub drawing_seconds: f64,
    pub seconds_left: Option<f64>,
    /// The finished film, once there is one.
    pub file: Option<String>,
}

impl From<FilmError> for EngineProblem {
    fn from(e: FilmError) -> Self {
        Self { message: e.to_string() }
    }
}

/// Starts making the film. Pieces that exist already are used again.
pub fn start_film(order: FilmOrder) -> Result<(), EngineProblem> {
    let bad = |message: &str| EngineProblem { message: message.into() };
    let rate = FrameRate::FPS_24;
    let format = VideoFormat::new(order.width, order.height, rate)
        .ok_or_else(|| bad("A film cannot have this size."))?;
    let path =
        walk(ClearingSettings::default()).ok_or_else(|| bad("This place has no camera path."))?;
    let shot = Shot {
        format,
        frames: rate.frames_in(order.seconds.min(f64::from(WALK_SECONDS))) as u32,
        path,
        samples: order.samples,
        blur: 0.5,
    };
    let name = format!("clearing-{}p-{}", order.height, order.samples);
    Ok(running::start_film(Path::new(&order.folder), &name, shot)?)
}

/// Nothing when no film was started since the app began.
#[frb(sync)]
pub fn film_progress() -> Option<FilmProgress> {
    let (s, file) = running::film()?;
    let (step, problem) = match &s.phase {
        FilmPhase::Checking => (FilmStep::Checking, None),
        FilmPhase::Drawing => (FilmStep::Drawing, None),
        FilmPhase::Joining => (FilmStep::Joining, None),
        FilmPhase::Done => (FilmStep::Done, None),
        FilmPhase::Stopped => (FilmStep::Stopped, None),
        FilmPhase::Failed { reason } => (FilmStep::Failed, Some(reason.clone())),
    };
    Some(FilmProgress {
        step,
        problem,
        frames: s.frames,
        frames_ready: s.frames_ready,
        frames_drawn: s.frames_drawn,
        pieces: s.pieces,
        pieces_reused: s.pieces_reused,
        drawing_seconds: s.drawing_time.as_secs_f64(),
        seconds_left: s.time_left().map(|t| t.as_secs_f64()),
        file: (step == FilmStep::Done).then(|| file.to_string_lossy().into_owned()),
    })
}

/// Takes effect after the frame being drawn. Finished pieces stay.
#[frb(sync)]
pub fn stop_film() {
    running::stop_film();
}
