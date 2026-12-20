//! Infrastructure Adapters implementing `lokara_app` Trait Ports:
//! - Atomic filesystem `ProjectStore` with `.tmp` -> SHA-256 -> `history/` snapshot -> rename
//! - `WorldLogicFileStore` seeding `WORLD_LOGIC_MASTER.md` without overwriting active edits
//! - `ScopedDiagnosticsExporter` writing sanitized human-readable `.txt` reports
//! - `NoopOfflineModelRuntime` allowing deterministic offline use with zero LLMs

pub mod export_interchange;

use lokara_app::{
    AppError, DiagnosticsProbePort, LogicRepository, ModelRuntimePort, ProjectRepository,
};
use lokara_domain::diagnostics_model::{
    DiagnosticSeverity, SubsystemCheckResult, SubsystemGroup, SubsystemStatus,
};
use lokara_domain::geometry::{MeshBuffer, PrintValidationReport};
use lokara_domain::lifecycle::UiSessionState;
use lokara_domain::logic::testing_history::{
    compare_logic_revisions, LogicMarkdownExport, LogicRecoveryReport, LogicRevisionDiff,
    LogicRevisionEntry,
};
use lokara_domain::logic::{
    evaluate_rule_validation_and_tests, parse_world_logic_markdown, LogicStorageStatus,
    RuleRegistry,
};
use lokara_domain::project::{
    validate_project_id, verify_unique_object_ids, CameraShotsFile, CameraTimelineFile,
    DataClassification, ProjectDomainError, ProjectHealthStatus, ProjectIntegrityReport,
    ProjectInventoryItem, ProjectManifest, ProjectMigrationPolicy, ProjectPathEntry,
    ProjectStorageBreakdown, ProjectStructureSnapshot, StoryBriefFile, StoryPlanFile,
    WorldMetadataFile, CURRENT_PROJECT_SCHEMA_VERSION, PROJECT_STANDARD_DIRS,
    PROJECT_STANDARD_FILES,
};
use lokara_engine::{generate_vertical_slice_scene, SceneGraph};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Mutex;

fn map_write_io_err(e: std::io::Error) -> AppError {
    if e.kind() == std::io::ErrorKind::StorageFull || e.raw_os_error() == Some(28) {
        AppError::InsufficientStorage {
            required_mb: 16,
            available_mb: 0,
            detail: e.to_string(),
        }
    } else {
        AppError::Project(e.to_string())
    }
}

fn sha256_hex(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    format!("{:x}", hasher.finalize())
}

