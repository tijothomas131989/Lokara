//! Application Orchestration Layer (Clean Architecture Use Cases & Ports).
//!
//! Defines Trait Ports implemented by `lokara_adapters` and `lokara_renderer`,
//! plus use cases for Projects, World Logic, Procedural World Generation,
//! Sequential AI Specialist Orchestration, and Diagnostics Aggregation.

pub mod director_pipeline;
pub mod runtime_orchestrator;
pub mod telemetry_budget;

use lokara_domain::diagnostics_model::{
    sanitize_diagnostic_text, DiagnosticSeverity, DiagnosticsSnapshot, IncidentRecord,
    RootCauseReport, SubsystemCheckResult, SubsystemGroup, SubsystemStatus,
};
use lokara_domain::director_contract::{
    PlannedCameraShot, PlannedPropOrSubject, ProductionPlan, SemanticAnchor,
    CURRENT_DIRECTOR_SCHEMA_VERSION,
};
use lokara_domain::logic::safe_exec::{
    execute_allowlisted_operation, safe_execution_spec, ExecutionLimits, SafeExecutionRequest,
    SafeExecutionResult, SafeExecutionSpec,
};
use lokara_domain::logic::testing_history::{
    run_custom_scenario_suite, run_default_scenario_suite, LogicMarkdownExport,
    LogicRecoveryReport, LogicRevisionDiff, LogicRevisionEntry, RuleScenarioInput,
    RuleScenarioSuiteReport,
};
use lokara_domain::logic::{
    evaluate_rule_validation_and_tests, parse_world_logic_markdown, validate_world_logic_markdown,
    ConflictAnalysisReport, LogicStorageStatus, LogicValidationReport, RegistryIndexStatus,
    RuleConflict, RuleDependencyLookup, RuleEvaluationReport, RuleRegistry, RuleRetrievalQuery,
    RuleRetrievalResult, WorldRule,
};
use lokara_domain::project::{
    validate_project_id, ProjectHealthStatus, ProjectIntegrityReport, ProjectInventoryItem,
    ProjectManifest, ProjectStructureSnapshot, QualityTier,
};
use lokara_engine::{generate_vertical_slice_scene, SceneGraph};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum AppError {
    #[error("project error: {0}")]
    Project(String),
    #[error(
        "project '{project_id}' uses unsupported schema v{found} (max supported v{max_supported})"
    )]
    UnsupportedProjectVersion {
        project_id: String,
        found: u32,
        max_supported: u32,
    },
    #[error("project '{project_id}' requires recovery: {reason}")]
    NeedsRecovery { project_id: String, reason: String },
    #[error("logic error: {0}")]
    Logic(String),
    #[error("ai orchestrator error: {0}")]
    Ai(String),
    #[error("insufficient memory: required {required_mb} MB, available {available_mb} MB")]
    InsufficientMemory { required_mb: u64, available_mb: u64 },
    #[error("insufficient storage ({available_mb} MB free < {required_mb} MB required): {detail}")]
    InsufficientStorage {
        required_mb: u64,
        available_mb: u64,
        detail: String,
    },
    #[error("operation cancelled")]
    Cancelled,
}

impl AppError {
    /// Stable machine-readable error code mapped across the FFI boundary (Phase 1.3.5).
    pub fn error_code(&self) -> &'static str {
        match self {
            AppError::Project(_) => "ERR_PROJECT",
            AppError::UnsupportedProjectVersion { .. } => "ERR_UNSUPPORTED_PROJECT_VERSION",
            AppError::NeedsRecovery { .. } => "ERR_PROJECT_RECOVERY_REQUIRED",
            AppError::Logic(_) => "ERR_LOGIC",
            AppError::Ai(_) => "ERR_AI_ORCHESTRATOR",
            AppError::InsufficientMemory { .. } => "ERR_INSUFFICIENT_MEMORY",
            AppError::InsufficientStorage { .. } => "ERR_INSUFFICIENT_STORAGE",
            AppError::Cancelled => "ERR_CANCELLED",
        }
    }

    /// Indicates whether the user can safely retry or downgrade quality after this error.
    pub fn is_recoverable(&self) -> bool {
        matches!(
            self,
            AppError::InsufficientMemory { .. }
                | AppError::InsufficientStorage { .. }
                | AppError::Cancelled
                | AppError::Ai(_)
                | AppError::NeedsRecovery { .. }
        )
    }
}

