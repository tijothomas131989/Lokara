use lokara_adapters::{
    export_binary_stl, read_binary_stl_triangle_count, recommend_models_for_purpose,
    verify_file_sha256, FileLogicRepository, FileProjectRepository, ModelCatalogueEntry,
    ModelPurpose,
};
use lokara_app::{LogicRepository, ProjectRepository};
use lokara_bridge::LokaraRuntimeFacade;
use lokara_domain::geometry::{generate_cube, generate_plane};
use lokara_domain::logic::{RuleOperation, RuleScope, RuleType, WorldRule};
use lokara_engine::{
    evaluate_timeline_camera, generate_vertical_slice_scene, sample_terrain_height,
    step_body_on_terrain, CameraShot, ChunkManager, RigidBodyState, TerritoryChunk,
};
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
    assert_eq!(
        facade.viewport_state().submitted_node_count,
        scene.nodes.len()
    );

    // Rules loaded cleanly and detect conflict
    let rules = facade.list_world_rules();
    assert!(rules.ok);
    assert!(rules.data.unwrap().len() >= 10);

    let bad_gravity = WorldRule {
        id: "PHYS-099".into(),
        heading: "Negative Zero Gravity".into(),
        category: "physics".into(),
        rule_type: RuleType::CreativeOverride,
        scope: RuleScope::Scene,
        priority: 10,
        override_policy: "allow_conditional".into(),
        status: "active".into(),
        version: "1.0.0".into(),
        author: "test".into(),
        tags: vec!["gravity".into()],
        conditions: vec![],
        operation: RuleOperation {
            op_id: "physics.set_gravity_y".into(),
            expr: "0.0".into(),
        },
        dependencies: vec![],
        variables: vec![],
        tests: vec![],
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

    // Verify existing active copy is never overwritten by seed init (Phase 3.2)
    let logic_repo = FileLogicRepository::new(dir.join("logic"));
    let custom_marker = "# CUSTOM USER EDIT\n";
    let seed = lokara_bridge::WORLD_LOGIC_SEED_MD;
    logic_repo.ensure_seed_initialized(seed).unwrap();
    assert!(logic_repo.active_copy_exists());
    assert!(!logic_repo.recovery_copy_exists());

    // Invalid Markdown must be rejected BEFORE creating recovery copy or overwriting active file
    let bad_md = "## INVALID-BAD: Broken\n```yaml\nid: bad\nop_id: shell.exec\n```\n";
    assert!(logic_repo.commit_validated_markdown(bad_md).is_err());
    assert!(!logic_repo.recovery_copy_exists());

    let edited = format!("{seed}\n{custom_marker}");
    logic_repo.commit_validated_markdown(&edited).unwrap();
    assert!(logic_repo.recovery_copy_exists());
    logic_repo.ensure_seed_initialized(seed).unwrap();
    assert!(logic_repo
        .read_active_markdown()
        .unwrap()
        .contains(custom_marker));
    let custom_status = logic_repo.status(seed, "inspect").unwrap();
    assert!(custom_status.customized_from_seed);
    assert!(custom_status.recovery_copy_exists);

    // Explicit restore-to-default saves pre-reset custom file into .bak and restores clean seed
    let restored = logic_repo.restore_default_seed(seed).unwrap();
    assert!(!restored.customized_from_seed);
    assert!(restored.recovery_copy_exists);

    // Rollback from .bak brings back the custom edit safely
    let rolled_back = logic_repo.rollback_to_recovery_copy(seed).unwrap();
    assert!(rolled_back.customized_from_seed);
    assert!(logic_repo
        .read_active_markdown()
        .unwrap()
        .contains(custom_marker));

    let _ = fs::remove_dir_all(&dir);
}

trait TestDiagExt {
    fn run_full_audit_for_test(
        &self,
        ts: &str,
    ) -> lokara_domain::diagnostics_model::DiagnosticsSnapshot;
}

impl TestDiagExt for LokaraRuntimeFacade {
    fn run_full_audit_for_test(
        &self,
        ts: &str,
    ) -> lokara_domain::diagnostics_model::DiagnosticsSnapshot {
        self.run_full_diagnostics(ts)
    }
}

