//! The one engine of this process.
//!
//! Flutter may restart its side (a rotated or recreated screen) while the
//! engine lives on, so starting twice gives the same engine again.

use lokara_application::ports::{RenderError, Renderer};
use lokara_application::session::{Phase, Session};
use lokara_domain::quality::DeviceQuality;
use lokara_render_filament::{Backend, FilamentRenderer};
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