/// Atomic write helper: validates non-empty payload, writes `.tmp`, flushes, snapshots existing file, and renames.
pub fn atomic_write_with_snapshot(
    target_path: &Path,
    snapshot_dir: Option<&Path>,
    bytes: &[u8],
) -> Result<String, AppError> {
    if bytes.is_empty() {
        return Err(AppError::Project(
            "refusing to commit empty 0-byte payload during atomic write".into(),
        ));
    }
    if let Some(parent) = target_path.parent() {
        fs::create_dir_all(parent).map_err(map_write_io_err)?;
    }

    let checksum = sha256_hex(bytes);

    let tmp_name = target_path
        .file_name()
        .map(|n| format!("{}.tmp", n.to_string_lossy()))
        .unwrap_or_else(|| "write.tmp".to_string());
    let tmp_path = target_path.with_file_name(tmp_name);
    {
        let mut f = fs::File::create(&tmp_path).map_err(map_write_io_err)?;
        f.write_all(bytes).map_err(map_write_io_err)?;
        f.sync_all().map_err(map_write_io_err)?;
    }

    if target_path.exists() {
        if let Some(snap_dir) = snapshot_dir {
            fs::create_dir_all(snap_dir).map_err(map_write_io_err)?;
            if let Some(name) = target_path.file_name() {
                let snap_path = snap_dir.join(format!("{}.bak", name.to_string_lossy()));
                fs::copy(target_path, snap_path).map_err(map_write_io_err)?;
            }
        }
    }

    fs::rename(&tmp_path, target_path).map_err(map_write_io_err)?;
    if let Some(parent) = target_path.parent() {
        if let Ok(dir_handle) = fs::File::open(parent) {
            let _ = dir_handle.sync_all();
        }
    }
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
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        Ok(self.root_dir.join(project_id))
    }

    fn dir_size_recursive(path: &Path) -> u64 {
        let mut total = 0u64;
        if let Ok(entries) = fs::read_dir(path) {
            for entry in entries.flatten() {
                let p = entry.path();
                if p.is_dir() {
                    total = total.saturating_add(Self::dir_size_recursive(&p));
                } else if let Ok(meta) = entry.metadata() {
                    total = total.saturating_add(meta.len());
                }
            }
        }
        total
    }

    /// Detects schema version even when full `ProjectManifest` fails deserialization due to newer fields.
    fn peek_schema_version(raw: &str) -> Option<u32> {
        let v: serde_json::Value = serde_json::from_str(raw).ok()?;
        v.get("schema_version")
            .and_then(|s| s.as_u64())
            .map(|n| n.min(u32::MAX as u64) as u32)
    }

    /// Recovers `project.json` from `history/project.json.bak` if primary manifest is missing/corrupt.
    pub fn recover_manifest_from_snapshot(
        &self,
        project_id: &str,
    ) -> Result<ProjectManifest, AppError> {
        let dir = self.project_dir(project_id)?;
        let bak = dir.join("history").join("project.json.bak");
        let raw = fs::read_to_string(&bak).map_err(|e| AppError::NeedsRecovery {
            project_id: project_id.to_string(),
            reason: e.to_string(),
        })?;
        if let Some(ver) = Self::peek_schema_version(&raw) {
            if ver == 0 || ver > CURRENT_PROJECT_SCHEMA_VERSION {
                return Err(AppError::UnsupportedProjectVersion {
                    project_id: project_id.to_string(),
                    found: ver,
                    max_supported: CURRENT_PROJECT_SCHEMA_VERSION,
                });
            }
        }
        let manifest: ProjectManifest =
            serde_json::from_str(&raw).map_err(|e| AppError::NeedsRecovery {
                project_id: project_id.to_string(),
                reason: e.to_string(),
            })?;
        manifest.validate().map_err(|e| AppError::NeedsRecovery {
            project_id: project_id.to_string(),
            reason: e.to_string(),
        })?;
        Ok(manifest)
    }

    /// Atomically persists durable generated-world state (`world/world_state.json`)
    /// with `.tmp` write, `fsync`, `.bak` recovery snapshot in `history/`, and SHA-256 sidecar.
    pub fn save_world_state(
        &self,
        project_id: &str,
        state: &lokara_engine::world_persistence::SavedWorldState,
    ) -> Result<String, AppError> {
        state.validate().map_err(AppError::Project)?;
        let dir = self.project_dir(project_id)?;
        let world_dir = dir.join("world");
        let snap_dir = dir.join("history");
        let target = world_dir.join("world_state.json");
        let mut normalized = state.clone();
        normalized.recompute_checksum();
        let json =
            serde_json::to_vec_pretty(&normalized).map_err(|e| AppError::Project(e.to_string()))?;
        let sha = atomic_write_with_snapshot(&target, Some(&snap_dir), &json)?;
        let sha_path = world_dir.join("world_state.json.sha256");
        let _ = atomic_write_with_snapshot(&sha_path, None, sha.as_bytes());
        Ok(normalized.content_checksum_hex)
    }

    /// Loads durable generated-world state, automatically recovering from `history/world_state.json.bak`
    /// if the primary file is corrupt or truncated.
    pub fn load_world_state(
        &self,
        project_id: &str,
    ) -> Result<Option<lokara_engine::world_persistence::SavedWorldState>, AppError> {
        let dir = self.project_dir(project_id)?;
        let primary = dir.join("world").join("world_state.json");
        let backup = dir.join("history").join("world_state.json.bak");
        let try_parse = |p: &Path| -> Option<lokara_engine::world_persistence::SavedWorldState> {
            let raw = fs::read_to_string(p).ok()?;
            let parsed: lokara_engine::world_persistence::SavedWorldState =
                serde_json::from_str(&raw).ok()?;
            parsed.validate().ok()?;
            Some(parsed)
        };
        if primary.exists() {
            if let Some(ws) = try_parse(&primary) {
                return Ok(Some(ws));
            }
            if let Some(ws) = try_parse(&backup) {
                return Ok(Some(ws));
            }
            return Err(AppError::NeedsRecovery {
                project_id: project_id.to_string(),
                reason: "world_state.json and backup snapshot are both unreadable".into(),
            });
        }
        Ok(None)
    }

    /// Atomically persists durable territory identities (`world/territories.json`)
    /// with validation, `.bak` snapshot, and SHA-256 sidecar (fixes P0 Save Identity).
    pub fn save_territory_identities(
        &self,
        project_id: &str,
        records: &[lokara_engine::world_persistence::SavedTerritoryIdentity],
    ) -> Result<usize, AppError> {
        for r in records {
            r.validate().map_err(AppError::Project)?;
        }
        let dir = self.project_dir(project_id)?;
        let world_dir = dir.join("world");
        let snap_dir = dir.join("history");
        let target = world_dir.join("territories.json");
        let json =
            serde_json::to_vec_pretty(records).map_err(|e| AppError::Project(e.to_string()))?;
        let sha = atomic_write_with_snapshot(&target, Some(&snap_dir), &json)?;
        let sha_path = world_dir.join("territories.json.sha256");
        let _ = atomic_write_with_snapshot(&sha_path, None, sha.as_bytes());
        Ok(records.len())
    }

    /// Loads durable territory identities, recovering from `history/territories.json.bak` if corrupt.
    pub fn load_territory_identities(
        &self,
        project_id: &str,
    ) -> Result<Vec<lokara_engine::world_persistence::SavedTerritoryIdentity>, AppError> {
        let dir = self.project_dir(project_id)?;
        let primary = dir.join("world").join("territories.json");
        let backup = dir.join("history").join("territories.json.bak");
        let try_parse =
            |p: &Path| -> Option<Vec<lokara_engine::world_persistence::SavedTerritoryIdentity>> {
                let raw = fs::read_to_string(p).ok()?;
                let list: Vec<lokara_engine::world_persistence::SavedTerritoryIdentity> =
                    serde_json::from_str(&raw).ok()?;
                if list.iter().all(|r| r.validate().is_ok()) {
                    Some(list)
                } else {
                    None
                }
            };
        if primary.exists() {
            if let Some(list) = try_parse(&primary) {
                return Ok(list);
            }
            if let Some(list) = try_parse(&backup) {
                return Ok(list);
            }
            return Err(AppError::NeedsRecovery {
                project_id: project_id.to_string(),
                reason: "territories.json and backup snapshot are both unreadable".into(),
            });
        }
        Ok(Vec::new())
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
        let json =
            serde_json::to_vec_pretty(manifest).map_err(|e| AppError::Project(e.to_string()))?;
        let checksum = atomic_write_with_snapshot(&manifest_path, Some(&history), &json)?;
        let sha_path = dir.join("project.sha256");
        let _ = atomic_write_with_snapshot(&sha_path, None, checksum.as_bytes());
        Ok(())
    }

    fn load_manifest(&self, project_id: &str) -> Result<ProjectManifest, AppError> {
        let dir = self.project_dir(project_id)?;
        let manifest_path = dir.join("project.json");
        match fs::read_to_string(&manifest_path) {
            Ok(raw) => {
                if let Some(ver) = Self::peek_schema_version(&raw) {
                    if ver == 0 || ver > CURRENT_PROJECT_SCHEMA_VERSION {
                        return Err(AppError::UnsupportedProjectVersion {
                            project_id: project_id.to_string(),
                            found: ver,
                            max_supported: CURRENT_PROJECT_SCHEMA_VERSION,
                        });
                    }
                }
                match serde_json::from_str::<ProjectManifest>(&raw) {
                    Ok(m) => match m.validate() {
                        Ok(()) => Ok(m),
                        Err(ProjectDomainError::UnsupportedSchemaVersion {
                            found,
                            max_supported,
                        }) => Err(AppError::UnsupportedProjectVersion {
                            project_id: project_id.to_string(),
                            found,
                            max_supported,
                        }),
                        Err(_) => self.recover_manifest_from_snapshot(project_id),
                    },
                    Err(_) => self.recover_manifest_from_snapshot(project_id),
                }
            }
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

    fn inspect_inventory(&self) -> Result<Vec<ProjectInventoryItem>, AppError> {
        if !self.root_dir.exists() {
            return Ok(Vec::new());
        }
        let mut items = Vec::new();
        let entries = fs::read_dir(&self.root_dir).map_err(|e| AppError::Project(e.to_string()))?;
        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_dir() {
                continue;
            }
            let Some(name) = entry.file_name().to_str().map(|s| s.to_string()) else {
                continue;
            };
            if validate_project_id(&name).is_err() {
                continue;
            }
            let storage_bytes = Self::dir_size_recursive(&path);
            let bak_exists = path.join("history").join("project.json.bak").exists();
            let node_count = self.load_scene(&name).map(|s| s.nodes.len()).unwrap_or(0);
            let raw_primary = fs::read_to_string(path.join("project.json")).ok();
            let detected_ver = raw_primary.as_deref().and_then(Self::peek_schema_version);

            match raw_primary
                .as_deref()
                .and_then(|r| serde_json::from_str::<ProjectManifest>(r).ok())
            {
                Some(m) if m.validate().is_ok() => {
                    items.push(ProjectInventoryItem {
                        project_id: name,
                        status: ProjectHealthStatus::Ok,
                        detected_schema_version: Some(m.schema_version),
                        storage_bytes,
                        node_count,
                        has_backup_snapshot: bak_exists,
                        diagnostic_message: None,
                        manifest: Some(m),
                    });
                }
                _ => {
                    if let Some(ver) = detected_ver {
                        if ver == 0 || ver > CURRENT_PROJECT_SCHEMA_VERSION {
                            items.push(ProjectInventoryItem {
                                project_id: name,
                                status: ProjectHealthStatus::UnsupportedVersion,
                                manifest: None,
                                detected_schema_version: Some(ver),
                                storage_bytes,
                                node_count,
                                has_backup_snapshot: bak_exists,
                                diagnostic_message: Some(format!(
                                    "Unsupported project schema v{ver} (max supported v{CURRENT_PROJECT_SCHEMA_VERSION}). Update LOKARA to open safely."
                                )),
                            });
                            continue;
                        }
                    }
                    items.push(ProjectInventoryItem {
                        project_id: name,
                        status: ProjectHealthStatus::NeedsRecovery,
                        manifest: None,
                        detected_schema_version: detected_ver,
                        storage_bytes,
                        node_count,
                        has_backup_snapshot: bak_exists,
                        diagnostic_message: Some(if bak_exists {
                            "Primary project.json missing or corrupted; backup snapshot is available for recovery.".into()
                        } else {
                            "Primary project.json damaged with no backup; deterministic seed recovery available.".into()
                        }),
                    });
                }
            }
        }
        items.sort_by(|a, b| {
            let a_ts = a
                .manifest
                .as_ref()
                .map(|m| m.last_opened_utc.as_str())
                .unwrap_or("");
            let b_ts = b
                .manifest
                .as_ref()
                .map(|m| m.last_opened_utc.as_str())
                .unwrap_or("");
            b_ts.cmp(a_ts)
        });
        Ok(items)
    }

    fn save_scene(&self, scene: &SceneGraph) -> Result<(), AppError> {
        let dir = self.project_dir(&scene.project_id)?;
        let history = dir.join("history");
        let scene_path = dir.join("world").join("scene_graph.json");
        let json =
            serde_json::to_vec_pretty(scene).map_err(|e| AppError::Project(e.to_string()))?;
        let checksum = atomic_write_with_snapshot(&scene_path, Some(&history), &json)?;
        let sha_path = dir.join("world").join("scene_graph.sha256");
        let _ = atomic_write_with_snapshot(&sha_path, None, checksum.as_bytes());
        Ok(())
    }

    fn load_scene(&self, project_id: &str) -> Result<SceneGraph, AppError> {
        let dir = self.project_dir(project_id)?;
        let scene_path = dir.join("world").join("scene_graph.json");
        match fs::read_to_string(&scene_path)
            .ok()
            .and_then(|r| serde_json::from_str::<SceneGraph>(&r).ok())
        {
            Some(scene) => Ok(scene),
            None => {
                let bak = dir.join("history").join("scene_graph.json.bak");
                let raw = fs::read_to_string(&bak).map_err(|e| AppError::Project(e.to_string()))?;
                serde_json::from_str(&raw).map_err(|e| AppError::Project(e.to_string()))
            }
        }
    }

    fn compute_storage_bytes(&self, project_id: &str) -> Result<u64, AppError> {
        let dir = self.project_dir(project_id)?;
        Ok(Self::dir_size_recursive(&dir))
    }

    fn delete_project(&self, project_id: &str) -> Result<(), AppError> {
        let dir = self.project_dir(project_id)?;
        if dir.exists() {
            fs::remove_dir_all(&dir).map_err(|e| AppError::Project(e.to_string()))?;
        }
        Ok(())
    }

    fn duplicate_project_files(
        &self,
        source_id: &str,
        dest_manifest: &ProjectManifest,
        dest_scene: &SceneGraph,
    ) -> Result<(), AppError> {
        let _ = self.project_dir(source_id)?;
        let dest_dir = self.project_dir(&dest_manifest.project_id)?;
        if dest_dir.exists() {
            return Err(AppError::Project(format!(
                "destination project '{}' already exists",
                dest_manifest.project_id
            )));
        }
        self.save_manifest(dest_manifest)?;
        self.save_scene(dest_scene)?;
        Ok(())
    }

    fn recover_project(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError> {
        let dir = self.project_dir(project_id)?;
        if let Ok(raw) = fs::read_to_string(dir.join("project.json")) {
            if let Some(ver) = Self::peek_schema_version(&raw) {
                if ver == 0 || ver > CURRENT_PROJECT_SCHEMA_VERSION {
                    return Err(AppError::UnsupportedProjectVersion {
                        project_id: project_id.to_string(),
                        found: ver,
                        max_supported: CURRENT_PROJECT_SCHEMA_VERSION,
                    });
                }
            }
        }

        let mut manifest = match self.recover_manifest_from_snapshot(project_id) {
            Ok(m) => m,
            Err(e @ AppError::UnsupportedProjectVersion { .. }) => return Err(e),
            Err(_) => ProjectManifest::new(
                project_id,
                format!("Recovered: {project_id}"),
                "Recovered after missing or unreadable manifest snapshot.",
                98765,
                timestamp_utc,
            )
            .map_err(|e| AppError::Project(e.to_string()))?,
        };
        manifest.project_id = project_id.to_string();
        manifest.mark_opened(timestamp_utc);
        self.save_manifest(&manifest)?;

        let scene = match self.load_scene(project_id) {
            Ok(s) => {
                if !dir.join("world").join("scene_graph.sha256").is_file() {
                    self.save_scene(&s)?;
                }
                s
            }
            Err(_) => {
                let rebuilt = generate_vertical_slice_scene(
                    &manifest.project_id,
                    manifest.deterministic_seed,
                );
                self.save_scene(&rebuilt)?;
                rebuilt
            }
        };

        let _ = self.cleanup_orphan_tmp_files(project_id);
        let _ = self.scaffold_project_structure(&manifest, &manifest.description);
        let storage_bytes = Self::dir_size_recursive(&dir);
        let bak_exists = dir.join("history").join("project.json.bak").exists();
        Ok(ProjectInventoryItem {
            project_id: manifest.project_id.clone(),
            status: ProjectHealthStatus::Ok,
            detected_schema_version: Some(manifest.schema_version),
            storage_bytes,
            node_count: scene.nodes.len(),
            has_backup_snapshot: bak_exists,
            diagnostic_message: None,
            manifest: Some(manifest),
        })
    }

    fn scaffold_project_structure(
        &self,
        manifest: &ProjectManifest,
        story_brief: &str,
    ) -> Result<ProjectStructureSnapshot, AppError> {
        let dir = self.project_dir(&manifest.project_id)?;
        for rel in PROJECT_STANDARD_DIRS {
            fs::create_dir_all(dir.join(rel)).map_err(|e| AppError::Project(e.to_string()))?;
        }
        Self::seed_json_if_missing(
            &dir,
            "story/brief.json",
            &StoryBriefFile::from_manifest(manifest, story_brief),
        )?;
        Self::seed_json_if_missing(
            &dir,
            "story/story_plan.json",
            &StoryPlanFile::from_manifest(manifest),
        )?;
        Self::seed_json_if_missing(
            &dir,
            "world/world.json",
            &WorldMetadataFile::from_manifest(manifest),
        )?;
        Self::seed_json_if_missing(
            &dir,
            "camera/shots.json",
            &CameraShotsFile::default_for_project(&manifest.project_id),
        )?;
        Self::seed_json_if_missing(
            &dir,
            "camera/timeline.json",
            &CameraTimelineFile::default_for_project(&manifest.project_id),
        )?;
        self.inspect_project_structure(&manifest.project_id)
    }

    fn inspect_project_structure(
        &self,
        project_id: &str,
    ) -> Result<ProjectStructureSnapshot, AppError> {
        let dir = self.project_dir(project_id)?;
        let manifest = self.load_manifest(project_id)?;
        let scene = self.load_scene(project_id).ok();
        let (stable_object_id_count, unique_object_ids_verified) = match scene.as_ref() {
            Some(s) => match verify_unique_object_ids(s.nodes.iter().map(|n| n.object_id.as_str()))
            {
                Ok(n) => (n, true),
                Err(_) => (s.nodes.len(), false),
            },
            None => (0, false),
        };

        let cache_bytes = Self::dir_size_recursive(&dir.join("generated"));
        let exports_bytes = Self::dir_size_recursive(&dir.join("exports"));
        let history_bytes = Self::dir_size_recursive(&dir.join("history"));
        let total_bytes = Self::dir_size_recursive(&dir);
        let source_bytes = total_bytes.saturating_sub(cache_bytes + exports_bytes + history_bytes);

        let mut entries =
            Vec::with_capacity(PROJECT_STANDARD_DIRS.len() + PROJECT_STANDARD_FILES.len());
        for rel in PROJECT_STANDARD_FILES {
            let full = dir.join(rel);
            let exists = full.is_file();
            let size_bytes = if exists {
                fs::metadata(&full).map(|m| m.len()).unwrap_or(0)
            } else {
                0
            };
            entries.push(ProjectPathEntry {
                relative_path: rel.to_string(),
                is_dir: false,
                classification: DataClassification::for_relative_path(rel),
                exists,
                size_bytes,
            });
        }
        for rel in PROJECT_STANDARD_DIRS {
            let full = dir.join(rel);
            let exists = full.is_dir();
            let size_bytes = if exists {
                Self::dir_size_recursive(&full)
            } else {
                0
            };
            entries.push(ProjectPathEntry {
                relative_path: format!("{rel}/"),
                is_dir: true,
                classification: DataClassification::for_relative_path(rel),
                exists,
                size_bytes,
            });
        }

        Ok(ProjectStructureSnapshot {
            project_id: manifest.project_id,
            schema_version: manifest.schema_version,
            revision: manifest.revision,
            deterministic_seed: manifest.deterministic_seed,
            generator_version: manifest.generator_version,
            engine_version: manifest.engine_version,
            stable_object_id_count,
            unique_object_ids_verified,
            storage: ProjectStorageBreakdown {
                source_bytes,
                cache_bytes,
                exports_bytes,
                history_bytes,
                total_bytes,
            },
            migration_policy: ProjectMigrationPolicy::v1(),
            entries,
        })
    }

    fn clear_generated_cache(
        &self,
        project_id: &str,
    ) -> Result<ProjectStructureSnapshot, AppError> {
        let dir = self.project_dir(project_id)?;
        let cache_dir = dir.join("generated");
        if cache_dir.exists() {
            for item in fs::read_dir(&cache_dir)
                .map_err(|e| AppError::Project(e.to_string()))?
                .flatten()
            {
                let p = item.path();
                if p.is_dir() {
                    fs::remove_dir_all(&p).map_err(|e| AppError::Project(e.to_string()))?;
                } else {
                    fs::remove_file(&p).map_err(|e| AppError::Project(e.to_string()))?;
                }
            }
        }
        fs::create_dir_all(&cache_dir).map_err(|e| AppError::Project(e.to_string()))?;
        self.inspect_project_structure(project_id)
    }

    fn verify_project_integrity(
        &self,
        project_id: &str,
        available_storage_mb: u64,
    ) -> Result<ProjectIntegrityReport, AppError> {
        let dir = self.project_dir(project_id)?;
        let manifest_path = dir.join("project.json");
        let manifest_sha_path = dir.join("project.sha256");
        let scene_path = dir.join("world").join("scene_graph.json");
        let scene_sha_path = dir.join("world").join("scene_graph.sha256");

        let manifest_checksum_valid = fs::read_to_string(&manifest_sha_path)
            .ok()
            .and_then(|hex| verify_file_sha256(&manifest_path, &hex).ok())
            .unwrap_or(false);
        let scene_checksum_valid = fs::read_to_string(&scene_sha_path)
            .ok()
            .and_then(|hex| verify_file_sha256(&scene_path, &hex).ok())
            .unwrap_or(false);

        let manifest_backup_present = dir.join("history").join("project.json.bak").is_file();
        let scene_backup_present = dir.join("history").join("scene_graph.json.bak").is_file();

        let mut orphan_tmp_files = Vec::new();
        Self::collect_orphan_tmp_files(&dir, &dir, &mut orphan_tmp_files);
        let storage_exhaustion_risk = available_storage_mb < 64;
        let integrity_passed = manifest_checksum_valid
            && scene_checksum_valid
            && orphan_tmp_files.is_empty()
            && !storage_exhaustion_risk;

        let summary = if integrity_passed {
            format!(
                "SHA-256 checksums verified ({} MB free, 0 incomplete .tmp files).",
                available_storage_mb
            )
        } else {
            format!(
                "Integrity alert: manifest_sha={}, scene_sha={}, orphan_tmp={}, free_mb={}",
                manifest_checksum_valid,
                scene_checksum_valid,
                orphan_tmp_files.len(),
                available_storage_mb
            )
        };

        Ok(ProjectIntegrityReport {
            project_id: project_id.to_string(),
            manifest_checksum_valid,
            scene_checksum_valid,
            manifest_backup_present,
            scene_backup_present,
            orphan_tmp_files,
            available_storage_mb,
            storage_exhaustion_risk,
            integrity_passed,
            summary,
        })
    }

    fn cleanup_orphan_tmp_files(&self, project_id: &str) -> Result<usize, AppError> {
        let dir = self.project_dir(project_id)?;
        let mut orphans = Vec::new();
        Self::collect_orphan_tmp_files(&dir, &dir, &mut orphans);
        let mut removed = 0usize;
        for rel in orphans {
            let full = dir.join(&rel);
            if full.is_file() && fs::remove_file(&full).is_ok() {
                removed += 1;
            }
        }
        Ok(removed)
    }
}

impl FileProjectRepository {
    fn collect_orphan_tmp_files(root: &Path, cur: &Path, out: &mut Vec<String>) {
        if let Ok(entries) = fs::read_dir(cur) {
            for entry in entries.flatten() {
                let p = entry.path();
                if p.is_dir() {
                    Self::collect_orphan_tmp_files(root, &p, out);
                } else if let Some(ext) = p.extension().and_then(|e| e.to_str()) {
                    if ext == "tmp" || ext == "part" {
                        if let Ok(rel) = p.strip_prefix(root) {
                            out.push(rel.to_string_lossy().replace('\\', "/"));
                        }
                    }
                }
            }
        }
    }
    fn seed_json_if_missing<T: Serialize>(
        project_dir: &Path,
        rel_path: &str,
        value: &T,
    ) -> Result<(), AppError> {
        let full = project_dir.join(rel_path);
        if full.exists() {
            return Ok(());
        }
        let bytes =
            serde_json::to_vec_pretty(value).map_err(|e| AppError::Project(e.to_string()))?;
        atomic_write_with_snapshot(&full, None, &bytes)?;
        Ok(())
    }
}

pub struct FileLogicRepository {
    active_file: PathBuf,
    legacy_file: PathBuf,
    history_dir: PathBuf,
}

impl FileLogicRepository {
    pub fn new(storage_dir: impl Into<PathBuf>) -> Self {
        let dir: PathBuf = storage_dir.into();
        Self {
            active_file: dir.join("WORLD_LOGIC_ACTIVE.md"),
            legacy_file: dir.join("WORLD_LOGIC_MASTER.md"),
            history_dir: dir.join("logic_history"),
        }
    }

    fn recovery_file(&self) -> PathBuf {
        self.history_dir.join("WORLD_LOGIC_ACTIVE.md.bak")
    }

    fn revisions_dir(&self) -> PathBuf {
        self.history_dir.join("revisions")
    }

    fn revisions_index_file(&self) -> PathBuf {
        self.revisions_dir().join("index.json")
    }

    fn is_safe_revision_id(rev_id: &str) -> bool {
        !rev_id.is_empty()
            && rev_id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
    }

    fn load_revision_index(&self) -> Vec<LogicRevisionEntry> {
        let path = self.revisions_index_file();
        if let Ok(raw) = fs::read_to_string(path) {
            if let Ok(entries) = serde_json::from_str::<Vec<LogicRevisionEntry>>(&raw) {
                return entries;
            }
        }
        Vec::new()
    }

    fn save_revision_index(&self, entries: &[LogicRevisionEntry]) -> Result<(), AppError> {
        let bytes =
            serde_json::to_vec_pretty(entries).map_err(|e| AppError::Logic(e.to_string()))?;
        atomic_write_with_snapshot(&self.revisions_index_file(), None, &bytes)?;
        Ok(())
    }

    fn record_revision(
        &self,
        markdown: &str,
        reason: &str,
    ) -> Result<LogicRevisionEntry, AppError> {
        let reg = Self::validate_markdown_strict(markdown)?;
        let sha256 = sha256_hex(markdown.as_bytes());
        let mut entries = self.load_revision_index();
        let next_num = entries.len() + 1;
        let rev_id = format!("rev_{next_num:04}");
        let rev_path = self.revisions_dir().join(format!("{rev_id}.md"));
        atomic_write_with_snapshot(&rev_path, None, markdown.as_bytes())?;
        let entry = LogicRevisionEntry {
            revision_id: rev_id,
            created_at_utc: format!("seq-{next_num:04}"),
            reason: reason.to_string(),
            rule_count: reg.list_all().len(),
            sha256,
            byte_size: markdown.len(),
        };
        entries.push(entry.clone());
        self.save_revision_index(&entries)?;
        Ok(entry)
    }

    fn read_revision_markdown(&self, rev_id: &str) -> Result<(String, String), AppError> {
        if rev_id == "active" {
            let md = self.read_active_markdown()?;
            let sha = sha256_hex(md.as_bytes());
            return Ok((md, sha));
        }
        if !Self::is_safe_revision_id(rev_id) {
            return Err(AppError::Logic(format!("Invalid revision ID '{rev_id}'.")));
        }
        let entries = self.load_revision_index();
        let Some(entry) = entries.into_iter().find(|e| e.revision_id == rev_id) else {
            return Err(AppError::Logic(format!("Revision '{rev_id}' not found.")));
        };
        let rev_path = self.revisions_dir().join(format!("{rev_id}.md"));
        let md = fs::read_to_string(&rev_path).map_err(|e| AppError::Logic(e.to_string()))?;
        let actual_sha = sha256_hex(md.as_bytes());
        if actual_sha != entry.sha256 {
            return Err(AppError::Logic(format!(
                "Revision '{rev_id}' SHA-256 checksum mismatch (expected {}, got {actual_sha}).",
                entry.sha256
            )));
        }
        Ok((md, actual_sha))
    }

    fn validate_markdown_strict(markdown: &str) -> Result<RuleRegistry, AppError> {
        let rules =
            parse_world_logic_markdown(markdown).map_err(|e| AppError::Logic(e.to_string()))?;
        let reg = RuleRegistry::from_rules(rules).map_err(|e| AppError::Logic(e.to_string()))?;
        let existing_ids: std::collections::HashSet<String> =
            reg.list_all().into_iter().map(|r| r.id.clone()).collect();
        for rule in reg.list_all() {
            let eval = evaluate_rule_validation_and_tests(rule, &existing_ids);
            if !eval.valid_schema || !eval.expression_parsed || eval.tests_failed > 0 {
                return Err(AppError::Logic(format!(
                    "Rule '{}' failed validation/tests; keeping previous active rules: {}",
                    rule.id, eval.summary
                )));
            }
        }
        Ok(reg)
    }
}

/// Atomic persistence for last safe UI session state & active project ID across process kill (Phase 1.4).
pub struct FileUiSessionStore {
    state_file: PathBuf,
    history_dir: PathBuf,
}

impl FileUiSessionStore {
    pub fn new(storage_dir: impl Into<PathBuf>) -> Self {
        let dir: PathBuf = storage_dir.into();
        Self {
            state_file: dir.join("ui_state.json"),
            history_dir: dir.join("history"),
        }
    }

    pub fn save_state(&self, state: &UiSessionState) -> Result<(), AppError> {
        state.validate().map_err(AppError::Project)?;
        let json =
            serde_json::to_vec_pretty(state).map_err(|e| AppError::Project(e.to_string()))?;
        atomic_write_with_snapshot(&self.state_file, Some(&self.history_dir), &json)?;
        Ok(())
    }

    pub fn load_state(&self) -> Result<UiSessionState, AppError> {
        if let Ok(raw) = fs::read_to_string(&self.state_file) {
            if let Ok(s) = serde_json::from_str::<UiSessionState>(&raw) {
                if s.validate().is_ok() {
                    return Ok(s);
                }
            }
        }
        let bak = self.history_dir.join("ui_state.json.bak");
        if let Ok(raw) = fs::read_to_string(&bak) {
            if let Ok(s) = serde_json::from_str::<UiSessionState>(&raw) {
                if s.validate().is_ok() {
                    return Ok(s);
                }
            }
        }
        Ok(UiSessionState::default())
    }
}

impl LogicRepository for FileLogicRepository {
    fn ensure_seed_initialized(&self, seed_markdown: &str) -> Result<(), AppError> {
        if self.active_file.exists() {
            // Constitution & Spec §10.1 (3.2.4): Never overwrite existing active copy on normal startup.
            return Ok(());
        }
        // Preserve edits from pre-3.2 installations storing WORLD_LOGIC_MASTER.md in writable storage.
        if self.legacy_file.exists() {
            if let Ok(legacy_md) = fs::read_to_string(&self.legacy_file) {
                if Self::validate_markdown_strict(&legacy_md).is_ok() {
                    atomic_write_with_snapshot(&self.active_file, None, legacy_md.as_bytes())?;
                    return Ok(());
                }
            }
        }
        Self::validate_markdown_strict(seed_markdown)?;
        atomic_write_with_snapshot(&self.active_file, None, seed_markdown.as_bytes())?;
        Ok(())
    }

    fn active_copy_exists(&self) -> bool {
        self.active_file.exists()
    }

    fn recovery_copy_exists(&self) -> bool {
        self.recovery_file().exists()
    }

    fn read_active_markdown(&self) -> Result<String, AppError> {
        fs::read_to_string(&self.active_file).map_err(|e| AppError::Logic(e.to_string()))
    }

    fn commit_validated_markdown(&self, next_markdown: &str) -> Result<(), AppError> {
        // 3.2.7 & 3.8.3: Validate strictly (schema + AST + unit tests) BEFORE modifying history or active file.
        Self::validate_markdown_strict(next_markdown)?;
        if let Ok(prev_md) = self.read_active_markdown() {
            if Self::validate_markdown_strict(&prev_md).is_ok() {
                let _ = self.record_revision(&prev_md, "pre_commit");
            }
        }
        // 3.2.6: atomic_write_with_snapshot writes `.bak` recovery snapshot before atomic rename.
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            next_markdown.as_bytes(),
        )?;
        let _ = self.record_revision(next_markdown, "commit_validated_markdown");
        Ok(())
    }

    fn status(
        &self,
        seed_markdown: &str,
        last_operation: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let seed_reg = Self::validate_markdown_strict(seed_markdown)?;
        let seed_sha = sha256_hex(seed_markdown.as_bytes());
        let active_exists = self.active_copy_exists();
        let recovery_exists = self.recovery_copy_exists();

        if !active_exists {
            return Ok(LogicStorageStatus {
                active_copy_exists: false,
                active_file_name: "WORLD_LOGIC_ACTIVE.md".into(),
                recovery_copy_exists: recovery_exists,
                recovery_file_name: "logic_history/WORLD_LOGIC_ACTIVE.md.bak".into(),
                active_rule_count: 0,
                seed_rule_count: seed_reg.list_all().len(),
                customized_from_seed: false,
                active_sha256: String::new(),
                seed_sha256: seed_sha,
                last_operation: last_operation.into(),
                status_summary: "Active copy missing; re-initialize from seed asset.".into(),
            });
        }

        let active_md = self.read_active_markdown()?;
        let active_reg = Self::validate_markdown_strict(&active_md)?;
        let active_sha = sha256_hex(active_md.as_bytes());
        let customized = active_sha != seed_sha;
        let active_count = active_reg.list_all().len();

        let status_summary = if customized {
            format!(
                "Active copy WORLD_LOGIC_ACTIVE.md customized ({active_count} rules); master seed asset untouched."
            )
        } else {
            format!("Active copy WORLD_LOGIC_ACTIVE.md matches master seed ({active_count} rules).")
        };

        Ok(LogicStorageStatus {
            active_copy_exists: true,
            active_file_name: "WORLD_LOGIC_ACTIVE.md".into(),
            recovery_copy_exists: recovery_exists,
            recovery_file_name: "logic_history/WORLD_LOGIC_ACTIVE.md.bak".into(),
            active_rule_count: active_count,
            seed_rule_count: seed_reg.list_all().len(),
            customized_from_seed: customized,
            active_sha256: active_sha,
            seed_sha256: seed_sha,
            last_operation: last_operation.into(),
            status_summary,
        })
    }

    fn restore_default_seed(&self, seed_markdown: &str) -> Result<LogicStorageStatus, AppError> {
        Self::validate_markdown_strict(seed_markdown)?;
        // Creates recovery copy of existing customized file BEFORE restoring seed.
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            seed_markdown.as_bytes(),
        )?;
        self.status(seed_markdown, "restore_default_seed")
    }

    fn rollback_to_recovery_copy(
        &self,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let bak_path = self.recovery_file();
        if !bak_path.exists() {
            return Err(AppError::Logic(
                "No recovery copy (WORLD_LOGIC_ACTIVE.md.bak) available to restore.".into(),
            ));
        }
        let bak_md = fs::read_to_string(&bak_path).map_err(|e| AppError::Logic(e.to_string()))?;
        Self::validate_markdown_strict(&bak_md)?;
        if let Ok(prev_md) = self.read_active_markdown() {
            if Self::validate_markdown_strict(&prev_md).is_ok() {
                let _ = self.record_revision(&prev_md, "pre_rollback");
            }
        }
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            bak_md.as_bytes(),
        )?;
        let _ = self.record_revision(&bak_md, "rollback_to_recovery_copy");
        self.status(seed_markdown, "rollback_to_recovery_copy")
    }

    fn list_revisions(&self) -> Result<Vec<LogicRevisionEntry>, AppError> {
        let mut entries = self.load_revision_index();
        entries.reverse();
        Ok(entries)
    }

    fn compare_revisions(
        &self,
        base_revision_id: &str,
        target_revision_id: &str,
    ) -> Result<LogicRevisionDiff, AppError> {
        let (base_md, base_sha) = self.read_revision_markdown(base_revision_id)?;
        let (target_md, target_sha) = self.read_revision_markdown(target_revision_id)?;
        compare_logic_revisions(
            base_revision_id,
            &base_md,
            &base_sha,
            target_revision_id,
            &target_md,
            &target_sha,
        )
        .map_err(|e| AppError::Logic(e.to_string()))
    }

    fn restore_revision(
        &self,
        revision_id: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let (target_md, _) = self.read_revision_markdown(revision_id)?;
        Self::validate_markdown_strict(&target_md)?;
        if let Ok(prev_md) = self.read_active_markdown() {
            if Self::validate_markdown_strict(&prev_md).is_ok() {
                let _ = self.record_revision(&prev_md, "pre_restore_revision");
            }
        }
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            target_md.as_bytes(),
        )?;
        let _ = self.record_revision(&target_md, &format!("restore_{revision_id}"));
        self.status(seed_markdown, "restore_revision")
    }

    fn export_active_markdown(&self) -> Result<LogicMarkdownExport, AppError> {
        let md = self.read_active_markdown()?;
        let reg = Self::validate_markdown_strict(&md)?;
        let sha256 = sha256_hex(md.as_bytes());
        Ok(LogicMarkdownExport {
            file_name: "WORLD_LOGIC_ACTIVE.md".into(),
            byte_size: md.len(),
            rule_count: reg.list_all().len(),
            sha256,
            markdown: md,
        })
    }

    fn import_master_markdown(
        &self,
        raw_markdown: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        Self::validate_markdown_strict(raw_markdown)?;
        if let Ok(prev_md) = self.read_active_markdown() {
            if Self::validate_markdown_strict(&prev_md).is_ok() {
                let _ = self.record_revision(&prev_md, "pre_import_master_markdown");
            }
        }
        atomic_write_with_snapshot(
            &self.active_file,
            Some(&self.history_dir),
            raw_markdown.as_bytes(),
        )?;
        let _ = self.record_revision(raw_markdown, "import_master_markdown");
        self.status(seed_markdown, "import_master_markdown")
    }

    fn recover_if_malformed(&self, seed_markdown: &str) -> Result<LogicRecoveryReport, AppError> {
        if let Ok(active_md) = self.read_active_markdown() {
            if let Ok(reg) = Self::validate_markdown_strict(&active_md) {
                return Ok(LogicRecoveryReport {
                    was_corrupted: false,
                    recovered_from: "healthy".into(),
                    quarantined_corrupt_file: None,
                    active_rule_count: reg.list_all().len(),
                    active_sha256: sha256_hex(active_md.as_bytes()),
                    summary: "Active WORLD_LOGIC_ACTIVE.md is healthy and passed validation."
                        .into(),
                });
            }
        }

        let quarantined = if self.active_file.exists() {
            let corrupt_name = "WORLD_LOGIC_ACTIVE.corrupt.md".to_string();
            let corrupt_path = self.history_dir.join(&corrupt_name);
            if let Ok(bytes) = fs::read(&self.active_file) {
                let _ = atomic_write_with_snapshot(&corrupt_path, None, &bytes);
            }
            Some(format!("logic_history/{corrupt_name}"))
        } else {
            None
        };

        // 1. Try .bak recovery copy
        if let Ok(bak_md) = fs::read_to_string(self.recovery_file()) {
            if let Ok(reg) = Self::validate_markdown_strict(&bak_md) {
                atomic_write_with_snapshot(&self.active_file, None, bak_md.as_bytes())?;
                let sha = sha256_hex(bak_md.as_bytes());
                return Ok(LogicRecoveryReport {
                    was_corrupted: true,
                    recovered_from: "recovery_bak".into(),
                    quarantined_corrupt_file: quarantined,
                    active_rule_count: reg.list_all().len(),
                    active_sha256: sha,
                    summary: "Recovered active file from validated .bak snapshot.".into(),
                });
            }
        }

        // 2. Try newest checksum-valid revision snapshot
        let mut entries = self.load_revision_index();
        entries.reverse();
        for entry in entries {
            if let Ok((rev_md, rev_sha)) = self.read_revision_markdown(&entry.revision_id) {
                if let Ok(reg) = Self::validate_markdown_strict(&rev_md) {
                    atomic_write_with_snapshot(&self.active_file, None, rev_md.as_bytes())?;
                    return Ok(LogicRecoveryReport {
                        was_corrupted: true,
                        recovered_from: "revision_history".into(),
                        quarantined_corrupt_file: quarantined,
                        active_rule_count: reg.list_all().len(),
                        active_sha256: rev_sha,
                        summary: format!(
                            "Recovered active file from verified revision '{}'.",
                            entry.revision_id
                        ),
                    });
                }
            }
        }

        // 3. Fallback to bundled read-only seed Markdown
        let reg = Self::validate_markdown_strict(seed_markdown)?;
        atomic_write_with_snapshot(&self.active_file, None, seed_markdown.as_bytes())?;
        Ok(LogicRecoveryReport {
            was_corrupted: true,
            recovered_from: "seed_fallback".into(),
            quarantined_corrupt_file: quarantined,
            active_rule_count: reg.list_all().len(),
            active_sha256: sha256_hex(seed_markdown.as_bytes()),
            summary: "Recovered active file from bundled read-only master seed.".into(),
        })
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

/// Specialist AI model purpose classification (Spec §9, Phase 9).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ModelPurpose {
    StoryPlanning,
    WorldPlanning,
    CharacterAnimation,
    CameraDirection,
    ImageUnderstanding,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ModelCatalogueEntry {
    pub model_id: String,
    pub display_name: String,
    pub purpose: ModelPurpose,
    pub licence: String,
    pub format_quant: String,
    pub file_size_mb: u64,
    pub measured_peak_ram_mb: u64,
    pub context_length: u32,
    pub sha256: String,
    pub recommendation_reason: String,
}

/// Recommends up to 3 evidence-backed specialist models fitting measured free RAM + headroom.
pub fn recommend_models_for_purpose(
    catalogue: &[ModelCatalogueEntry],
    purpose: ModelPurpose,
    available_ram_mb: u64,
) -> Vec<ModelCatalogueEntry> {
    let mut matches: Vec<ModelCatalogueEntry> = catalogue
        .iter()
        .filter(|m| {
            m.purpose == purpose && m.measured_peak_ram_mb.saturating_add(512) <= available_ram_mb
        })
        .cloned()
        .collect();
    matches.sort_by_key(|m| m.measured_peak_ram_mb);
    matches.truncate(3);
    matches
}

/// Streaming SHA-256 checksum verifier for downloaded model weights (Phase 9 & Security §6.3).
pub fn verify_file_sha256(path: &Path, expected_hex: &str) -> Result<bool, AppError> {
    let mut file = fs::File::open(path).map_err(|e| AppError::Project(e.to_string()))?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 64 * 1024];
    loop {
        let read = file
            .read(&mut buf)
            .map_err(|e| AppError::Project(e.to_string()))?;
        if read == 0 {
            break;
        }
        hasher.update(&buf[..read]);
    }
    let actual = format!("{:x}", hasher.finalize());
    Ok(actual.eq_ignore_ascii_case(expected_hex.trim()))
}