#[test]
fn connected_territories_chunk_lru_physics_camera_and_stl_pipeline() {
    let dir = temp_test_dir("wave3_4");

    // 1. Connected territory boundary blending (zero cracks)
    let mut west = TerritoryChunk::generate((0, 0), "mountain", 42, 8, 20.0);
    let mut east = TerritoryChunk::generate((1, 0), "forest", 99, 8, 20.0);
    TerritoryChunk::blend_east_west_seam(&mut west, &mut east);
    let stride = (west.resolution + 1) as usize;
    for iz in 0..stride {
        assert_eq!(
            west.heights[iz * stride + (stride - 1)],
            east.heights[iz * stride]
        );
    }

    // 2. Bounded LRU chunk cache
    let mut chunk_mgr = ChunkManager::new(2);
    chunk_mgr.insert_or_touch(west);
    chunk_mgr.insert_or_touch(east);
    chunk_mgr.insert_or_touch(TerritoryChunk::generate((2, 0), "valley", 42, 8, 20.0));
    assert_eq!(chunk_mgr.cached_count(), 2);

    // 3. Localized scene regeneration preserves unrelated object IDs
    let mut scene = generate_vertical_slice_scene("p_local", 42);
    let before_ids: Vec<String> = scene.nodes.iter().map(|n| n.object_id.clone()).collect();
    assert!(scene.regenerate_single_node("tree_0", 7777));
    let after_ids: Vec<String> = scene.nodes.iter().map(|n| n.object_id.clone()).collect();
    assert_eq!(before_ids, after_ids);

    // 4. Rigid body falls under gravity and rests on terrain
    let mut body = RigidBodyState {
        position: [0.0, 25.0, 5.0],
        velocity: [0.0, 0.0, 0.0],
        restitution: 0.2,
        friction: 0.8,
    };
    for _ in 0..200 {
        step_body_on_terrain(&mut body, 42, 80.0, -9.80665, 0.03);
    }
    let ground_y = sample_terrain_height(42, 80.0, 0.0, 5.0);
    assert!((body.position[1] - ground_y).abs() < 0.05);

    // 5. Camera timeline enforces CAM-001 minimum ground clearance
    let shots = vec![CameraShot {
        shot_id: "shot_low".into(),
        start_s: 0.0,
        duration_s: 4.0,
        start_pos: [0.0, -50.0, 0.0],
        end_pos: [0.0, -50.0, 5.0],
        target: [0.0, 2.0, -10.0],
        fov_deg: 50.0,
    }];
    let cam = evaluate_timeline_camera(&shots, 2.0, 42, 80.0, 0.35).unwrap();
    let terrain_cam_y = sample_terrain_height(42, 80.0, cam.position[0], cam.position[2]);
    assert!(cam.position[1] >= terrain_cam_y + 0.35 - 1e-4);

    // 6. Model Hub recommendation cap (<= 3) + streaming SHA-256 verification
    let catalogue = (0..5)
        .map(|i| ModelCatalogueEntry {
            model_id: format!("planner_{i}"),
            display_name: format!("Planner {i}"),
            purpose: ModelPurpose::StoryPlanning,
            licence: "Apache-2.0".into(),
            format_quant: "GGUF Q4_K_M".into(),
            file_size_mb: 800 + i * 150,
            measured_peak_ram_mb: 1400 + i * 300,
            context_length: 4096,
            sha256: "abc".into(),
            recommendation_reason: "Benchmark verified".into(),
        })
        .collect::<Vec<_>>();
    let recs = recommend_models_for_purpose(&catalogue, ModelPurpose::StoryPlanning, 4096);
    assert_eq!(recs.len(), 3);

    let sample_file = dir.join("model.gguf");
    fs::write(&sample_file, b"lokara-test-weights").unwrap();
    assert!(verify_file_sha256(
        &sample_file,
        "4cf730689f2c5b8225754e84c527a528a93f94735048a2879964f712fb529be0"
    )
    .is_ok());

    // 7. STL 3D print pipeline blocks open plane and exports + re-imports closed cube
    let plane_stl = dir.join("plane.stl");
    assert!(export_binary_stl(&generate_plane(2.0, 2.0, 2, 2), &plane_stl, 1000.0).is_err());

    let cube_stl = dir.join("cube.stl");
    let cube = generate_cube(0.05);
    let report = export_binary_stl(&cube, &cube_stl, 1000.0).unwrap();
    assert!(report.printable);
    assert_eq!(read_binary_stl_triangle_count(&cube_stl).unwrap(), 12);

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn c_abi_ffi_entrypoints_initialize_ping_plan_and_diagnose() {
    use lokara_bridge::ffi::{
        lokara_analyze_rule_conflicts, lokara_begin_task, lokara_benchmark_ffi, lokara_cancel_task,
        lokara_clear_project_cache, lokara_commit_world_logic_markdown, lokara_create_project,
        lokara_create_project_with_tier, lokara_delete_project, lokara_duplicate_project,
        lokara_evaluate_rule_tests, lokara_execute_safe_rule_op,
        lokara_export_world_logic_markdown, lokara_free_string,
        lokara_generate_architecture_preview, lokara_generate_connected_territories_preview,
        lokara_generate_rule_id, lokara_generate_terrain_preview,
        lokara_generate_vegetation_preview, lokara_generate_water_system_preview,
        lokara_generate_world_streaming_preview, lokara_get_architecture_decisions,
        lokara_get_architecture_system_spec, lokara_get_build_info,
        lokara_get_connected_territories_spec, lokara_get_generator_framework_spec,
        lokara_get_logging_policy, lokara_get_logic_storage_status, lokara_get_master_logic_spec,
        lokara_get_math_primitives_spec, lokara_get_mesh_operations_spec,
        lokara_get_mesh_representation_spec, lokara_get_probe_mesh, lokara_get_product_spec,
        lokara_get_renderer_integration_spec, lokara_get_renderer_selection_report,
        lokara_get_safe_execution_spec, lokara_get_spatial_coordinate_spec,
        lokara_get_spatial_queries_spec, lokara_get_tech_investigations,
        lokara_get_terrain_system_spec, lokara_get_vegetation_system_spec,
        lokara_get_viewport_controls_spec, lokara_get_visual_quality_spec,
        lokara_get_water_system_spec, lokara_get_world_streaming_spec, lokara_init,
        lokara_inspect_project_structure, lokara_list_logic_revisions, lokara_list_projects,
        lokara_list_world_rules, lokara_load_ui_state, lokara_lookup_rule_dependencies,
        lokara_notify_lifecycle_event, lokara_open_project, lokara_ping, lokara_plan_story,
        lokara_poll_task_progress, lokara_probe_terrain_ground, lokara_query_world_logic_registry,
        lokara_read_active_world_logic_markdown, lokara_rebuild_world_logic_index,
        lokara_recover_project, lokara_recover_world_logic_if_malformed, lokara_rename_project,
        lokara_restore_default_world_logic, lokara_rollback_world_logic_recovery,
        lokara_run_diagnostics, lokara_run_geometry_perf_benchmark,
        lokara_run_logic_scenario_suite, lokara_run_spatial_validation_suite, lokara_save_ui_state,
        lokara_set_project_archived, lokara_validate_world_logic_markdown,
    };
    use std::ffi::{CStr, CString};

    let dir = temp_test_dir("ffi");
    let c_dir = CString::new(dir.to_string_lossy().as_ref()).unwrap();
    let c_pid = CString::new("ffi_proj_1").unwrap();
    let c_title = CString::new("FFI Valley").unwrap();
    let c_desc = CString::new("Test FFI bridge").unwrap();
    let c_ts = CString::new("2026-12-18T06:55:00Z").unwrap();
    let c_brief = CString::new("Traveller crossing mountain forest to waterfall").unwrap();

    unsafe {
        let init_ptr = lokara_init(c_dir.as_ptr(), 6144);
        let init_json = CStr::from_ptr(init_ptr).to_string_lossy().into_owned();
        lokara_free_string(init_ptr);
        assert!(init_json.contains("\"ok\":true"));

        let ping_ptr = lokara_ping();
        let ping_json = CStr::from_ptr(ping_ptr).to_string_lossy().into_owned();
        lokara_free_string(ping_ptr);
        assert!(ping_json.contains("Filament backend ready"));

        let create_ptr = lokara_create_project(
            c_pid.as_ptr(),
            c_title.as_ptr(),
            c_desc.as_ptr(),
            4242,
            c_ts.as_ptr(),
        );
        let create_json = CStr::from_ptr(create_ptr).to_string_lossy().into_owned();
        lokara_free_string(create_ptr);
        assert!(create_json.contains("\"project_id\":\"ffi_proj_1\""));

        let rules_ptr = lokara_list_world_rules();
        let rules_json = CStr::from_ptr(rules_ptr).to_string_lossy().into_owned();
        lokara_free_string(rules_ptr);
        assert!(rules_json.contains("PHYS-001"));
        assert!(rules_json.contains("LIGHT-001"));
        assert!(rules_json.contains("PERF-001"));

        let master_spec_ptr = lokara_get_master_logic_spec();
        let master_spec_json = CStr::from_ptr(master_spec_ptr)
            .to_string_lossy()
            .into_owned();
        lokara_free_string(master_spec_ptr);
        assert!(master_spec_json.contains("\"schema_version\":\"1.0.0\""));
        assert!(master_spec_json.contains("UPPERCASE_PREFIX-NNN"));

        // Phase 3.2 writable active copy + recovery + restore-to-default over FFI
        let lstat_ptr = lokara_get_logic_storage_status();
        let lstat_json = CStr::from_ptr(lstat_ptr).to_string_lossy().into_owned();
        lokara_free_string(lstat_ptr);
        assert!(lstat_json.contains("\"active_copy_exists\":true"));
        assert!(lstat_json.contains("\"active_file_name\":\"WORLD_LOGIC_ACTIVE.md\""));
        assert!(lstat_json.contains("\"customized_from_seed\":false"));

        let active_md_ptr = lokara_read_active_world_logic_markdown();
        let active_md_resp = CStr::from_ptr(active_md_ptr).to_string_lossy().into_owned();
        lokara_free_string(active_md_ptr);
        assert!(active_md_resp.contains("PHYS-001"));

        let custom_md = format!(
            "{}\n# Phase 3.2 FFI Edit\n",
            lokara_bridge::WORLD_LOGIC_SEED_MD
        );
        let c_custom_md = CString::new(custom_md).unwrap();
        let commit_ptr = lokara_commit_world_logic_markdown(c_custom_md.as_ptr());
        let commit_json = CStr::from_ptr(commit_ptr).to_string_lossy().into_owned();
        lokara_free_string(commit_ptr);
        assert!(commit_json.contains("\"customized_from_seed\":true"));
        assert!(commit_json.contains("\"recovery_copy_exists\":true"));

        let restore_ptr = lokara_restore_default_world_logic();
        let restore_json = CStr::from_ptr(restore_ptr).to_string_lossy().into_owned();
        lokara_free_string(restore_ptr);
        assert!(restore_json.contains("\"customized_from_seed\":false"));
        assert!(restore_json.contains("\"recovery_copy_exists\":true"));

        let rollback_ptr = lokara_rollback_world_logic_recovery();
        let rollback_json = CStr::from_ptr(rollback_ptr).to_string_lossy().into_owned();
        lokara_free_string(rollback_ptr);
        assert!(rollback_json.contains("\"customized_from_seed\":true"));

        // Phase 3.3: Validate malformed Markdown reports line+rule_id and preserves active file
        let bad_md = CString::new("## BAD-001: Broken\n```yaml\nid: BAD-001\nheading: Broken\ncategory: physics\noperation:\n  op_id: physics.set_gravity_y\n  expr: \"1 + ;\"\n```\nBroken explain.\n").unwrap();
        let val_ptr = lokara_validate_world_logic_markdown(bad_md.as_ptr());
        let val_json = CStr::from_ptr(val_ptr).to_string_lossy().into_owned();
        lokara_free_string(val_ptr);
        assert!(val_json.contains("\"valid\":false"));
        assert!(val_json.contains("\"rule_id\":\"BAD-001\""));

        let bad_commit_ptr = lokara_commit_world_logic_markdown(bad_md.as_ptr());
        let bad_commit_json = CStr::from_ptr(bad_commit_ptr)
            .to_string_lossy()
            .into_owned();
        lokara_free_string(bad_commit_ptr);
        assert!(bad_commit_json.contains("\"ok\":false"));
        assert!(bad_commit_json.contains("[rule BAD-001]"));

        // Active customized copy must remain completely intact after rejected commit
        let active_after_ptr = lokara_read_active_world_logic_markdown();
        let active_after = CStr::from_ptr(active_after_ptr)
            .to_string_lossy()
            .into_owned();
        lokara_free_string(active_after_ptr);
        assert!(active_after.contains("Phase 3.2 FFI Edit"));

        // Phase 3.4: Indexed retrieval, dependency lookup, and disposable index rebuild over FFI
        let q_json =
            CString::new(r#"{"task_text":"river waterfall spray","max_rules":4}"#).unwrap();
        let query_ptr = lokara_query_world_logic_registry(q_json.as_ptr());
        let query_resp = CStr::from_ptr(query_ptr).to_string_lossy().into_owned();
        lokara_free_string(query_ptr);
        assert!(query_resp.contains("\"ok\":true"));
        assert!(query_resp.contains("WATR-001"));

        let c_weat = CString::new("WEAT-001").unwrap();
        let deps_ptr = lokara_lookup_rule_dependencies(c_weat.as_ptr());
        let deps_resp = CStr::from_ptr(deps_ptr).to_string_lossy().into_owned();
        lokara_free_string(deps_ptr);
        assert!(deps_resp.contains("WATR-001"));
        assert!(deps_resp.contains("PHYS-001"));

        let rebuild_ptr = lokara_rebuild_world_logic_index();
        let rebuild_resp = CStr::from_ptr(rebuild_ptr).to_string_lossy().into_owned();
        lokara_free_string(rebuild_ptr);
        assert!(rebuild_resp.contains("\"disposable\":true"));
        assert!(rebuild_resp.contains("\"index_generation\":"));

        // Phase 3.5: Structured conflict analysis over FFI
        let conflicting_rule = r#"{
          "id": "PHYS-088",
          "heading": "Zero Gravity Override",
          "category": "physics",
          "rule_type": "creative_override",
          "scope": "scene",
          "priority": 50,
          "override_policy": "allow_conditional",
          "status": "active",
          "version": "1.0.0",
          "author": "test",
          "tags": ["gravity"],
          "variables": [],
          "conditions": [],
          "operation": { "op_id": "physics.set_gravity_y", "expr": "0.0" },
          "dependencies": [],
          "tests": [],
          "explanation": "Tests scope contradiction"
        }"#;
        let c_rule = CString::new(conflicting_rule).unwrap();
        let conflict_ptr = lokara_analyze_rule_conflicts(c_rule.as_ptr());
        let conflict_resp = CStr::from_ptr(conflict_ptr).to_string_lossy().into_owned();
        lokara_free_string(conflict_ptr);
        assert!(conflict_resp.contains("\"has_blocking_contradiction\":true"));
        assert!(conflict_resp.contains("scope_override_blocked"));

        let c_cat = CString::new("physics").unwrap();
        let gen_ptr = lokara_generate_rule_id(c_cat.as_ptr());
        let gen_resp = CStr::from_ptr(gen_ptr).to_string_lossy().into_owned();
        lokara_free_string(gen_ptr);
        assert!(gen_resp.contains("PHYS-002"));

        let eval_ptr = lokara_evaluate_rule_tests(c_rule.as_ptr());
        let eval_resp = CStr::from_ptr(eval_ptr).to_string_lossy().into_owned();
        lokara_free_string(eval_ptr);
        assert!(eval_resp.contains("\"valid_schema\":true"));
        assert!(eval_resp.contains("\"expression_parsed\":true"));

        let safe_spec_ptr = lokara_get_safe_execution_spec();
        let safe_spec_resp = CStr::from_ptr(safe_spec_ptr).to_string_lossy().into_owned();
        lokara_free_string(safe_spec_ptr);
        assert!(safe_spec_resp.contains("lokara_domain::logic::safe_exec::exec_set_gravity_y"));
        assert!(safe_spec_resp.contains("max_steps"));

        let safe_req = r#"{
          "op_id": "physics.set_gravity_y",
          "expr": "-9.80665",
          "explanation": "Earth gravity",
          "inputs": {},
          "input_units": {}
        }"#;
        let c_safe_req = CString::new(safe_req).unwrap();
        let safe_exec_ptr = lokara_execute_safe_rule_op(c_safe_req.as_ptr());
        let safe_exec_resp = CStr::from_ptr(safe_exec_ptr).to_string_lossy().into_owned();
        lokara_free_string(safe_exec_ptr);
        assert!(safe_exec_resp.contains("\"allowed\":true"));
        assert!(safe_exec_resp.contains("-9.80665"));

        let bad_req = r#"{
          "op_id": "physics.set_gravity_y",
          "expr": "system(\"id\")",
          "explanation": "Exploit attempt",
          "inputs": {},
          "input_units": {}
        }"#;
        let c_bad_req = CString::new(bad_req).unwrap();
        let bad_exec_ptr = lokara_execute_safe_rule_op(c_bad_req.as_ptr());
        let bad_exec_resp = CStr::from_ptr(bad_exec_ptr).to_string_lossy().into_owned();
        lokara_free_string(bad_exec_ptr);
        assert!(bad_exec_resp.contains("\"allowed\":false"));

        let sc_ptr = lokara_run_logic_scenario_suite();
        let sc_json = CStr::from_ptr(sc_ptr).to_string_lossy().into_owned();
        lokara_free_string(sc_ptr);
        assert!(sc_json.contains("\"all_passed\":true"), "sc_json={sc_json}");

        let lr_ptr = lokara_list_logic_revisions();
        let lr_json = CStr::from_ptr(lr_ptr).to_string_lossy().into_owned();
        lokara_free_string(lr_ptr);
        assert!(lr_json.contains("\"ok\":true"));

        let ex_ptr = lokara_export_world_logic_markdown();
        let ex_json = CStr::from_ptr(ex_ptr).to_string_lossy().into_owned();
        lokara_free_string(ex_ptr);
        assert!(ex_json.contains("WORLD_LOGIC_ACTIVE.md"));

        let rec_ptr = lokara_recover_world_logic_if_malformed();
        let rec_json = CStr::from_ptr(rec_ptr).to_string_lossy().into_owned();
        lokara_free_string(rec_ptr);
        assert!(rec_json.contains("\"recovered_from\":\"healthy\""));

        let sp_ptr = lokara_get_spatial_coordinate_spec();
        let sp_json = CStr::from_ptr(sp_ptr).to_string_lossy().into_owned();
        lokara_free_string(sp_ptr);
        assert!(sp_json.contains("\"distance_unit\":\"metres\""));
        assert!(sp_json.contains("\"basis_verified_right_handed\":true"));

        let mp_ptr = lokara_get_math_primitives_spec();
        let mp_json = CStr::from_ptr(mp_ptr).to_string_lossy().into_owned();
        lokara_free_string(mp_ptr);
        assert!(mp_json.contains("Unit Quaternion"));
        assert!(mp_json.contains("ease_out_back"));

        let sq_ptr = lokara_get_spatial_queries_spec();
        let sq_json = CStr::from_ptr(sq_ptr).to_string_lossy().into_owned();
        lokara_free_string(sq_ptr);
        assert!(sq_json.contains("SpatialHashGrid"));
        assert!(sq_json.contains("ViewFrustum"));

        let sv_ptr = lokara_run_spatial_validation_suite();
        let sv_json = CStr::from_ptr(sv_ptr).to_string_lossy().into_owned();
        lokara_free_string(sv_ptr);
        assert!(sv_json.contains("\"all_passed\":true"), "sv_json={sv_json}");
        assert!(sv_json.contains("\"total_checks\":6"));
        assert!(sv_json.contains("4.4.6_deterministic_spatial_queries"));

        let mr_ptr = lokara_get_mesh_representation_spec();
        let mr_json = CStr::from_ptr(mr_ptr).to_string_lossy().into_owned();
        lokara_free_string(mr_ptr);
        assert!(mr_json.contains("\"vertex_stride_bytes\":32"));
        assert!(mr_json.contains("triangle_strip"));
        assert!(mr_json.contains("estimated_gpu_bytes"));

        let mo_ptr = lokara_get_mesh_operations_spec();
        let mo_json = CStr::from_ptr(mo_ptr).to_string_lossy().into_owned();
        lokara_free_string(mo_ptr);
        assert!(mo_json.contains("subdivide_mesh"));
        assert!(mo_json.contains("split_mesh_by_region"));
        assert!(mo_json.contains("generate_terrain_grid"));

        let gf_ptr = lokara_get_generator_framework_spec();
        let gf_json = CStr::from_ptr(gf_ptr).to_string_lossy().into_owned();
        lokara_free_string(gf_ptr);
        assert!(gf_json.contains("terrain.grid.v1"));
        assert!(gf_json.contains("SafeGeneratorCache"));
        assert!(gf_json.contains("GeneratorCancelToken"));

        let gp_ptr = lokara_run_geometry_perf_benchmark(98765);
        let gp_json = CStr::from_ptr(gp_ptr).to_string_lossy().into_owned();
        lokara_free_string(gp_ptr);
        assert!(
            gp_json.contains("\"reproducible_from_seed\":true"),
            "gp_json={gp_json}"
        );
        assert!(gp_json.contains("\"draw_calls_saved\":15"));

        let rs_ptr = lokara_get_renderer_selection_report();
        let rs_json = CStr::from_ptr(rs_ptr).to_string_lossy().into_owned();
        lokara_free_string(rs_ptr);
        assert!(rs_json.contains("google_filament_pbr"));
        assert!(rs_json.contains("wgpu_rust"));
        assert!(rs_json.contains("flutter_software_raster"));

        let ri_ptr = lokara_get_renderer_integration_spec();
        let ri_json = CStr::from_ptr(ri_ptr).to_string_lossy().into_owned();
        lokara_free_string(ri_ptr);
        assert!(ri_json.contains("golden_hour"));
        assert!(ri_json.contains("recreate_surface"));
        assert!(ri_json.contains("zero per-frame CPU mesh copies"));

        let mut integ = lokara_renderer::RendererSceneIntegrationState::default();
        assert!(!integ.register_mesh_upload(1));
        assert_eq!(integ.avoided_redundant_uploads, 1);
        assert!(integ.register_mesh_upload(2));
        integ.handle_resize(1920, 1080);
        assert_eq!((integ.surface_width, integ.surface_height), (1920, 1080));
        integ.record_recreation();
        assert_eq!(integ.surface_recreation_count, 1);

        let vc_ptr = lokara_get_viewport_controls_spec();
        let vc_json = CStr::from_ptr(vc_ptr).to_string_lossy().into_owned();
        lokara_free_string(vc_ptr);
        assert!(vc_json.contains("free_fly"));
        assert!(vc_json.contains("normals"));
        assert!(vc_json.contains("developer_perf_hud"));

        let vq_ptr = lokara_get_visual_quality_spec();
        let vq_json = CStr::from_ptr(vq_ptr).to_string_lossy().into_owned();
        lokara_free_string(vq_ptr);
        assert!(vq_json.contains("aces_filmic"));
        assert!(vq_json.contains("msaa_4x"));
        assert!(vq_json.contains("WEAT-001"));

        let mut vq_settings = lokara_renderer::VisualQualitySettings::preview();
        vq_settings.fog_density = 2.0;
        vq_settings.clamp_rules();
        assert!((vq_settings.fog_density - 0.55).abs() < 1e-6);

        let ts_ptr = lokara_get_terrain_system_spec();
        let ts_json = CStr::from_ptr(ts_ptr).to_string_lossy().into_owned();
        lokara_free_string(ts_ptr);
        assert!(ts_json.contains("ridged_fbm_2d"));
        assert!(ts_json.contains("Snow Peak"));
        assert!(ts_json.contains("0.000m shared edge delta"));

        let c_profile = CString::new("terraced_canyons").unwrap();
        let tp_ptr = lokara_generate_terrain_preview(98765, c_profile.as_ptr(), 16.0, 4, 16);
        let tp_json = CStr::from_ptr(tp_ptr).to_string_lossy().into_owned();
        lokara_free_string(tp_ptr);
        assert!(tp_json.contains("\"vertex_count\":289"));
        assert!(tp_json.contains("\"triangle_count\":512"));
        assert!(tp_json.contains("\"boundary_seam_error_m\":0.0"));

        let pg_ptr = lokara_probe_terrain_ground(98765, c_profile.as_ptr(), 16.0, 4, 0.0, 0.0);
        let pg_json = CStr::from_ptr(pg_ptr).to_string_lossy().into_owned();
        lokara_free_string(pg_ptr);
        assert!(pg_json.contains("\"walkable\":"));
        assert!(pg_json.contains("\"slope_deg\":"));

        let ct_spec_ptr = lokara_get_connected_territories_spec();
        let ct_spec_json = CStr::from_ptr(ct_spec_ptr).to_string_lossy().into_owned();
        lokara_free_string(ct_spec_ptr);
        assert!(ct_spec_json.contains("Alpine Ridge"));
        assert!(ct_spec_json.contains("Canyon Terrace"));

        let ct_ptr = lokara_generate_connected_territories_preview(98765, 6.0, 8);
        let ct_json = CStr::from_ptr(ct_ptr).to_string_lossy().into_owned();
        lokara_free_string(ct_ptr);
        assert!(ct_json.contains("\"zero_cracks\":true"));
        assert!(ct_json.contains("\"seams_checked\":4"));
        assert!(ct_json.contains("\"identity_checksum_hex\":\""));

        let ws_ptr = lokara_get_water_system_spec();
        let ws_json = CStr::from_ptr(ws_ptr).to_string_lossy().into_owned();
        lokara_free_string(ws_ptr);
        assert!(ws_json.contains("IOR 1.333"));
        assert!(ws_json.contains("waterfall"));

        let wp_ptr = lokara_generate_water_system_preview(98765, 0.2, 0.4, 16);
        let wp_json = CStr::from_ptr(wp_ptr).to_string_lossy().into_owned();
        lokara_free_string(wp_ptr);
        assert!(wp_json.contains("\"intersected_cleanly\":true"));
        assert!(wp_json.contains("\"waterfall_drop_height_m\":"));

        let vs_ptr = lokara_get_vegetation_system_spec();
        let vs_json = CStr::from_ptr(vs_ptr).to_string_lossy().into_owned();
        lokara_free_string(vs_ptr);
        assert!(vs_json.contains("secondary_branches"));
        assert!(vs_json.contains("displaced_boulders"));

        let c_biome = CString::new("alpine_forest").unwrap();
        let vp_ptr = lokara_generate_vegetation_preview(98765, c_biome.as_ptr(), 0.9, 0.3);
        let vp_json = CStr::from_ptr(vp_ptr).to_string_lossy().into_owned();
        lokara_free_string(vp_ptr);
        assert!(vp_json.contains("\"instanced_batches\":"));
        assert!(vp_json.contains("\"draw_calls_saved\":"));

        let as_ptr = lokara_get_architecture_system_spec();
        let as_json = CStr::from_ptr(as_ptr).to_string_lossy().into_owned();
        lokara_free_string(as_ptr);
        assert!(as_json.contains("arched_stream_bridge"));
        assert!(as_json.contains("courtyard_table"));

        let c_preset = CString::new("stone_watchtower").unwrap();
        let ap_ptr = lokara_generate_architecture_preview(98765, c_preset.as_ptr(), 2);
        let ap_json = CStr::from_ptr(ap_ptr).to_string_lossy().into_owned();
        lokara_free_string(ap_ptr);
        assert!(ap_json.contains("\"constraints_passed\":true"));
        assert!(ap_json.contains("\"stable_ids_checksum_hex\":\""));

        let st_spec_ptr = lokara_get_world_streaming_spec();
        let st_spec_json = CStr::from_ptr(st_spec_ptr).to_string_lossy().into_owned();
        lokara_free_string(st_spec_ptr);
        assert!(st_spec_json.contains("Bounded LRU cache"));
        assert!(st_spec_json.contains("LOD0"));

        let c_pressure = CString::new("critical").unwrap();
        let st_ptr = lokara_generate_world_streaming_preview(98765, 12.0, 0.0, c_pressure.as_ptr());
        let st_json = CStr::from_ptr(st_ptr).to_string_lossy().into_owned();
        lokara_free_string(st_ptr);
        assert!(st_json.contains("\"memory_pressure\":\"critical\""));
        assert!(st_json.contains("\"max_cache_chunks\":9"));

        let plan_ptr = lokara_plan_story(c_pid.as_ptr(), c_brief.as_ptr(), 4242);
        let plan_json = CStr::from_ptr(plan_ptr).to_string_lossy().into_owned();
        lokara_free_string(plan_ptr);
        assert!(plan_json.contains("waterfall_viewpoint"));

        let diag_ptr = lokara_run_diagnostics(c_ts.as_ptr());
        let diag_json = CStr::from_ptr(diag_ptr).to_string_lossy().into_owned();
        lokara_free_string(diag_ptr);
        assert!(diag_json.contains("\"health_score\":100"));

        let spec_ptr = lokara_get_product_spec();
        let spec_json = CStr::from_ptr(spec_ptr).to_string_lossy().into_owned();
        lokara_free_string(spec_ptr);
        assert!(spec_json.contains("\"spec_version\":\"0.1.0\""));
        assert!(spec_json.contains("\"target_sdk\":35"));
        assert!(spec_json.contains("\"offline_core_guaranteed\":true"));

        let tech_ptr = lokara_get_tech_investigations();
        let tech_json = CStr::from_ptr(tech_ptr).to_string_lossy().into_owned();
        lokara_free_string(tech_ptr);
        assert!(tech_json.contains("\"spec_version\":\"0.2.0\""));
        assert!(tech_json.contains("llama.cpp"));

        let bench_ptr = lokara_benchmark_ffi(20);
        let bench_json = CStr::from_ptr(bench_ptr).to_string_lossy().into_owned();
        lokara_free_string(bench_ptr);
        assert!(bench_json.contains("\"iterations\":20"));

        let mesh_ptr = lokara_get_probe_mesh(98765);
        let mesh_json = CStr::from_ptr(mesh_ptr).to_string_lossy().into_owned();
        lokara_free_string(mesh_ptr);
        assert!(mesh_json.contains("\"vertex_count\":"));
        assert!(mesh_json.contains("\"triangle_count\":"));

        let arch_ptr = lokara_get_architecture_decisions();
        let arch_json = CStr::from_ptr(arch_ptr).to_string_lossy().into_owned();
        lokara_free_string(arch_ptr);
        assert!(arch_json.contains("\"spec_version\":\"0.3.0\""));
        assert!(arch_json.contains("\"handedness\":\"right_handed\""));

        let build_ptr = lokara_get_build_info();
        let build_json = CStr::from_ptr(build_ptr).to_string_lossy().into_owned();
        lokara_free_string(build_ptr);
        assert!(build_json.contains("\"licence_spdx\":\"Apache-2.0\""));

        let c_op = CString::new("verify_bridge_task").unwrap();
        let begin_ptr = lokara_begin_task(c_op.as_ptr());
        let begin_json = CStr::from_ptr(begin_ptr).to_string_lossy().into_owned();
        lokara_free_string(begin_ptr);
        assert!(begin_json.contains("\"operation\":\"verify_bridge_task\""));

        let poll_ptr = lokara_poll_task_progress(1);
        let poll_json = CStr::from_ptr(poll_ptr).to_string_lossy().into_owned();
        lokara_free_string(poll_ptr);
        assert!(poll_json.contains("\"task_id\":1"));

        let cancel_ptr = lokara_cancel_task(1);
        let cancel_json = CStr::from_ptr(cancel_ptr).to_string_lossy().into_owned();
        lokara_free_string(cancel_ptr);
        assert!(cancel_json.contains("\"cancelled\":true"));

        let log_ptr = lokara_get_logging_policy();
        let log_json = CStr::from_ptr(log_ptr).to_string_lossy().into_owned();
        lokara_free_string(log_ptr);
        assert!(log_json.contains("\"pii_scrubbed\":true"));

        let c_state = CString::new(
            r#"{"schema_version":1,"active_project_id":"ffi_proj_1","selected_tab_index":2,"theme_family":"oceanMist","theme_dark_mode":false,"locale_code":"es","updated_utc":"2026-12-18T10:40:00Z","clean_shutdown":true}"#,
        )
        .unwrap();
        let save_ptr = lokara_save_ui_state(c_state.as_ptr());
        let save_json = CStr::from_ptr(save_ptr).to_string_lossy().into_owned();
        lokara_free_string(save_ptr);
        assert!(save_json.contains("\"theme_family\":\"oceanMist\""));

        let load_ptr = lokara_load_ui_state();
        let load_json = CStr::from_ptr(load_ptr).to_string_lossy().into_owned();
        lokara_free_string(load_ptr);
        assert!(load_json.contains("\"active_project_id\":\"ffi_proj_1\""));
        assert!(load_json.contains("\"selected_tab_index\":2"));

        let c_paused = CString::new("paused").unwrap();
        let life_ptr = lokara_notify_lifecycle_event(c_paused.as_ptr(), true);
        let life_json = CStr::from_ptr(life_ptr).to_string_lossy().into_owned();
        lokara_free_string(life_ptr);
        assert!(life_json.contains("lifecycle_ack:paused"));

        // Phase 2.1 Project Lifecycle FFI round-trip
        let c_p2 = CString::new("ffi_proj_2").unwrap();
        let c_p2_title = CString::new("Glacier Crest").unwrap();
        let c_tier = CString::new("advanced").unwrap();
        let c2_ptr = lokara_create_project_with_tier(
            c_p2.as_ptr(),
            c_p2_title.as_ptr(),
            c_desc.as_ptr(),
            5555,
            c_tier.as_ptr(),
            c_ts.as_ptr(),
        );
        let c2_json = CStr::from_ptr(c2_ptr).to_string_lossy().into_owned();
        lokara_free_string(c2_ptr);
        assert!(c2_json.contains("\"quality_tier\":\"advanced\""));
        assert!(c2_json.contains("\"storage_bytes\":"));

        let c_renamed = CString::new("Glacier Crest Renamed").unwrap();
        let ren_ptr = lokara_rename_project(c_p2.as_ptr(), c_renamed.as_ptr(), c_ts.as_ptr());
        let ren_json = CStr::from_ptr(ren_ptr).to_string_lossy().into_owned();
        lokara_free_string(ren_ptr);
        assert!(ren_json.contains("Glacier Crest Renamed"));

        let c_dup = CString::new("ffi_proj_2_dup").unwrap();
        let c_dup_title = CString::new("Glacier Copy").unwrap();
        let dup_ptr = lokara_duplicate_project(
            c_p2.as_ptr(),
            c_dup.as_ptr(),
            c_dup_title.as_ptr(),
            c_ts.as_ptr(),
        );
        let dup_json = CStr::from_ptr(dup_ptr).to_string_lossy().into_owned();
        lokara_free_string(dup_ptr);
        assert!(dup_json.contains("\"project_id\":\"ffi_proj_2_dup\""));

        let arch_p_ptr = lokara_set_project_archived(c_dup.as_ptr(), true, c_ts.as_ptr());
        let arch_p_json = CStr::from_ptr(arch_p_ptr).to_string_lossy().into_owned();
        lokara_free_string(arch_p_ptr);
        assert!(arch_p_json.contains("\"archived\":true"));

        let open_ptr = lokara_open_project(c_p2.as_ptr(), c_ts.as_ptr());
        let open_json = CStr::from_ptr(open_ptr).to_string_lossy().into_owned();
        lokara_free_string(open_ptr);
        assert!(open_json.contains("\"ok\":true"));

        // Corrupt primary manifest and recover via FFI
        fs::write(
            dir.join("projects").join("ffi_proj_2").join("project.json"),
            "{broken",
        )
        .unwrap();
        let list_ptr = lokara_list_projects();
        let list_json = CStr::from_ptr(list_ptr).to_string_lossy().into_owned();
        lokara_free_string(list_ptr);
        assert!(list_json.contains("\"status\":\"needs_recovery\""));

        let rec_ptr = lokara_recover_project(c_p2.as_ptr(), c_ts.as_ptr());
        let rec_json = CStr::from_ptr(rec_ptr).to_string_lossy().into_owned();
        lokara_free_string(rec_ptr);
        assert!(rec_json.contains("\"status\":\"ok\""));

        // Delete duplicated project cleanly
        let del_ptr = lokara_delete_project(c_dup.as_ptr());
        let del_json = CStr::from_ptr(del_ptr).to_string_lossy().into_owned();
        lokara_free_string(del_ptr);
        assert!(del_json.contains("\"ok\":true"));
        assert!(!dir.join("projects").join("ffi_proj_2_dup").exists());

        // Unsupported schema version detection
        let future_dir = dir.join("projects").join("future_proj");
        fs::create_dir_all(&future_dir).unwrap();
        fs::write(
            future_dir.join("project.json"),
            r#"{"schema_version":99,"project_id":"future_proj","title":"Future"}"#,
        )
        .unwrap();
        let list2_ptr = lokara_list_projects();
        let list2_json = CStr::from_ptr(list2_ptr).to_string_lossy().into_owned();
        lokara_free_string(list2_ptr);
        assert!(list2_json.contains("\"status\":\"unsupported_version\""));
        let c_fut = CString::new("future_proj").unwrap();
        let open_fut_ptr = lokara_open_project(c_fut.as_ptr(), c_ts.as_ptr());
        let open_fut_json = CStr::from_ptr(open_fut_ptr).to_string_lossy().into_owned();
        lokara_free_string(open_fut_ptr);
        assert!(open_fut_json.contains("ERR_UNSUPPORTED_PROJECT_VERSION"));

        // Phase 2.2 Structure Inspection & Regenerable Cache Cleanup (preserves Source Data)
        let gen_cache_file = dir
            .join("projects")
            .join("ffi_proj_2")
            .join("generated")
            .join("chunk_0_0.bin");
        fs::write(&gen_cache_file, vec![42u8; 512]).unwrap();

        let struct_ptr = lokara_inspect_project_structure(c_p2.as_ptr());
        let struct_json = CStr::from_ptr(struct_ptr).to_string_lossy().into_owned();
        lokara_free_string(struct_ptr);
        assert!(struct_json.contains("\"unique_object_ids_verified\":true"));
        assert!(struct_json.contains("story/brief.json"));
        assert!(struct_json.contains("camera/shots.json"));
        assert!(struct_json.contains("\"cache_bytes\":512"));

        let clr_ptr = lokara_clear_project_cache(c_p2.as_ptr());
        let clr_json = CStr::from_ptr(clr_ptr).to_string_lossy().into_owned();
        lokara_free_string(clr_ptr);
        assert!(clr_json.contains("\"cache_bytes\":0"));
        assert!(!gen_cache_file.exists());
        assert!(dir
            .join("projects")
            .join("ffi_proj_2")
            .join("story")
            .join("brief.json")
            .exists());
    }

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn character_animation_gltf_3mf_and_still_export_pipeline() {
    use lokara_adapters::export_interchange::{
        export_3mf_model_xml, export_scene_gltf, export_still_preview_and_metadata,
    };
    use lokara_engine::animation::{ArticulatedCharacter, MotionAction};
    use lokara_engine::{evaluate_timeline_camera, generate_vertical_slice_scene, CameraShot};

    let dir = temp_test_dir("phase13_15_17");

    // 1. Traveller walk & Deer head-look across terrain
    let traveller = ArticulatedCharacter::traveller("traveller_01");
    let deer = ArticulatedCharacter::deer("deer_01");
    let ground_y = sample_terrain_height(42, 80.0, -3.0, 6.0);
    let (pos_t0, joints_t0) = traveller.evaluate_pose(MotionAction::Walk, 0.25, ground_y);
    let (_pos_t1, joints_t1) = traveller.evaluate_pose(MotionAction::Walk, 0.75, ground_y);
    assert!(pos_t0.y >= ground_y);
    assert_ne!(
        joints_t0[3].rotation_euler_rad[0],
        joints_t1[3].rotation_euler_rad[0]
    );

    let (_deer_pos, deer_joints) = deer.evaluate_pose(MotionAction::HeadLook, 0.5, ground_y);
    assert_ne!(deer_joints[1].rotation_euler_rad[1], 0.0);

    // 2. Vertical slice scene contains both Traveller and Deer and exports valid glTF 2.0
    let scene = generate_vertical_slice_scene("vertical_slice", 42);
    assert!(scene.nodes.iter().any(|n| n.object_id == "traveller_01"));
    assert!(scene.nodes.iter().any(|n| n.object_id == "deer_01"));

    let gltf_path = dir.join("scene.gltf");
    export_scene_gltf(&scene, &gltf_path).unwrap();
    let gltf_raw = fs::read_to_string(&gltf_path).unwrap();
    let gltf_json: serde_json::Value = serde_json::from_str(&gltf_raw).unwrap();
    assert_eq!(gltf_json["asset"]["version"], "2.0");
    assert!(!gltf_json["nodes"].as_array().unwrap().is_empty());

    // 3. 3MF export enforces watertight/manifold print gate
    let bad_3mf = dir.join("plane.model");
    assert!(export_3mf_model_xml(&generate_plane(2.0, 2.0, 2, 2), &bad_3mf, 1000.0).is_err());

    let cube_3mf = dir.join("cube.model");
    let rep = export_3mf_model_xml(&generate_cube(0.05), &cube_3mf, 1000.0).unwrap();
    assert!(rep.printable);
    let xml = fs::read_to_string(&cube_3mf).unwrap();
    assert!(xml.contains("unit=\"millimeter\""));

    // 4. Still preview PPM + reproducibility metadata
    let shots = vec![CameraShot {
        shot_id: "shot_1".into(),
        start_s: 0.0,
        duration_s: 4.0,
        start_pos: [0.0, 8.0, 20.0],
        end_pos: [0.0, 6.0, 12.0],
        target: [0.0, 2.0, -10.0],
        fov_deg: 50.0,
    }];
    let cam = evaluate_timeline_camera(&shots, 1.5, 42, 80.0, 0.35).unwrap();
    let ppm_path = dir.join("preview.ppm");
    let meta_path = dir.join("preview.json");
    let meta = export_still_preview_and_metadata(&scene, cam, 160, 90, 1.5, &ppm_path, &meta_path)
        .unwrap();
    assert_eq!(meta.width, 160);
    assert!(fs::read(&ppm_path)
        .unwrap()
        .starts_with(b"P6\n160 90\n255\n"));

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn audio_timeline_fade_and_adaptive_thermal_budget_governor_work() {
    use lokara_app::telemetry_budget::{
        evaluate_adaptive_budget, DeviceTelemetrySnapshot, ThermalState,
    };
    use lokara_domain::project::QualityTier;
    use lokara_engine::audio::AudioClipTrack;

    let clip = AudioClipTrack {
        clip_id: "waterfall_ambience".into(),
        relative_asset_path: "audio/waterfall.wav".into(),
        start_s: 1.0,
        duration_s: 5.0,
        trim_in_s: 0.0,
        volume: 0.8,
        fade_in_s: 1.0,
        fade_out_s: 1.0,
        ambient_position: Some([0.0, 2.0, -10.0]),
        licence: "CC0-1.0".into(),
        attribution: "LOKARA Field Sample".into(),
    };
    assert_eq!(clip.gain_at_time(0.5), 0.0);
    assert!((clip.gain_at_time(1.5) - 0.4).abs() < 1e-4);
    assert!((clip.gain_at_time(3.5) - 0.8).abs() < 1e-4);
    assert!((clip.gain_at_time(5.5) - 0.4).abs() < 1e-4);

    let critical_dev = DeviceTelemetrySnapshot {
        free_ram_mb: 750,
        thermal_state: ThermalState::Critical,
        p95_frame_ms: 48.0,
        available_storage_mb: 1200,
    };
    let decision = evaluate_adaptive_budget(QualityTier::Advanced, &critical_dev);
    assert_eq!(decision.recommended_tier, QualityTier::Simplified);
    assert!(!decision.allow_ai_model_load);
    assert!(decision.pause_background_chunks);
}

#[test]
fn phase_2_reliability_and_acceptance_tests() {
    use lokara_adapters::atomic_write_with_snapshot;
    use lokara_app::{AppError, ProjectRepository, ProjectUseCases};
    use lokara_domain::project::ProjectManifest;
    use std::sync::Arc;

    let dir = temp_test_dir("phase23_reliability");

    // Acceptance 1: Create, close (drop facade), and reopen a project cleanly.
    {
        let f1 = LokaraRuntimeFacade::initialize(&dir, 4096);
        let created = f1.create_project_with_tier(
            "rel_proj",
            "Rel Glacier",
            "Original description",
            12345,
            "advanced",
            "2026-12-18T12:00:00Z",
        );
        assert!(created.ok);
    }
    let f2 = LokaraRuntimeFacade::initialize(&dir, 4096);
    let reopened = f2.open_project_and_touch("rel_proj", "2026-12-18T12:05:00Z");
    assert!(reopened.ok);
    let (item, scene) = reopened.data.unwrap();
    assert_eq!(item.manifest.as_ref().unwrap().title, "Rel Glacier");
    assert!(scene.nodes.len() >= 10);

    let audit_ok = f2.verify_project_integrity("rel_proj", 2048);
    assert!(audit_ok.ok);
    let report_ok = audit_ok.data.unwrap();
    assert!(report_ok.integrity_passed);
    assert!(report_ok.manifest_checksum_valid);
    assert!(report_ok.scene_checksum_valid);
    assert!(report_ok.orphan_tmp_files.is_empty());

    // Acceptance 2: Duplicate project without sharing mutable state.
    let dup = f2.duplicate_project("rel_proj", "rel_copy", "Rel Copy", "2026-12-18T12:06:00Z");
    assert!(dup.ok);
    assert!(
        f2.rename_project("rel_copy", "Edited Copy Title", "2026-12-18T12:07:00Z")
            .ok
    );
    let orig_after = f2
        .open_project_and_touch("rel_proj", "2026-12-18T12:08:00Z")
        .data
        .unwrap()
        .0;
    assert_eq!(orig_after.manifest.unwrap().title, "Rel Glacier");

    // 2.3.2 & 2.3.8 & 2.3.9: Reject empty writes, simulate app termination during save (.tmp + truncated manifest), recover last valid state.
    let target_dummy = dir.join("empty_test.json");
    assert!(atomic_write_with_snapshot(&target_dummy, None, b"").is_err());

    // Write rev 2 so history/project.json.bak holds rev 1
    assert!(
        f2.rename_project("rel_proj", "Rel Glacier Rev2", "2026-12-18T12:09:00Z")
            .ok
    );
    let proj_dir = dir.join("projects").join("rel_proj");
    fs::write(proj_dir.join("project.json"), "{truncated_crash_write").unwrap();
    fs::write(proj_dir.join("project.json.tmp"), "{\"partial\":").unwrap();

    let audit_corrupt = f2.verify_project_integrity("rel_proj", 2048).data.unwrap();
    assert!(!audit_corrupt.integrity_passed);
    assert!(!audit_corrupt.manifest_checksum_valid);
    assert_eq!(audit_corrupt.orphan_tmp_files, vec!["project.json.tmp"]);
    assert!(audit_corrupt.manifest_backup_present);

    let recovered = f2.recover_project("rel_proj", "2026-12-18T12:10:00Z");
    assert!(recovered.ok);
    let audit_fixed = f2.verify_project_integrity("rel_proj", 2048).data.unwrap();
    assert!(audit_fixed.integrity_passed);
    assert!(audit_fixed.orphan_tmp_files.is_empty());

    // Acceptance 4 & 2.3.7: Detect invalid/unsupported manifest without crashing + storage exhaustion check.
    let repo = Arc::new(FileProjectRepository::new(dir.join("projects")));
    let invalid_m =
        ProjectManifest::new("rel_bad", "Valid Temp", "Desc", 1, "2026-12-18T12:11:00Z").unwrap();
    repo.save_manifest(&invalid_m).unwrap();
    let bad_dir = dir.join("projects").join("rel_bad");
    fs::write(bad_dir.join("project.json"), "not valid json").unwrap();
    assert!(f2.list_projects().ok);

    let err = ProjectUseCases::<FileProjectRepository>::check_storage_headroom(8, 32).unwrap_err();
    assert_eq!(err.error_code(), "ERR_INSUFFICIENT_STORAGE");
    assert!(matches!(err, AppError::InsufficientStorage { .. }));

    // 2.3.10: Test project reopen after upgrade (legacy pre-2.2 folder containing only project.json & scene_graph.json).
    let legacy_id = "legacy_upgrade_proj";
    let legacy_m = ProjectManifest::new(
        legacy_id,
        "Legacy Pre-2.2",
        "Old folder",
        444,
        "2026-01-01T00:00:00Z",
    )
    .unwrap();
    repo.save_manifest(&legacy_m).unwrap();
    let legacy_scene = generate_vertical_slice_scene(legacy_id, 444);
    repo.save_scene(&legacy_scene).unwrap();
    assert!(!dir
        .join("projects")
        .join(legacy_id)
        .join("story")
        .join("brief.json")
        .exists());

    let upgraded = f2.open_project_and_touch(legacy_id, "2026-12-18T12:12:00Z");
    assert!(upgraded.ok);
    assert!(dir
        .join("projects")
        .join(legacy_id)
        .join("story")
        .join("brief.json")
        .exists());
    assert!(dir
        .join("projects")
        .join(legacy_id)
        .join("camera")
        .join("shots.json")
        .exists());

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn phase_3_8_revision_history_checksum_recovery_and_atomic_import_export_work() {
    use lokara_adapters::FileLogicRepository;
    use lokara_app::LogicRepository;

    let dir = std::env::temp_dir().join(format!("lokara_p38_{}", std::process::id()));
    let _ = fs::remove_dir_all(&dir);
    let seed = include_str!("../../../assets/WORLD_LOGIC_MASTER.md");
    let repo = FileLogicRepository::new(&dir);
    repo.ensure_seed_initialized(seed).unwrap();

    // 1. Export active seed Markdown with SHA-256 checksum
    let exported = repo.export_active_markdown().unwrap();
    assert_eq!(exported.rule_count, 11);
    assert!(!exported.sha256.is_empty());

    // 2. Import valid extended Markdown -> records revisions & zero orphan .tmp files
    let extended = format!(
        "{seed}\n## PHYS-002: Low Gravity Test\n\n```yaml\nid: PHYS-002\nheading: Low Gravity Test\ncategory: physics\nrule_type: creative_override\nscope: scene\npriority: 40\noverride_policy: allow_within_scope\nstatus: active\nversion: 1.0.0\nauthor: test\ntags: [gravity]\nvariables: []\nconditions: []\noperation:\n  op_id: physics.set_gravity_y\n  expr: \"-4.5\"\ndependencies: []\ntests: []\nexplanation: \"Low gravity scene test.\"\n```\n"
    );
    let st = repo.import_master_markdown(&extended, seed).unwrap();
    assert_eq!(st.active_rule_count, 12);
    let revs = repo.list_revisions().unwrap();
    assert!(revs.len() >= 2);
    let diff = repo
        .compare_revisions(&revs.last().unwrap().revision_id, "active")
        .unwrap();
    assert_eq!(diff.added_count, 1);

    // 3. Reject malformed import without losing active 12-rule file
    assert!(repo
        .import_master_markdown("## BAD-1: broken\n```yaml\nid: BAD-1\n```", seed)
        .is_err());
    assert_eq!(repo.export_active_markdown().unwrap().rule_count, 12);

    // 4. Reject restore when revision SHA-256 is tampered
    let target_rev = revs[0].revision_id.clone();
    let rev_file = dir
        .join("logic_history")
        .join("revisions")
        .join(format!("{target_rev}.md"));
    fs::write(&rev_file, "tampered content").unwrap();
    assert!(repo.restore_revision(&target_rev, seed).is_err());

    // 5. Malformed active file recovery quarantines corrupt copy & restores valid .bak/revision
    fs::write(dir.join("WORLD_LOGIC_ACTIVE.md"), "{{corrupt_markdown}}").unwrap();
    let recovery = repo.recover_if_malformed(seed).unwrap();
    assert!(recovery.was_corrupted);
    assert!(recovery.quarantined_corrupt_file.is_some());
    assert!(recovery.active_rule_count >= 11);

    // 6. Zero orphan .tmp files left behind
    let tmp_count = fs::read_dir(&dir)
        .unwrap()
        .flatten()
        .filter(|e| e.file_name().to_string_lossy().ends_with(".tmp"))
        .count();
    assert_eq!(tmp_count, 0);

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn p0_world_state_and_territory_identity_persist_recover_and_reopen_across_restart() {
    use lokara_adapters::FileProjectRepository;
    use lokara_engine::world_persistence::{
        build_integrated_world_preview, SavedCameraState, SavedTerritoryIdentity, SavedWorldState,
        WORLD_GENERATOR_VERSION, WORLD_STATE_SCHEMA_VERSION,
    };

    let dir = temp_test_dir("p0_world_persist");
    let projects_root = dir.join("projects");
    let repo = FileProjectRepository::new(&projects_root);

    // 1. Build integrated Phase 7 world (terrain + biomes + river/waterfall + trees + cabin/bridge)
    let integrated = build_integrated_world_preview(98765, 0.4, 0.8, 2);
    assert!(integrated.has_river_and_waterfall);
    assert!(integrated.tree_count > 0);
    assert_eq!(integrated.building_count, 1);

    let territories = vec![SavedTerritoryIdentity {
        schema_version: 1,
        territory_id: "terr_98765_0_0_alpine".into(),
        project_id: "persist_proj".into(),
        region_id: "region_north".into(),
        name: "Alpine Ridge NW".into(),
        biome_type: "alpine_ridge".into(),
        generation_seed: 98765,
        blend_width_m: 6.5,
        min_x: -18.0,
        max_x: 0.0,
        min_z: -18.0,
        max_z: 0.0,
        neighbor_ids: vec!["terr_98765_1_0_canyon".into()],
        generator_version: WORLD_GENERATOR_VERSION.into(),
        identity_checksum_hex: "abcd1234abcd1234".into(),
        created_utc: "2026-12-19T14:00:00Z".into(),
        updated_utc: "2026-12-19T14:00:00Z".into(),
    }];

    let mut world = SavedWorldState {
        schema_version: WORLD_STATE_SCHEMA_VERSION,
        project_id: "persist_proj".into(),
        world_id: "world_98765".into(),
        world_seed: 98765,
        generator_version: WORLD_GENERATOR_VERSION.into(),
        active_mode: "integrated".into(),
        terrain_profile: "alpine_peaks".into(),
        mountain_height_m: 15.0,
        cliff_steps: 2,
        biome_blend_width_m: 6.5,
        water_level_offset_m: 0.4,
        vegetation_biome: "alpine_forest".into(),
        wind_strength: 0.8,
        architecture_preset: "alpine_cabin".into(),
        architecture_floors: 2,
        quality_profile: "BALANCED".into(),
        memory_pressure: "normal".into(),
        stable_object_ids: integrated.stable_object_ids.clone(),
        territory_ids: vec!["terr_98765_0_0_alpine".into()],
        camera: SavedCameraState {
            yaw_rad: 1.15,
            pitch_rad: 0.55,
            distance_m: 28.0,
            target_x: -2.0,
            target_y: 3.0,
            target_z: 1.5,
        },
        saved_at_utc: "2026-12-19T14:00:00Z".into(),
        content_checksum_hex: String::new(),
    };

    // 2. Save rev 1 & rev 2 (so history/*.bak snapshots exist)
    let sum1 = repo.save_world_state("persist_proj", &world).unwrap();
    world.saved_at_utc = "2026-12-19T14:01:00Z".into();
    let sum2 = repo.save_world_state("persist_proj", &world).unwrap();
    assert_eq!(sum1, sum2);

    let t_count = repo
        .save_territory_identities("persist_proj", &territories)
        .unwrap();
    assert_eq!(t_count, 1);
    let _ = repo
        .save_territory_identities("persist_proj", &territories)
        .unwrap();

    // 3. Simulate app restart by instantiating a brand new FileProjectRepository handle
    let restarted_repo = FileProjectRepository::new(&projects_root);
    let loaded_ws = restarted_repo
        .load_world_state("persist_proj")
        .unwrap()
        .expect("saved world_state.json must reload after restart");
    assert_eq!(loaded_ws.world_seed, 98765);
    assert_eq!(loaded_ws.content_checksum_hex, sum1);
    assert_eq!(loaded_ws.active_mode, "integrated");
    assert!((loaded_ws.camera.yaw_rad - 1.15).abs() < 1e-5);
    assert_eq!(loaded_ws.stable_object_ids, integrated.stable_object_ids);

    let loaded_terrs = restarted_repo
        .load_territory_identities("persist_proj")
        .unwrap();
    assert_eq!(loaded_terrs.len(), 1);
    assert_eq!(loaded_terrs[0].territory_id, "terr_98765_0_0_alpine");
    assert_eq!(loaded_terrs[0].biome_type, "alpine_ridge");

    // 4. Simulate interrupted/corrupt primary writes & verify .bak recovery succeeds
    fs::write(
        projects_root.join("persist_proj/world/world_state.json"),
        "{truncated_crash",
    )
    .unwrap();
    fs::write(
        projects_root.join("persist_proj/world/territories.json"),
        "[broken",
    )
    .unwrap();
    let recovered_ws = restarted_repo
        .load_world_state("persist_proj")
        .unwrap()
        .expect("world_state.json must recover from .bak");
    assert_eq!(recovered_ws.world_seed, 98765);
    let recovered_terrs = restarted_repo
        .load_territory_identities("persist_proj")
        .unwrap();
    assert_eq!(recovered_terrs.len(), 1);

    // 5. Verify renderer backend honesty (ADR-0002 Rev 2)
    let caps = lokara_renderer::RendererCapabilities::active_android_gles3();
    assert_eq!(caps.active_backend, "android_gles3_egl14");
    assert_eq!(caps.planned_pbr_backend, "google_filament_pbr");
    assert!(caps.supports_gles3);
    assert!(!caps.supports_hardware_pbr_ibl);

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn phase_8_physics_spec_and_simulation_preview_ffi_work() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_physics_system_spec, lokara_run_physics_simulation_preview,
    };
    use std::ffi::CStr;

    unsafe {
        let spec_ptr = lokara_get_physics_system_spec();
        assert!(!spec_ptr.is_null());
        let spec_json: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec_json["ok"], true);
        assert_eq!(
            spec_json["data"]["backend"],
            "lokara_deterministic_fixed_step_v1"
        );
        assert_eq!(spec_json["data"]["rapier_feature_deferred"], true);

        let sim_ptr = lokara_run_physics_simulation_preview(42, 1, 1, 4.5, 18, 60);
        assert!(!sim_ptr.is_null());
        let sim_json: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(sim_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(sim_ptr);
        assert_eq!(sim_json["ok"], true);
        assert_eq!(sim_json["data"]["fidelity"], "Balanced");
        assert_eq!(sim_json["data"]["weather"], "Rain");
        assert_eq!(sim_json["data"]["gravity_bounce_passed"], true);
        assert_eq!(sim_json["data"]["friction_slide_passed"], true);
        assert_eq!(sim_json["data"]["layer_mask_passed"], true);
        assert_eq!(sim_json["data"]["character_grounding_passed"], true);
        assert!(sim_json["data"]["precipitation_count"].as_u64().unwrap() > 0);
        assert!(sim_json["data"]["buoyancy_force_n"].as_f64().unwrap() > 0.0);
    }
}

#[test]
fn phase_9_model_hub_catalog_auto_plan_and_library_store_work() {
    use lokara_adapters::FileModelLibraryStore;
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_model_hub_spec, lokara_resolve_agent_model_plan,
    };
    use lokara_domain::model_hub::{AgentRole, InstalledModelRecord, ModelTaskCategory};
    use std::ffi::CStr;

    unsafe {
        let spec_ptr = lokara_get_model_hub_spec();
        let spec_json: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec_json["ok"], true);
        assert_eq!(spec_json["data"]["catalog_count"], 21);

        let plan_ptr = lokara_resolve_agent_model_plan(8192, 5200);
        let plan_json: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(plan_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(plan_ptr);
        assert_eq!(plan_json["ok"], true);
        assert_eq!(plan_json["data"]["device_ram_tier"], "8 GB+ Studio");
        assert_eq!(
            plan_json["data"]["assignments"].as_array().unwrap().len(),
            9
        );
    }

    let tmp_dir = std::env::temp_dir().join("lokara_phase9_store_test");
    let _ = std::fs::remove_dir_all(&tmp_dir);
    let store = FileModelLibraryStore::new(&tmp_dir);
    let rec = InstalledModelRecord {
        model_id: "qwen3_5_2b".into(),
        display_name: "Qwen3.5 2B".into(),
        agent_role: AgentRole::WorldBuilder,
        task_category: ModelTaskCategory::World,
        version: "3.5".into(),
        file_format: "gguf".into(),
        quantization: "Q4_K_M".into(),
        local_relative_path: "qwen3_5_2b.gguf".into(),
        file_size_bytes: 1_503_238_553,
        verified_sha256: "a".repeat(64),
        license_spdx: "Apache-2.0".into(),
        runtime_id: "llama.cpp".into(),
        installed_at_utc: "2026-12-20T09:00:00Z".into(),
        last_used_utc: None,
        measured_peak_ram_mb: Some(2040),
        runtime_compatible: true,
    };
    let after_install = store.upsert_installed(rec).unwrap();
    assert_eq!(after_install.installed.len(), 1);
    assert!(store.delete_installed("qwen3_5_2b", true).is_err());

    let updated = store
        .mark_last_used("qwen3_5_2b", "2026-12-20T09:05:00Z")
        .unwrap();
    assert_eq!(
        updated.installed[0].last_used_utc.as_deref(),
        Some("2026-12-20T09:05:00Z")
    );

    // Corrupt primary and verify .bak recovery
    std::fs::write(tmp_dir.join("library_manifest.json"), "{broken").unwrap();
    let recovered = store.load_manifest().unwrap();
    assert_eq!(recovered.installed.len(), 1);

    let after_delete = store.delete_installed("qwen3_5_2b", false).unwrap();
    assert!(after_delete.installed.is_empty());
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[test]
fn phase_10_runtime_orchestrator_ffi_runs_sequential_handoff() {
    use lokara_bridge::ffi::{
        lokara_estimate_model_memory, lokara_free_string, lokara_get_runtime_orchestrator_spec,
        lokara_run_orchestrator_demo,
    };
    use std::ffi::CStr;

    unsafe {
        let spec_ptr = lokara_get_runtime_orchestrator_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["default_max_resident_models"], 1);

        let est_ptr = lokara_estimate_model_memory(1434, 4096, false);
        let est: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(est_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(est_ptr);
        assert_eq!(est["ok"], true);
        assert!(est["data"]["total_required_mb"].as_u64().unwrap() > 2000);

        let demo_ptr = lokara_run_orchestrator_demo(5200);
        let demo: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(demo_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(demo_ptr);
        assert_eq!(demo["ok"], true);
        let arr = demo["data"].as_array().unwrap();
        assert_eq!(arr.len(), 2);
        assert_eq!(arr[0]["checkpoint_saved"], true);
        assert_eq!(arr[1]["memory_after_unload_mb"], 5200);
    }
}

#[test]
fn phase_11_ai_director_pipeline_ffi_produces_validated_pbr_bundle() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_director_protocol_spec, lokara_run_ai_director_pipeline,
    };
    use std::ffi::{CStr, CString};

    unsafe {
        let spec_ptr = lokara_get_director_protocol_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["pbr_surface_count"], 8);

        let pid = CString::new("mountain_valley_01").unwrap();
        let brief = CString::new(
            "A traveller crosses a rainy mountain forest, passes a stone house, reaches a waterfall and sees a deer.",
        )
        .unwrap();
        let run_ptr = lokara_run_ai_director_pipeline(
            pid.as_ptr(),
            brief.as_ptr(),
            98765,
            8192,
            5200,
            true,
            false,
        );
        let run: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(run_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(run_ptr);
        assert_eq!(run["ok"], true);
        assert_eq!(run["data"]["max_concurrent_resident_models"], 1);
        assert_eq!(run["data"]["agent_handoffs"].as_array().unwrap().len(), 6);
        assert_eq!(
            run["data"]["bundle"]["pbr_details"]["surfaces"]
                .as_array()
                .unwrap()
                .len(),
            8
        );
        assert_eq!(run["data"]["bundle"]["validation"]["schema_valid"], true);
        assert_eq!(
            run["data"]["bundle"]["validation"]["continuity_valid"],
            true
        );
    }
}

#[test]
fn phase_12_scene_editing_and_local_regen_ffi_work() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_scene_editing_spec, lokara_run_scene_edit_acceptance_demo,
    };
    use std::ffi::{CStr, CString};

    unsafe {
        let spec_ptr = lokara_get_scene_editing_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["supports_local_regen_preview"], true);

        let pid = CString::new("mountain_valley_01").unwrap();
        let demo_ptr = lokara_run_scene_edit_acceptance_demo(pid.as_ptr(), 98765);
        let demo: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(demo_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(demo_ptr);
        assert_eq!(demo["ok"], true);
        assert_eq!(demo["data"]["unrelated_nodes_preserved"], true);
        assert_eq!(demo["data"]["undo_restored_count"], true);
    }
}

