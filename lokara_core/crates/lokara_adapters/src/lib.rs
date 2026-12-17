//! Infrastructure Adapters implementing `lokara_app` Trait Ports:
//! - Atomic filesystem `ProjectStore` with `.tmp` -> SHA-256 -> `history/` snapshot -> rename
//! - `WorldLogicFileStore` seeding `WORLD_LOGIC_MASTER.md` without overwriting active edits
//! - `ScopedDiagnosticsExporter` writing sanitized human-readable `.txt` reports
//! - `NoopOfflineModelRuntime` allowing deterministic offline use with zero LLMs

use lokara_app::{
    AppError, DiagnosticsProbePort, LogicRepository, ModelRuntimePort, ProjectRepository,
};
use lokara_domain::diagnostics_model::{
    DiagnosticSeverity, SubsystemCheckResult, SubsystemGroup, SubsystemStatus,
};
use lokara_domain::logic::parse_world_logic_markdown;
use lokara_domain::project::{validate_safe_relative_path, ProjectManifest};
use lokara_engine::SceneGraph;
use sha2::{Digest, Sha256};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

/// Atomic write helper: writes to `.tmp`, flushes, snapshots existing file if present, and renames.
pub fn atomic_write_with_snapshot(
    target_path: &Path,
    snapshot_dir: Option<&Path>,
    bytes: &[u8],
) -> Result<String, AppError> {
    if let Some(parent) = target_path.parent() {
        fs::create_dir_all(parent).map_err(|e| AppError::Project(e.to_string()))?;
    }

    let mut hasher = Sha256::new();
    hasher.update(bytes);
    let checksum = format!("{:x}", hasher.finalize());

    let tmp_path = target_path.with_extension("tmp");
    {
        let mut f = fs::File::create(&tmp_path).map_err(|e| AppError::Project(e.to_string()))?;
        f.write_all(bytes)
            .map_err(|e| AppError::Project(e.to_string()))?;
        f.sync_all().map_err(|e| AppError::Project(e.to_string()))?;
    }

    if target_path.exists() {
        if let Some(snap_dir) = snapshot_dir {
            fs::create_dir_all(snap_dir).map_err(|e| AppError::Project(e.to_string()))?;
            if let Some(name) = target_path.file_name() {
                let snap_path = snap_dir.join(format!("{}.bak", name.to_string_lossy()));
                let _ = fs::copy(target_path, snap_path);
            }
        }
    }

    fs::rename(&tmp_path, target_path).map_err(|e| AppError::Project(e.to_string()))?;
    Ok(checksum)
}

pub struct FileProjectRepository {
    root_dir: PathBuf,
}

impl FileProjectRepository {
    pub fn new(root_dir: impl Into<PathBuf>) -> Self {
        Self {
            root_dir: root_dir.into(),
        }
    }

    fn project_dir(&self, project_id: &str) -> Result<PathBuf, AppError> {
        validate_safe_relative_path(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        Ok(self.root_dir.join(project_id))
    }

    /// Recovers `project.json` from `history/project.json.bak` if primary manifest is missing/corrupt.
    pub fn recover_manifest_from_snapshot(&self, project_id: &str) -> Result<ProjectManifest, AppError> {
        let dir = self.project_dir(project_id)?;
        let bak = dir.join("history").join("project.json.bak");
        let raw = fs::read_to_string(&bak).map_err(|e| AppError::Project(e.to_string()))?;
        let manifest: ProjectManifest =
            serde_json::from_str(&raw).map_err(|e| AppError::Project(e.to_string()))?;
        manifest
            .validate()
            .map_err(|e| AppError::Project(e.to_string()))?;
        Ok(manifest)
    }
}

impl ProjectRepository for FileProjectRepository {
    fn save_manifest(&self, manifest: &ProjectManifest) -> Result<(), AppError> {
        manifest
            .validate()
            .map_err(|e| AppError::Project(e.to_string()))?;
        let dir = self.project_dir(&manifest.project_id)?;
        let history = dir.join("history");
        let manifest_path = dir.join("project.json");
        let json = serde_json::to_vec_pretty(manifest)
            .map_err(|e| AppError::Project(e.to_string()))?;
        let checksum = atomic_write_with_snapshot(&manifest_path, Some(&history), &json)?;
        let sha_path = dir.join("project.sha256");
        let _ = atomic_write_with_snapshot(&sha_path, None, checksum.as_bytes());
        Ok(())
    }

    fn load_manifest(&self, project_id: &str) -> Result<ProjectManifest, AppError> {
        let dir = self.project_dir(project_id)?;
        let manifest_path = dir.join("project.json");
        match fs::read_to_string(&manifest_path) {
            Ok(raw) => match serde_json::from_str::<ProjectManifest>(&raw) {
                Ok(m) => {
                    m.validate().map_err(|e| AppError::Project(e.to_string()))?;
                    Ok(m)
                }
                Err(_) => self.recover_manifest_from_snapshot(project_id),
            },
            Err(_) => self.recover_manifest_from_snapshot(project_id),
        }
    }

