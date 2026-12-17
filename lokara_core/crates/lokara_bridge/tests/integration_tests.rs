use lokara_adapters::{FileLogicRepository, FileProjectRepository};
use lokara_app::{LogicRepository, ProjectRepository};
use lokara_bridge::LokaraRuntimeFacade;
use lokara_domain::logic::{RuleOperation, RuleScope, RuleType, WorldRule};
use std::fs;
use std::time::{SystemTime, UNIX_EPOCH};

fn temp_test_dir(suffix: &str) -> std::path::PathBuf {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    let dir = std::env::temp_dir().join(format!("lokara_test_{suffix}_{nanos}"));
    fs::create_dir_all(&dir).unwrap();
    dir
}

#[test]
fn end_to_end_project_lifecycle_logic_and_diagnostics() {
    let dir = temp_test_dir("e2e");
    let facade = LokaraRuntimeFacade::initialize(&dir, 4096);

    assert!(facade.ping().ok);

    // Create & reopen project
    let created = facade.create_project(
        "mountain_valley_01",
        "Mountain Valley",
        "Traveller reaching a waterfall",
        98765,
        "2026-12-17T23:00:00Z",
    );
    assert!(created.ok);

    let opened = facade.open_project("mountain_valley_01");
    assert!(opened.ok);
    let (_, scene) = opened.data.unwrap();
    assert!(scene.nodes.len() >= 10);
    assert_eq!(facade.viewport_state().submitted_node_count, scene.nodes.len());

    // Rules loaded cleanly and detect conflict
    let rules = facade.list_world_rules();
    assert!(rules.ok);
    assert!(rules.data.unwrap().len() >= 5);

    let bad_gravity = WorldRule {
        id: "PHYS-BAD".into(),
        heading: "Negative Zero Gravity".into(),
        category: "physics".into(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Scene,
        priority: 10,
        override_policy: "allow_conditional".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        tags: vec!["gravity".into()],
        conditions: vec![],
        operation: RuleOperation {
            op_id: "physics.set_gravity_y".into(),
            expr: "0.0".into(),
        },
        dependencies: vec![],
        explanation: "Contradicts core gravity.".into(),
    };
    let conflicts = facade.check_rule_conflicts(&bad_gravity);
    assert!(conflicts.ok);
    assert!(!conflicts.data.unwrap().is_empty());

    // Offline deterministic planner works with zero LLM
    let plan_resp = facade.plan_story(
        "mountain_valley_01",
        "Create a traveller crossing a mountain forest and reaching a waterfall",
        98765,
    );
    assert!(plan_resp.ok);
    let plan = plan_resp.data.unwrap();
    assert_eq!(plan.shots.len(), 3);

    // Diagnostics & sanitized export
    let snap = facade.run_full_audit_for_test("2026-12-17T23:01:00Z");
    assert_eq!(snap.health_score, 100);
    let report = facade.format_diagnostics_report(&snap);
    assert!(report.contains("NO ACTIVE ISSUES"));

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn corrupted_manifest_recovers_from_snapshot_and_active_logic_never_overwritten() {
    let dir = temp_test_dir("recovery");
    let repo = FileProjectRepository::new(dir.join("projects"));
    let m1 = lokara_domain::project::ProjectManifest::new(
        "proj_rec",
        "Recovery Test",
        "Initial",
        101,
        "2026-12-17T23:00:00Z",
    )
    .unwrap();
    repo.save_manifest(&m1).unwrap();
    let mut m2 = m1.clone();
    m2.revision = 2;
    repo.save_manifest(&m2).unwrap();

    // Corrupt primary project.json
    let manifest_path = dir.join("projects").join("proj_rec").join("project.json");
    fs::write(&manifest_path, "{corrupt json").unwrap();

    // Should recover previous valid snapshot from history/project.json.bak
    let recovered = repo.load_manifest("proj_rec").unwrap();
    assert_eq!(recovered.project_id, "proj_rec");

    // Verify existing WORLD_LOGIC_MASTER.md is never overwritten by seed init
    let logic_repo = FileLogicRepository::new(dir.join("logic"));
    let custom_marker = "# CUSTOM USER EDIT\n";
    let seed = lokara_bridge::WORLD_LOGIC_SEED_MD;
    logic_repo.ensure_seed_initialized(seed).unwrap();
    let edited = format!("{seed}\n{custom_marker}");
    logic_repo.commit_validated_markdown(&edited).unwrap();
    logic_repo.ensure_seed_initialized(seed).unwrap();
    assert!(logic_repo.read_active_markdown().unwrap().contains(custom_marker));

    let _ = fs::remove_dir_all(&dir);
}

trait TestDiagExt {
    fn run_full_audit_for_test(&self, ts: &str) -> lokara_domain::diagnostics_model::DiagnosticsSnapshot;
}

impl TestDiagExt for LokaraRuntimeFacade {
    fn run_full_audit_for_test(&self, ts: &str) -> lokara_domain::diagnostics_model::DiagnosticsSnapshot {
        self.run_full_diagnostics(ts)
    }
}