#[derive(Clone, Default)]
pub struct CancellationToken {
    cancelled: Arc<AtomicBool>,
}

impl CancellationToken {
    pub fn cancel(&self) {
        self.cancelled.store(true, Ordering::SeqCst);
    }

    pub fn is_cancelled(&self) -> bool {
        self.cancelled.load(Ordering::SeqCst)
    }
}

pub trait ProjectRepository: Send + Sync {
    fn save_manifest(&self, manifest: &ProjectManifest) -> Result<(), AppError>;
    fn load_manifest(&self, project_id: &str) -> Result<ProjectManifest, AppError>;
    fn list_manifests(&self) -> Result<Vec<ProjectManifest>, AppError>;
    fn inspect_inventory(&self) -> Result<Vec<ProjectInventoryItem>, AppError>;
    fn save_scene(&self, scene: &SceneGraph) -> Result<(), AppError>;
    fn load_scene(&self, project_id: &str) -> Result<SceneGraph, AppError>;
    fn compute_storage_bytes(&self, project_id: &str) -> Result<u64, AppError>;
    fn delete_project(&self, project_id: &str) -> Result<(), AppError>;
    fn duplicate_project_files(
        &self,
        source_id: &str,
        dest_manifest: &ProjectManifest,
        dest_scene: &SceneGraph,
    ) -> Result<(), AppError>;
    fn recover_project(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError>;
    fn scaffold_project_structure(
        &self,
        manifest: &ProjectManifest,
        story_brief: &str,
    ) -> Result<ProjectStructureSnapshot, AppError>;
    fn inspect_project_structure(
        &self,
        project_id: &str,
    ) -> Result<ProjectStructureSnapshot, AppError>;
    fn clear_generated_cache(&self, project_id: &str)
        -> Result<ProjectStructureSnapshot, AppError>;
    fn verify_project_integrity(
        &self,
        project_id: &str,
        available_storage_mb: u64,
    ) -> Result<ProjectIntegrityReport, AppError>;
    fn cleanup_orphan_tmp_files(&self, project_id: &str) -> Result<usize, AppError>;
}

pub trait LogicRepository: Send + Sync {
    fn ensure_seed_initialized(&self, seed_markdown: &str) -> Result<(), AppError>;
    fn active_copy_exists(&self) -> bool;
    fn recovery_copy_exists(&self) -> bool;
    fn read_active_markdown(&self) -> Result<String, AppError>;
    fn commit_validated_markdown(&self, next_markdown: &str) -> Result<(), AppError>;
    fn status(
        &self,
        seed_markdown: &str,
        last_operation: &str,
    ) -> Result<LogicStorageStatus, AppError>;
    fn restore_default_seed(&self, seed_markdown: &str) -> Result<LogicStorageStatus, AppError>;
    fn rollback_to_recovery_copy(
        &self,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError>;
    fn list_revisions(&self) -> Result<Vec<LogicRevisionEntry>, AppError>;
    fn compare_revisions(
        &self,
        base_revision_id: &str,
        target_revision_id: &str,
    ) -> Result<LogicRevisionDiff, AppError>;
    fn restore_revision(
        &self,
        revision_id: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError>;
    fn export_active_markdown(&self) -> Result<LogicMarkdownExport, AppError>;
    fn import_master_markdown(
        &self,
        raw_markdown: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError>;
    fn recover_if_malformed(&self, seed_markdown: &str) -> Result<LogicRecoveryReport, AppError>;
}

pub trait RendererPort: Send + Sync {
    fn attach_surface(&self, surface_handle: u64, width: u32, height: u32) -> Result<(), AppError>;
    fn submit_scene(&self, scene: &SceneGraph, quality: QualityTier) -> Result<(), AppError>;
    fn set_camera_orbit(
        &self,
        yaw_rad: f32,
        pitch_rad: f32,
        distance_m: f32,
    ) -> Result<(), AppError>;
    fn pause_surface(&self) -> Result<(), AppError>;
    fn is_surface_ready(&self) -> bool;
}

pub trait ModelRuntimePort: Send + Sync {
    fn available_memory_mb(&self) -> u64;
    fn load_model(&self, model_id: &str, estimated_total_mb: u64) -> Result<(), AppError>;
    fn generate_plan_json(&self, prompt: &str, context_rules: &str) -> Result<String, AppError>;
    fn unload_active_model(&self) -> Result<(), AppError>;
    fn active_model_id(&self) -> Option<String>;
}

pub trait DiagnosticsProbePort: Send + Sync {
    fn group(&self) -> SubsystemGroup;
    fn run_probe(&self) -> SubsystemCheckResult;
}

pub struct ProjectUseCases<R: ProjectRepository> {
    repo: Arc<R>,
}

impl<R: ProjectRepository> ProjectUseCases<R> {
    pub fn new(repo: Arc<R>) -> Self {
        Self { repo }
    }

    pub fn create_project(
        &self,
        project_id: &str,
        title: &str,
        description: &str,
        seed: u64,
        timestamp_utc: &str,
    ) -> Result<ProjectManifest, AppError> {
        self.create_project_with_tier(
            project_id,
            title,
            description,
            seed,
            QualityTier::Balanced,
            timestamp_utc,
        )
    }

    pub fn create_project_with_tier(
        &self,
        project_id: &str,
        title: &str,
        description: &str,
        seed: u64,
        quality_tier: QualityTier,
        timestamp_utc: &str,
    ) -> Result<ProjectManifest, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        let mut manifest =
            ProjectManifest::new(project_id, title, description, seed, timestamp_utc)
                .map_err(|e| AppError::Project(e.to_string()))?;
        manifest.quality_tier = quality_tier;
        manifest
            .validate()
            .map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.save_manifest(&manifest)?;
        let scene = generate_vertical_slice_scene(project_id, seed);
        self.repo.save_scene(&scene)?;
        self.repo
            .scaffold_project_structure(&manifest, description)?;
        Ok(manifest)
    }

    pub fn open_project(
        &self,
        project_id: &str,
    ) -> Result<(ProjectManifest, SceneGraph), AppError> {
        let manifest = self.repo.load_manifest(project_id)?;
        manifest
            .validate()
            .map_err(|e| AppError::Project(e.to_string()))?;
        let scene = self.repo.load_scene(project_id)?;
        Ok((manifest, scene))
    }

    pub fn open_project_and_touch(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> Result<(ProjectInventoryItem, SceneGraph), AppError> {
        let mut manifest = self.repo.load_manifest(project_id)?;
        manifest.mark_opened(timestamp_utc);
        self.repo.save_manifest(&manifest)?;
        let scene = self.repo.load_scene(project_id)?;
        let _ = self
            .repo
            .scaffold_project_structure(&manifest, &manifest.description);
        let storage_bytes = self.repo.compute_storage_bytes(project_id)?;
        Ok((
            ProjectInventoryItem {
                project_id: manifest.project_id.clone(),
                status: ProjectHealthStatus::Ok,
                node_count: scene.nodes.len(),
                storage_bytes,
                manifest: Some(manifest.clone()),
                detected_schema_version: Some(manifest.schema_version),
                has_backup_snapshot: true,
                diagnostic_message: None,
            },
            scene,
        ))
    }

    pub fn rename_project(
        &self,
        project_id: &str,
        next_title: &str,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError> {
        let mut manifest = self.repo.load_manifest(project_id)?;
        manifest
            .rename(next_title, timestamp_utc)
            .map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.save_manifest(&manifest)?;
        self.inventory_item_for(manifest)
    }

    pub fn duplicate_project(
        &self,
        source_id: &str,
        new_id: &str,
        new_title: &str,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError> {
        validate_project_id(new_id).map_err(|e| AppError::Project(e.to_string()))?;
        let src_manifest = self.repo.load_manifest(source_id)?;
        let dest_manifest = src_manifest
            .duplicate_as(new_id, new_title, timestamp_utc)
            .map_err(|e| AppError::Project(e.to_string()))?;
        let mut dest_scene = self.repo.load_scene(source_id)?;
        dest_scene.project_id = new_id.to_string();
        self.repo
            .duplicate_project_files(source_id, &dest_manifest, &dest_scene)?;
        let _ = self
            .repo
            .scaffold_project_structure(&dest_manifest, &dest_manifest.description);
        self.inventory_item_for(dest_manifest)
    }

    pub fn set_archived(
        &self,
        project_id: &str,
        archived: bool,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError> {
        let mut manifest = self.repo.load_manifest(project_id)?;
        manifest.set_archived(archived, timestamp_utc);
        self.repo.save_manifest(&manifest)?;
        self.inventory_item_for(manifest)
    }

    pub fn delete_project(&self, project_id: &str) -> Result<(), AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.delete_project(project_id)
    }

    pub fn recover_project(
        &self,
        project_id: &str,
        timestamp_utc: &str,
    ) -> Result<ProjectInventoryItem, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.recover_project(project_id, timestamp_utc)
    }

    pub fn inspect_project_structure(
        &self,
        project_id: &str,
    ) -> Result<ProjectStructureSnapshot, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        let manifest = self.repo.load_manifest(project_id)?;
        self.repo
            .scaffold_project_structure(&manifest, &manifest.description)
    }

    pub fn clear_generated_cache(
        &self,
        project_id: &str,
    ) -> Result<ProjectStructureSnapshot, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.clear_generated_cache(project_id)
    }

    pub fn verify_project_integrity(
        &self,
        project_id: &str,
        available_storage_mb: u64,
    ) -> Result<ProjectIntegrityReport, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        self.repo
            .verify_project_integrity(project_id, available_storage_mb)
    }

    pub fn cleanup_orphan_tmp_files(&self, project_id: &str) -> Result<usize, AppError> {
        validate_project_id(project_id).map_err(|e| AppError::Project(e.to_string()))?;
        self.repo.cleanup_orphan_tmp_files(project_id)
    }

    pub fn check_storage_headroom(available_mb: u64, required_mb: u64) -> Result<(), AppError> {
        if available_mb < required_mb {
            return Err(AppError::InsufficientStorage {
                required_mb,
                available_mb,
                detail: "Free disk space on device before saving or exporting project files."
                    .into(),
            });
        }
        Ok(())
    }

    pub fn inspect_inventory(&self) -> Result<Vec<ProjectInventoryItem>, AppError> {
        self.repo.inspect_inventory()
    }

    pub fn list_projects(&self) -> Result<Vec<ProjectManifest>, AppError> {
        self.repo.list_manifests()
    }

    fn inventory_item_for(
        &self,
        manifest: ProjectManifest,
    ) -> Result<ProjectInventoryItem, AppError> {
        let node_count = self
            .repo
            .load_scene(&manifest.project_id)
            .map(|s| s.nodes.len())
            .unwrap_or(0);
        let storage_bytes = self.repo.compute_storage_bytes(&manifest.project_id)?;
        Ok(ProjectInventoryItem {
            project_id: manifest.project_id.clone(),
            status: ProjectHealthStatus::Ok,
            detected_schema_version: Some(manifest.schema_version),
            storage_bytes,
            node_count,
            has_backup_snapshot: true,
            diagnostic_message: None,
            manifest: Some(manifest),
        })
    }
}

struct CachedRuleIndex {
    generation: u64,
    markdown_snapshot: String,
    registry: RuleRegistry,
}

pub struct LogicUseCases<L: LogicRepository> {
    repo: Arc<L>,
    disposable_index: Mutex<Option<CachedRuleIndex>>,
    next_generation: std::sync::atomic::AtomicU64,
}

impl<L: LogicRepository> LogicUseCases<L> {
    pub fn new(repo: Arc<L>) -> Self {
        Self {
            repo,
            disposable_index: Mutex::new(None),
            next_generation: std::sync::atomic::AtomicU64::new(1),
        }
    }

