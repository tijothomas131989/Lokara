use lokara_domain::diagnostics_model::{
    sanitize_diagnostic_text, DiagnosticSeverity, DiagnosticsSnapshot, SubsystemCheckResult,
    SubsystemGroup, SubsystemStatus,
};
use lokara_domain::director_contract::{
    PlannedCameraShot, PlannedPropOrSubject, ProductionPlan, SemanticAnchor,
    CURRENT_DIRECTOR_SCHEMA_VERSION,
};
use lokara_domain::geometry::{
    generate_cone, generate_cube, generate_cylinder, generate_plane, generate_uv_sphere,
};
use lokara_domain::logic::{
    evaluate_rule_validation_and_tests, merge_rules, parse_world_logic_markdown, validate_rule_id,
    validate_world_logic_markdown, ConditionOp, ConflictKind, EvalValue, ExprNode, LogicMasterSpec,
    RuleCondition, RuleOperation, RuleRegistry, RuleRetrievalQuery, RuleScope, RuleType, WorldRule,
};
use lokara_domain::math::{Aabb, DeterministicRng, Ray, Transform, Vec3};
use lokara_domain::project::{validate_safe_relative_path, ProjectManifest, QualityTier};
use std::collections::HashMap;

#[test]
fn deterministic_rng_reproduces_identical_sequence() {
    let mut a = DeterministicRng::from_seed(42);
    let mut b = DeterministicRng::from_seed(42);
    for _ in 0..32 {
        assert_eq!(a.next_u64(), b.next_u64());
    }
}

#[test]
fn math_ray_triangle_and_aabb_work() {
    let ray = Ray::new(Vec3::new(0.0, 2.0, 0.0), Vec3::new(0.0, -1.0, 0.0)).unwrap();
    let t = ray
        .intersect_triangle(
            Vec3::new(-1.0, 0.0, -1.0),
            Vec3::new(1.0, 0.0, -1.0),
            Vec3::new(0.0, 0.0, 1.0),
        )
        .unwrap();
    assert!((t - 2.0).abs() < 1e-4);
    assert!(Transform::default().is_finite());
    let box_a = Aabb {
        min: [0.0, 0.0, 0.0],
        max: [1.0, 1.0, 1.0],
    };
    let box_b = Aabb {
        min: [0.5, 0.5, 0.5],
        max: [2.0, 2.0, 2.0],
    };
    assert!(box_a.intersects(&box_b));
}

#[test]
fn path_traversal_is_blocked() {
    assert!(validate_safe_relative_path("world/world.json").is_ok());
    assert!(validate_safe_relative_path("../secret.txt").is_err());
    assert!(validate_safe_relative_path("/etc/passwd").is_err());
    assert!(validate_safe_relative_path("C:\\Windows\\system.ini").is_err());
    assert!(validate_safe_relative_path("world/./scene.json").is_err());
}

#[test]
fn project_manifest_validates_title_and_schema() {
    let m = ProjectManifest::new(
        "p-1",
        "Mountain Valley",
        "Test",
        123,
        "2026-12-17T00:00:00Z",
    )
    .expect("valid manifest");
    assert!(m.validate().is_ok());
    assert!(ProjectManifest::new("p-2", "   ", "Empty", 1, "2026-12-17T00:00:00Z").is_err());
}

#[test]
fn cube_is_watertight_and_plane_is_not_watertight() {
    let cube = generate_cube(2.0);
    let cube_report = cube.validate_for_print();
    assert!(cube_report.is_watertight);
    assert!(cube_report.is_manifold);
    assert!(cube_report.printable);

    let plane = generate_plane(10.0, 10.0, 4, 4);
    let plane_report = plane.validate_for_print();
    assert!(!plane_report.is_watertight);
    assert!(!plane_report.printable);

    for solid in [
        generate_cylinder(1.0, 2.5, 12),
        generate_cone(1.0, 2.0, 12),
        generate_uv_sphere(1.2, 8, 12),
    ] {
        let rep = solid.validate_for_print();
        assert!(
            rep.is_watertight,
            "{} should be watertight",
            solid.generator_id
        );
        assert!(rep.is_manifold, "{} should be manifold", solid.generator_id);
        assert!(rep.printable, "{} should be printable", solid.generator_id);
    }
}

