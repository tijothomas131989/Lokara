//! Making a film with made-up drawing, encoding and storage.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod support;

use lokara_application::film::*;
use lokara_application::fingerprint::{Fingerprint, of_scene};
use lokara_application::ports::*;
use lokara_application::session::SessionError;
use lokara_domain::camera::Camera;
use lokara_domain::camera_path::{CameraKey, CameraPath};
use lokara_domain::film::{Shot, VideoFormat};
use lokara_domain::frame_rate::FrameRate;
use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Arc, Mutex};
use support::*;

#[derive(Default)]
struct Store {
    pieces: Mutex<HashMap<Fingerprint, EncodedPiece>>,
    full: bool,
}

impl PieceStore for Store {
    fn load(&self, id: &Fingerprint) -> Option<EncodedPiece> {
        self.pieces.lock().unwrap().get(id).cloned()
    }
    fn save(&self, id: &Fingerprint, piece: &EncodedPiece) -> Result<(), StoreError> {
        if self.full {
            return Err(StoreError("The storage is full.".into()));
        }
        self.pieces.lock().unwrap().insert(*id, piece.clone());
        Ok(())
    }
}

/// Counts frames; the finished "film" is the number of its packets.
#[derive(Default)]
struct Codec {
    film: Arc<Mutex<Option<usize>>>,
    started: AtomicU32,
    moody: bool,
}

struct Encoder(EncodedPiece);
struct Film(usize, Arc<Mutex<Option<usize>>>);

impl VideoCodec for Codec {
    fn identity(&self) -> String {
        "test".into()
    }
    fn encoder(&self, _: &VideoFormat) -> Result<Box<dyn PieceEncoder>, CodecError> {
        let n = self.started.fetch_add(1, Ordering::Relaxed);
        let setup = vec![vec![if self.moody { n as u8 } else { 7 }]];
        Ok(Box::new(Encoder(EncodedPiece { setup, packets: vec![] })))
    }
    fn film(
        &self,
        _: &Path,
        _: &VideoFormat,
        _: &[Vec<u8>],
    ) -> Result<Box<dyn FilmFile>, CodecError> {
        Ok(Box::new(Film(0, self.film.clone())))
    }
}

impl PieceEncoder for Encoder {
    fn push(&mut self, _: &Picture) -> Result<(), CodecError> {
        let whole = self.0.packets.is_empty();
        self.0.packets.push(Packet { data: vec![1, 2, 3], whole });
        Ok(())
    }
    fn finish(self: Box<Self>) -> Result<EncodedPiece, CodecError> {
        Ok(self.0)
    }
}

impl FilmFile for Film {
    fn add(&mut self, piece: &EncodedPiece) -> Result<(), CodecError> {
        self.0 += piece.packets.len();
        Ok(())
    }
    fn finish(self: Box<Self>) -> Result<(), CodecError> {
        *self.1.lock().unwrap() = Some(self.0);
        Ok(())
    }
}

/// 200 frames in pieces of 48: five pieces, the last with 8 frames.
fn shot(last_x: f32) -> Shot {
    let key = |seconds, x| CameraKey {
        seconds,
        camera: Camera::daylight(glam::Vec3::new(x, 1.0, 5.0), glam::Vec3::ZERO),
    };
    Shot {
        format: VideoFormat::new(64, 64, FrameRate::FPS_24).unwrap(),
        frames: 200,
        path: CameraPath::new(vec![key(0.0, 0.0), key(4.0, 2.0), key(6.0, 2.0), key(9.0, last_x)])
            .unwrap(),
        samples: 1,
        blur: 0.5,
    }
}

struct Studio {
    session: Arc<lokara_application::session::Session>,
    codec: Arc<Codec>,
    store: Arc<Store>,
}

impl Studio {
    fn new(slow_ms: u64) -> Self {
        let (session, _) = session(slow_ms);
        session.load(scene("a")).unwrap();
        Self { session, codec: Arc::default(), store: Arc::default() }
    }

    fn job(&self, shot: Shot) -> Result<FilmJob, FilmError> {
        let (codec, store) = (self.codec.clone(), self.store.clone());
        FilmJob::start(&self.session, codec, store, shot, PathBuf::from("film.mp4"))
    }