    fn ensure_registry_with_generation(&self) -> Result<(RuleRegistry, u64), AppError> {
        let md = self.repo.read_active_markdown()?;
        let mut guard = self
            .disposable_index
            .lock()
            .map_err(|_| AppError::Logic("disposable index lock poisoned".into()))?;
        if let Some(cached) = guard.as_ref() {
            if cached.markdown_snapshot == md {
                return Ok((cached.registry.clone(), cached.generation));
            }
        }
        // Rebuild disposable index when missing or active file changed (Phase 3.4.8 / 3.4.9)
        let rules = parse_world_logic_markdown(&md).map_err(|e| AppError::Logic(e.to_string()))?;
        let reg = RuleRegistry::from_rules(rules).map_err(|e| AppError::Logic(e.to_string()))?;
        let gen = self.next_generation.fetch_add(1, Ordering::SeqCst);
        *guard = Some(CachedRuleIndex {
            generation: gen,
            markdown_snapshot: md,
            registry: reg.clone(),
        });
        Ok((reg, gen))
    }

    pub fn dispose_index(&self) {
        if let Ok(mut guard) = self.disposable_index.lock() {
            *guard = None;
        }
    }

    pub fn rebuild_index(&self, reason: &str) -> Result<RegistryIndexStatus, AppError> {
        self.dispose_index();
        let (reg, gen) = self.ensure_registry_with_generation()?;
        Ok(RegistryIndexStatus {
            index_generation: gen,
            rule_count: reg.len(),
            category_count: reg.category_count(),
            tag_count: reg.tag_count(),
            keyword_count: reg.keyword_count(),
            disposable: true,
            rebuild_reason: reason.to_string(),
        })
    }

