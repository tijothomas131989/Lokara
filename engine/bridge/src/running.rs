//! The one engine of this process.
//!
//! Flutter may restart its side (a rotated or recreated screen) while the
//! engine lives on, so starting twice gives the same engine again.

use lokara_application::film::{FilmError, FilmJob, FilmStatus};
use lokara_application::ports::{RenderError, Renderer};
use lokara_application::session::{Phase, Session, SessionError};
use lokara_domain::film::Shot;
use lokara_domain::quality::DeviceQuality;
use lokara_render_filament::{Backend, FilamentRenderer};
use lokara_storage::PieceFolder;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, PoisonError};

static ENGINE: Mutex<Option<Arc<Session>>> = Mutex::new(None);

pub fn engine() -> Option<Arc<Session>> {
    ENGINE.lock().unwrap_or_else(PoisonError::into_inner).clone()
}

pub fn start(backend: Backend, quality: DeviceQuality) -> std::io::Result<Arc<Session>> {
    let mut slot = ENGINE.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some(running) = slot.as_ref()
        && !matches!(running.status().phase, Phase::Failed { .. })
    {
        running.set_quality(quality);
        return Ok(running.clone());
    }
    // Ends a failed engine before its successor asks for the same graphics.
    *slot = None;
    let create = move || -> Result<Box<dyn Renderer>, RenderError> {
        Ok(Box::new(FilamentRenderer::new(backend)?))
    };
    let session = Arc::new(Session::start(create, quality)?);
    *slot = Some(session.clone());
    Ok(session)
}

/// The film being made, or the last one.
struct Film {
    job: FilmJob,
    file: PathBuf,
}

static FILM: Mutex<Option<Film>> = Mutex::new(None);

/// Pieces and films live apart: pieces may be deleted at any time and are
/// drawn again, films are the person's.
pub fn start_film(folder: &Path, name: &str, shot: Shot) -> Result<(), FilmError> {
    let session = engine().ok_or(SessionError::Closed)?;
    let mut slot = FILM.lock().unwrap_or_else(PoisonError::into_inner);
    let codec = Arc::from(lokara_video::device_codec()?);
    let store = Arc::new(PieceFolder::open(folder.join("pieces"))?);
    let file = folder.join("films").join(format!("{name}.mp4"));
    let job = FilmJob::start(&session, codec, store, shot, file.clone())?;
    *slot = Some(Film { job, file });
    Ok(())
}

pub fn film() -> Option<(FilmStatus, PathBuf)> {
    let slot = FILM.lock().unwrap_or_else(PoisonError::into_inner);
    slot.as_ref().map(|f| (f.job.status(), f.file.clone()))
}

pub fn stop_film() {
    if let Some(f) = FILM.lock().unwrap_or_else(PoisonError::into_inner).as_ref() {
        f.job.stop();
    }
}