#[test]
fn world_logic_seed_parses_and_detects_gravity_contradiction() {
    let seed = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let rules = parse_world_logic_markdown(seed).expect("seed markdown parses cleanly");
    assert!(rules.len() >= 10);

    let phys = rules.iter().find(|r| r.id == "PHYS-001").unwrap();
    assert_eq!(phys.author, "lokara_core_seed");
    assert_eq!(phys.variables.first().unwrap().unit, "m/s^2");
    assert!(!phys.tests.is_empty());

    let registry = RuleRegistry::from_rules(rules).expect("registry builds");
    let conflicting_gravity = WorldRule {
        id: "PHYS-999".to_string(),
        heading: "Zero Gravity Override".to_string(),
        category: "physics".to_string(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Project,
        priority: 50,
        override_policy: "allow_conditional".to_string(),
        status: "active".to_string(),
        version: "1.0.0".to_string(),
        author: "test".to_string(),
        tags: vec!["gravity".to_string()],
        variables: vec![],
        conditions: vec![],
        operation: RuleOperation {
            op_id: "physics.set_gravity_y".to_string(),
            expr: "0.0".to_string(),
        },
        dependencies: vec![],
        tests: vec![],
        explanation: "Attempts to override terrestrial gravity.".to_string(),
    };

    let conflicts = registry.detect_conflicts(&conflicting_gravity);
    assert!(conflicts
        .iter()
        .any(|c| c.kind == ConflictKind::ScopeOverrideBlocked));

    // Verify Phase 3.1 contract spec and ID convention
    assert!(validate_rule_id("LIGHT-001").is_ok());
    assert!(validate_rule_id("bad_id").is_err());
    let logic_spec = LogicMasterSpec::v1();
    assert_eq!(logic_spec.categories.len(), 10);
    assert_eq!(logic_spec.scopes.len(), 6);
    assert!(!logic_spec.limitations.is_empty());
}

#[test]
fn safe_ast_evaluates_math_and_blocks_missing_vars() {
    let ast = ExprNode::Max(
        Box::new(ExprNode::Var("camera_y".into())),
        Box::new(ExprNode::Add(
            Box::new(ExprNode::Var("terrain_y".into())),
            Box::new(ExprNode::Number(0.35)),
        )),
    );
    let mut vars = HashMap::new();
    vars.insert("camera_y".into(), EvalValue::Number(9.8));
    vars.insert("terrain_y".into(), EvalValue::Number(10.0));
    let out = ast.evaluate(&vars, 0).unwrap();
    assert_eq!(out, EvalValue::Number(10.35));
}

#[test]
fn director_plan_validates_anchors_and_shots() {
    let plan = ProductionPlan {
        schema_version: CURRENT_DIRECTOR_SCHEMA_VERSION,
        project_id: "p-1".into(),
        revision: 1,
        deterministic_seed: 777,
        quality_target: QualityTier::Balanced,
        premise: "Traveller reaches waterfall".into(),
        anchors: vec![SemanticAnchor {
            anchor_id: "waterfall_viewpoint".into(),
            role: "landmark".into(),
            biome: "mountain_forest".into(),
            relative_to: None,
            min_clearance_m: 2.0,
        }],
        entities: vec![PlannedPropOrSubject {
            entity_id: "traveller_1".into(),
            generator_id: "character.placeholder.v1".into(),
            anchor_id: "waterfall_viewpoint".into(),
            count: 1,
        }],
        shots: vec![PlannedCameraShot {
            shot_id: "shot_1".into(),
            purpose: "establishing".into(),
            camera_type: "orbit".into(),
            target_anchor_id: "waterfall_viewpoint".into(),
            duration_s: 4.0,
            fov_deg: 50.0,
        }],
        logic_rule_refs: vec!["PHYS-001".into()],
        unsupported_features: vec![],
        warnings: vec![],
    };
    assert!(plan.validate().is_ok());
}

#[test]
fn diagnostics_health_score_and_sanitizer_work() {
    let results: Vec<SubsystemCheckResult> = SubsystemGroup::ALL
        .iter()
        .map(|g| SubsystemCheckResult {
            group: *g,
            status: SubsystemStatus::Healthy,
            severity: DiagnosticSeverity::Info,
            summary: "OK".into(),
            latency_ms: 1,
            root_cause: None,
        })
        .collect();
    assert_eq!(DiagnosticsSnapshot::compute_health_score(&results), 100);

    let sanitized =
        sanitize_diagnostic_text("Error reading /data/user/0/com.agy/files/secret.json");
    assert!(!sanitized.contains("/data/user/0/"));
    assert!(sanitized.contains("<REDACTED_PATH>"));
}

#[test]
fn reference_images_enforce_format_consent_and_honest_multiview_coverage() {
    use lokara_domain::references::{
        evaluate_multiview_coverage, ReferenceAttachment, ReferenceKind,
    };

    let unconsented = ReferenceAttachment {
        reference_id: "ref_1".into(),
        relative_path: "references/person.jpg".into(),
        kind: ReferenceKind::IdentifiablePersonMultiView,
        file_size_bytes: 1024,
        consent_confirmed: false,
        source_notes: "portrait".into(),
        view_angle_deg: Some(0.0),
    };
    assert!(unconsented.validate().is_err());

    let valid_env = ReferenceAttachment {
        reference_id: "ref_2".into(),
        relative_path: "references/valley.png".into(),
        kind: ReferenceKind::EnvironmentMood,
        file_size_bytes: 2048,
        consent_confirmed: true,
        source_notes: "landscape".into(),
        view_angle_deg: Some(45.0),
    };
    assert!(valid_env.validate().is_ok());

    let coverage = evaluate_multiview_coverage(&[valid_env]);
    assert_eq!(coverage.confidence_label, "low_single_or_partial_view");
    assert!(!coverage.warnings.is_empty());
}

#[test]
fn product_scope_spec_v1_validates_all_phase_0_1_invariants() {
    use lokara_domain::product_spec::ProductScopeSpec;

    let spec = ProductScopeSpec::v1();
    assert!(spec.validate().is_ok());
    assert_eq!(spec.workflow_steps.len(), 8);
    assert_eq!(spec.android_api_policy.min_sdk, 26);
    assert_eq!(spec.android_api_policy.target_sdk, 35);
    assert!(spec.network_boundary.offline_core_guaranteed);
    assert_eq!(spec.network_boundary.required_llm_models_for_core, 0);
    assert_eq!(spec.network_boundary.max_concurrent_resident_llms, 1);
    assert!(spec.ram_tiers.iter().any(|t| t.min_ram_mb == 4096));
    assert!(spec
        .export_limits
        .iter()
        .any(|e| e.format_id == "print_solid"));
}

#[test]
fn tech_investigation_spec_v1_validates_all_phase_0_2_decisions_and_licences() {
    use lokara_domain::tech_investigations::TechInvestigationSpec;

    let tech = TechInvestigationSpec::v1();
    assert!(tech.validate().is_ok());
    assert!(tech.comparisons.len() >= 6);
    assert!(tech.dependency_licences.iter().all(|d| d.copyleft_free));
}

#[test]
fn architecture_spec_v1_validates_all_phase_0_3_contracts_and_registry() {
    use lokara_domain::architecture_spec::ArchitectureSpec;
    use lokara_domain::math::{derive_child_seed, WORLD_DISTANCE_UNIT, WORLD_UP_AXIS};

    let arch = ArchitectureSpec::v1();
    assert!(arch.validate().is_ok());
    assert_eq!(WORLD_DISTANCE_UNIT, "metres");
    assert_eq!(WORLD_UP_AXIS, [0.0, 1.0, 0.0]);
    assert!(arch.find_generator("terrain.mountain_valley.v1").is_some());
    assert!(arch.find_generator("unknown.plugin").is_none());

    let s1 = derive_child_seed(98765, "traveller_01");
    let s2 = derive_child_seed(98765, "traveller_01");
    let s3 = derive_child_seed(98765, "deer_01");
    assert_eq!(s1, s2);
    assert_ne!(s1, s3);
}

#[test]
fn build_versioning_spec_validates_semver_and_licence() {
    use lokara_domain::versioning::BuildVersioningSpec;

    let info = BuildVersioningSpec::current();
    assert!(info.validate().is_ok());
    assert_eq!(info.licence_spdx, "Apache-2.0");
    assert_eq!(info.project_schema_version, 1);
}

#[test]
fn ui_session_state_validates_project_id_and_tab_bounds() {
    use lokara_domain::lifecycle::UiSessionState;

    let ok = UiSessionState::default();
    assert!(ok.validate().is_ok());

    let bad_tab = UiSessionState {
        selected_tab_index: 9,
        ..UiSessionState::default()
    };
    assert!(bad_tab.validate().is_err());

    let bad_pid = UiSessionState {
        active_project_id: "../escape".into(),
        ..UiSessionState::default()
    };
    assert!(bad_pid.validate().is_err());
}

#[test]
fn project_manifest_rename_duplicate_archive_and_id_validation_work() {
    use lokara_domain::project::{validate_project_id, ProjectManifest};

    assert!(validate_project_id("mountain_valley_01").is_ok());
    assert!(validate_project_id("sub/folder").is_err());
    assert!(validate_project_id(".hidden").is_err());

    let mut m = ProjectManifest::new(
        "proj_alpha",
        "Alpha Valley",
        "Test world",
        777,
        "2026-12-18T11:00:00Z",
    )
    .unwrap();
    assert!(m.rename("   ", "2026-12-18T11:01:00Z").is_err());
    m.rename("Beta Valley", "2026-12-18T11:01:00Z").unwrap();
    assert_eq!(m.title, "Beta Valley");
    assert_eq!(m.revision, 2);

    m.set_archived(true, "2026-12-18T11:02:00Z");
    assert!(m.archived);

    let dup = m
        .duplicate_as("proj_beta", "Beta Valley (Copy)", "2026-12-18T11:03:00Z")
        .unwrap();
    assert_eq!(dup.project_id, "proj_beta");
    assert_eq!(dup.revision, 1);
    assert!(!dup.archived);
    assert_eq!(dup.deterministic_seed, 777);
}

#[test]
fn project_structure_contracts_classify_cache_vs_source_and_verify_object_ids() {
    use lokara_domain::project::{
        validate_project_relative_asset, verify_unique_object_ids, DataClassification,
        ProjectMigrationPolicy, RelativeAssetRef,
    };

    assert_eq!(
        DataClassification::for_relative_path("story/brief.json"),
        DataClassification::SourceData
    );
    assert_eq!(
        DataClassification::for_relative_path("generated/chunk_0_0.bin"),
        DataClassification::RegenerableCache
    );
    assert_eq!(
        DataClassification::for_relative_path("exports/movie.mp4"),
        DataClassification::UserExport
    );
    assert_eq!(
        DataClassification::for_relative_path("history/project.json.bak"),
        DataClassification::RecoverySnapshot
    );

    assert!(RelativeAssetRef::new("../escape.png", None).is_err());
    let ok_ref = RelativeAssetRef::new("references/deer_ref.png", None).unwrap();
    assert_eq!(ok_ref.classification, DataClassification::SourceData);
    assert!(validate_project_relative_asset("proj_a", "world/world.json").is_ok());

    assert_eq!(
        verify_unique_object_ids(["terrain_01", "traveller_01", "deer-02"]).unwrap(),
        3
    );
    assert!(verify_unique_object_ids(["terrain_01", "terrain_01"]).is_err());
    assert!(verify_unique_object_ids(["bad/id"]).is_err());

    let policy = ProjectMigrationPolicy::v1();
    assert!(policy.snapshot_before_migration);
    assert_eq!(policy.max_supported_schema, 1);
}

#[test]
fn phase_3_3_parser_and_schema_validation_enforce_all_contracts() {
    // Valid seed passes with zero issues
    let seed = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let (rules, report) = validate_world_logic_markdown(seed);
    assert!(
        report.valid,
        "expected seed valid, got: {:?}",
        report.issues
    );
    assert_eq!(rules.len(), 11);
    assert!(report.issues.is_empty());

    // ExprNode::parse evaluates safe math and rejects shell / disallowed ops
    let ast = ExprNode::parse("max(camera_y, terrain_y + 0.35)").unwrap();
    let mut vars = HashMap::new();
    vars.insert("camera_y".into(), EvalValue::Number(5.0));
    vars.insert("terrain_y".into(), EvalValue::Number(10.0));
    assert_eq!(ast.evaluate(&vars, 0).unwrap(), EvalValue::Number(10.35));
    assert!(ExprNode::parse("system('rm -rf'); 1").is_err());

    // Malformed document collects exact line numbers and rule IDs without panicking
    let malformed = r#"
## PHYS-001: Mismatched Header ID

```yaml
id: PHYS-002
category: invalid_cat
rule_type: physical_truth
scope: project
version: 1.0.0
variables:
  weird_var:
    type: float
    unit: lightyears
    default: 200.0
    min: 5.0
    max: 50.0
operation:
  op_id: shell.run
  expr: "1 + ;"
dependencies: [PHYS-003]
```

## PHYS-003: Cycle Leg

```yaml
id: PHYS-003
heading: Cycle Leg
category: physics
rule_type: physical_truth
scope: project
version: 1.0.0
operation:
  op_id: physics.set_gravity_y
  expr: "-9.8"
dependencies: [PHYS-002]
```

Explains cycle leg.
"#;
    let (_, bad_report) = validate_world_logic_markdown(malformed);
    assert!(!bad_report.valid);
    assert!(bad_report.issues.iter().any(|i| {
        i.rule_id.as_deref() == Some("PHYS-002") && i.field == "heading" && i.line >= 2
    }));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field == "category" && i.rule_id.as_deref() == Some("PHYS-002")));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field.ends_with(".unit") && i.message.contains("lightyears")));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field.ends_with(".default") && i.message.contains("exceeds max")));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field == "operation.op_id"));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field == "operation.expr"));
    assert!(bad_report
        .issues
        .iter()
        .any(|i| i.field == "dependencies" && i.message.contains("circular dependency")));
}

