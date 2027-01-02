//! Everything Flutter can ask of the engine.

use crate::running;
use flutter_rust_bridge::frb;
use lokara_application::ports::PictureOrder;
use lokara_application::session::{Gesture, Phase, Session, SessionError};
use lokara_domain::quality::DeviceQuality;
use lokara_render_filament::Backend;
use lokara_world::clearing::{ClearingSettings, clearing};
use lokara_world::kit::{ClearingKit, Plant, Scan};
use std::sync::Arc;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EngineQuality {
    Low,
    Medium,
    High,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EngineGraphics {
    /// What the 3D engine considers best for this device.
    Automatic,
    Vulkan,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EnginePhase {
    Stopped,
    Starting,
    Ready,
    Failed,
}

#[derive(Clone, Debug)]
pub struct EngineSpeed {
    pub average_fps: f64,
    pub median_ms: f64,
    pub p95_ms: f64,
    pub worst_ms: f64,
}

#[derive(Clone, Debug)]
pub struct EngineStatus {
    pub phase: EnginePhase,
    /// Why it failed, in words for people.
    pub problem: Option<String>,
    pub graphics: Option<String>,
    pub scene: Option<String>,
    pub triangles: u32,
    pub objects: u32,
    pub visible: bool,
    pub frames: u32,
    pub speed: Option<EngineSpeed>,
}

pub struct FinishedPicture {
    pub width: u32,
    pub height: u32,
    /// RGBA, 8 bits each, top row first.
    pub pixels: Vec<u8>,
    pub seconds: f64,
}

/// A message for people; Flutter shows it as it is.
#[derive(Debug)]
pub struct EngineProblem {
    pub message: String,
}

impl From<SessionError> for EngineProblem {
    fn from(e: SessionError) -> Self {
        Self { message: e.to_string() }
    }
}

impl From<EngineQuality> for DeviceQuality {
    fn from(q: EngineQuality) -> Self {
        match q {
            EngineQuality::Low => Self::Low,
            EngineQuality::Medium => Self::Medium,
            EngineQuality::High => Self::High,
        }
    }
}

fn engine() -> Result<Arc<Session>, EngineProblem> {
    running::engine().ok_or_else(|| SessionError::Closed.into())
}

/// The engine's version, to show that both halves of the app belong together.
#[frb(sync)]
pub fn engine_version() -> String {
    env!("CARGO_PKG_VERSION").into()
}

/// Starts the engine, or finds the one already running.
pub fn start_engine(graphics: EngineGraphics, quality: EngineQuality) -> Result<(), EngineProblem> {
    let backend = match graphics {
        EngineGraphics::Automatic => Backend::Default,
        EngineGraphics::Vulkan => Backend::Vulkan,
    };
    running::start(backend, quality.into()).map(drop).map_err(|_| EngineProblem {
        message: "The 3D engine could not get a thread to run on.".into(),
    })
}

/// The three KTX2 files of one scanned surface.
pub struct SurfaceScan {
    pub color: Vec<u8>,
    pub normal: Vec<u8>,
    pub occlusion_roughness_metal: Vec<u8>,
}

impl From<SurfaceScan> for Scan {
    fn from(s: SurfaceScan) -> Self {
        Self {
            color: s.color,
            normal: s.normal,
            occlusion_roughness_metal: s.occlusion_roughness_metal,
        }
    }
}

/// The files in the app's folder `assets/world`.
pub struct ClearingFiles {
    pub meadow: SurfaceScan,
    pub stone: SurfaceScan,
    pub bark: SurfaceScan,
    pub twig: SurfaceScan,
    pub grass: SurfaceScan,
    pub fern: SurfaceScan,
    pub fern_shapes: Vec<u8>,
}

/// Builds the Stage 0 place from scanned surfaces and plants and shows it.
/// Takes a few seconds, in the background.
pub fn load_clearing(files: ClearingFiles) -> Result<(), EngineProblem> {
    let surface = |scan: SurfaceScan, name, metres| Scan::from(scan).surface(name, metres);
    // Pictures of ground and stone repeat at the size they were scanned.
    let kit = ClearingKit {
        ground: surface(files.meadow, "meadow", 2.0),
        stone: surface(files.stone, "stone", 1.8),
        bark: surface(files.bark, "bark", 1.0),
        twigs: surface(files.twig, "twig", 1.0),
        grass: surface(files.grass, "grass", 1.0),
        fern: Plant::from_files("fern", files.fern.into(), &files.fern_shapes)
            .map_err(|e| EngineProblem { message: e.to_string() })?,
    };
    Ok(engine()?.load(clearing(ClearingSettings::default(), kit))?)
}

#[frb(sync)]
pub fn engine_status() -> EngineStatus {
    let Some(s) = running::engine().map(|e| e.status()) else {
        return EngineStatus {
            phase: EnginePhase::Stopped,
            problem: None,
            graphics: None,
            scene: None,
            triangles: 0,
            objects: 0,
            visible: false,
            frames: 0,
            speed: None,
        };
    };
    let (phase, problem) = match s.phase {
        Phase::Starting => (EnginePhase::Starting, None),
        Phase::Ready => (EnginePhase::Ready, None),
        Phase::Failed { reason } => (EnginePhase::Failed, Some(reason)),
    };
    EngineStatus {
        phase,
        problem,
        graphics: s.backend,
        scene: s.scene,
        triangles: s.size.map_or(0, |z| u32::try_from(z.triangles_drawn).unwrap_or(u32::MAX)),
        objects: s.size.map_or(0, |z| u32::try_from(z.objects).unwrap_or(u32::MAX)),
        visible: s.visible,
        frames: u32::try_from(s.frames).unwrap_or(u32::MAX),
        speed: s.speed.map(|f| EngineSpeed {
            average_fps: f.average_fps.into(),
            median_ms: f.median_ms.into(),
            p95_ms: f.p95_ms.into(),
            worst_ms: f.worst_ms.into(),
        }),
    }
}

/// Distances are parts of the view's size, so they fit every screen.
#[frb(sync)]
pub fn turn_view(dx: f32, dy: f32) {
    gesture(Gesture::Turn { dx, dy });
}

#[frb(sync)]
pub fn zoom_view(factor: f32) {
    gesture(Gesture::Zoom { factor });
}

#[frb(sync)]
pub fn slide_view(dx: f32, dy: f32) {
    gesture(Gesture::Slide { dx, dy });
}

fn gesture(g: Gesture) {
    if let Some(e) = running::engine() {
        e.gesture(g);
    }
}

#[frb(sync)]
pub fn set_engine_quality(quality: EngineQuality) {
    if let Some(e) = running::engine() {
        e.set_quality(quality.into());
    }
}

/// Draws one final frame from the present view, averaged from `samples`
/// passes. Waits until it is done, in the background.
pub fn make_picture(
    width: u32,
    height: u32,
    samples: u32,
) -> Result<FinishedPicture, EngineProblem> {
    let begun = std::time::Instant::now();
    let p = engine()?.picture(PictureOrder { width, height, samples })?;
    Ok(FinishedPicture {
        width: p.width,
        height: p.height,
        pixels: p.pixels,
        seconds: begun.elapsed().as_secs_f64(),
    })
}