#[test]
fn phase_13_character_animal_animation_ffi_work() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_character_system_spec, lokara_run_character_path_demo,
    };
    use std::ffi::CStr;

    unsafe {
        let spec_ptr = lokara_get_character_system_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["supports_two_bone_ik"], true);
        assert_eq!(spec["data"]["exact_identity_claimed"], false);

        let demo_ptr = lokara_run_character_path_demo(98765);
        let demo: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(demo_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(demo_ptr);
        assert_eq!(demo["ok"], true);
        assert_eq!(demo["data"]["all_grounded"], true);
        assert_eq!(demo["data"]["consistent_identity_across_shots"], true);
    }
}

#[test]
fn phase_14_cinematography_and_timeline_ffi_work() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_cinematography_spec, lokara_run_cinematography_demo,
    };
    use std::ffi::CStr;

    unsafe {
        let spec_ptr = lokara_get_cinematography_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["supports_spline_paths"], true);
        assert_eq!(spec["data"]["supports_selective_shot_rerender"], true);

        let demo_ptr = lokara_run_cinematography_demo(98765);
        let demo: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(demo_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(demo_ptr);
        assert_eq!(demo["ok"], true);
        assert_eq!(demo["data"]["shot_count"], 3);
        assert_eq!(demo["data"]["all_cameras_above_terrain"], true);
        assert_eq!(demo["data"]["undo_restored_duration"], true);
    }
}