/// Exports a mesh to binary STL strictly after passing watertight/manifold validation (`EXPT-001`).
/// Applies ADR-0001 export boundary conversion: metres -> millimetres and `+Y`-up -> `+Z`-up.
pub fn export_binary_stl(
    mesh: &MeshBuffer,
    target_path: &Path,
    scale_m_to_mm: f32,
) -> Result<PrintValidationReport, AppError> {
    let report = mesh.validate_for_print();
    if !report.printable {
        return Err(AppError::Project(format!(
            "3D print export blocked: {}",
            report.warnings.join(" ")
        )));
    }

    let scale = scale_m_to_mm.max(0.01);
    let tris = mesh.indices.as_chunks::<3>().0;
    let mut bytes = Vec::with_capacity(84 + tris.len() * 50);

    // 80-byte binary STL header
    let mut header = [0u8; 80];
    let tag = b"LOKARA Binary STL (mm, +Z up)";
    header[..tag.len()].copy_from_slice(tag);
    bytes.extend_from_slice(&header);
    bytes.extend_from_slice(&(tris.len() as u32).to_le_bytes());

    let to_print_space = |p: [f32; 3]| -> [f32; 3] {
        // +Y up -> +Z up: (x, -z, y) * scale
        [p[0] * scale, -p[2] * scale, p[1] * scale]
    };

    for &[i0, i1, i2] in tris {
        let p0 = to_print_space(mesh.vertices[i0 as usize].position);
        let p1 = to_print_space(mesh.vertices[i1 as usize].position);
        let p2 = to_print_space(mesh.vertices[i2 as usize].position);

        let ux = p1[0] - p0[0];
        let uy = p1[1] - p0[1];
        let uz = p1[2] - p0[2];
        let vx = p2[0] - p0[0];
        let vy = p2[1] - p0[1];
        let vz = p2[2] - p0[2];
        let mut nx = uy * vz - uz * vy;
        let mut ny = uz * vx - ux * vz;
        let mut nz = ux * vy - uy * vx;
        let len = (nx * nx + ny * ny + nz * nz).sqrt();
        if len > 1e-12 {
            nx /= len;
            ny /= len;
            nz /= len;
        } else {
            nx = 0.0;
            ny = 0.0;
            nz = 1.0;
        }

        for f in [nx, ny, nz] {
            bytes.extend_from_slice(&f.to_le_bytes());
        }
        for corner in [p0, p1, p2] {
            for f in corner {
                bytes.extend_from_slice(&f.to_le_bytes());
            }
        }
        bytes.extend_from_slice(&0u16.to_le_bytes());
    }

    atomic_write_with_snapshot(target_path, None, &bytes)?;
    Ok(report)
}