    pub fn load_registry(&self) -> Result<RuleRegistry, AppError> {
        let (reg, _) = self.ensure_registry_with_generation()?;
        Ok(reg)
    }

    pub fn query_registry(
        &self,
        query: &RuleRetrievalQuery,
    ) -> Result<RuleRetrievalResult, AppError> {
        let (reg, gen) = self.ensure_registry_with_generation()?;
        Ok(reg.retrieve_for_task(query, gen))
    }

    pub fn lookup_dependencies(&self, rule_id: &str) -> Result<RuleDependencyLookup, AppError> {
        let (reg, _) = self.ensure_registry_with_generation()?;
        reg.lookup_dependencies(rule_id)
            .ok_or_else(|| AppError::Logic(format!("rule ID '{rule_id}' not found in registry")))
    }

    pub fn format_agent_context_for_task(&self, task_text: &str, max_rules: usize) -> String {
        self.ensure_registry_with_generation()
            .map(|(reg, _)| reg.format_compact_agent_context(task_text, max_rules))
            .unwrap_or_default()
    }

    pub fn check_incoming_rule(&self, incoming: &WorldRule) -> Result<Vec<RuleConflict>, AppError> {
        let reg = self.load_registry()?;
        Ok(reg.detect_conflicts(incoming))
    }

