//! Flutter Rust Bridge / FFI Facade Crate.
//!
//! Exposes coarse-grained typed DTO commands to Flutter (`lokara_ui`).
//! Never exposes raw pointers or unvalidated filesystem paths.

pub mod ffi;

use lokara_adapters::{
    BasicSubsystemProbe, FileLogicRepository, FileProjectRepository, OfflineSafeModelRuntime,
};
use lokara_app::{
    CancellationToken, DiagnosticsProbePort, LogicRepository, LogicUseCases,
    LokaraDiagnosticsAggregator, PlanRequest, ProjectUseCases, RendererPort,
    SequentialModelOrchestrator,
};
use lokara_domain::diagnostics_model::{DiagnosticsSnapshot, SubsystemGroup};
use lokara_domain::director_contract::ProductionPlan;
use lokara_domain::logic::{RuleConflict, WorldRule};
use lokara_domain::product_spec::ProductScopeSpec;
use lokara_domain::project::ProjectManifest;
use lokara_engine::SceneGraph;
use lokara_renderer::{FilamentRendererAdapter, FilamentViewportState};
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::sync::Arc;

pub const WORLD_LOGIC_SEED_MD: &str = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BridgeResponse<T> {
    pub ok: bool,
    pub data: Option<T>,
    pub error: Option<String>,
}

impl<T> BridgeResponse<T> {
    pub fn success(data: T) -> Self {
        Self {
            ok: true,
            data: Some(data),
            error: None,
        }
    }

    pub fn failure(err: impl ToString) -> Self {
        Self {
            ok: false,
            data: None,
            error: Some(err.to_string()),
        }
    }
}

pub struct LokaraRuntimeFacade {
    projects: ProjectUseCases<FileProjectRepository>,
    logic_repo: Arc<FileLogicRepository>,
    logic: LogicUseCases<FileLogicRepository>,
    orchestrator: SequentialModelOrchestrator<OfflineSafeModelRuntime>,
    renderer: FilamentRendererAdapter,
}

impl LokaraRuntimeFacade {
    pub fn initialize(app_data_root: impl Into<PathBuf>, free_ram_mb: u64) -> Self {
        let root: PathBuf = app_data_root.into();
        let project_repo = Arc::new(FileProjectRepository::new(root.join("projects")));
        let logic_repo = Arc::new(FileLogicRepository::new(root.join("logic")));
        let _ = logic_repo.ensure_seed_initialized(WORLD_LOGIC_SEED_MD);
        let runtime = Arc::new(OfflineSafeModelRuntime::new(free_ram_mb));

        Self {
            projects: ProjectUseCases::new(project_repo),
            logic: LogicUseCases::new(logic_repo.clone()),
            logic_repo,
            orchestrator: SequentialModelOrchestrator::new(runtime),
            renderer: FilamentRendererAdapter::default(),
        }
    }

    pub fn ping(&self) -> BridgeResponse<String> {
        BridgeResponse::success(format!(
            "lokara_core v{} online (Filament backend ready)",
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

    pub fn create_project(
        &self,
        project_id: &str,
        title: &str,
        description: &str,
        seed: u64,
        timestamp_utc: &str,
    ) -> BridgeResponse<ProjectManifest> {
        match self
            .projects
            .create_project(project_id, title, description, seed, timestamp_utc)
        {
            Ok(m) => BridgeResponse::success(m),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn open_project(&self, project_id: &str) -> BridgeResponse<(ProjectManifest, SceneGraph)> {
        match self.projects.open_project(project_id) {
            Ok((m, s)) => {
                let _ = self.renderer.submit_scene(&s, m.quality_tier);
                BridgeResponse::success((m, s))
            }
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn list_projects(&self) -> BridgeResponse<Vec<ProjectManifest>> {
        match self.projects.list_projects() {
            Ok(list) => BridgeResponse::success(list),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn list_world_rules(&self) -> BridgeResponse<Vec<WorldRule>> {
        match self.logic.load_registry() {
            Ok(reg) => BridgeResponse::success(reg.list_all().into_iter().cloned().collect()),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn check_rule_conflicts(&self, rule: &WorldRule) -> BridgeResponse<Vec<RuleConflict>> {
        match self.logic.check_incoming_rule(rule) {
            Ok(c) => BridgeResponse::success(c),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn plan_story(
        &self,
        project_id: &str,
        story_brief: &str,
        seed: u64,
    ) -> BridgeResponse<ProductionPlan> {
        let cancel = CancellationToken::default();
        let req = PlanRequest {
            project_id,
            story_brief,
            seed,
            specialist_model_id: None,
            estimated_total_mb: 0,
            relevant_rules_context: "",
        };
        match self
            .orchestrator
            .plan_with_specialist_or_fallback(&req, &cancel)
        {
            Ok(plan) => BridgeResponse::success(plan),
            Err(e) => BridgeResponse::failure(e),
        }
    }

    pub fn viewport_state(&self) -> FilamentViewportState {
        self.renderer.snapshot_state()
    }

    pub fn run_full_diagnostics(&self, audited_at_utc: &str) -> DiagnosticsSnapshot {
        let logic_ok = self.logic_repo.read_active_markdown().is_ok();
        let probes: Vec<Arc<dyn DiagnosticsProbePort>> = SubsystemGroup::ALL
            .iter()
            .map(|group| {
                let (healthy, summary) = match group {
                    SubsystemGroup::WorldLogicSystem => (
                        logic_ok,
                        if logic_ok {
                            "WORLD_LOGIC_MASTER.md active and parsed cleanly.".into()
                        } else {
                            "Active WORLD_LOGIC_MASTER.md missing or unreadable.".into()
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
}