/// Reads triangle count from a binary STL file for re-import verification (Phase 17.3).
pub fn read_binary_stl_triangle_count(path: &Path) -> Result<u32, AppError> {
    let bytes = fs::read(path).map_err(|e| AppError::Project(e.to_string()))?;
    if bytes.len() < 84 {
        return Err(AppError::Project(
            "invalid binary STL: shorter than 84 bytes".into(),
        ));
    }
    let count = u32::from_le_bytes([bytes[80], bytes[81], bytes[82], bytes[83]]);
    let expected_len = 84usize + (count as usize) * 50;
    if bytes.len() != expected_len {
        return Err(AppError::Project(format!(
            "binary STL byte length mismatch: expected {expected_len}, got {}",
            bytes.len()
        )));
    }
    Ok(count)
}

/// Durable Phase 9.4 managed model library store (`models/library_manifest.json`)
/// with atomic writes, `.bak` snapshot recovery, and `in_use` deletion locks.
#[derive(Debug, Clone)]
pub struct FileModelLibraryStore {
    root: PathBuf,
}

impl FileModelLibraryStore {
    pub fn new(root: impl Into<PathBuf>) -> Self {
        Self { root: root.into() }
    }

    pub fn root_path(&self) -> &Path {
        &self.root
    }

    fn manifest_path(&self) -> PathBuf {
        self.root.join("library_manifest.json")
    }