#[test]
fn phase_15_export_pipeline_validation_and_recovery_ffi_work() {
    use lokara_bridge::ffi::{
        lokara_free_string, lokara_get_export_pipeline_spec, lokara_run_export_pipeline_demo,
        lokara_validate_export_job,
    };
    use std::ffi::{CStr, CString};

    unsafe {
        let spec_ptr = lokara_get_export_pipeline_spec();
        let spec: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(spec_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(spec_ptr);
        assert_eq!(spec["ok"], true);
        assert_eq!(spec["data"]["refuses_tmp_as_final"], true);

        let req = CString::new(
            r#"{"job_id":"j1","project_id":"p1","shot_ids":["s1"],"resolution":"hd720","fps":30,"duration_s":5.0,"quality":"balanced","include_audio":true}"#,
        )
        .unwrap();
        let est_ptr = lokara_validate_export_job(req.as_ptr(), 1024);
        let est: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(est_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(est_ptr);
        assert_eq!(est["ok"], true);
        assert_eq!(est["data"]["valid"], true);
        assert_eq!(est["data"]["total_frames"], 150);

        let demo_ptr = lokara_run_export_pipeline_demo(98765);
        let demo: serde_json::Value =
            serde_json::from_str(CStr::from_ptr(demo_ptr).to_str().unwrap()).unwrap();
        lokara_free_string(demo_ptr);
        assert_eq!(demo["ok"], true);
        assert_eq!(demo["data"]["low_storage_rejected"], true);
        assert_eq!(demo["data"]["temp_refused_as_final"], true);
        assert_eq!(demo["data"]["finalized_cleanly"], true);
    }
}