    pub fn analyze_incoming_rule(
        &self,
        incoming: &WorldRule,
    ) -> Result<ConflictAnalysisReport, AppError> {
        let reg = self.load_registry()?;
        Ok(reg.analyze_conflicts(incoming))
    }

    pub fn generate_unique_rule_id(&self, category: &str) -> Result<String, AppError> {
        let reg = self.load_registry()?;
        Ok(reg.generate_unique_rule_id(category))
    }

    pub fn evaluate_rule(&self, rule: &WorldRule) -> Result<RuleEvaluationReport, AppError> {
        let reg = self.load_registry()?;
        let ids: std::collections::HashSet<String> =
            reg.list_all().into_iter().map(|r| r.id.clone()).collect();
        Ok(evaluate_rule_validation_and_tests(rule, &ids))
    }

    pub fn safe_execution_spec() -> SafeExecutionSpec {
        safe_execution_spec()
    }

    pub fn execute_safe_operation(req: &SafeExecutionRequest) -> SafeExecutionResult {
        execute_allowlisted_operation(req, &ExecutionLimits::default_mobile())
    }

    pub fn read_active_markdown(&self) -> Result<String, AppError> {
        self.repo.read_active_markdown()
    }

    pub fn validate_markdown_report(&self, markdown: &str) -> LogicValidationReport {
        let (_, report) = validate_world_logic_markdown(markdown);
        report
    }

    pub fn storage_status(&self, seed_markdown: &str) -> Result<LogicStorageStatus, AppError> {
        self.repo.status(seed_markdown, "inspect")
    }

    pub fn commit_markdown(
        &self,
        next_markdown: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        self.repo.commit_validated_markdown(next_markdown)?;
        let _ = self.rebuild_index("commit_validated_markdown");
        self.repo.status(seed_markdown, "commit_validated_markdown")
    }