    fn backup_path(&self) -> PathBuf {
        self.root.join("library_manifest.json.bak")
    }

    pub fn load_manifest(
        &self,
    ) -> Result<lokara_domain::model_hub::ModelLibraryManifest, AppError> {
        let primary = self.manifest_path();
        let backup = self.backup_path();
        if primary.exists() {
            if let Ok(bytes) = fs::read(&primary) {
                if let Ok(parsed) = serde_json::from_slice(&bytes) {
                    return Ok(parsed);
                }
            }
        }
        if backup.exists() {
            if let Ok(bytes) = fs::read(&backup) {
                if let Ok(parsed) = serde_json::from_slice(&bytes) {
                    return Ok(parsed);
                }
            }
        }
        Ok(lokara_domain::model_hub::ModelLibraryManifest::default())
    }

    pub fn save_manifest(
        &self,
        manifest: &lokara_domain::model_hub::ModelLibraryManifest,
    ) -> Result<(), AppError> {
        fs::create_dir_all(&self.root).map_err(|e| AppError::Project(e.to_string()))?;
        let primary = self.manifest_path();
        if primary.exists() {
            let _ = fs::copy(&primary, self.backup_path());
        }
        let bytes =
            serde_json::to_vec_pretty(manifest).map_err(|e| AppError::Project(e.to_string()))?;
        let _checksum = atomic_write_with_snapshot(&primary, None, &bytes)?;
        Ok(())
    }