    fn make(&self, shot: Shot) -> FilmStatus {
        let job = self.job(shot).unwrap();
        wait_for("the film", || job.status().phase.is_over());
        job.status()
    }
}

#[test]
fn makes_every_frame_once_and_joins_them() {
    let s = Studio::new(0);
    let status = s.make(shot(3.0));
    assert_eq!(status.phase, FilmPhase::Done);
    assert_eq!((status.frames_drawn, status.frames_ready, status.pieces), (200, 200, 5));
    assert_eq!(*s.codec.film.lock().unwrap(), Some(200));
    assert!(s.session.picture(ORDER).is_ok(), "the engine is free again");
}

#[test]
fn the_same_film_again_draws_nothing() {
    let s = Studio::new(0);
    s.make(shot(3.0));
    let again = s.make(shot(3.0));
    assert_eq!(again.phase, FilmPhase::Done);
    assert_eq!((again.frames_drawn, again.pieces_reused), (0, 5));
}

#[test]
fn a_new_ending_redraws_only_the_ending() {
    let s = Studio::new(0);
    s.make(shot(3.0));
    // The last key bends the path from 4 seconds on, that is frame 96.
    let changed = s.make(shot(5.0));
    assert_eq!(changed.phase, FilmPhase::Done);
    assert_eq!((changed.pieces_reused, changed.frames_drawn), (2, 200 - 96));
}

#[test]
fn another_scene_redraws_everything() {
    let s = Studio::new(0);
    s.make(shot(3.0));
    let mut other = scene("b");
    assert_eq!(of_scene(&other), of_scene(&scene("a")), "a name is not a picture");
    other.sun.lux *= 1.01;
    s.session.load(other).unwrap();
    assert_eq!(s.make(shot(3.0)).pieces_reused, 0);
}

#[test]
fn stopping_keeps_finished_pieces_and_starting_again_continues() {
    let s = Studio::new(1);
    let job = s.job(shot(3.0)).unwrap();
    wait_for("some frames", || job.status().frames_drawn > 60);
    assert!(job.status().time_left().is_some());
    job.stop();
    wait_for("the stop", || job.status().phase == FilmPhase::Stopped);
    assert!(s.codec.film.lock().unwrap().is_none());
    let rest = s.make(shot(3.0));
    assert_eq!(rest.phase, FilmPhase::Done);
    assert!(rest.pieces_reused >= 1);
    assert_eq!(rest.frames_ready, 200);
}

#[test]
fn a_damaged_piece_is_drawn_again() {
    let s = Studio::new(0);
    s.make(shot(3.0));
    s.store.pieces.lock().unwrap().values_mut().next().unwrap().packets.pop();
    let again = s.make(shot(3.0));
    assert_eq!((again.phase, again.pieces_reused), (FilmPhase::Done, 4));
}

#[test]
fn nobody_disturbs_a_film_being_made() {
    let s = Studio::new(2);
    let job = s.job(shot(3.0)).unwrap();
    assert_eq!(s.session.picture(ORDER).unwrap_err(), SessionError::Filming);
    assert_eq!(s.session.load(scene("b")).unwrap_err(), SessionError::Filming);
    assert!(matches!(s.job(shot(3.0)), Err(FilmError::Session(SessionError::Filming))));
    drop(job);
    assert!(s.session.load(scene("b")).is_ok());
}

#[test]
fn problems_are_told_and_leave_no_film() {
    let mut s = Studio::new(0);
    s.codec = Arc::new(Codec { moody: true, ..Codec::default() });
    let FilmPhase::Failed { reason } = s.make(shot(3.0)).phase else { panic!() };
    assert!(reason.contains("fit together"), "{reason}");
    assert!(s.codec.film.lock().unwrap().is_none());

    let mut s = Studio::new(0);
    s.store = Arc::new(Store { full: true, ..Store::default() });
    let FilmPhase::Failed { reason } = s.make(shot(3.0)).phase else { panic!() };
    assert!(reason.contains("full"), "{reason}");
}