    pub fn restore_default_seed(
        &self,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let status = self.repo.restore_default_seed(seed_markdown)?;
        let _ = self.rebuild_index("restore_default_seed");
        Ok(status)
    }

    pub fn rollback_to_recovery_copy(
        &self,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let status = self.repo.rollback_to_recovery_copy(seed_markdown)?;
        let _ = self.rebuild_index("rollback_to_recovery_copy");
        Ok(status)
    }

    pub fn run_default_scenarios(&self) -> Result<RuleScenarioSuiteReport, AppError> {
        let reg = self.load_registry()?;
        Ok(run_default_scenario_suite(&reg))
    }

    pub fn run_custom_scenarios(
        &self,
        scenarios: &[RuleScenarioInput],
    ) -> Result<RuleScenarioSuiteReport, AppError> {
        let reg = self.load_registry()?;
        Ok(run_custom_scenario_suite(&reg, scenarios))
    }

    pub fn list_revisions(&self) -> Result<Vec<LogicRevisionEntry>, AppError> {
        self.repo.list_revisions()
    }

    pub fn compare_revisions(
        &self,
        base_revision_id: &str,
        target_revision_id: &str,
    ) -> Result<LogicRevisionDiff, AppError> {
        self.repo
            .compare_revisions(base_revision_id, target_revision_id)
    }

    pub fn restore_revision(
        &self,
        revision_id: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let status = self.repo.restore_revision(revision_id, seed_markdown)?;
        let _ = self.rebuild_index("restore_revision");
        Ok(status)
    }

    pub fn export_active_markdown(&self) -> Result<LogicMarkdownExport, AppError> {
        self.repo.export_active_markdown()
    }

    pub fn import_master_markdown(
        &self,
        raw_markdown: &str,
        seed_markdown: &str,
    ) -> Result<LogicStorageStatus, AppError> {
        let status = self
            .repo
            .import_master_markdown(raw_markdown, seed_markdown)?;
        let _ = self.rebuild_index("import_master_markdown");
        Ok(status)
    }

    pub fn recover_if_malformed(
        &self,
        seed_markdown: &str,
    ) -> Result<LogicRecoveryReport, AppError> {
        let report = self.repo.recover_if_malformed(seed_markdown)?;
        if report.was_corrupted {
            let _ = self.rebuild_index("recover_if_malformed");
        }
        Ok(report)
    }
}

/// Structured request passed to [SequentialModelOrchestrator].
pub struct PlanRequest<'a> {
    pub project_id: &'a str,
    pub story_brief: &'a str,
    pub seed: u64,
    pub specialist_model_id: Option<&'a str>,
    pub estimated_total_mb: u64,
    pub relevant_rules_context: &'a str,
}

/// Sequential AI Specialist Runtime Orchestrator (Spec §9, Constitution §7.2).
pub struct SequentialModelOrchestrator<M: ModelRuntimePort> {
    runtime: Arc<M>,
}

impl<M: ModelRuntimePort> SequentialModelOrchestrator<M> {
    pub fn new(runtime: Arc<M>) -> Self {
        Self { runtime }
    }