    pub fn upsert_installed(
        &self,
        record: lokara_domain::model_hub::InstalledModelRecord,
    ) -> Result<lokara_domain::model_hub::ModelLibraryManifest, AppError> {
        lokara_domain::model_hub::validate_sha256_hex(&record.verified_sha256)
            .map_err(AppError::Project)?;
        let mut manifest = self.load_manifest()?;
        manifest.installed.retain(|m| m.model_id != record.model_id);
        manifest.installed.push(record);
        self.save_manifest(&manifest)?;
        Ok(manifest)
    }

    pub fn delete_installed(
        &self,
        model_id: &str,
        in_use: bool,
    ) -> Result<lokara_domain::model_hub::ModelLibraryManifest, AppError> {
        if in_use {
            return Err(AppError::Project(format!(
                "ERR_MODEL_IN_USE: Unload '{model_id}' before deleting it."
            )));
        }
        let mut manifest = self.load_manifest()?;
        if let Some(pos) = manifest
            .installed
            .iter()
            .position(|m| m.model_id == model_id)
        {
            let removed = manifest.installed.remove(pos);
            let file_path = self.root.join(&removed.local_relative_path);
            if file_path.exists() && file_path.starts_with(&self.root) {
                let _ = fs::remove_file(file_path);
            }
            self.save_manifest(&manifest)?;
        }
        Ok(manifest)
    }

    pub fn mark_last_used(
        &self,
        model_id: &str,
        timestamp_utc: &str,
    ) -> Result<lokara_domain::model_hub::ModelLibraryManifest, AppError> {
        let mut manifest = self.load_manifest()?;
        for m in &mut manifest.installed {
            if m.model_id == model_id {
                m.last_used_utc = Some(timestamp_utc.to_string());
            }
        }
        self.save_manifest(&manifest)?;
        Ok(manifest)
    }
}
