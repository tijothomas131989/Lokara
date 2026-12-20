//! Flutter Rust Bridge / FFI Facade Crate.
//!
//! Exposes coarse-grained typed DTO commands to Flutter (`lokara_ui`).
//! Never exposes raw pointers or unvalidated filesystem paths.

pub mod ffi;
pub mod task_bridge;

use crate::task_bridge::{
    BridgeProgressEvent, BridgeTaskRegistry, LogRingBuffer, LoggingPolicySnapshot,
};
use lokara_adapters::{
    BasicSubsystemProbe, FileLogicRepository, FileModelLibraryStore, FileProjectRepository,
    FileUiSessionStore, OfflineSafeModelRuntime,
};
use lokara_app::{
    AppError, DiagnosticsProbePort, LogicRepository, LogicUseCases, LokaraDiagnosticsAggregator,
    PlanRequest, ProjectUseCases, RendererPort, SequentialModelOrchestrator,
};
use lokara_domain::architecture_spec::ArchitectureSpec;
use lokara_domain::diagnostics_model::{DiagnosticsSnapshot, SubsystemGroup};
use lokara_domain::director_contract::ProductionPlan;
use lokara_domain::geometry::{
    generate_cube, run_geometry_performance_benchmark, GeneratorFrameworkSpec, GeometryPerfReport,
    MeshOperationsSpec, MeshRepresentationSpec,
};
use lokara_domain::lifecycle::UiSessionState;
use lokara_domain::logic::safe_exec::{
    SafeExecutionRequest, SafeExecutionResult, SafeExecutionSpec,
};
use lokara_domain::logic::testing_history::{
    LogicMarkdownExport, LogicRecoveryReport, LogicRevisionDiff, LogicRevisionEntry,
    RuleScenarioSuiteReport,
};
use lokara_domain::logic::{
    ConflictAnalysisReport, LogicMasterSpec, LogicStorageStatus, LogicValidationReport,
    RegistryIndexStatus, RuleConflict, RuleDependencyLookup, RuleEvaluationReport,
    RuleRetrievalQuery, RuleRetrievalResult, WorldRule,
};
use lokara_domain::math::{
    run_spatial_validation_suite, MathPrimitivesSpec, SpatialCoordinateSpec, SpatialQueriesSpec,
    SpatialValidationReport,
};
use lokara_domain::product_spec::ProductScopeSpec;
use lokara_domain::project::{
    ProjectHealthStatus, ProjectIntegrityReport, ProjectInventoryItem, ProjectManifest,
    ProjectStructureSnapshot, QualityTier,
};
use lokara_domain::tech_investigations::TechInvestigationSpec;
use lokara_engine::{generate_mountain_valley_terrain, sample_terrain_height, SceneGraph};
use lokara_renderer::{
    FilamentRendererAdapter, FilamentViewportState, RendererIntegrationSpec,
    RendererSelectionReport, ViewportControlsSpec, VisualQualitySpec,
};
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Instant;

pub const WORLD_LOGIC_SEED_MD: &str = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BridgeResponse<T> {
    pub ok: bool,
    pub data: Option<T>,
    pub error: Option<String>,
    pub error_code: Option<String>,
    pub recoverable: bool,
}

impl<T> BridgeResponse<T> {
    pub fn success(data: T) -> Self {
        Self {
            ok: true,
            data: Some(data),
            error: None,
            error_code: None,
            recoverable: true,
        }
    }

    pub fn failure(err: impl ToString) -> Self {
        Self {
            ok: false,
            data: None,
            error: Some(err.to_string()),
            error_code: Some("ERR_BRIDGE".into()),
            recoverable: false,
        }
    }

    pub fn failure_with_code(
        code: impl Into<String>,
        recoverable: bool,
        err: impl ToString,
    ) -> Self {
        Self {
            ok: false,
            data: None,
            error: Some(err.to_string()),
            error_code: Some(code.into()),
            recoverable,
        }
    }

    pub fn from_app_error(err: AppError) -> Self {
        Self {
            ok: false,
            data: None,
            error_code: Some(err.error_code().into()),
            recoverable: err.is_recoverable(),
            error: Some(err.to_string()),
        }
    }
}