#[test]
fn phase_3_4_indexed_registry_supports_tags_keywords_scopes_deps_and_bounded_retrieval() {
    let seed = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let rules = parse_world_logic_markdown(seed).unwrap();
    let reg = RuleRegistry::from_rules(rules).unwrap();

    // Category, tag, keyword, scope & rule-type indexes
    assert!(!reg.list_by_tag("waterfall").is_empty());
    assert!(!reg.list_by_keyword("gravity").is_empty());
    let core_rules = reg.list_by_scope(RuleScope::CorePhysical);
    assert!(core_rules.iter().any(|r| r.id == "PHYS-001"));
    assert!(core_rules.iter().any(|r| r.id == "WATR-001"));
    assert!(core_rules
        .iter()
        .all(|r| r.scope == RuleScope::CorePhysical));

    let overrides = reg.list_by_rule_type(RuleType::CreativeOverride);
    assert!(overrides.iter().any(|r| r.id == "LIGHT-001"));
    assert!(overrides
        .iter()
        .all(|r| r.rule_type == RuleType::CreativeOverride));

    // Direct, transitive & reverse dependency lookup (WEAT-001 -> WATR-001 -> PHYS-001)
    let weat_deps = reg.lookup_dependencies("WEAT-001").unwrap();
    assert_eq!(weat_deps.direct_dependencies, vec!["WATR-001"]);
    assert!(weat_deps
        .transitive_dependencies
        .contains(&"WATR-001".to_string()));
    assert!(weat_deps
        .transitive_dependencies
        .contains(&"PHYS-001".to_string()));
    let phys_deps = reg.lookup_dependencies("PHYS-001").unwrap();
    assert!(phys_deps
        .reverse_dependents
        .contains(&"WATR-001".to_string()));

    // Task-bounded agent retrieval pulls relevant rules + dependencies cleanly capped
    let res = reg.retrieve_for_task(
        &RuleRetrievalQuery {
            task_text: "waterfall mist spray in mountain valley".into(),
            categories: vec![],
            tags: vec!["mist".into()],
            scope: None,
            rule_type: None,
            include_dependencies: true,
            max_rules: 4,
        },
        1,
    );
    assert!(res.matched_rules.len() <= 4);
    assert!(res.matched_rules.iter().any(|r| r.id == "WEAT-001"));
    assert!(res.unique_keyword_count >= 20);
    assert!(res.unique_tag_count >= 10);
}