    /// Loads one specialist model (checking memory + KV cache headroom), infers, validates JSON, and unloads.
    pub fn plan_with_specialist_or_fallback(
        &self,
        req: &PlanRequest<'_>,
        cancel: &CancellationToken,
    ) -> Result<ProductionPlan, AppError> {
        if cancel.is_cancelled() {
            return Err(AppError::Cancelled);
        }

        if let Some(model_id) = req.specialist_model_id {
            let avail = self.runtime.available_memory_mb();
            // Require at least 512 MB safety headroom beyond model + KV-cache estimate
            if avail < req.estimated_total_mb.saturating_add(512) {
                return Err(AppError::InsufficientMemory {
                    required_mb: req.estimated_total_mb + 512,
                    available_mb: avail,
                });
            }
            if self.runtime.active_model_id().is_some() {
                self.runtime.unload_active_model()?;
            }
            self.runtime.load_model(model_id, req.estimated_total_mb)?;
            let raw_result = self
                .runtime
                .generate_plan_json(req.story_brief, req.relevant_rules_context);
            // Always unload native runtime & KV cache after inference
            let _ = self.runtime.unload_active_model();

            let json_str = raw_result?;
            let plan: ProductionPlan =
                serde_json::from_str(&json_str).map_err(|e| AppError::Ai(e.to_string()))?;
            plan.validate().map_err(|e| AppError::Ai(e.to_string()))?;
            return Ok(plan);
        }

        // Zero-LLM Deterministic Fallback Planner (Spec §1, Roadmap Phase 22)
        let plan = ProductionPlan {
            schema_version: CURRENT_DIRECTOR_SCHEMA_VERSION,
            project_id: req.project_id.to_string(),
            revision: 1,
            deterministic_seed: req.seed,
            quality_target: QualityTier::Balanced,
            premise: req.story_brief.to_string(),
            anchors: vec![
                SemanticAnchor {
                    anchor_id: "forest_path_start".into(),
                    role: "spawn".into(),
                    biome: "mountain_forest".into(),
                    relative_to: None,
                    min_clearance_m: 1.5,
                },
                SemanticAnchor {
                    anchor_id: "waterfall_viewpoint".into(),
                    role: "landmark".into(),
                    biome: "mountain_valley".into(),
                    relative_to: Some("forest_path_start".into()),
                    min_clearance_m: 3.0,
                },
            ],
            entities: vec![
                PlannedPropOrSubject {
                    entity_id: "traveller_01".into(),
                    generator_id: "character.placeholder.v1".into(),
                    anchor_id: "forest_path_start".into(),
                    count: 1,
                },
                PlannedPropOrSubject {
                    entity_id: "waterfall_main".into(),
                    generator_id: "water.waterfall.v1".into(),
                    anchor_id: "waterfall_viewpoint".into(),
                    count: 1,
                },
            ],
            shots: vec![
                PlannedCameraShot {
                    shot_id: "shot_establishing".into(),
                    purpose: "establishing".into(),
                    camera_type: "orbit".into(),
                    target_anchor_id: "waterfall_viewpoint".into(),
                    duration_s: 4.0,
                    fov_deg: 55.0,
                },
                PlannedCameraShot {
                    shot_id: "shot_tracking".into(),
                    purpose: "tracking".into(),
                    camera_type: "follow".into(),
                    target_anchor_id: "forest_path_start".into(),
                    duration_s: 5.0,
                    fov_deg: 45.0,
                },
                PlannedCameraShot {
                    shot_id: "shot_reveal".into(),
                    purpose: "reveal".into(),
                    camera_type: "spline".into(),
                    target_anchor_id: "waterfall_viewpoint".into(),
                    duration_s: 4.5,
                    fov_deg: 40.0,
                },
            ],
            logic_rule_refs: vec![
                "PHYS-001".into(),
                "TERR-001".into(),
                "WATR-001".into(),
                "CAM-001".into(),
            ],
            unsupported_features: vec![],
            warnings: vec!["Planned via deterministic offline template (no LLM loaded).".into()],
        };
        plan.validate().map_err(|e| AppError::Ai(e.to_string()))?;
        Ok(plan)
    }
}

/// Central Diagnostics Aggregator with strict fault isolation & sanitized reporting (Constitution Part IV).
pub struct LokaraDiagnosticsAggregator {
    probes: Vec<Arc<dyn DiagnosticsProbePort>>,
    incident_history: Vec<IncidentRecord>,
}

impl LokaraDiagnosticsAggregator {
    pub fn new(
        probes: Vec<Arc<dyn DiagnosticsProbePort>>,
        incident_history: Vec<IncidentRecord>,
    ) -> Self {
        Self {
            probes,
            incident_history,
        }
    }

