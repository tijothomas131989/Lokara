//! Makes a film, piece by piece. A piece that was made before is used again;
//! a new one is stored the moment it is done. Stopping, crashing or an empty
//! battery therefore costs one piece at most, and starting again continues.

use crate::fingerprint::{Fingerprint, of_piece};
use crate::ports::{CodecError, EncodedPiece, PictureOrder, PieceStore, StoreError, VideoCodec};
use crate::session::{FilmSeat, Session, SessionError};
use core::fmt;
use lokara_domain::film::{Piece, Shot};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

#[derive(Clone, Debug, PartialEq)]
pub enum FilmPhase {
    /// Looking which pieces exist already.
    Checking,
    Drawing,
    Joining,
    Done,
    /// By the person. What is finished stays finished.
    Stopped,
    Failed {
        reason: String,
    },
}

impl FilmPhase {
    pub fn is_over(&self) -> bool {
        matches!(self, Self::Done | Self::Stopped | Self::Failed { .. })
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct FilmStatus {
    pub phase: FilmPhase,
    pub frames: u32,
    /// Drawn now or found from before.
    pub frames_ready: u32,
    pub frames_drawn: u32,
    pub pieces: u32,
    pub pieces_reused: u32,
    /// Spent on the frames drawn now, encoding included.
    pub drawing_time: Duration,
}

impl FilmStatus {
    /// From this film's own speed so far, so it knows this phone and its heat.
    pub fn time_left(&self) -> Option<Duration> {
        (self.phase == FilmPhase::Drawing && self.frames_drawn > 0).then(|| {
            self.drawing_time / self.frames_drawn * self.frames.saturating_sub(self.frames_ready)
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum FilmError {
    Stopped,
    BadRequest(&'static str),
    Session(SessionError),
    Codec(CodecError),
    Store(StoreError),
    /// The encoder gave pieces that do not fit together.
    DoNotJoin,
    PieceLost,
}

impl fmt::Display for FilmError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Stopped => f.write_str("The film was stopped."),
            Self::BadRequest(r) => f.write_str(r),
            Self::Session(e) => e.fmt(f),
            Self::Codec(e) => write!(f, "The video could not be written. {}", e.0),
            Self::Store(e) => write!(f, "A finished piece could not be saved. {}", e.0),
            Self::DoNotJoin => {
                f.write_str("This phone's video encoder made pieces that do not fit together.")
            }
            Self::PieceLost => {
                f.write_str("A finished piece was lost. Start again: only that piece is redrawn.")
            }
        }
    }
}

impl std::error::Error for FilmError {}

impl From<SessionError> for FilmError {
    fn from(e: SessionError) -> Self {
        Self::Session(e)
    }
}

impl From<CodecError> for FilmError {
    fn from(e: CodecError) -> Self {
        Self::Codec(e)
    }
}

impl From<StoreError> for FilmError {
    fn from(e: StoreError) -> Self {
        Self::Store(e)
    }
}

/// A film being made on its own thread. Dropping it stops the work.
pub struct FilmJob {
    status: Arc<Mutex<FilmStatus>>,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

fn read(status: &Mutex<FilmStatus>) -> MutexGuard<'_, FilmStatus> {
    status.lock().unwrap_or_else(PoisonError::into_inner)
}

impl FilmJob {
    pub fn start(
        session: &Arc<Session>,
        codec: Arc<dyn VideoCodec>,
        store: Arc<dyn PieceStore>,
        shot: Shot,
        file: PathBuf,
    ) -> Result<Self, FilmError> {
        shot.check().map_err(FilmError::BadRequest)?;
        let seat = session.film_seat()?;
        let status = Arc::new(Mutex::new(FilmStatus {
            phase: FilmPhase::Checking,
            frames: shot.frames,
            frames_ready: 0,
            frames_drawn: 0,
            pieces: shot.pieces().len() as u32,
            pieces_reused: 0,
            drawing_time: Duration::ZERO,
        }));
        let stop = Arc::new(AtomicBool::new(false));
        let work =
            Work { seat, codec, store, shot, file, status: status.clone(), stop: stop.clone() };
        let s = status.clone();
        let thread = std::thread::Builder::new()
            .name("lokara-film".into())
            .spawn(move || {
                let end = match catch_unwind(AssertUnwindSafe(|| work.run())) {
                    Ok(Ok(())) => FilmPhase::Done,
                    Ok(Err(FilmError::Stopped)) => FilmPhase::Stopped,
                    Ok(Err(e)) => FilmPhase::Failed { reason: e.to_string() },
                    Err(_) => {
                        FilmPhase::Failed { reason: "Making the film stopped unexpectedly.".into() }
                    }
                };
                // Last, when the engine is free again for the next wish.
                read(&s).phase = end;
            })
            .map_err(|_| FilmError::BadRequest("There is no thread left to make a film."))?;
        Ok(Self { status, stop, thread: Some(thread) })
    }

    pub fn status(&self) -> FilmStatus {
        read(&self.status).clone()
    }

    /// Takes effect after the frame being drawn.
    pub fn stop(&self) {
        self.stop.store(true, Ordering::Release);
    }
}

impl Drop for FilmJob {
    fn drop(&mut self) {
        self.stop();
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

struct Work {
    seat: FilmSeat,
    codec: Arc<dyn VideoCodec>,
    store: Arc<dyn PieceStore>,
    shot: Shot,
    file: PathBuf,
    status: Arc<Mutex<FilmStatus>>,
    stop: Arc<AtomicBool>,
}

impl Work {
    fn run(self) -> Result<(), FilmError> {
        let facts = self.seat.facts.clone();
        let codec = self.codec.identity();
        let mut all = Vec::with_capacity(self.shot.pieces().len());
        let mut missing = Vec::new();
        for piece in self.shot.pieces() {
            self.go_on()?;
            let id = of_piece(&facts.fingerprint, &codec, &self.shot, piece, facts.ground.as_ref());
            all.push((piece, id));
            if self.stored(piece, &id).is_some() {
                let mut s = read(&self.status);
                s.pieces_reused += 1;
                s.frames_ready += piece.frames;
            } else {
                missing.push((piece, id));
            }
        }
        read(&self.status).phase = FilmPhase::Drawing;
        for (piece, id) in missing {
            let encoded = self.draw(piece)?;
            self.store.save(&id, &encoded)?;
        }
        read(&self.status).phase = FilmPhase::Joining;
        self.join(&all)
    }

    fn go_on(&self) -> Result<(), FilmError> {
        if self.stop.load(Ordering::Acquire) { Err(FilmError::Stopped) } else { Ok(()) }
    }

    fn stored(&self, piece: Piece, id: &Fingerprint) -> Option<EncodedPiece> {
        self.store.load(id).filter(|e| fits(piece, e))
    }

    fn draw(&self, piece: Piece) -> Result<EncodedPiece, FilmError> {
        let f = self.shot.format;
        let order = PictureOrder { width: f.width, height: f.height, samples: self.shot.samples };
        let mut encoder = self.codec.encoder(&f)?;
        for frame in piece.first_frame..piece.first_frame + piece.frames {
            self.go_on()?;
            let begun = Instant::now();
            let exposure = self.shot.exposure(frame, self.seat.facts.ground.as_ref());
            encoder.push(&self.seat.frame(exposure, order)?)?;
            let mut s = read(&self.status);
            s.frames_ready += 1;
            s.frames_drawn += 1;
            s.drawing_time += begun.elapsed();
        }
        let encoded = encoder.finish()?;
        if fits(piece, &encoded) {
            Ok(encoded)
        } else {
            Err(CodecError("The video encoder lost frames.".into()).into())
        }
    }

    fn join(&self, all: &[(Piece, Fingerprint)]) -> Result<(), FilmError> {
        let mut film = None;
        let mut setup = Vec::new();
        for (piece, id) in all {
            self.go_on()?;
            let encoded = self.stored(*piece, id).ok_or(FilmError::PieceLost)?;
            let film = match &mut film {
                Some(film) => film,
                None => {
                    setup.clone_from(&encoded.setup);
                    film.insert(self.codec.film(&self.file, &self.shot.format, &setup)?)
                }
            };
            if encoded.setup != setup {
                return Err(FilmError::DoNotJoin);
            }
            film.add(&encoded)?;
        }
        match film {
            Some(film) => Ok(film.finish()?),
            None => Err(FilmError::BadRequest("The film is empty.")),
        }
    }
}

/// Every frame is there and the first one needs no other.
fn fits(piece: Piece, encoded: &EncodedPiece) -> bool {
    encoded.packets.len() == piece.frames as usize
        && encoded.packets.first().is_some_and(|p| p.whole)
}