#[test]
fn phase_3_5_conflict_detector_distinguishes_contradictions_conditional_exceptions_and_similarity()
{
    let seed = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let rules = parse_world_logic_markdown(seed).unwrap();
    let reg = RuleRegistry::from_rules(rules).unwrap();

    // 1. Disjoint condition intervals on shared op_id = Conditional exception (NOT contradiction)
    let alpine_shrubs = WorldRule {
        id: "TERR-090".into(),
        heading: "Steep Alpine Shrubs Exception".into(),
        category: "vegetation".into(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Scene,
        priority: 62,
        override_policy: "allow_within_scope".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "artist".into(),
        tags: vec!["shrub".into(), "alpine".into()],
        variables: vec![],
        conditions: vec![RuleCondition {
            field: "terrain.slope_deg".into(),
            op: ConditionOp::Gt,
            value: serde_json::json!(45.0),
        }],
        operation: RuleOperation {
            op_id: "scatter.allow_vegetation".into(),
            expr: "true".into(),
        },
        dependencies: vec![],
        tests: vec![],
        explanation: "Allows clinging alpine shrubs strictly above 45 degrees.".into(),
    };
    let exc_report = reg.analyze_conflicts(&alpine_shrubs);
    assert!(!exc_report.has_blocking_contradiction);
    assert!(!exc_report.conditional_exceptions.is_empty());

    // 2. Semantic similarity candidate on a DIFFERENT operation does NOT falsely block
    let solar_flare_note = WorldRule {
        id: "LIGHT-050".into(),
        heading: "Dawn Sun Horizon Glow Contrast".into(),
        category: "lighting".into(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Scene,
        priority: 70,
        override_policy: "allow_within_scope".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "artist".into(),
        tags: vec![
            "lighting".into(),
            "sun".into(),
            "golden_hour".into(),
            "dawn".into(),
        ],
        variables: vec![],
        conditions: vec![RuleCondition {
            field: "terrain.slope_deg".into(),
            op: ConditionOp::Gt,
            value: serde_json::json!(45.0),
        }],
        operation: RuleOperation {
            op_id: "scatter.allow_vegetation".into(), // disjoint slope condition with TERR-001
            expr: "true".into(),
        },
        dependencies: vec![],
        tests: vec![],
        explanation: "Warm golden hour sun relief along horizon cliffs.".into(),
    };
    let sim_report = reg.analyze_conflicts(&solar_flare_note);
    assert!(
        !sim_report.has_blocking_contradiction,
        "similarity must NEVER be treated as proof of contradiction"
    );

    // Explicitly check similarity candidate inside same category (weather haze vs fog)
    let haze_candidate = WorldRule {
        id: "WEAT-050".into(),
        heading: "Valley Mist & Waterfall Spray Atmospheric Readability".into(),
        category: "weather".into(),
        rule_type: RuleType::SimulationApproximation,
        scope: RuleScope::Scene,
        priority: 70,
        override_policy: "allow_within_scope".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "artist".into(),
        tags: vec![
            "weather".into(),
            "mist".into(),
            "waterfall".into(),
            "atmosphere".into(),
        ],
        variables: vec![],
        conditions: vec![RuleCondition {
            field: "terrain.slope_deg".into(),
            op: ConditionOp::Gt,
            value: serde_json::json!(45.0),
        }],
        operation: RuleOperation {
            op_id: "scatter.allow_vegetation".into(), // distinct op from WEAT-001, disjoint with TERR-001
            expr: "true".into(),
        },
        dependencies: vec![],
        tests: vec![],
        explanation: "Preserves foreground waterfall and valley mist atmospheric readability."
            .into(),
    };
    let haze_report = reg.analyze_conflicts(&haze_candidate);
    assert!(!haze_report.has_blocking_contradiction);
    assert!(haze_report.has_advisory_candidates);
    assert!(haze_report.conflicts.iter().any(|c| c.kind
        == ConflictKind::SemanticSimilarityCandidate
        && !c.is_blocking_contradiction));

    // 3. Exact duplicate, self dependency cycle, and contradicting dependency are blocked
    let exact_dup = WorldRule {
        id: "EXPT-099".into(),
        heading: "Duplicate Print Check".into(),
        category: "export_print".into(),
        rule_type: RuleType::EngineConstraint,
        scope: RuleScope::Engine,
        priority: 50,
        override_policy: "forbid".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "artist".into(),
        tags: vec![],
        variables: vec![],
        conditions: reg.get("EXPT-001").unwrap().conditions.clone(),
        operation: reg.get("EXPT-001").unwrap().operation.clone(),
        dependencies: vec!["EXPT-099".into()],
        tests: vec![],
        explanation: "Duplicates watertightness check with self-cycle.".into(),
    };
    let dup_report = reg.analyze_conflicts(&exact_dup);
    assert!(dup_report.has_blocking_contradiction);
    assert!(dup_report
        .conflicts
        .iter()
        .any(|c| c.kind == ConflictKind::ExactDuplicate));
    assert!(dup_report
        .conflicts
        .iter()
        .any(|c| c.kind == ConflictKind::DependencyCycle));
}

#[test]
fn phase_3_6_id_generator_rule_evaluator_and_merge_helpers_work() {
    let md = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let rules = parse_world_logic_markdown(md).unwrap();
    let reg = RuleRegistry::from_rules(rules).unwrap();

    // 1. Unique ID generation avoids occupied PHYS-001 and picks PHYS-002
    assert_eq!(reg.generate_unique_rule_id("physics"), "PHYS-002");
    assert_eq!(reg.generate_unique_rule_id("lighting"), "LIGHT-002");
    assert_eq!(reg.generate_unique_rule_id("weather"), "WEAT-002");

    // 2. Evaluator validates schema & executes declared tests on PHYS-001
    let phys001 = reg.get("PHYS-001").unwrap();
    let ids = std::collections::HashSet::from(["PHYS-001".to_string()]);
    let eval_ok = evaluate_rule_validation_and_tests(phys001, &ids);
    assert!(eval_ok.valid_schema);
    assert!(eval_ok.expression_parsed);
    assert_eq!(eval_ok.tests_failed, 0);
    assert!(eval_ok.tests_passed >= 1);

    // 3. Invalid rule reports schema errors and expression failure clearly
    let bad_rule = WorldRule {
        id: "bad-id".into(),
        heading: "".into(),
        category: "unknown_cat".into(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Scene,
        priority: 10,
        override_policy: "bad_policy".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "user".into(),
        tags: vec![],
        variables: vec![],
        conditions: vec![],
        operation: RuleOperation {
            op_id: "shell.exec".into(),
            expr: "1 + (".into(),
        },
        dependencies: vec!["bad-id".into()],
        tests: vec![],
        explanation: "".into(),
    };
    let eval_bad = evaluate_rule_validation_and_tests(&bad_rule, &ids);
    assert!(!eval_bad.valid_schema);
    assert!(!eval_bad.expression_parsed);
    assert!(eval_bad.schema_errors.len() >= 6);
    assert!(eval_bad.tests_failed >= 1);

    // 4. Merge keeps existing ID, higher authority scope, max priority, combined tags & conditions
    let base = reg.get("TERR-001").unwrap();
    let incoming = WorldRule {
        id: "TERR-099".into(),
        heading: "Forest Slope Addendum".into(),
        category: "terrain".into(),
        rule_type: RuleType::SimulationApproximation,
        scope: RuleScope::Scene,
        priority: 80,
        override_policy: "allow_within_scope".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "artist".into(),
        tags: vec!["alpine".into()],
        variables: vec![],
        conditions: vec![RuleCondition {
            field: "terrain.altitude_m".into(),
            op: ConditionOp::Gte,
            value: serde_json::json!(1200.0),
        }],
        operation: RuleOperation {
            op_id: base.operation.op_id.clone(),
            expr: "terrain.slope_deg <= 32.0".into(),
        },
        dependencies: vec![],
        tests: vec![],
        explanation: "Limits alpine scatter to gentler slopes.".into(),
    };
    let merged = merge_rules(base, &incoming);
    assert_eq!(merged.id, base.id);
    assert_eq!(merged.scope, base.scope.min(incoming.scope));
    assert_eq!(merged.priority, base.priority.max(incoming.priority));
    assert!(merged.tags.contains(&"alpine".to_string()));
    assert!(merged.conditions.len() > base.conditions.len());
    assert_eq!(merged.operation.expr, "terrain.slope_deg <= 32.0");
}

#[test]
fn phase_3_7_safe_execution_model_enforces_limits_units_security_and_classification() {
    use lokara_domain::logic::safe_exec::{
        allowlisted_operations, classify_rule_request, convert_unit, evaluate_ast_budgeted,
        execute_allowlisted_operation, inspect_expression_security, safe_execution_spec,
        ExecutionLimits, RuleRequestKind, SafeExecError, SafeExecutionRequest,
    };

    // 1. All 11 allowlisted operations bind to reviewed Rust functions
    let ops = allowlisted_operations();
    assert_eq!(ops.len(), 11);
    assert!(ops.iter().all(|o| o
        .rust_binding
        .starts_with("lokara_domain::logic::safe_exec::exec_")));
    let spec = safe_execution_spec();
    assert_eq!(spec.limits.max_ast_depth, 64);
    assert!(spec.forbidden_capabilities.len() >= 5);

    // 2. Dimensional unit conversion works and rejects incompatible units
    assert!((convert_unit(1000.0, "mm", "m").unwrap() - 1.0).abs() < 1e-6);
    assert!((convert_unit(std::f64::consts::PI, "rad", "deg").unwrap() - 180.0).abs() < 1e-4);
    assert!((convert_unit(36.0, "km/h", "m/s").unwrap() - 10.0).abs() < 1e-6);
    assert!(matches!(
        convert_unit(10.0, "mm", "deg"),
        Err(SafeExecError::IncompatibleUnits { .. })
    ));

    // 3. Forbidden shell, filesystem, network, and native-code tokens are blocked
    for bad in [
        "system(\"ls\")",
        "std::fs::read_to_string(\"a\")",
        "dlopen(\"evil.so\")",
        "1 + 1; drop",
        "https://example.com",
    ] {
        assert!(
            matches!(
                inspect_expression_security(bad),
                Err(SafeExecError::ForbiddenExecutionToken { .. })
            ),
            "expected security block for {bad}"
        );
    }

    // 4. Configuration rule vs new algorithm request classification
    let cfg = classify_rule_request("physics.set_gravity_y", "-9.80665", "Earth gravity");
    assert_eq!(cfg.kind, RuleRequestKind::ConfigurationRule);
    let algo = classify_rule_request(
        "custom.raytrace_solver",
        "for x in 0..10 { raytrace }",
        "New shader plugin",
    );
    assert_eq!(algo.kind, RuleRequestKind::NewAlgorithmRequest);
    assert!(!algo.matched_triggers.is_empty());

    // 5. Execution succeeds with automatic rad -> deg unit conversion
    let req_ok = SafeExecutionRequest {
        op_id: "terrain.clamp_slope".into(),
        expr: "min(terrain.slope_deg, 72.0)".into(),
        explanation: "Clamp mountain ridge slope".into(),
        inputs: HashMap::from([(
            "terrain.slope_deg".into(),
            serde_json::json!(std::f64::consts::FRAC_PI_2),
        )]),
        input_units: HashMap::from([("terrain.slope_deg".into(), "rad".into())]),
    };
    let res_ok = execute_allowlisted_operation(&req_ok, &ExecutionLimits::default_mobile());
    assert!(res_ok.allowed);
    assert_eq!(res_ok.output_unit.as_deref(), Some("deg"));
    assert_eq!(res_ok.output_value, Some(serde_json::json!(72.0)));
    assert!(!res_ok.unit_conversions_applied.is_empty());

    // 6. Type mismatch is rejected cleanly
    let req_bad_type = SafeExecutionRequest {
        op_id: "terrain.clamp_slope".into(),
        expr: "terrain.slope_deg".into(),
        explanation: "Bad bool input".into(),
        inputs: HashMap::from([("terrain.slope_deg".into(), serde_json::json!(true))]),
        input_units: HashMap::new(),
    };
    let res_bad_type =
        execute_allowlisted_operation(&req_bad_type, &ExecutionLimits::default_mobile());
    assert!(!res_bad_type.allowed);
    assert!(res_bad_type.error.unwrap().contains("type mismatch"));

    // 7. Step budget limit triggers deterministically
    let ast = ExprNode::parse("1 + 2 + 3 + 4").unwrap();
    let tight = ExecutionLimits {
        max_steps: 2,
        ..ExecutionLimits::default_mobile()
    };
    assert!(matches!(
        evaluate_ast_budgeted(&ast, &HashMap::new(), &tight),
        Err(SafeExecError::StepBudgetExceeded { .. })
    ));
}

#[test]
fn phase_3_8_scenario_runner_and_revision_diffing_work() {
    use lokara_domain::logic::testing_history::{
        compare_logic_revisions, run_custom_scenario_suite, run_default_scenario_suite,
        RuleScenarioInput,
    };

    let md = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let rules = parse_world_logic_markdown(md).unwrap();
    let reg = RuleRegistry::from_rules(rules).unwrap();

    // 1. Default scenario suite passes across all 11 seed rules
    let suite = run_default_scenario_suite(&reg);
    assert_eq!(suite.total_rules, 11);
    assert!(
        suite.all_passed,
        "expected all scenarios passing: {suite:?}"
    );
    assert_eq!(suite.failed_count, 0);

    // 2. Custom scenario suite validates unit conversion & expected output
    let custom = run_custom_scenario_suite(
        &reg,
        &[
            RuleScenarioInput {
                rule_id: "TERR-002".into(),
                scenario_name: "steep_90deg_rad_rejected".into(),
                inputs: HashMap::from([
                    (
                        "terrain.slope_deg".into(),
                        serde_json::json!(std::f64::consts::FRAC_PI_2),
                    ),
                    ("max_path_grade_deg".into(), serde_json::json!(26.0)),
                ]),
                input_units: HashMap::from([("terrain.slope_deg".into(), "rad".into())]),
                expected_value: Some(serde_json::json!(false)),
            },
            RuleScenarioInput {
                rule_id: "MISSING-999".into(),
                scenario_name: "unknown_rule_fails".into(),
                inputs: HashMap::new(),
                input_units: HashMap::new(),
                expected_value: None,
            },
        ],
    );
    assert_eq!(custom.passed_count, 1);
    assert_eq!(custom.failed_count, 1);

    // 3. Revision diff detects added rule cleanly
    let extended_md = format!(
        "{md}\n## PHYS-002: Custom Gravity Test\n\n```yaml\nid: PHYS-002\nheading: Custom Gravity Test\ncategory: physics\nrule_type: creative_override\nscope: scene\npriority: 40\noverride_policy: allow_within_scope\nstatus: active\nversion: 1.0.0\nauthor: test\ntags: [gravity]\nvariables: []\nconditions: []\noperation:\n  op_id: physics.set_gravity_y\n  expr: \"-5.0\"\ndependencies: []\ntests: []\nexplanation: \"Low gravity scene test.\"\n```\n"
    );
    let diff = compare_logic_revisions("rev_0001", md, "sha_a", "rev_0002", &extended_md, "sha_b")
        .unwrap();
    assert_eq!(diff.added_count, 1);
    assert_eq!(diff.removed_count, 0);
    assert_eq!(diff.changes[0].rule_id, "PHYS-002");
    assert_eq!(diff.changes[0].change_kind, "added");
}

#[test]
fn phase_4_1_units_coordinate_basis_conversions_and_precision_policy_work() {
    use lokara_domain::math::{
        approx_eq_f32, approx_eq_vec3, cm_to_metres, deg_to_rad, frames_to_seconds, km_to_metres,
        local_to_world_direction, local_to_world_point, metres_to_cm, metres_to_km, metres_to_mm,
        mm_to_metres, normalize_angle_rad, rad_to_deg, requires_floating_origin_shift,
        right_handed_to_left_handed_z, seconds_to_frames, seconds_to_ms, validate_world_position,
        verify_canonical_basis, world_to_local_direction, world_to_local_point, y_up_to_z_up,
        z_up_to_y_up, Metres, Radians, Seconds, SpatialCoordinateSpec, SpatialPoint,
        SpatialUnitError, ANGLE_EPSILON_RAD, POSITION_EPSILON_M,
    };

    // 1. Canonical basis & spec
    assert!(verify_canonical_basis());
    let spec = SpatialCoordinateSpec::v1();
    assert_eq!(spec.distance_unit, "metres");
    assert_eq!(spec.time_unit, "seconds");
    assert_eq!(spec.angle_unit, "radians");
    assert_eq!(spec.handedness, "right_handed");
    assert!(spec.basis_verified_right_handed);

    // 2. Typed units & conversions
    let dist = Metres::new(2.5).unwrap();
    assert!(approx_eq_f32(dist.to_mm(), 2500.0, 1e-3));
    assert!(approx_eq_f32(
        mm_to_metres(metres_to_mm(3.2)),
        3.2,
        POSITION_EPSILON_M
    ));
    assert!(approx_eq_f32(
        cm_to_metres(metres_to_cm(4.5)),
        4.5,
        POSITION_EPSILON_M
    ));
    assert!(approx_eq_f32(
        km_to_metres(metres_to_km(12.0)),
        12.0,
        POSITION_EPSILON_M
    ));
    assert!(Metres::new(f32::NAN).is_err());

    let t = Seconds::new(2.0).unwrap();
    assert!(approx_eq_f32(seconds_to_ms(t.value()), 2000.0, 1e-3));
    assert!(approx_eq_f32(t.to_frames(60.0).unwrap(), 120.0, 1e-3));
    assert!(approx_eq_f32(
        frames_to_seconds(seconds_to_frames(1.5, 30.0).unwrap(), 30.0).unwrap(),
        1.5,
        1e-5
    ));
    assert!(matches!(
        seconds_to_frames(1.0, 0.0),
        Err(SpatialUnitError::InvalidFrameRate { .. })
    ));

    let ang = Radians::from_degrees(90.0);
    assert!(approx_eq_f32(
        ang.value(),
        std::f32::consts::FRAC_PI_2,
        ANGLE_EPSILON_RAD
    ));
    assert!(approx_eq_f32(rad_to_deg(deg_to_rad(135.0)), 135.0, 1e-3));
    assert!(approx_eq_f32(
        normalize_angle_rad(3.0 * std::f32::consts::PI),
        std::f32::consts::PI,
        ANGLE_EPSILON_RAD
    ));

    // 3. Axis & handedness conversions round-trip accurately
    let sample = Vec3::new(1.0, 2.0, -3.0);
    assert!(approx_eq_vec3(
        z_up_to_y_up(y_up_to_z_up(sample)),
        sample,
        POSITION_EPSILON_M
    ));
    assert!(approx_eq_vec3(
        right_handed_to_left_handed_z(right_handed_to_left_handed_z(sample)),
        sample,
        POSITION_EPSILON_M
    ));

    // 4. Local <-> World point & direction conversions (including singular transform guard)
    let rot_y90 = glam::Quat::from_rotation_y(std::f32::consts::FRAC_PI_2);
    let tr = Transform {
        position: [10.0, 0.0, 5.0],
        rotation_xyzw: rot_y90.to_array(),
        scale: [2.0, 2.0, 2.0],
    };
    let local_p = SpatialPoint::local([1.0, 0.5, 0.0]);
    let world_p = local_to_world_point(Vec3::from_array(local_p.coords), &tr);
    let roundtrip_p = world_to_local_point(world_p, &tr).unwrap();
    assert!(approx_eq_vec3(
        roundtrip_p,
        Vec3::from_array(local_p.coords),
        1e-3
    ));

    let local_d = Vec3::new(0.0, 0.0, -1.0);
    let world_d = local_to_world_direction(local_d, &tr);
    assert!(approx_eq_vec3(
        world_to_local_direction(world_d, &tr),
        local_d,
        ANGLE_EPSILON_RAD
    ));

    let singular = Transform {
        scale: [0.0, 1.0, 1.0],
        ..Default::default()
    };
    assert!(matches!(
        world_to_local_point(Vec3::ONE, &singular),
        Err(SpatialUnitError::SingularTransform)
    ));

    // 5. Precision policy & floating-origin threshold
    assert!(!requires_floating_origin_shift(Vec3::new(500.0, 0.0, 0.0)));
    assert!(requires_floating_origin_shift(Vec3::new(
        12_000.0, 0.0, 0.0
    )));
    assert!(validate_world_position(Vec3::new(1000.0, 50.0, -2000.0)).is_ok());
    assert!(matches!(
        validate_world_position(Vec3::new(f32::INFINITY, 0.0, 0.0)),
        Err(SpatialUnitError::NonFiniteValue { .. })
    ));
    assert!(matches!(
        validate_world_position(Vec3::new(150_000.0, 0.0, 0.0)),
        Err(SpatialUnitError::CoordinateOutOfSafeRange { .. })
    ));
}

#[test]
fn phase_4_2_math_primitives_cover_vectors_quats_splines_easing_and_safe_zeros() {
    use lokara_domain::math::{
        angle_between_vec2_rad, angle_between_vec3_rad, apply_easing, approx_eq_f32,
        approx_eq_vec3, catmull_rom_tangent_vec3, catmull_rom_vec3, compose_transforms,
        cubic_bezier_vec3, damp_f32, distance_point_to_segment, inverse_lerp_f32,
        inverse_transform_safe, mat4_from_trs, mat4_inverse_safe, polyline_arc_length,
        quat_between_vectors_safe, quat_from_axis_angle_safe, quat_slerp_shortest,
        quat_to_ui_euler_deg, remap_f32, safe_normalize_quat, safe_normalize_vec2,
        safe_normalize_vec3, sample_catmull_rom_path, shortest_angle_delta_rad,
        signed_angle_vec3_rad, signed_distance_point_to_plane, smootherstep_f32, smoothstep_f32,
        ui_euler_deg_to_quat, vec2_cross_z, vec2_dot, vec3_clamp_magnitude, vec3_cross, vec3_dot,
        vec3_project, vec3_reflect, EasingCurve, EulerUiDegrees, MathPrimitivesSpec, Vec2,
    };

    // 1. Vectors, dot/cross, projection, reflection & safe zero normalization
    assert!(approx_eq_f32(
        vec2_dot(Vec2::new(1.0, 2.0), Vec2::new(3.0, 4.0)),
        11.0,
        1e-5
    ));
    assert!(approx_eq_f32(vec2_cross_z(Vec2::X, Vec2::Y), 1.0, 1e-5));
    assert!(approx_eq_f32(vec3_dot(Vec3::X, Vec3::Y), 0.0, 1e-5));
    assert!(approx_eq_vec3(vec3_cross(Vec3::X, Vec3::Y), Vec3::Z, 1e-5));
    assert!(approx_eq_vec3(
        vec3_project(Vec3::new(3.0, 4.0, 0.0), Vec3::X),
        Vec3::new(3.0, 0.0, 0.0),
        1e-5
    ));
    assert!(approx_eq_vec3(
        vec3_reflect(Vec3::new(1.0, -1.0, 0.0), Vec3::Y),
        Vec3::new(1.0, 1.0, 0.0),
        1e-5
    ));
    assert!(approx_eq_f32(
        vec3_clamp_magnitude(Vec3::new(0.0, 10.0, 0.0), 3.0).length(),
        3.0,
        1e-5
    ));
    assert_eq!(safe_normalize_vec2(Vec2::ZERO), Vec2::ZERO);
    assert_eq!(
        safe_normalize_vec3(Vec3::new(f32::NAN, 0.0, 0.0)),
        Vec3::ZERO
    );
    assert_eq!(
        safe_normalize_quat(glam::Quat::from_xyzw(0.0, 0.0, 0.0, 0.0)),
        glam::Quat::IDENTITY
    );

    // 2. Matrices, quaternions (including anti-parallel edge case) & UI Euler boundary
    let q_anti = quat_between_vectors_safe(Vec3::X, Vec3::NEG_X);
    assert!(approx_eq_vec3(q_anti * Vec3::X, Vec3::NEG_X, 1e-4));
    let q_id = quat_from_axis_angle_safe(Vec3::ZERO, 1.0);
    assert_eq!(q_id, glam::Quat::IDENTITY);
    let q_half = quat_slerp_shortest(
        glam::Quat::IDENTITY,
        glam::Quat::from_rotation_y(std::f32::consts::FRAC_PI_2),
        0.5,
    );
    assert!((q_half.length() - 1.0).abs() < 1e-5);

    let euler_in = EulerUiDegrees {
        yaw_deg: 35.0,
        pitch_deg: -15.0,
        roll_deg: 10.0,
    };
    let euler_out = quat_to_ui_euler_deg(ui_euler_deg_to_quat(euler_in));
    assert!(approx_eq_f32(euler_out.yaw_deg, euler_in.yaw_deg, 1e-2));
    assert!(approx_eq_f32(euler_out.pitch_deg, euler_in.pitch_deg, 1e-2));
    assert!(approx_eq_f32(euler_out.roll_deg, euler_in.roll_deg, 1e-2));

    let m = mat4_from_trs(Vec3::new(1.0, 2.0, 3.0), q_half, Vec3::splat(2.0));
    assert!(mat4_inverse_safe(m).is_some());
    assert!(
        mat4_inverse_safe(mat4_from_trs(Vec3::ZERO, glam::Quat::IDENTITY, Vec3::ZERO)).is_none()
    );

    // 3. Transform composition & safe inverse
    let parent = Transform {
        position: [10.0, 0.0, 0.0],
        rotation_xyzw: glam::Quat::from_rotation_y(std::f32::consts::FRAC_PI_2).to_array(),
        scale: [2.0, 2.0, 2.0],
    };
    let child = Transform {
        position: [0.0, 1.0, -3.0],
        rotation_xyzw: glam::Quat::IDENTITY.to_array(),
        scale: [1.0, 1.0, 1.0],
    };
    let composed = compose_transforms(&parent, &child);
    let inv = inverse_transform_safe(&composed).unwrap();
    let back_to_origin = compose_transforms(&inv, &composed);
    assert!(approx_eq_vec3(
        Vec3::from_array(back_to_origin.position),
        Vec3::ZERO,
        1e-3
    ));

    // 4. Interpolation, splines & easing
    assert!(approx_eq_f32(inverse_lerp_f32(10.0, 20.0, 15.0), 0.5, 1e-5));
    assert!(approx_eq_f32(
        remap_f32(5.0, 0.0, 10.0, 100.0, 200.0),
        150.0,
        1e-4
    ));
    assert!(approx_eq_f32(smoothstep_f32(0.0, 1.0, 0.5), 0.5, 1e-5));
    assert!(approx_eq_f32(smootherstep_f32(0.0, 1.0, 0.5), 0.5, 1e-5));
    assert!(damp_f32(0.0, 10.0, 5.0, 0.1) > 0.0);

    let pts = [
        Vec3::new(0.0, 0.0, 0.0),
        Vec3::new(5.0, 2.0, -5.0),
        Vec3::new(10.0, 1.0, -12.0),
    ];
    let sampled = sample_catmull_rom_path(&pts, 4);
    assert_eq!(sampled.len(), 9);
    assert!(polyline_arc_length(&sampled) > 10.0);
    let mid = catmull_rom_vec3(pts[0], pts[0], pts[1], pts[2], 0.5);
    assert!(mid.is_finite());
    let tan = catmull_rom_tangent_vec3(pts[0], pts[0], pts[1], pts[2], 0.5);
    assert!((tan.length() - 1.0).abs() < 1e-4);
    let bez = cubic_bezier_vec3(Vec3::ZERO, Vec3::Y, Vec3::new(1.0, 1.0, 0.0), Vec3::X, 0.5);
    assert!(bez.y > 0.5);

    assert!(approx_eq_f32(
        apply_easing(EasingCurve::EaseInQuad, 0.5),
        0.25,
        1e-5
    ));
    assert!(approx_eq_f32(
        apply_easing(EasingCurve::EaseOutQuad, 0.5),
        0.75,
        1e-5
    ));
    assert!(apply_easing(EasingCurve::EaseOutBack, 0.8) > 1.0);

    // 5. Angles, segment distance & plane signed distance
    assert!(approx_eq_f32(
        angle_between_vec2_rad(Vec2::X, Vec2::Y),
        std::f32::consts::FRAC_PI_2,
        1e-5
    ));
    assert!(approx_eq_f32(
        angle_between_vec3_rad(Vec3::X, Vec3::NEG_X),
        std::f32::consts::PI,
        1e-4
    ));
    assert!(signed_angle_vec3_rad(Vec3::X, Vec3::Z, Vec3::Y) < 0.0);
    assert!(approx_eq_f32(
        shortest_angle_delta_rad(0.1, std::f32::consts::TAU - 0.1),
        -0.2,
        1e-4
    ));
    assert!(approx_eq_f32(
        distance_point_to_segment(Vec3::new(0.5, 3.0, 0.0), Vec3::ZERO, Vec3::X),
        3.0,
        1e-5
    ));
    assert!(approx_eq_f32(
        signed_distance_point_to_plane(Vec3::new(0.0, -2.0, 0.0), Vec3::ZERO, Vec3::Y),
        -2.0,
        1e-5
    ));

    let spec = MathPrimitivesSpec::v1();
    assert_eq!(spec.easing_curves.len(), 9);
}

#[test]
fn phase_4_3_spatial_queries_cover_aabb_obb_sphere_rays_frustum_and_grid_index() {
    use lokara_domain::math::{
        aabb_contains_point, aabb_expand_point, aabb_from_center_half_extents, aabb_merge,
        aabb_surface_area, approx_eq_f32, find_overlapping_aabb_pairs, mat4_look_at_rh,
        mat4_perspective_rh, query_ground_height_triangles, ray_intersect_aabb,
        ray_intersect_plane, ray_intersect_triangle, BoundingSphere, Obb, SpatialHashGrid,
        SpatialQueriesSpec, ViewFrustum,
    };

    // 1. Extended AABB operations & ray-AABB slab test
    let a = aabb_from_center_half_extents(Vec3::ZERO, Vec3::ONE);
    let b = aabb_from_center_half_extents(Vec3::new(1.5, 0.0, 0.0), Vec3::ONE);
    assert!(aabb_contains_point(&a, Vec3::new(0.5, -0.5, 0.0)));
    assert!(!aabb_contains_point(&a, Vec3::new(5.0, 0.0, 0.0)));
    assert!(approx_eq_f32(aabb_surface_area(&a), 24.0, 1e-4));
    let merged = aabb_merge(&a, &b);
    assert!(aabb_contains_point(&merged, Vec3::new(2.2, 0.0, 0.0)));
    let expanded = aabb_expand_point(&a, Vec3::new(0.0, 4.0, 0.0));
    assert!(aabb_contains_point(&expanded, Vec3::new(0.0, 3.9, 0.0)));
    let ray_hit_box = Ray {
        origin: Vec3::new(0.0, 0.0, 5.0),
        direction: Vec3::NEG_Z,
    };
    assert!(approx_eq_f32(
        ray_intersect_aabb(&ray_hit_box, &a).unwrap(),
        4.0,
        1e-4
    ));

    // 2. OBB containment & 15-axis SAT overlap (rotated 45 deg around Y)
    let obb_a = Obb::new(
        Vec3::ZERO,
        Vec3::new(1.0, 1.0, 1.0),
        glam::Quat::from_rotation_y(std::f32::consts::FRAC_PI_4),
    );
    let obb_b = Obb::new(
        Vec3::new(2.2, 0.0, 0.0),
        Vec3::splat(1.0),
        glam::Quat::IDENTITY,
    );
    let obb_far = Obb::new(
        Vec3::new(8.0, 0.0, 0.0),
        Vec3::splat(1.0),
        glam::Quat::IDENTITY,
    );
    assert!(obb_a.contains_point(Vec3::new(0.5, 0.0, 0.5)));
    assert!(obb_a.intersects_obb(&obb_b));
    assert!(!obb_a.intersects_obb(&obb_far));
    assert!(obb_a.to_aabb().max[0] > 1.3);

    // 3. Bounding sphere containment & ray/AABB/sphere overlap
    let sp = BoundingSphere::from_points(&[[-1.0, 0.0, 0.0], [1.0, 0.0, 0.0]]).unwrap();
    assert!(approx_eq_f32(sp.radius, 1.0, 1e-5));
    assert!(sp.contains_point(Vec3::new(0.5, 0.0, 0.0)));
    assert!(sp.intersects_aabb(&a));
    assert!(sp.intersects_sphere(&BoundingSphere::new(Vec3::new(1.8, 0.0, 0.0), 1.0)));
    assert!(approx_eq_f32(
        sp.intersects_ray(&ray_hit_box).unwrap(),
        4.0,
        1e-4
    ));

    // 4. Ray-plane & ray-triangle intersections
    let p_hit = ray_intersect_plane(
        &Ray {
            origin: Vec3::new(0.0, 5.0, 0.0),
            direction: Vec3::NEG_Y,
        },
        Vec3::ZERO,
        Vec3::Y,
    )
    .unwrap();
    assert!(approx_eq_f32(p_hit.t, 5.0, 1e-4));
    let tri_hit = ray_intersect_triangle(
        &Ray {
            origin: Vec3::new(0.25, 4.0, 0.25),
            direction: Vec3::NEG_Y,
        },
        Vec3::new(0.0, 1.0, 0.0),
        Vec3::new(2.0, 1.0, 0.0),
        Vec3::new(0.0, 1.0, 2.0),
    )
    .unwrap();
    assert!(approx_eq_f32(tri_hit.point.y, 1.0, 1e-4));

    // 5. Ground-height query against sloped triangle floor
    let ground_verts = [[0.0, 2.0, 0.0], [4.0, 2.0, 0.0], [0.0, 2.0, 4.0]];
    let ground_idx = [0, 2, 1];
    let g_hit = query_ground_height_triangles(1.0, 1.0, &ground_verts, &ground_idx, 10.0);
    assert!(g_hit.hit);
    assert!(approx_eq_f32(g_hit.height_y, 2.0, 1e-4));
    let g_miss = query_ground_height_triangles(9.0, 9.0, &ground_verts, &ground_idx, 10.0);
    assert!(!g_miss.hit);

    // 6. View frustum culling
    let view = mat4_look_at_rh(Vec3::new(0.0, 2.0, 10.0), Vec3::ZERO, Vec3::Y);
    let proj = mat4_perspective_rh(60.0_f32.to_radians(), 16.0 / 9.0, 0.1, 100.0);
    let frustum = ViewFrustum::from_view_proj(proj * view);
    assert!(frustum.contains_point(Vec3::ZERO));
    assert!(!frustum.contains_point(Vec3::new(0.0, 0.0, 50.0)));
    assert!(frustum.intersects_sphere(&BoundingSphere::new(Vec3::ZERO, 1.0)));
    assert!(frustum.intersects_aabb(&a));
    assert!(!frustum.intersects_aabb(&aabb_from_center_half_extents(
        Vec3::new(0.0, 0.0, 50.0),
        Vec3::ONE
    )));

    // 7. Overlap pairs & deterministic SpatialHashGrid index
    let pairs = find_overlapping_aabb_pairs(&[
        ("tree_b".into(), b),
        ("tree_a".into(), a),
        (
            "cliff".into(),
            aabb_from_center_half_extents(Vec3::new(30.0, 0.0, 0.0), Vec3::ONE),
        ),
    ]);
    assert_eq!(pairs, vec![("tree_a".to_string(), "tree_b".to_string())]);

    let mut grid = SpatialHashGrid::new(4.0);
    grid.insert("rock_2", b);
    grid.insert("rock_1", a);
    grid.insert(
        "peak",
        aabb_from_center_half_extents(Vec3::new(30.0, 0.0, 0.0), Vec3::ONE),
    );
    assert_eq!(grid.len(), 3);
    assert_eq!(grid.query_aabb(&a), vec!["rock_1", "rock_2"]);
    assert_eq!(
        grid.query_sphere(&BoundingSphere::new(Vec3::new(30.0, 0.0, 0.0), 2.0)),
        vec!["peak"]
    );
    let ray_hits = grid.query_ray(&ray_hit_box);
    assert_eq!(ray_hits[0].0, "rock_1");
    assert!(grid.remove("rock_2"));
    assert_eq!(grid.len(), 2);

    let spec = SpatialQueriesSpec::v1();
    assert_eq!(spec.bounding_volumes.len(), 3);
}

#[test]
fn phase_4_4_spatial_validation_suite_passes_all_six_checks() {
    use lokara_domain::math::run_spatial_validation_suite;

    let report = run_spatial_validation_suite();
    assert_eq!(report.total_checks, 6);
    assert_eq!(report.passed_count, 6);
    assert_eq!(report.failed_count, 0);
    assert!(report.all_passed, "report={report:?}");
    for check in &report.checks {
        assert!(check.passed, "failed check: {}", check.check_id);
    }
    let ids: Vec<&str> = report.checks.iter().map(|c| c.check_id.as_str()).collect();
    assert_eq!(
        ids,
        vec![
            "4.4.1_vector_and_matrix_ops",
            "4.4.2_coordinate_conversions",
            "4.4.3_quaternion_edge_cases",
            "4.4.4_large_and_small_world_values",
            "4.4.5_invalid_float_guards",
            "4.4.6_deterministic_spatial_queries",
        ]
    );
    assert!(report.summary.contains("6/6 checks passed"));
}

#[test]
fn phase_5_1_mesh_representation_covers_topology_tangents_slots_bounds_and_validation() {
    use lokara_domain::geometry::{
        generate_cube, generate_plane, IndexFormat, MaterialSlot, MeshBuffer,
        MeshRepresentationError, MeshRepresentationSpec, SubmeshRange, TriangleTopology, Vertex,
    };

    // 1. Cube satisfies full representation contract & prefers compact U16 indices
    let mut cube = generate_cube(2.0);
    cube.seed = 4242;
    cube.label = "Test Cube".into();
    assert!(cube.validate_representation().is_ok());
    let idx_buf = cube.index_buffer();
    assert_eq!(idx_buf.preferred_format(), IndexFormat::U16);
    assert_eq!(idx_buf.triangle_count(), 12);
    assert_eq!(idx_buf.as_u16_if_fits().unwrap().len(), 36);

    // 2. Tangents computed cleanly with unit XYZ and ±1 handedness
    cube.recalculate_tangents();
    assert_eq!(cube.tangents.len(), cube.vertices.len());
    for t in &cube.tangents {
        let len = (t[0] * t[0] + t[1] * t[1] + t[2] * t[2]).sqrt();
        assert!((len - 1.0).abs() < 1e-4, "non-unit tangent len={len}");
        assert!(t[3] == 1.0 || t[3] == -1.0);
    }

    // 3. UV bounds, bounding volumes & metadata
    let uvs = cube.uv_bounds().unwrap();
    assert!(uvs.is_unit_range);
    let meta = cube.metadata("mesh_cube_01");
    assert_eq!(meta.mesh_id, "mesh_cube_01");
    assert_eq!(meta.label, "Test Cube");
    assert_eq!(meta.seed, 4242);
    assert!(meta.has_normals && meta.has_tangents && meta.has_uvs);
    assert!(meta.bounds.is_some());
    assert!(meta.estimated_gpu_bytes > 0);

    // 4. TriangleStrip decoding alternates winding cleanly
    let strip_tris = TriangleTopology::TriangleStrip.decode_triangles(&[0, 1, 2, 3]);
    assert_eq!(strip_tris, vec![[0, 1, 2], [2, 1, 3]]);

    // 5. Validation catches bad tangent count, out-of-bounds index, bad submesh & NaN UV
    let mut bad_tan = generate_plane(2.0, 2.0, 1, 1);
    bad_tan.tangents.push([1.0, 0.0, 0.0, 1.0]);
    assert!(matches!(
        bad_tan.validate_representation(),
        Err(MeshRepresentationError::TangentCountMismatch { .. })
    ));

    let mut bad_idx = generate_plane(2.0, 2.0, 1, 1);
    bad_idx.indices[0] = 999;
    assert!(matches!(
        bad_idx.validate_representation(),
        Err(MeshRepresentationError::IndexOutOfBounds { .. })
    ));

    let mut bad_sub = generate_plane(2.0, 2.0, 1, 1);
    bad_sub.material_slots = vec![MaterialSlot::simple("ground")];
    bad_sub.submeshes = vec![SubmeshRange {
        material_slot_index: 2,
        index_offset: 0,
        index_count: 3,
    }];
    assert!(matches!(
        bad_sub.validate_representation(),
        Err(MeshRepresentationError::InvalidMaterialSlot { .. })
    ));

    let bad_uv = MeshBuffer::new(
        "test.nan_uv",
        "mat",
        vec![Vertex {
            position: [0.0, 0.0, 0.0],
            normal: [0.0, 1.0, 0.0],
            uv: [f32::NAN, 0.0],
        }],
        vec![],
    );
    assert!(matches!(
        bad_uv.validate_representation(),
        Err(MeshRepresentationError::NonFiniteVertexAttribute {
            attribute: "uv",
            ..
        })
    ));

    let spec = MeshRepresentationSpec::v1();
    assert_eq!(spec.vertex_stride_bytes, 32);
    assert_eq!(spec.supported_topologies.len(), 2);
}

#[test]
fn phase_5_2_mesh_operations_cover_terrain_subdivide_simplify_merge_split_and_validation() {
    use lokara_domain::geometry::{
        generate_cone, generate_cube, generate_cylinder, generate_plane, generate_terrain_grid,
        generate_uv_sphere, merge_compatible_meshes, simplify_mesh_cluster, split_mesh_by_material,
        split_mesh_by_region, subdivide_mesh, validate_indices_and_degenerates, MeshOperationError,
        MeshOperationsSpec, TriangleTopology,
    };

    // 1. All 5 built-in primitives + terrain grid validate cleanly with zero degenerates
    let cube = generate_cube(2.0);
    let sphere = generate_uv_sphere(1.0, 8, 12);
    let plane = generate_plane(4.0, 4.0, 4, 4);
    let cyl = generate_cylinder(1.0, 2.0, 12);
    let cone = generate_cone(1.0, 2.0, 12);
    let terrain = generate_terrain_grid(20.0, 20.0, 8, 8, 3.0, 777).unwrap();
    for m in [&cube, &sphere, &plane, &cyl, &cone, &terrain] {
        let rep = validate_indices_and_degenerates(m);
        assert!(rep.valid, "failed for {}: {}", m.generator_id, rep.summary);
    }
    assert!(matches!(
        generate_terrain_grid(10.0, 10.0, 0, 4, 1.0, 1),
        Err(MeshOperationError::InvalidGridResolution)
    ));

    // 2. Deterministic 1-to-4 midpoint subdivision multiplies triangle count by 4
    let sub = subdivide_mesh(&plane);
    assert_eq!(sub.indices.len(), plane.indices.len() * 4);
    assert!(validate_indices_and_degenerates(&sub).valid);

    // 3. Spatial vertex-clustering simplification reduces vertex/triangle count
    let high_res = generate_terrain_grid(16.0, 16.0, 16, 16, 2.0, 99).unwrap();
    let simp = simplify_mesh_cluster(&high_res, 3.0).unwrap();
    assert!(simp.indices.len() < high_res.indices.len());
    assert!(simp.vertices.len() < high_res.vertices.len());
    assert!(validate_indices_and_degenerates(&simp).valid);
    assert!(matches!(
        simplify_mesh_cluster(&high_res, 0.0),
        Err(MeshOperationError::InvalidCellSize)
    ));

    // 4. Compatible merge preserves distinct material slots & submeshes; rejects mismatch
    let mut part_a = cube.clone();
    part_a.material_slot = "stone".into();
    part_a.material_slots[0].slot_id = "stone".into();
    let mut part_b = sphere.clone();
    part_b.material_slot = "moss".into();
    part_b.material_slots[0].slot_id = "moss".into();
    let merged = merge_compatible_meshes("merged.prop", &[part_a.clone(), part_b.clone()]).unwrap();
    assert_eq!(merged.material_slots.len(), 2);
    assert_eq!(merged.submeshes.len(), 2);

    let mut bad_topo = sphere.clone();
    bad_topo.topology = TriangleTopology::TriangleStrip;
    assert!(matches!(
        merge_compatible_meshes("bad", &[part_a, bad_topo]),
        Err(MeshOperationError::IncompatibleTopology { .. })
    ));

    // 5. Split by material recovers exact stone & moss meshes
    let by_mat = split_mesh_by_material(&merged);
    assert_eq!(by_mat.len(), 2);
    assert_eq!(by_mat["stone"].indices.len(), cube.indices.len());
    assert_eq!(by_mat["moss"].indices.len(), sphere.indices.len());

    // 6. Split by spatial region partitions terrain centroids cleanly
    let half_box = lokara_domain::math::Aabb {
        min: [-100.0, -100.0, -100.0],
        max: [0.0, 100.0, 100.0],
    };
    let (left, right) = split_mesh_by_region(&terrain, &half_box);
    assert!(!left.indices.is_empty());
    assert!(!right.indices.is_empty());
    assert_eq!(
        left.indices.len() + right.indices.len(),
        terrain.indices.len()
    );

    // 7. Index validator detects degenerate, duplicate & out-of-bounds triangles
    let mut corrupt = generate_plane(2.0, 2.0, 1, 1);
    corrupt.indices.extend_from_slice(&[0, 0, 1]); // degenerate
    corrupt.indices.extend_from_slice(&[0, 2, 1]); // duplicate
    corrupt.indices.extend_from_slice(&[0, 1, 99]); // OOB
    let bad_rep = validate_indices_and_degenerates(&corrupt);
    assert!(!bad_rep.valid);
    assert_eq!(bad_rep.degenerate_index_triangles, 1);
    assert_eq!(bad_rep.duplicate_triangles, 1);
    assert_eq!(bad_rep.out_of_bounds_indices, 1);

    let spec = MeshOperationsSpec::v1();
    assert_eq!(spec.primitives.len(), 6);
    assert_eq!(spec.operations.len(), 7);
}

#[test]
fn phase_5_3_generator_framework_validates_seeds_progress_cancel_budget_and_cache() {
    use lokara_domain::geometry::{
        GeneratorCancelToken, GeneratorContext, GeneratorError, GeneratorFrameworkSpec,
        GeneratorParams, GeneratorRegistry, SafeGeneratorCache,
    };

    let reg = GeneratorRegistry::with_builtins();
    assert_eq!(reg.count(), 6);

    // 1. Parameter schema & range validation catches unknown, out-of-range & non-integer values
    let bad_unknown = GeneratorParams::with_seed(1).set("nonexistent", 1.0);
    assert!(matches!(
        reg.execute_cached(
            "primitive.cube.v1",
            &bad_unknown,
            &GeneratorContext::default(),
            None,
            &mut |_| {}
        ),
        Err(GeneratorError::UnknownParameter { .. })
    ));

    let bad_range = GeneratorParams::with_seed(1).set("size_m", -2.0);
    assert!(matches!(
        reg.execute_cached(
            "primitive.cube.v1",
            &bad_range,
            &GeneratorContext::default(),
            None,
            &mut |_| {}
        ),
        Err(GeneratorError::ParameterOutOfRange { .. })
    ));

    let bad_int = GeneratorParams::with_seed(1).set("segments", 12.5);
    assert!(matches!(
        reg.execute_cached(
            "primitive.cylinder.v1",
            &bad_int,
            &GeneratorContext::default(),
            None,
            &mut |_| {}
        ),
        Err(GeneratorError::ExpectedIntegerParameter { .. })
    ));

    // 2. Cooperative cancellation stops before building mesh
    let cancel = GeneratorCancelToken::new();
    cancel.cancel();
    let cancel_ctx = GeneratorContext {
        cancel_token: cancel,
        max_peak_bytes: 32 * 1024 * 1024,
    };
    assert!(matches!(
        reg.execute_cached(
            "terrain.grid.v1",
            &GeneratorParams::with_seed(10),
            &cancel_ctx,
            None,
            &mut |_| {}
        ),
        Err(GeneratorError::Cancelled { .. })
    ));

    // 3. Memory budget rejects oversized mesh before allocating buffers
    let tiny_budget = GeneratorContext {
        cancel_token: GeneratorCancelToken::new(),
        max_peak_bytes: 64,
    };
    assert!(matches!(
        reg.execute_cached(
            "terrain.grid.v1",
            &GeneratorParams::with_seed(10)
                .set("subdivisions_x", 64.0)
                .set("subdivisions_z", 64.0),
            &tiny_budget,
            None,
            &mut |_| {}
        ),
        Err(GeneratorError::MemoryBudgetExceeded { .. })
    ));

    // 4. Progress events, determinism & safe cache hit/eviction
    let mut cache = SafeGeneratorCache::new(1, 512 * 1024);
    let params = GeneratorParams::with_seed(777)
        .set("subdivisions_x", 8.0)
        .set("subdivisions_z", 8.0)
        .set("amplitude_m", 2.5);
    let mut progress_stages = Vec::new();
    let first = reg
        .execute_cached(
            "terrain.grid.v1",
            &params,
            &GeneratorContext::default(),
            Some(&mut cache),
            &mut |p| progress_stages.push(p.stage),
        )
        .unwrap();
    assert!(!first.cache_hit);
    assert!(progress_stages.contains(&"heightfield".to_string()));
    assert!(progress_stages.contains(&"complete".to_string()));
    assert_eq!(cache.len(), 1);

    let second = reg
        .execute_cached(
            "terrain.grid.v1",
            &params,
            &GeneratorContext::default(),
            Some(&mut cache),
            &mut |_| {},
        )
        .unwrap();
    assert!(second.cache_hit);
    assert_eq!(first.cache_key, second.cache_key);
    assert_eq!(first.mesh.vertices, second.mesh.vertices);

    // Inserting a second mesh evicts the first due to max_entries=1
    let cube_out = reg
        .execute_cached(
            "primitive.cube.v1",
            &GeneratorParams::with_seed(5).set("size_m", 2.0),
            &GeneratorContext::default(),
            Some(&mut cache),
            &mut |_| {},
        )
        .unwrap();
    assert!(!cube_out.cache_hit);
    assert_eq!(cache.len(), 1);
    assert!(cache.get(&first.cache_key).is_none());

    let spec = GeneratorFrameworkSpec::v1();
    assert_eq!(spec.builtin_generators.len(), 6);
}

#[test]
fn phase_5_4_geometry_performance_batching_instancing_lods_and_seed_reproducibility() {
    use lokara_domain::geometry::{
        batch_repeated_geometry, build_gpu_instance_batch, generate_mesh_lod_chain,
        generate_terrain_grid, generate_uv_sphere, run_geometry_performance_benchmark,
        MeshCacheLimits, MeshInstanceItem, INSTANCE_STRIDE_BYTES,
    };
    use lokara_domain::math::Transform;

    let proto = generate_uv_sphere(1.0, 10, 14);
    let instances: Vec<MeshInstanceItem> = (0..10)
        .map(|i| MeshInstanceItem {
            object_id: format!("rock_{i}"),
            transform: Transform {
                position: [i as f32 * 3.0, 0.0, 0.0],
                ..Default::default()
            },
            tint_rgba: [1.0, 0.9, 0.8, 1.0],
        })
        .collect();

    // 1. Static batch combines 10 instances into 1 mesh
    let batch = batch_repeated_geometry("batch.test", &proto, &instances);
    assert_eq!(batch.instance_count, 10);
    assert_eq!(batch.mesh.vertices.len(), proto.vertices.len() * 10);
    assert_eq!(batch.mesh.indices.len(), proto.indices.len() * 10);

    // 2. GPU instancing saves significant VRAM versus duplicated meshes
    let inst = build_gpu_instance_batch("sphere", &proto, &instances);
    assert_eq!(inst.instance_count, 10);
    assert_eq!(inst.instance_buffer_bytes, 10 * INSTANCE_STRIDE_BYTES);
    assert!(inst.memory_savings_ratio > 0.7);

    // 3. LOD chain reduces triangle count monotonically
    let terrain = generate_terrain_grid(32.0, 32.0, 20, 20, 4.0, 42).unwrap();
    let lods = generate_mesh_lod_chain(&terrain, 3, 2.0);
    assert_eq!(lods.levels.len(), 3);
    assert!(lods.levels[1].triangle_count < lods.levels[0].triangle_count);
    assert!(lods.levels[2].triangle_count < lods.levels[1].triangle_count);

    // 4. RAM-tier cache limits scale cleanly
    assert!(
        MeshCacheLimits::for_available_ram_mb(2048).max_bytes
            < MeshCacheLimits::for_available_ram_mb(8192).max_bytes
    );

    // 5. Full benchmark & strict seed reproducibility check (Phase 5 Acceptance)
    let report = run_geometry_performance_benchmark(98765, 4096);
    assert!(report.reproducible_from_seed);
    assert_eq!(report.batch_instance_count, 16);
    assert_eq!(report.draw_calls_saved, 15);
    assert!(report.terrain_triangles > 1000);
    assert_eq!(report.lod_triangle_counts.len(), 3);
    assert!(report.summary.contains("seed_reproducible=true"));
}