    pub fn run_full_audit(&self, audited_at_utc: &str) -> DiagnosticsSnapshot {
        let mut results = Vec::with_capacity(SubsystemGroup::ALL.len());

        for group in SubsystemGroup::ALL {
            if let Some(probe) = self.probes.iter().find(|p| p.group() == group) {
                let res =
                    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| probe.run_probe()));
                match res {
                    Ok(r) => results.push(r),
                    Err(_) => results.push(SubsystemCheckResult {
                        group,
                        status: SubsystemStatus::Unavailable,
                        severity: DiagnosticSeverity::Medium,
                        summary: "Probe panicked and was safely isolated.".into(),
                        latency_ms: 0,
                        root_cause: Some(RootCauseReport {
                            what_happened: format!("{} probe threw an unexpected fault.", group.display_name()),
                            why_it_happened: "Unhandled internal probe exception caught by fault isolator.".into(),
                            what_was_affected: group.display_name().into(),
                            what_was_done: "Isolated probe failure without crashing Diagnostics Control Center.".into(),
                            current_status: "UNAVAILABLE".into(),
                            how_to_verify: "Re-run Full Diagnostic after inspecting probe logs.".into(),
                        }),
                    }),
                }
            } else {
                results.push(SubsystemCheckResult {
                    group,
                    status: SubsystemStatus::Unavailable,
                    severity: DiagnosticSeverity::Info,
                    summary: "No live probe registered on this host target.".into(),
                    latency_ms: 0,
                    root_cause: None,
                });
            }
        }

        let health_score = DiagnosticsSnapshot::compute_health_score(&results);
        let checks_passed = results
            .iter()
            .filter(|r| r.status == SubsystemStatus::Healthy)
            .count();
        let warnings_count = results
            .iter()
            .filter(|r| r.status == SubsystemStatus::Warning)
            .count();
        let active_issues_count = results
            .iter()
            .filter(|r| {
                matches!(
                    r.status,
                    SubsystemStatus::ActionRequired | SubsystemStatus::Critical
                )
            })
            .count();

        DiagnosticsSnapshot {
            audited_at_utc: audited_at_utc.to_string(),
            health_score,
            checks_passed,
            warnings_count,
            active_issues_count,
            resolved_incidents_count: self.incident_history.len(),
            current_health: results,
            incident_history: self.incident_history.clone(),
        }
    }

    pub fn format_sanitized_human_report(snapshot: &DiagnosticsSnapshot) -> String {
        let mut out = String::new();
        out.push_str("============================================================\n");
        out.push_str("LOKARA DIAGNOSTICS & HEALTH REPORT\n");
        out.push_str("============================================================\n");
        out.push_str(&format!("Audited At (UTC): {}\n", snapshot.audited_at_utc));
        out.push_str(&format!(
            "Health Score:     {}/100\n",
            snapshot.health_score
        ));
        out.push_str(&format!("Checks Passed:    {}\n", snapshot.checks_passed));
        out.push_str(&format!("Warnings:         {}\n", snapshot.warnings_count));
        out.push_str(&format!(
            "Active Issues:    {}\n",
            snapshot.active_issues_count
        ));
        out.push_str(&format!(
            "Resolved History: {}\n\n",
            snapshot.resolved_incidents_count
        ));

        out.push_str("CURRENT HEALTH\n");
        out.push_str("------------------------------------------------------------\n");
        if snapshot.active_issues_count == 0 && snapshot.warnings_count == 0 {
            out.push_str("✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.\n");
        }
        for item in &snapshot.current_health {
            out.push_str(&format!(
                "- [ {:?} | {:?} ] {}: {}\n",
                item.status,
                item.severity,
                item.group.display_name(),
                item.summary
            ));
        }

        out.push_str("\nINCIDENT HISTORY (RESOLVED)\n");
        out.push_str("------------------------------------------------------------\n");
        if snapshot.incident_history.is_empty() {
            out.push_str("No historical incidents recorded.\n");
        } else {
            for inc in &snapshot.incident_history {
                out.push_str(&format!(
                    "- [{}] {} ({}) — {}\n",
                    inc.status,
                    inc.group.display_name(),
                    inc.timestamp_utc,
                    inc.root_cause.what_happened
                ));
            }
        }

        sanitize_diagnostic_text(&out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn app_error_codes_and_cancellation_token_work() {
        let mem_err = AppError::InsufficientMemory {
            required_mb: 2400,
            available_mb: 1200,
        };
        assert_eq!(mem_err.error_code(), "ERR_INSUFFICIENT_MEMORY");
        assert!(mem_err.is_recoverable());

        let proj_err = AppError::Project("invalid manifest".into());
        assert_eq!(proj_err.error_code(), "ERR_PROJECT");
        assert!(!proj_err.is_recoverable());

        let token = CancellationToken::default();
        assert!(!token.is_cancelled());
        token.cancel();
        assert!(token.is_cancelled());
    }
}
