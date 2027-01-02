//! The live 3D view: one thread owns the renderer, everyone else sends it
//! messages. No lock is ever held while drawing.

use crate::fingerprint::{Fingerprint, of_scene};
use crate::ports::{Drawn, Picture, PictureOrder, RenderError, Renderer, Surface};
use lokara_domain::camera::{Camera, Orbit};
use lokara_domain::frame_stats::{FrameStats, FrameSummary};
use lokara_domain::ground::HeightGrid;
use lokara_domain::quality::{DeviceQuality, MAX_SAMPLES};
use lokara_domain::scene::{Scene, SceneError, SceneSize};
use lokara_domain::weather::Moment;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::mpsc::{Receiver, Sender, SyncSender, TryRecvError, channel, sync_channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;

pub const MAX_PICTURE_SIDE: u32 = 4096;

#[derive(Clone, Debug, PartialEq)]
pub enum Phase {
    /// Graphics or the scene are being prepared.
    Starting,
    Ready,
    Failed {
        reason: String,
    },
}

/// What the screens may know about the engine at this moment.
#[derive(Clone, Debug, PartialEq)]
pub struct Status {
    pub phase: Phase,
    pub backend: Option<String>,
    pub scene: Option<String>,
    pub size: Option<SceneSize>,
    pub quality: DeviceQuality,
    pub visible: bool,
    pub frames: u64,
    pub speed: Option<FrameSummary>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Gesture {
    Turn { dx: f32, dy: f32 },
    Zoom { factor: f32 },
    Slide { dx: f32, dy: f32 },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SessionError {
    Scene(SceneError),
    Render(RenderError),
    BadRequest(&'static str),
    /// A film is being made; changing the scene now would spoil it.
    Filming,
    /// Something newer took its place.
    Cancelled,
    /// The render thread has ended.
    Closed,
}

impl core::fmt::Display for SessionError {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        match self {
            Self::Scene(e) => write!(f, "The scene cannot be used. {e}"),
            Self::Render(e) => write!(f, "The 3D engine reported a problem. {e}"),
            Self::BadRequest(r) => f.write_str(r),
            Self::Filming => f.write_str("A film is being made. Wait for it, or stop it first."),
            Self::Cancelled => f.write_str("The picture was cancelled."),
            Self::Closed => f.write_str("The 3D engine is not running."),
        }
    }
}

impl std::error::Error for SessionError {}

type PictureReply = SyncSender<Result<Picture, SessionError>>;

enum Message {
    Load(Box<Scene>, SceneSize, SyncSender<Result<(), SessionError>>),
    Attach(Surface),
    /// Answered when the surface is no longer used.
    Detach(SyncSender<()>),
    Tick,
    Gesture(Gesture),
    Quality(DeviceQuality),
    /// Without moments: what the live view shows at that moment.
    Picture(Option<[Moment; 2]>, PictureOrder, PictureReply),
    Stop,
}

#[derive(Default)]
struct Ticker {
    waiting: AtomicBool,
    time_ns: AtomicU64,
}

/// What a film needs to know about the scene it is made from.
pub struct SceneFacts {
    pub fingerprint: Fingerprint,
    pub ground: Option<HeightGrid>,
    pub camera: Camera,
}

pub struct Session {
    sender: Sender<Message>,
    facts: Mutex<Option<Arc<SceneFacts>>>,
    filming: AtomicBool,
    ticker: Arc<Ticker>,
    status: Arc<Mutex<Status>>,
    thread: Option<JoinHandle<()>>,
}

fn read(status: &Mutex<Status>) -> MutexGuard<'_, Status> {
    // Status is plain data: even after a panic elsewhere it is safe to read.
    status.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Session {
    /// `create` runs on the render thread, because graphics contexts belong
    /// to the thread that made them.
    pub fn start<F>(create: F, quality: DeviceQuality) -> std::io::Result<Self>
    where
        F: FnOnce() -> Result<Box<dyn Renderer>, RenderError> + Send + 'static,
    {
        let (sender, receiver) = channel();
        let ticker = Arc::new(Ticker::default());
        let status = Arc::new(Mutex::new(Status {
            phase: Phase::Starting,
            backend: None,
            scene: None,
            size: None,
            quality,
            visible: false,
            frames: 0,
            speed: None,
        }));
        let (t, s) = (ticker.clone(), status.clone());
        let thread = std::thread::Builder::new().name("lokara-render".into()).spawn(move || {
            let run = catch_unwind(AssertUnwindSafe(|| match create() {
                Ok(renderer) => RenderLoop::new(renderer, t, s.clone(), quality).run(&receiver),
                Err(e) => fail(&s, e.to_string()),
            }));
            if run.is_err() {
                fail(&s, "The 3D engine stopped unexpectedly.".into());
            }
            // Dropping the receiver here makes every later call answer `Closed`.
        })?;
        let facts = Mutex::new(None);
        Ok(Self {
            sender,
            facts,
            filming: AtomicBool::new(false),
            ticker,
            status,
            thread: Some(thread),
        })
    }

    pub fn status(&self) -> Status {
        read(&self.status).clone()
    }

    /// Checks the scene here, on the caller's thread, then hands it over.
    pub fn load(&self, scene: Scene) -> Result<(), SessionError> {
        let size = scene.check().map_err(SessionError::Scene)?;
        let facts = SceneFacts {
            fingerprint: of_scene(&scene),
            ground: scene.ground.clone(),
            camera: scene.camera,
        };
        // Held until the scene has changed, so no film can begin half way.
        let mut slot = self.facts.lock().unwrap_or_else(PoisonError::into_inner);
        if self.filming.load(Ordering::Acquire) {
            return Err(SessionError::Filming);
        }
        *slot = None;
        self.ask(|reply| Message::Load(Box::new(scene), size, reply))??;
        *slot = Some(Arc::new(facts));
        Ok(())
    }

    pub fn attach(&self, surface: Surface) -> Result<(), SessionError> {
        if surface.width == 0 || surface.height == 0 {
            return Err(SessionError::BadRequest("The 3D view has no size yet."));
        }
        self.sender.send(Message::Attach(surface)).map_err(|_| SessionError::Closed)
    }

    /// Returns only when the surface is free, as Android requires.
    pub fn detach(&self) {
        let _ = self.ask(Message::Detach);
    }

    /// The screen asks for a frame. Ticks never pile up: while one waits,
    /// later ones only move its time forward.
    pub fn tick(&self, time_ns: u64) {
        self.ticker.time_ns.store(time_ns, Ordering::Release);
        if !self.ticker.waiting.swap(true, Ordering::AcqRel)
            && self.sender.send(Message::Tick).is_err()
        {
            self.ticker.waiting.store(false, Ordering::Release);
        }
    }

    pub fn gesture(&self, gesture: Gesture) {
        let _ = self.sender.send(Message::Gesture(gesture));
    }

    pub fn set_quality(&self, quality: DeviceQuality) {
        let _ = self.sender.send(Message::Quality(quality));
    }

    /// Waits for the finished picture; call it from a background thread.
    /// The live view stands still meanwhile, but can be closed at any time.
    pub fn picture(&self, order: PictureOrder) -> Result<Picture, SessionError> {
        if self.filming.load(Ordering::Acquire) {
            return Err(SessionError::Filming);
        }
        self.order(None, order)
    }

    /// Reserves the engine for one film. The live view may stay open.
    pub fn film_seat(self: &Arc<Self>) -> Result<FilmSeat, SessionError> {
        let slot = self.facts.lock().unwrap_or_else(PoisonError::into_inner);
        let facts = slot.clone().ok_or(SessionError::BadRequest(NO_SCENE))?;
        if self.filming.swap(true, Ordering::AcqRel) {
            return Err(SessionError::Filming);
        }
        Ok(FilmSeat { session: self.clone(), facts })
    }

    fn order(
        &self,
        exposure: Option<[Moment; 2]>,
        order: PictureOrder,
    ) -> Result<Picture, SessionError> {
        let side = 16..=MAX_PICTURE_SIDE;
        if !side.contains(&order.width) || !side.contains(&order.height) {
            return Err(SessionError::BadRequest("A picture side must be 16 to 4096 pixels."));
        }
        if !(1..=MAX_SAMPLES).contains(&order.samples) {
            return Err(SessionError::BadRequest("Use 1 to 256 samples."));
        }
        self.ask(|reply| Message::Picture(exposure, order, reply))?
    }

    fn ask<T>(&self, message: impl FnOnce(SyncSender<T>) -> Message) -> Result<T, SessionError> {
        let (reply, answer) = sync_channel(1);
        self.sender.send(message(reply)).map_err(|_| SessionError::Closed)?;
        answer.recv().map_err(|_| SessionError::Closed)
    }
}

const NO_SCENE: &str = "No scene is loaded yet.";

/// While this lives, the scene cannot change and nobody else gets pictures.
pub struct FilmSeat {
    session: Arc<Session>,
    pub facts: Arc<SceneFacts>,
}

impl FilmSeat {
    pub fn frame(
        &self,
        exposure: [Moment; 2],
        order: PictureOrder,
    ) -> Result<Picture, SessionError> {
        self.session.order(Some(exposure), order)
    }
}

impl Drop for FilmSeat {
    fn drop(&mut self) {
        self.session.filming.store(false, Ordering::Release);
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        let _ = self.sender.send(Message::Stop);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn fail(status: &Mutex<Status>, reason: String) {
    let mut s = read(status);
    s.phase = Phase::Failed { reason };
    s.visible = false;
}

struct View {
    lens: Camera,
    orbit: Orbit,
    ground: Option<HeightGrid>,
    /// The world's clock. It runs only while the world is seen.
    seconds: f64,
    last_tick_ns: Option<u64>,
}

/// After a longer gap the world goes on where it stood, without a jump.
const LONGEST_FRAME_NS: u64 = 250_000_000;

impl View {
    fn moment(&self) -> Moment {
        let camera = self.orbit.apply_to(&self.lens, self.ground.as_ref());
        Moment { camera, seconds: self.seconds }
    }

    fn pass_time(&mut self, now_ns: u64) {
        let gone = self.last_tick_ns.map_or(0, |last| now_ns.saturating_sub(last));
        if gone <= LONGEST_FRAME_NS {
            self.seconds += gone as f64 * 1e-9;
        }
        self.last_tick_ns = Some(now_ns);
    }
}

struct RenderLoop {
    renderer: Box<dyn Renderer>,
    ticker: Arc<Ticker>,
    status: Arc<Mutex<Status>>,
    view: Option<View>,
    attached: bool,
    stats: FrameStats,
    /// Who waits for the picture being drawn.
    picture: Option<PictureReply>,
}

impl RenderLoop {
    fn new(
        mut renderer: Box<dyn Renderer>,
        ticker: Arc<Ticker>,
        status: Arc<Mutex<Status>>,
        quality: DeviceQuality,
    ) -> Self {
        renderer.set_view(&quality.view_settings());
        read(&status).backend = Some(renderer.backend().to_owned());
        Self {
            renderer,
            ticker,
            status,
            view: None,
            attached: false,
            stats: FrameStats::default(),
            picture: None,
        }
    }

    fn run(mut self, receiver: &Receiver<Message>) {
        loop {
            // While a picture is being drawn: answer what waits, then one pass.
            let message = if self.picture.is_some() {
                match receiver.try_recv() {
                    Ok(message) => message,
                    Err(TryRecvError::Empty) => {
                        self.picture_step();
                        continue;
                    }
                    Err(TryRecvError::Disconnected) => break,
                }
            } else {
                match receiver.recv() {
                    Ok(message) => message,
                    Err(_) => break,
                }
            };
            match message {
                Message::Stop => break,
                Message::Load(scene, size, reply) => {
                    let result = self.load(&scene, size);
                    let _ = reply.send(result);
                }
                Message::Attach(surface) => self.attach(surface),
                Message::Detach(reply) => {
                    self.detach();
                    let _ = reply.send(());
                }
                Message::Tick => {
                    // Cleared first, so a tick arriving while we draw is kept.
                    self.ticker.waiting.store(false, Ordering::Release);
                    if !self.draw() {
                        break;
                    }
                }
                Message::Gesture(g) => self.gesture(g),
                Message::Quality(q) => {
                    self.renderer.set_view(&q.view_settings());
                    self.stats.reset();
                    let mut s = read(&self.status);
                    s.quality = q;
                    s.speed = None;
                }
                Message::Picture(exposure, order, reply) => {
                    self.picture_start(exposure, order, reply);
                }
            }
        }
        self.picture_cancel();
        self.detach();
    }

    fn load(&mut self, scene: &Scene, size: SceneSize) -> Result<(), SessionError> {
        self.picture_cancel();
        read(&self.status).phase = Phase::Starting;
        self.view = None;
        if let Err(e) = self.renderer.load(scene) {
            fail(&self.status, e.to_string());
            return Err(SessionError::Render(e));
        }
        self.view = Some(View {
            lens: scene.camera,
            orbit: Orbit::looking_at(&scene.camera, scene.orbit_limits, scene.ground.as_ref()),
            ground: scene.ground.clone(),
            seconds: 0.0,
            last_tick_ns: None,
        });
        self.stats.reset();
        let mut s = read(&self.status);
        s.phase = Phase::Ready;
        s.scene = Some(scene.name.clone());
        s.size = Some(size);
        Ok(())
    }

    fn attach(&mut self, surface: Surface) {
        match self.renderer.attach(surface) {
            Ok(()) => {
                self.attached = true;
                self.stats.interrupt();
                read(&self.status).visible = true;
            }
            Err(e) => {
                self.attached = false;
                fail(&self.status, e.to_string());
            }
        }
    }

    fn detach(&mut self) {
        self.renderer.detach();
        self.attached = false;
        self.stats.interrupt();
        read(&self.status).visible = false;
    }

    /// False when drawing has failed for good.
    fn draw(&mut self) -> bool {
        let Some(view) = self.view.as_mut().filter(|_| self.attached && self.picture.is_none())
        else {
            return true;
        };
        let time_ns = self.ticker.time_ns.load(Ordering::Acquire);
        view.pass_time(time_ns);
        match self.renderer.draw(&view.moment(), time_ns) {
            Ok(Drawn::Yes) => {
                self.stats.record(time_ns);
                let frames = self.stats.frames_drawn();
                let speed = frames.is_multiple_of(30).then(|| self.stats.summary());
                let mut s = read(&self.status);
                s.frames = frames;
                if let Some(speed) = speed {
                    s.speed = speed;
                }
                true
            }
            Ok(Drawn::Skipped) => true,
            Err(e) => {
                fail(&self.status, e.to_string());
                false
            }
        }
    }

    fn gesture(&mut self, gesture: Gesture) {
        if let Some(view) = &mut self.view {
            match gesture {
                Gesture::Turn { dx, dy } => view.orbit.turn(dx, dy),
                Gesture::Zoom { factor } => view.orbit.zoom(factor),
                Gesture::Slide { dx, dy } => view.orbit.slide(dx, dy, view.ground.as_ref()),
            }
        }
    }

    fn picture_start(
        &mut self,
        exposure: Option<[Moment; 2]>,
        order: PictureOrder,
        reply: PictureReply,
    ) {
        let Some(view) = &self.view else {
            let _ = reply.send(Err(SessionError::BadRequest(NO_SCENE)));
            return;
        };
        let exposure = exposure.unwrap_or([view.moment(); 2]);
        self.picture_cancel();
        match self.renderer.picture_start(&exposure, order) {
            Ok(()) => self.picture = Some(reply),
            Err(e) => {
                let _ = reply.send(Err(SessionError::Render(e)));
            }
        }
        self.stats.interrupt();
    }

    fn picture_step(&mut self) {
        let answer = match self.renderer.picture_step() {
            Ok(None) => return,
            Ok(Some(picture)) => Ok(picture),
            Err(e) => Err(SessionError::Render(e)),
        };
        if let Some(reply) = self.picture.take() {
            let _ = reply.send(answer);
        }
    }

    fn picture_cancel(&mut self) {
        if let Some(reply) = self.picture.take() {
            self.renderer.picture_cancel();
            let _ = reply.send(Err(SessionError::Cancelled));
        }
    }
}