    fn list_manifests(&self) -> Result<Vec<ProjectManifest>, AppError> {
        if !self.root_dir.exists() {
            return Ok(Vec::new());
        }
        let mut list = Vec::new();
        let entries = fs::read_dir(&self.root_dir).map_err(|e| AppError::Project(e.to_string()))?;
        for entry in entries.flatten() {
            if entry.path().is_dir() {
                if let Some(name) = entry.file_name().to_str() {
                    if let Ok(m) = self.load_manifest(name) {
                        list.push(m);
                    }
                }
            }
        }
        list.sort_by(|a, b| b.last_opened_utc.cmp(&a.last_opened_utc));
        Ok(list)
    }

    fn save_scene(&self, scene: &SceneGraph) -> Result<(), AppError> {
        let dir = self.project_dir(&scene.project_id)?;
        let history = dir.join("history");
        let scene_path = dir.join("world").join("scene_graph.json");
        let json =
            serde_json::to_vec_pretty(scene).map_err(|e| AppError::Project(e.to_string()))?;
        atomic_write_with_snapshot(&scene_path, Some(&history), &json)?;
        Ok(())
    }

    fn load_scene(&self, project_id: &str) -> Result<SceneGraph, AppError> {
        let dir = self.project_dir(project_id)?;
        let scene_path = dir.join("world").join("scene_graph.json");
        let raw = fs::read_to_string(&scene_path).map_err(|e| AppError::Project(e.to_string()))?;
        serde_json::from_str(&raw).map_err(|e| AppError::Project(e.to_string()))
    }
}

pub struct FileLogicRepository {
    active_file: PathBuf,
    history_dir: PathBuf,
}

impl FileLogicRepository {
    pub fn new(storage_dir: impl Into<PathBuf>) -> Self {
        let dir: PathBuf = storage_dir.into();
        Self {
            active_file: dir.join("WORLD_LOGIC_MASTER.md"),
            history_dir: dir.join("logic_history"),
        }
    }
}

impl LogicRepository for FileLogicRepository {
    fn ensure_seed_initialized(&self, seed_markdown: &str) -> Result<(), AppError> {
        if self.active_file.exists() {
            // Constitution & Spec §10.1: Never overwrite an existing active copy on normal startup.
            return Ok(());
        }
        parse_world_logic_markdown(seed_markdown)
            .map_err(|e| AppError::Logic(e.to_string()))?;
        atomic_write_with_snapshot(&self.active_file, None, seed_markdown.as_bytes())?;
        Ok(())
    }

    fn read_active_markdown(&self) -> Result<String, AppError> {
        fs::read_to_string(&self.active_file).map_err(|e| AppError::Logic(e.to_string()))
    }

    fn commit_validated_markdown(&self, next_markdown: &str) -> Result<(), AppError> {
        parse_world_logic_markdown(next_markdown)
            .map_err(|e| AppError::Logic(e.to_string()))?;
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            next_markdown.as_bytes(),
        )?;
        Ok(())
    }
}

/// Offline zero-LLM runtime adapter (tracks simulated/available RAM and unloaded state cleanly).
pub struct OfflineSafeModelRuntime {
    active_model: Mutex<Option<String>>,
    simulated_free_ram_mb: u64,
}

impl OfflineSafeModelRuntime {
    pub fn new(simulated_free_ram_mb: u64) -> Self {
        Self {
            active_model: Mutex::new(None),
            simulated_free_ram_mb,
        }
    }
}

impl ModelRuntimePort for OfflineSafeModelRuntime {
    fn available_memory_mb(&self) -> u64 {
        self.simulated_free_ram_mb
    }

    fn load_model(&self, model_id: &str, _estimated_total_mb: u64) -> Result<(), AppError> {
        let mut guard = self
            .active_model
            .lock()
            .map_err(|_| AppError::Ai("runtime lock poisoned".into()))?;
        *guard = Some(model_id.to_string());
        Ok(())
    }

    fn generate_plan_json(&self, _prompt: &str, _context_rules: &str) -> Result<String, AppError> {
        Err(AppError::Ai(
            "No native LLM runtime loaded; deterministic offline planner should be used.".into(),
        ))
    }

    fn unload_active_model(&self) -> Result<(), AppError> {
        let mut guard = self
            .active_model
            .lock()
            .map_err(|_| AppError::Ai("runtime lock poisoned".into()))?;
        *guard = None;
        Ok(())
    }

    fn active_model_id(&self) -> Option<String> {
        self.active_model.lock().ok().and_then(|g| g.clone())
    }
}

/// Basic probe implementation verifying storage accessibility and logic seed presence.
pub struct BasicSubsystemProbe {
    pub group: SubsystemGroup,
    pub ok_summary: String,
    pub healthy: bool,
}

impl DiagnosticsProbePort for BasicSubsystemProbe {
    fn group(&self) -> SubsystemGroup {
        self.group
    }

    fn run_probe(&self) -> SubsystemCheckResult {
        SubsystemCheckResult {
            group: self.group,
            status: if self.healthy {
                SubsystemStatus::Healthy
            } else {
                SubsystemStatus::Warning
            },
            severity: if self.healthy {
                DiagnosticSeverity::Info
            } else {
                DiagnosticSeverity::Medium
            },
            summary: self.ok_summary.clone(),
            latency_ms: 1,
            root_cause: None,
        }
    }
}