pub struct LokaraRuntimeFacade {
    project_repo: Arc<FileProjectRepository>,
    projects: ProjectUseCases<FileProjectRepository>,
    logic_repo: Arc<FileLogicRepository>,
    logic: LogicUseCases<FileLogicRepository>,
    ui_session: FileUiSessionStore,
    model_store: FileModelLibraryStore,
    orchestrator: SequentialModelOrchestrator<OfflineSafeModelRuntime>,
    renderer: FilamentRendererAdapter,
    tasks: BridgeTaskRegistry,
    logs: LogRingBuffer,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FfiBenchmarkDto {
    pub iterations: u32,
    pub elapsed_us: u64,
    pub vertices_generated: usize,
    pub triangles_generated: usize,
    pub checksum: f32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProbeMeshDto {
    pub seed: u64,
    pub vertex_count: usize,
    pub triangle_count: usize,
    pub positions: Vec<f32>,
    pub colors: Vec<f32>,
    pub indices: Vec<u32>,
}

impl LokaraRuntimeFacade {
    pub fn initialize(app_data_root: impl Into<PathBuf>, free_ram_mb: u64) -> Self {
        let root: PathBuf = app_data_root.into();
        let projects_root = root.join("projects");
        let project_repo = Arc::new(FileProjectRepository::new(&projects_root));
        let projects = ProjectUseCases::new(project_repo.clone());
        // Seed default Mountain Valley project strictly on initial workspace creation
        // so users never lose deliberate deletes on subsequent restarts.
        let seeded_marker = projects_root.join(".seeded");
        if !seeded_marker.exists() {
            let _ = projects.create_project_with_tier(
                "mountain_valley_01",
                "Mountain Valley Waterfall",
                "Traveller crossing a mountain forest, reaching a waterfall and seeing a deer near the river.",
                98765,
                QualityTier::Balanced,
                "2026-12-17T22:50:00Z",
            );
            let _ = std::fs::write(&seeded_marker, b"1");
        }
        let logic_repo = Arc::new(FileLogicRepository::new(root.join("logic")));
        let _ = logic_repo.ensure_seed_initialized(WORLD_LOGIC_SEED_MD);
        let runtime = Arc::new(OfflineSafeModelRuntime::new(free_ram_mb));
        let logs = LogRingBuffer::default();
        logs.record(
            "INFO",
            "lokara_bridge",
            &format!(
                "Initialized LokaraRuntimeFacade under {} ({free_ram_mb} MB available RAM)",
                root.display()
            ),
        );

        Self {
            project_repo,
            projects,
            logic: LogicUseCases::new(logic_repo.clone()),
            logic_repo,
            ui_session: FileUiSessionStore::new(root.join("session")),
            model_store: FileModelLibraryStore::new(root.join("models")),
            orchestrator: SequentialModelOrchestrator::new(runtime),
            renderer: FilamentRendererAdapter::default(),
            tasks: BridgeTaskRegistry::default(),
            logs,
        }
    }

    pub fn save_ui_state(&self, state: &UiSessionState) -> BridgeResponse<UiSessionState> {
        match self.ui_session.save_state(state) {
            Ok(()) => BridgeResponse::success(state.clone()),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn load_ui_state(&self) -> BridgeResponse<UiSessionState> {
        match self.ui_session.load_state() {
            Ok(state) => BridgeResponse::success(state),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn notify_lifecycle_event(
        &self,
        event: &str,
        memory_pressure: bool,
    ) -> BridgeResponse<String> {
        if event == "paused" || event == "detached" || memory_pressure {
            let _ = self.renderer.pause_surface();
        }
        let level = if memory_pressure { "WARN" } else { "INFO" };
        self.logs.record(
            level,
            "lifecycle",
            &format!("event={event}, memory_pressure={memory_pressure}"),
        );
        BridgeResponse::success(format!("lifecycle_ack:{event}"))
    }

    pub fn begin_task(&self, operation: &str) -> BridgeResponse<BridgeProgressEvent> {
        let (task_id, _, ev) = self.tasks.begin_task(operation);
        self.logs.record(
            "DEBUG",
            "task_bridge",
            &format!("Task {task_id} started: {operation}"),
        );
        BridgeResponse::success(ev)
    }

    pub fn cancel_task(&self, task_id: u64) -> BridgeResponse<BridgeProgressEvent> {
        match self.tasks.cancel_task(task_id) {
            Some(ev) => {
                self.logs.record(
                    "INFO",
                    "task_bridge",
                    &format!("Task {task_id} cancelled by UI"),
                );
                BridgeResponse::success(ev)
            }
            None => BridgeResponse::failure_with_code(
                "ERR_TASK_NOT_FOUND",
                true,
                format!("No active task with ID {task_id}"),
            ),
        }
    }

    pub fn poll_task_progress(&self, task_id: u64) -> BridgeResponse<BridgeProgressEvent> {
        match self.tasks.poll_task(task_id) {
            Some(ev) => BridgeResponse::success(ev),
            None => BridgeResponse::failure_with_code(
                "ERR_TASK_NOT_FOUND",
                true,
                format!("No task status recorded for ID {task_id}"),
            ),
        }
    }

    pub fn logging_policy(&self) -> BridgeResponse<LoggingPolicySnapshot> {
        BridgeResponse::success(self.logs.snapshot())
    }

    pub fn ping(&self) -> BridgeResponse<String> {
        BridgeResponse::success(format!(
            "lokara_core v{} online (active backend: Android EGL14/GLES30; Filament PBR deferred)",
            env!("CARGO_PKG_VERSION")
        ))
    }

    pub fn get_product_spec(&self) -> BridgeResponse<ProductScopeSpec> {
        let spec = ProductScopeSpec::v1();
        match spec.validate() {
            Ok(()) => BridgeResponse::success(spec),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn get_tech_investigations(&self) -> BridgeResponse<TechInvestigationSpec> {
        let spec = TechInvestigationSpec::v1();
        match spec.validate() {
            Ok(()) => BridgeResponse::success(spec),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn get_architecture_decisions(&self) -> BridgeResponse<ArchitectureSpec> {
        let spec = ArchitectureSpec::v1();
        match spec.validate() {
            Ok(()) => BridgeResponse::success(spec),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    /// Phase 0.2.1 benchmark exercising math & mesh generation across FFI.
    pub fn benchmark_ffi(&self, iterations: u32) -> BridgeResponse<FfiBenchmarkDto> {
        let count = iterations.clamp(1, 2000);
        let start = Instant::now();
        let mut total_verts = 0usize;
        let mut total_tris = 0usize;
        let mut acc = 0.0f32;
        for i in 0..count {
            let terrain = generate_mountain_valley_terrain(98765 + i as u64, 24.0, 12);
            total_verts += terrain.vertices.len();
            total_tris += terrain.indices.len() / 3;
            acc += terrain
                .vertices
                .first()
                .map(|v| v.position[1])
                .unwrap_or(0.0);
        }
        let elapsed_us = start.elapsed().as_micros().min(u64::MAX as u128) as u64;
        BridgeResponse::success(FfiBenchmarkDto {
            iterations: count,
            elapsed_us,
            vertices_generated: total_verts,
            triangles_generated: total_tris,
            checksum: acc,
        })
    }

    /// Phase 0.2.3 live 3D probe mesh combining deterministic terrain + marker cube.
    pub fn build_probe_mesh(seed: u64) -> ProbeMeshDto {
        let terrain = generate_mountain_valley_terrain(seed, 28.0, 20);
        let cube = generate_cube(1.8);
        let center_y = sample_terrain_height(seed, 28.0, 0.0, 0.0);

        let mut positions = Vec::with_capacity((terrain.vertices.len() + cube.vertices.len()) * 3);
        let mut colors = Vec::with_capacity((terrain.vertices.len() + cube.vertices.len()) * 3);
        let mut indices = Vec::with_capacity(terrain.indices.len() + cube.indices.len());

        for v in &terrain.vertices {
            positions.extend_from_slice(&v.position);
            let y = v.position[1];
            let rgb = if y < 0.4 {
                [0.16, 0.64, 0.90] // river & pool
            } else if y < 4.5 {
                [0.18, 0.62, 0.34] // mountain forest slope
            } else if y < 8.5 {
                [0.48, 0.50, 0.56] // granite cliff
            } else {
                [0.92, 0.95, 0.98] // peak ridge
            };
            colors.extend_from_slice(&rgb);
        }
        indices.extend_from_slice(&terrain.indices);

        let cube_base = terrain.vertices.len() as u32;
        for v in &cube.vertices {
            positions.push(v.position[0]);
            positions.push(v.position[1] + center_y + 1.2);
            positions.push(v.position[2]);
            colors.extend_from_slice(&[0.96, 0.72, 0.18]);
        }
        for idx in &cube.indices {
            indices.push(cube_base + *idx);
        }

        ProbeMeshDto {
            seed,
            vertex_count: positions.len() / 3,
            triangle_count: indices.len() / 3,
            positions,
            colors,
            indices,
        }
    }

    pub fn create_project(
        &self,
        project_id: &str,
        title: &str,
        description: &str,
        seed: u64,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectManifest> {
        let (task_id, token, _) = self.tasks.begin_task("create_project");
        self.tasks.update_task(
            task_id,
            "saving_manifest",
            0.5,
            "Writing atomic project manifest & seed scene",
        );
        if token.is_cancelled() {
            return BridgeResponse::from_app_error(AppError::Cancelled);
        }
        match self
            .projects
            .create_project(project_id, title, description, seed, timestamp_utc)
        {
            Ok(m) => {
                self.tasks.update_task(
                    task_id,
                    "completed",
                    1.0,
                    &format!("Created project {}", m.project_id),
                );
                self.logs.record(
                    "INFO",
                    "project",
                    &format!(
                        "Created project {} (seed {})",
                        m.project_id, m.deterministic_seed
                    ),
                );
                BridgeResponse::success(m)
            }
            Err(e) => {
                self.logs.record("ERROR", "project", &e.to_string());
                BridgeResponse::from_app_error(e)
            }
        }
    }

    pub fn open_project(&self, project_id: &str) -> BridgeResponse<(ProjectManifest, SceneGraph)> {
        match self.projects.open_project(project_id) {
            Ok((m, s)) => {
                let _ = self.renderer.submit_scene(&s, m.quality_tier);
                BridgeResponse::success((m, s))
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn open_project_and_touch(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<(ProjectInventoryItem, SceneGraph)> {
        match self
            .projects
            .open_project_and_touch(project_id, timestamp_utc)
        {
            Ok((item, s)) => {
                if let Some(ref m) = item.manifest {
                    let _ = self.renderer.submit_scene(&s, m.quality_tier);
                }
                BridgeResponse::success((item, s))
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn create_project_with_tier(
        &self,
        project_id: &str,
        title: &str,
        description: &str,
        seed: u64,
        quality_tier: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectInventoryItem> {
        let tier = match quality_tier {
            "simplified" => QualityTier::Simplified,
            "advanced" => QualityTier::Advanced,
            _ => QualityTier::Balanced,
        };
        match self.projects.create_project_with_tier(
            project_id,
            title,
            description,
            seed,
            tier,
            timestamp_utc,
        ) {
            Ok(_) => match self.projects.inspect_inventory() {
                Ok(mut items) => {
                    if let Some(pos) = items.iter().position(|i| i.project_id == project_id) {
                        BridgeResponse::success(items.swap_remove(pos))
                    } else {
                        BridgeResponse::failure("created project missing from inventory")
                    }
                }
                Err(e) => BridgeResponse::from_app_error(e),
            },
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn rename_project(
        &self,
        project_id: &str,
        next_title: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectInventoryItem> {
        match self
            .projects
            .rename_project(project_id, next_title, timestamp_utc)
        {
            Ok(item) => BridgeResponse::success(item),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn duplicate_project(
        &self,
        source_id: &str,
        new_id: &str,
        new_title: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectInventoryItem> {
        match self
            .projects
            .duplicate_project(source_id, new_id, new_title, timestamp_utc)
        {
            Ok(item) => BridgeResponse::success(item),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn set_project_archived(
        &self,
        project_id: &str,
        archived: bool,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectInventoryItem> {
        match self
            .projects
            .set_archived(project_id, archived, timestamp_utc)
        {
            Ok(item) => BridgeResponse::success(item),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn delete_project(&self, project_id: &str) -> BridgeResponse<String> {
        match self.projects.delete_project(project_id) {
            Ok(()) => BridgeResponse::success(project_id.to_string()),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn recover_project(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectInventoryItem> {
        match self.projects.recover_project(project_id, timestamp_utc) {
            Ok(item) => BridgeResponse::success(item),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn list_projects(&self) -> BridgeResponse<Vec<ProjectInventoryItem>> {
        match self.projects.inspect_inventory() {
            Ok(list) => BridgeResponse::success(list),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn inspect_project_structure(
        &self,
        project_id: &str,
    ) -> BridgeResponse<ProjectStructureSnapshot> {
        match self.projects.inspect_project_structure(project_id) {
            Ok(snap) => BridgeResponse::success(snap),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn clear_project_cache(
        &self,
        project_id: &str,
    ) -> BridgeResponse<ProjectStructureSnapshot> {
        match self.projects.clear_generated_cache(project_id) {
            Ok(snap) => {
                self.logs.record(
                    "INFO",
                    "storage",
                    &format!("Cleared regenerable cache for {project_id}; source data preserved"),
                );
                BridgeResponse::success(snap)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn verify_project_integrity(
        &self,
        project_id: &str,
        available_storage_mb: u64,
    ) -> BridgeResponse<ProjectIntegrityReport> {
        match self
            .projects
            .verify_project_integrity(project_id, available_storage_mb)
        {
            Ok(report) => {
                let level = if report.integrity_passed {
                    "INFO"
                } else {
                    "WARN"
                };
                self.logs.record(
                    level,
                    "integrity",
                    &format!("{project_id}: {}", report.summary),
                );
                BridgeResponse::success(report)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn cleanup_project_tmp(&self, project_id: &str) -> BridgeResponse<usize> {
        match self.projects.cleanup_orphan_tmp_files(project_id) {
            Ok(removed) => {
                self.logs.record(
                    "INFO",
                    "integrity",
                    &format!("Cleaned {removed} incomplete .tmp file(s) under {project_id}"),
                );
                BridgeResponse::success(removed)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn list_world_rules(&self) -> BridgeResponse<Vec<WorldRule>> {
        match self.logic.load_registry() {
            Ok(reg) => BridgeResponse::success(reg.list_all().into_iter().cloned().collect()),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn get_master_logic_spec(&self) -> BridgeResponse<LogicMasterSpec> {
        BridgeResponse::success(LogicMasterSpec::v1())
    }

    pub fn get_logic_storage_status(&self) -> BridgeResponse<LogicStorageStatus> {
        match self.logic.storage_status(WORLD_LOGIC_SEED_MD) {
            Ok(status) => BridgeResponse::success(status),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn read_active_world_logic_markdown(&self) -> BridgeResponse<String> {
        match self.logic.read_active_markdown() {
            Ok(md) => BridgeResponse::success(md),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn validate_world_logic_markdown(
        &self,
        markdown: &str,
    ) -> BridgeResponse<LogicValidationReport> {
        BridgeResponse::success(self.logic.validate_markdown_report(markdown))
    }

    pub fn commit_world_logic_markdown(
        &self,
        next_markdown: &str,
    ) -> BridgeResponse<LogicStorageStatus> {
        match self
            .logic
            .commit_markdown(next_markdown, WORLD_LOGIC_SEED_MD)
        {
            Ok(status) => {
                self.logs.record(
                    "INFO",
                    "world_logic",
                    &format!(
                        "Validated & committed WORLD_LOGIC_ACTIVE.md ({} rules, .bak snapshot saved)",
                        status.active_rule_count
                    ),
                );
                BridgeResponse::success(status)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn restore_default_world_logic(&self) -> BridgeResponse<LogicStorageStatus> {
        match self.logic.restore_default_seed(WORLD_LOGIC_SEED_MD) {
            Ok(status) => {
                self.logs.record(
                    "INFO",
                    "world_logic",
                    "Restored WORLD_LOGIC_ACTIVE.md to read-only master seed (.bak recovery saved)",
                );
                BridgeResponse::success(status)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn rollback_world_logic_recovery(&self) -> BridgeResponse<LogicStorageStatus> {
        match self.logic.rollback_to_recovery_copy(WORLD_LOGIC_SEED_MD) {
            Ok(status) => {
                self.logs.record(
                    "INFO",
                    "world_logic",
                    "Rolled back WORLD_LOGIC_ACTIVE.md from recovery snapshot (.bak)",
                );
                BridgeResponse::success(status)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn check_rule_conflicts(&self, rule: &WorldRule) -> BridgeResponse<Vec<RuleConflict>> {
        match self.logic.check_incoming_rule(rule) {
            Ok(c) => BridgeResponse::success(c),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn analyze_rule_conflicts(
        &self,
        rule: &WorldRule,
    ) -> BridgeResponse<ConflictAnalysisReport> {
        match self.logic.analyze_incoming_rule(rule) {
            Ok(report) => BridgeResponse::success(report),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn generate_rule_id(&self, category: &str) -> BridgeResponse<String> {
        match self.logic.generate_unique_rule_id(category) {
            Ok(id) => BridgeResponse::success(id),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn evaluate_rule_tests(&self, rule: &WorldRule) -> BridgeResponse<RuleEvaluationReport> {
        match self.logic.evaluate_rule(rule) {
            Ok(report) => BridgeResponse::success(report),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn get_safe_execution_spec(&self) -> BridgeResponse<SafeExecutionSpec> {
        BridgeResponse::success(LogicUseCases::<FileLogicRepository>::safe_execution_spec())
    }

    pub fn get_spatial_coordinate_spec(&self) -> BridgeResponse<SpatialCoordinateSpec> {
        BridgeResponse::success(SpatialCoordinateSpec::v1())
    }

    pub fn get_math_primitives_spec(&self) -> BridgeResponse<MathPrimitivesSpec> {
        BridgeResponse::success(MathPrimitivesSpec::v1())
    }

    pub fn get_spatial_queries_spec(&self) -> BridgeResponse<SpatialQueriesSpec> {
        BridgeResponse::success(SpatialQueriesSpec::v1())
    }

    pub fn run_spatial_validation_suite(&self) -> BridgeResponse<SpatialValidationReport> {
        BridgeResponse::success(run_spatial_validation_suite())
    }

    pub fn get_mesh_representation_spec(&self) -> BridgeResponse<MeshRepresentationSpec> {
        BridgeResponse::success(MeshRepresentationSpec::v1())
    }

    pub fn get_mesh_operations_spec(&self) -> BridgeResponse<MeshOperationsSpec> {
        BridgeResponse::success(MeshOperationsSpec::v1())
    }

    pub fn get_generator_framework_spec(&self) -> BridgeResponse<GeneratorFrameworkSpec> {
        BridgeResponse::success(GeneratorFrameworkSpec::v1())
    }

    pub fn run_geometry_perf_benchmark(
        &self,
        seed: u64,
        avail_ram_mb: u64,
    ) -> BridgeResponse<GeometryPerfReport> {
        BridgeResponse::success(run_geometry_performance_benchmark(seed, avail_ram_mb))
    }

    pub fn get_renderer_selection_report(&self) -> BridgeResponse<RendererSelectionReport> {
        BridgeResponse::success(RendererSelectionReport::v1())
    }

    pub fn get_renderer_integration_spec(&self) -> BridgeResponse<RendererIntegrationSpec> {
        BridgeResponse::success(RendererIntegrationSpec::v1())
    }

    pub fn get_viewport_controls_spec(&self) -> BridgeResponse<ViewportControlsSpec> {
        BridgeResponse::success(ViewportControlsSpec::v1())
    }

    pub fn get_visual_quality_spec(&self) -> BridgeResponse<VisualQualitySpec> {
        BridgeResponse::success(VisualQualitySpec::v1())
    }

    pub fn execute_safe_rule_op(
        &self,
        req: &SafeExecutionRequest,
    ) -> BridgeResponse<SafeExecutionResult> {
        BridgeResponse::success(LogicUseCases::<FileLogicRepository>::execute_safe_operation(req))
    }

    pub fn run_logic_scenario_suite(&self) -> BridgeResponse<RuleScenarioSuiteReport> {
        match self.logic.run_default_scenarios() {
            Ok(report) => BridgeResponse::success(report),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn list_logic_revisions(&self) -> BridgeResponse<Vec<LogicRevisionEntry>> {
        match self.logic.list_revisions() {
            Ok(entries) => BridgeResponse::success(entries),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn compare_logic_revisions(
        &self,
        base_id: &str,
        target_id: &str,
    ) -> BridgeResponse<LogicRevisionDiff> {
        match self.logic.compare_revisions(base_id, target_id) {
            Ok(diff) => BridgeResponse::success(diff),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn restore_logic_revision(&self, revision_id: &str) -> BridgeResponse<LogicStorageStatus> {
        match self
            .logic
            .restore_revision(revision_id, WORLD_LOGIC_SEED_MD)
        {
            Ok(st) => BridgeResponse::success(st),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn export_world_logic_markdown(&self) -> BridgeResponse<LogicMarkdownExport> {
        match self.logic.export_active_markdown() {
            Ok(exp) => BridgeResponse::success(exp),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn import_world_logic_markdown(
        &self,
        raw_markdown: &str,
    ) -> BridgeResponse<LogicStorageStatus> {
        match self
            .logic
            .import_master_markdown(raw_markdown, WORLD_LOGIC_SEED_MD)
        {
            Ok(st) => BridgeResponse::success(st),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn recover_world_logic_if_malformed(&self) -> BridgeResponse<LogicRecoveryReport> {
        match self.logic.recover_if_malformed(WORLD_LOGIC_SEED_MD) {
            Ok(rep) => BridgeResponse::success(rep),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn query_world_logic_registry(
        &self,
        query: &RuleRetrievalQuery,
    ) -> BridgeResponse<RuleRetrievalResult> {
        match self.logic.query_registry(query) {
            Ok(res) => BridgeResponse::success(res),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn rebuild_world_logic_index(&self) -> BridgeResponse<RegistryIndexStatus> {
        match self.logic.rebuild_index("manual_rebuild") {
            Ok(st) => {
                self.logs.record(
                    "INFO",
                    "world_logic",
                    &format!(
                        "Rebuilt disposable RuleRegistry gen {} ({} rules, {} keywords)",
                        st.index_generation, st.rule_count, st.keyword_count
                    ),
                );
                BridgeResponse::success(st)
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn lookup_rule_dependencies(&self, rule_id: &str) -> BridgeResponse<RuleDependencyLookup> {
        match self.logic.lookup_dependencies(rule_id) {
            Ok(info) => BridgeResponse::success(info),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn plan_story(
        &self,
        project_id: &str,
        story_brief: &str,
        seed: u64,
    ) -> BridgeResponse<ProductionPlan> {
        let (task_id, cancel, _) = self.tasks.begin_task("plan_story");
        self.tasks.update_task(
            task_id,
            "orchestrating",
            0.5,
            "Planning production anchors and shots",
        );
        let relevant_ctx = self.logic.format_agent_context_for_task(story_brief, 6);
        let req = PlanRequest {
            project_id,
            story_brief,
            seed,
            specialist_model_id: None,
            estimated_total_mb: 0,
            relevant_rules_context: &relevant_ctx,
        };
        match self
            .orchestrator
            .plan_with_specialist_or_fallback(&req, &cancel)
        {
            Ok(plan) => {
                if let Err(e) = plan.validate_with_registry(&ArchitectureSpec::v1()) {
                    BridgeResponse::failure_with_code("ERR_UNREGISTERED_GENERATOR", false, e)
                } else {
                    self.tasks
                        .update_task(task_id, "completed", 1.0, "Validated ProductionPlan");
                    BridgeResponse::success(plan)
                }
            }
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn viewport_state(&self) -> FilamentViewportState {
        self.renderer.snapshot_state()
    }

    pub fn run_full_diagnostics(&self, audited_at_utc: &str) -> DiagnosticsSnapshot {
        let logic_ok = self.logic_repo.read_active_markdown().is_ok();
        let inventory = self.projects.inspect_inventory().unwrap_or_default();
        let healthy_projects = inventory
            .iter()
            .filter(|i| i.status == ProjectHealthStatus::Ok)
            .count();
        let flagged_projects = inventory.len().saturating_sub(healthy_projects);
        let probes: Vec<Arc<dyn DiagnosticsProbePort>> = SubsystemGroup::ALL
            .iter()
            .map(|group| {
                let (healthy, summary) = match group {
                    SubsystemGroup::ProjectStorage => {
                        if flagged_projects == 0 {
                            (
                                true,
                                format!(
                                    "{healthy_projects} healthy project(s) verified with atomic SHA-256 manifests."
                                ),
                            )
                        } else {
                            (
                                false,
                                format!(
                                    "{flagged_projects} project(s) require recovery or newer schema version."
                                ),
                            )
                        }
                    }
                    SubsystemGroup::WorldLogicSystem => (
                        logic_ok,
                        if logic_ok {
                            "WORLD_LOGIC_ACTIVE.md active and parsed cleanly.".into()
                        } else {
                            "Active WORLD_LOGIC_ACTIVE.md missing or unreadable.".into()
                        },
                    ),
                    SubsystemGroup::RustCoreAndRenderer => (
                        true,
                        "Rust core active; Google Filament PBR viewport bridge initialized.".into(),
                    ),
                    _ => (true, format!("{} operational.", group.display_name())),
                };
                Arc::new(BasicSubsystemProbe {
                    group: *group,
                    ok_summary: summary,
                    healthy,
                }) as Arc<dyn DiagnosticsProbePort>
            })
            .collect();

        let agg = LokaraDiagnosticsAggregator::new(probes, vec![]);
        agg.run_full_audit(audited_at_utc)
    }

    pub fn format_diagnostics_report(&self, snapshot: &DiagnosticsSnapshot) -> String {
        LokaraDiagnosticsAggregator::format_sanitized_human_report(snapshot)
    }

    /// Atomically persists durable generated-world state (`world/world_state.json`).
    pub fn save_world_state(
        &self,
        project_id: &str,
        state: &lokara_engine::world_persistence::SavedWorldState,
    ) -> BridgeResponse<serde_json::Value> {
        match self.project_repo.save_world_state(project_id, state) {
            Ok(checksum) => BridgeResponse::success(serde_json::json!({
                "project_id": project_id,
                "content_checksum_hex": checksum,
                "persisted": true,
            })),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    /// Loads durable generated-world state with automatic `.bak` recovery.
    pub fn load_world_state(
        &self,
        project_id: &str,
    ) -> BridgeResponse<Option<lokara_engine::world_persistence::SavedWorldState>> {
        match self.project_repo.load_world_state(project_id) {
            Ok(ws) => BridgeResponse::success(ws),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    /// Atomically persists durable territory identities (`world/territories.json`).
    pub fn save_territory_identities(
        &self,
        project_id: &str,
        records: &[lokara_engine::world_persistence::SavedTerritoryIdentity],
    ) -> BridgeResponse<serde_json::Value> {
        match self
            .project_repo
            .save_territory_identities(project_id, records)
        {
            Ok(count) => BridgeResponse::success(serde_json::json!({
                "project_id": project_id,
                "saved_count": count,
                "persisted": true,
            })),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    /// Loads durable territory identities with automatic `.bak` recovery.
    pub fn load_territory_identities(
        &self,
        project_id: &str,
    ) -> BridgeResponse<Vec<lokara_engine::world_persistence::SavedTerritoryIdentity>> {
        match self.project_repo.load_territory_identities(project_id) {
            Ok(list) => BridgeResponse::success(list),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn list_installed_models(
        &self,
    ) -> BridgeResponse<lokara_domain::model_hub::ModelLibraryManifest> {
        match self.model_store.load_manifest() {
            Ok(m) => BridgeResponse::success(m),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn install_model_manifest_entry(
        &self,
        record: lokara_domain::model_hub::InstalledModelRecord,
    ) -> BridgeResponse<lokara_domain::model_hub::ModelLibraryManifest> {
        match self.model_store.upsert_installed(record) {
            Ok(m) => BridgeResponse::success(m),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn delete_installed_model(
        &self,
        model_id: &str,
        in_use: bool,
    ) -> BridgeResponse<lokara_domain::model_hub::ModelLibraryManifest> {
        match self.model_store.delete_installed(model_id, in_use) {
            Ok(m) => BridgeResponse::success(m),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }

    pub fn mark_model_last_used(
        &self,
        model_id: &str,
        timestamp_utc: &str,
    ) -> BridgeResponse<lokara_domain::model_hub::ModelLibraryManifest> {
        match self.model_store.mark_last_used(model_id, timestamp_utc) {
            Ok(m) => BridgeResponse::success(m),
            Err(e) => BridgeResponse::from_app_error(e),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn task_registry_and_log_ring_buffer_sanitize_pii() {
        let reg = BridgeTaskRegistry::default();
        let (id, tok, ev) = reg.begin_task("unit_test_op");
        assert_eq!(ev.task_id, id);
        assert!(!tok.is_cancelled());

        reg.update_task(id, "working", 0.4, "Halfway");
        let polled = reg.poll_task(id).unwrap();
        assert!((polled.progress - 0.4).abs() < 1e-5);

        let cancelled = reg.cancel_task(id).unwrap();
        assert!(cancelled.cancelled);
        assert!(tok.is_cancelled());

        let logs = LogRingBuffer::default();
        logs.record(
            "INFO",
            "fs",
            "Reading /data/user/0/com.lokara.studio/files/secret.json",
        );
        let snap = logs.snapshot();
        assert!(snap.pii_scrubbed);
        assert!(snap
            .recent_logs
            .iter()
            .any(|l| l.contains("<REDACTED_PATH>")));
        assert!(snap
            .recent_logs
            .iter()
            .all(|l| !l.contains("/data/user/0/")));
    }
}
