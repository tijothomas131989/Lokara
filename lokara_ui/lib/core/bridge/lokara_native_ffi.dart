import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:typed_data';

typedef _LokaraInitNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
);
typedef _LokaraInitDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  int,
);

typedef _LokaraNoArgNative = ffi.Pointer<ffi.Char> Function();
typedef _LokaraNoArgDart = ffi.Pointer<ffi.Char> Function();

typedef _LokaraTerrainPreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
  ffi.Float,
  ffi.Uint32,
  ffi.Uint32,
);
typedef _LokaraTerrainPreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  ffi.Pointer<ffi.Char>,
  double,
  int,
  int,
);

typedef _LokaraTerrainProbeNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
  ffi.Float,
  ffi.Uint32,
  ffi.Float,
  ffi.Float,
);
typedef _LokaraTerrainProbeDart = ffi.Pointer<ffi.Char> Function(
  int,
  ffi.Pointer<ffi.Char>,
  double,
  int,
  double,
  double,
);

typedef _LokaraConnectedTerritoriesNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Float,
  ffi.Uint32,
);
typedef _LokaraConnectedTerritoriesDart = ffi.Pointer<ffi.Char> Function(
  int,
  double,
  int,
);

typedef _LokaraWaterPreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Float,
  ffi.Float,
  ffi.Uint32,
);
typedef _LokaraWaterPreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  double,
  double,
  int,
);

typedef _LokaraVegetationPreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
  ffi.Float,
  ffi.Float,
);
typedef _LokaraVegetationPreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  ffi.Pointer<ffi.Char>,
  double,
  double,
);

typedef _LokaraArchitecturePreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
  ffi.Uint32,
);
typedef _LokaraArchitecturePreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  ffi.Pointer<ffi.Char>,
  int,
);

typedef _LokaraWorldStreamingPreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Float,
  ffi.Float,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraWorldStreamingPreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  double,
  double,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraIntegratedWorldNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Float,
  ffi.Float,
  ffi.Uint32,
);
typedef _LokaraIntegratedWorldDart = ffi.Pointer<ffi.Char> Function(
  int,
  double,
  double,
  int,
);

typedef _LokaraPhysicsPreviewNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Uint32,
  ffi.Uint32,
  ffi.Float,
  ffi.Uint32,
  ffi.Uint32,
);
typedef _LokaraPhysicsPreviewDart = ffi.Pointer<ffi.Char> Function(
  int,
  int,
  int,
  double,
  int,
  int,
);

typedef _LokaraTwoU32Native = ffi.Pointer<ffi.Char> Function(
  ffi.Uint32,
  ffi.Uint32,
);
typedef _LokaraTwoU32Dart = ffi.Pointer<ffi.Char> Function(int, int);

typedef _LokaraStrBoolNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Bool,
);
typedef _LokaraStrBoolDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  bool,
);

typedef _LokaraEstimateMemNative = ffi.Pointer<ffi.Char> Function(
  ffi.Uint64,
  ffi.Uint32,
  ffi.Bool,
);
typedef _LokaraEstimateMemDart = ffi.Pointer<ffi.Char> Function(int, int, bool);

typedef _LokaraDirectorPipelineNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
  ffi.Uint32,
  ffi.Uint32,
  ffi.Bool,
  ffi.Bool,
);
typedef _LokaraDirectorPipelineDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  int,
  int,
  int,
  bool,
  bool,
);

typedef _LokaraOneStrNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraOneStrDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraU32Native = ffi.Pointer<ffi.Char> Function(ffi.Uint32);
typedef _LokaraU32Dart = ffi.Pointer<ffi.Char> Function(int);

typedef _LokaraU64Native = ffi.Pointer<ffi.Char> Function(ffi.Uint64);
typedef _LokaraU64Dart = ffi.Pointer<ffi.Char> Function(int);

typedef _LokaraCreateProjNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraCreateProjDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  int,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraPlanStoryNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
);
typedef _LokaraPlanStoryDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  int,
);

typedef _LokaraLifecycleNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Bool,
);
typedef _LokaraLifecycleDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  bool,
);

typedef _LokaraTwoStrNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraTwoStrDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraThreeStrNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraThreeStrDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraFourStrNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraFourStrDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraArchiveProjNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Bool,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraArchiveProjDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  bool,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraCreateProjTierNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraCreateProjTierDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
  int,
  ffi.Pointer<ffi.Char>,
  ffi.Pointer<ffi.Char>,
);

typedef _LokaraStrU64Native = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
);
typedef _LokaraStrU64Dart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  int,
);

typedef _LokaraFreeNative = ffi.Void Function(ffi.Pointer<ffi.Char>);
typedef _LokaraFreeDart = void Function(ffi.Pointer<ffi.Char>);

/// Native `dart:ffi` binding to `lokara_bridge` across Android, iOS, macOS,
/// Windows, and Linux. Gracefully returns `null` when running UI-only tests
/// without a compiled native dynamic library.
class LokaraNativeBridge {
  LokaraNativeBridge._() {
    _lib = _openLibrary();
    if (_lib != null) {
      _init = _lib!.lookupFunction<_LokaraInitNative, _LokaraInitDart>(
        'lokara_init',
      );
      _ping = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_ping',
      );
      _productSpec = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_get_product_spec',
      );
      _techInvestigations = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_tech_investigations',
          );
      _benchmarkFfi = _lib!.lookupFunction<_LokaraU32Native, _LokaraU32Dart>(
        'lokara_benchmark_ffi',
      );
      _probeMesh = _lib!.lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
        'lokara_get_probe_mesh',
      );
      _archSpec = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_get_architecture_decisions',
      );
      _buildInfo = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_get_build_info',
      );
      _beginTask = _lib!.lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
        'lokara_begin_task',
      );
      _cancelTask = _lib!.lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
        'lokara_cancel_task',
      );
      _pollTask = _lib!.lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
        'lokara_poll_task_progress',
      );
      _loggingPolicy = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_logging_policy',
          );
      _createProject = _lib!
          .lookupFunction<_LokaraCreateProjNative, _LokaraCreateProjDart>(
            'lokara_create_project',
          );
      _planStory = _lib!
          .lookupFunction<_LokaraPlanStoryNative, _LokaraPlanStoryDart>(
            'lokara_plan_story',
          );
      _listRules = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_list_world_rules',
      );
      _masterLogicSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_master_logic_spec',
          );
      _logicStorageStatus = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_logic_storage_status',
          );
      _readActiveLogicMd = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_read_active_world_logic_markdown',
          );
      _commitLogicMd = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_commit_world_logic_markdown',
          );
      _restoreDefaultLogic = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_restore_default_world_logic',
          );
      _rollbackLogicRecovery = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_rollback_world_logic_recovery',
          );
      _validateLogicMd = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_validate_world_logic_markdown',
          );
      _queryLogicRegistry = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_query_world_logic_registry',
          );
      _rebuildLogicIndex = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_rebuild_world_logic_index',
          );
      _lookupRuleDeps = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_lookup_rule_dependencies',
          );
      _analyzeConflicts = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_analyze_rule_conflicts',
          );
      _generateRuleId = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_generate_rule_id',
          );
      _evaluateRuleTests = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_evaluate_rule_tests',
          );
      _getSafeExecSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_safe_execution_spec',
          );
      _execSafeRuleOp = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_execute_safe_rule_op',
          );
      _runLogicScenarios = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_run_logic_scenario_suite',
          );
      _listLogicRevisions = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_list_logic_revisions',
          );
      _compareLogicRevisions = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_compare_logic_revisions',
          );
      _restoreLogicRevision = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_restore_logic_revision',
          );
      _exportLogicMd = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_export_world_logic_markdown',
          );
      _importLogicMd = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_import_world_logic_markdown',
          );
      _recoverLogic = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_recover_world_logic_if_malformed',
          );
      _getSpatialSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_spatial_coordinate_spec',
          );
      _getMathPrimitivesSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_math_primitives_spec',
          );
      _getSpatialQueriesSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_spatial_queries_spec',
          );
      _runSpatialValidationSuite = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_run_spatial_validation_suite',
          );
      _getMeshRepSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_mesh_representation_spec',
          );
      _getMeshOpsSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_mesh_operations_spec',
          );
      _getGenFrameworkSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_generator_framework_spec',
          );
      _runGeoPerfBench = _lib!.lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
        'lokara_run_geometry_perf_benchmark',
      );
      _getRendererSelection = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_renderer_selection_report',
          );
      _getRendererIntegration = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_renderer_integration_spec',
          );
      _getViewportControls = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_viewport_controls_spec',
          );
      _getVisualQuality = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_visual_quality_spec',
          );
      _getTerrainSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_terrain_system_spec',
          );
      _genTerrainPreview = _lib!
          .lookupFunction<
            _LokaraTerrainPreviewNative,
            _LokaraTerrainPreviewDart
          >('lokara_generate_terrain_preview');
      _probeTerrainGround = _lib!
          .lookupFunction<_LokaraTerrainProbeNative, _LokaraTerrainProbeDart>(
            'lokara_probe_terrain_ground',
          );
      _getConnectedTerritoriesSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_connected_territories_spec',
          );
      _genConnectedTerritories = _lib!
          .lookupFunction<
            _LokaraConnectedTerritoriesNative,
            _LokaraConnectedTerritoriesDart
          >('lokara_generate_connected_territories_preview');
      _getWaterSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_water_system_spec',
          );
      _genWaterPreview = _lib!
          .lookupFunction<_LokaraWaterPreviewNative, _LokaraWaterPreviewDart>(
            'lokara_generate_water_system_preview',
          );
      _getVegSpec = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_get_vegetation_system_spec',
      );
      _genVegPreview = _lib!
          .lookupFunction<
            _LokaraVegetationPreviewNative,
            _LokaraVegetationPreviewDart
          >('lokara_generate_vegetation_preview');
      _getArchSpec = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_get_architecture_system_spec',
      );
      _genArchPreview = _lib!
          .lookupFunction<
            _LokaraArchitecturePreviewNative,
            _LokaraArchitecturePreviewDart
          >('lokara_generate_architecture_preview');
      _getStreamSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_world_streaming_spec',
          );
      _genStreamPreview = _lib!
          .lookupFunction<
            _LokaraWorldStreamingPreviewNative,
            _LokaraWorldStreamingPreviewDart
          >('lokara_generate_world_streaming_preview');
      _saveWorldState = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_save_world_state',
          );
      _loadWorldState = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_load_world_state',
          );
      _saveTerritoryIdentities = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_save_territory_identities',
          );
      _loadTerritoryIdentities = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_load_territory_identities',
          );
      _genIntegratedWorld = _lib!
          .lookupFunction<
            _LokaraIntegratedWorldNative,
            _LokaraIntegratedWorldDart
          >('lokara_generate_integrated_world_preview');
      _getPhysicsSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_physics_system_spec',
          );
      _runPhysicsPreview = _lib!
          .lookupFunction<
            _LokaraPhysicsPreviewNative,
            _LokaraPhysicsPreviewDart
          >('lokara_run_physics_simulation_preview');
      _getModelHubSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_model_hub_spec',
          );
      _resolveAgentPlan = _lib!
          .lookupFunction<_LokaraTwoU32Native, _LokaraTwoU32Dart>(
            'lokara_resolve_agent_model_plan',
          );
      _listInstalledModels = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_list_installed_models',
          );
      _verifyModelSha256 = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_verify_model_sha256',
          );
      _installModelEntry = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_install_model_manifest_entry',
          );
      _deleteInstalledModel = _lib!
          .lookupFunction<_LokaraStrBoolNative, _LokaraStrBoolDart>(
            'lokara_delete_installed_model',
          );
      _setModelLastUsed = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_set_model_last_used',
          );
      _getRuntimeSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_runtime_orchestrator_spec',
          );
      _estimateModelMem = _lib!
          .lookupFunction<_LokaraEstimateMemNative, _LokaraEstimateMemDart>(
            'lokara_estimate_model_memory',
          );
      _runOrchestratorDemo = _lib!
          .lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
            'lokara_run_orchestrator_demo',
          );
      _getDirectorSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_director_protocol_spec',
          );
      _runDirectorPipeline = _lib!
          .lookupFunction<
            _LokaraDirectorPipelineNative,
            _LokaraDirectorPipelineDart
          >('lokara_run_ai_director_pipeline');
      _getSceneEditingSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_scene_editing_spec',
          );
      _runSceneEditDemo = _lib!
          .lookupFunction<_LokaraStrU64Native, _LokaraStrU64Dart>(
            'lokara_run_scene_edit_acceptance_demo',
          );
      _getCharacterSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_character_system_spec',
          );
      _runCharacterDemo = _lib!
          .lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
            'lokara_run_character_path_demo',
          );
      _getCinematographySpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_cinematography_spec',
          );
      _runCinematographyDemo = _lib!
          .lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
            'lokara_run_cinematography_demo',
          );
      _getExportSpec = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_get_export_pipeline_spec',
          );
      _validateExportJob = _lib!
          .lookupFunction<_LokaraStrU64Native, _LokaraStrU64Dart>(
            'lokara_validate_export_job',
          );
      _runExportDemo = _lib!.lookupFunction<_LokaraU64Native, _LokaraU64Dart>(
        'lokara_run_export_pipeline_demo',
      );
      _diag = _lib!.lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
        'lokara_run_diagnostics',
      );
      _saveUiState = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_save_ui_state',
          );
      _loadUiState = _lib!.lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
        'lokara_load_ui_state',
      );
      _notifyLifecycle = _lib!
          .lookupFunction<_LokaraLifecycleNative, _LokaraLifecycleDart>(
            'lokara_notify_lifecycle_event',
          );
      _listProjects = _lib!
          .lookupFunction<_LokaraNoArgNative, _LokaraNoArgDart>(
            'lokara_list_projects',
          );
      _createProjectWithTier = _lib!
          .lookupFunction<
            _LokaraCreateProjTierNative,
            _LokaraCreateProjTierDart
          >('lokara_create_project_with_tier');
      _openProject = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_open_project',
          );
      _renameProject = _lib!
          .lookupFunction<_LokaraThreeStrNative, _LokaraThreeStrDart>(
            'lokara_rename_project',
          );
      _duplicateProject = _lib!
          .lookupFunction<_LokaraFourStrNative, _LokaraFourStrDart>(
            'lokara_duplicate_project',
          );
      _archiveProject = _lib!
          .lookupFunction<_LokaraArchiveProjNative, _LokaraArchiveProjDart>(
            'lokara_set_project_archived',
          );
      _deleteProject = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_delete_project',
          );
      _recoverProject = _lib!
          .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
            'lokara_recover_project',
          );
      _inspectStructure = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_inspect_project_structure',
          );
      _clearCache = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_clear_project_cache',
          );
      _verifyIntegrity = _lib!
          .lookupFunction<_LokaraStrU64Native, _LokaraStrU64Dart>(
            'lokara_verify_project_integrity',
          );
      _cleanupTmp = _lib!
          .lookupFunction<_LokaraOneStrNative, _LokaraOneStrDart>(
            'lokara_cleanup_project_tmp',
          );
      try {
        _exportWorldGlb = _lib!
            .lookupFunction<_LokaraTwoStrNative, _LokaraTwoStrDart>(
              'lokara_export_world_glb',
            );
      } catch (_) {
        _exportWorldGlb = null;
      }
      _free = _lib!.lookupFunction<_LokaraFreeNative, _LokaraFreeDart>(
        'lokara_free_string',
      );
    }
  }

  static final LokaraNativeBridge instance = LokaraNativeBridge._();

  ffi.DynamicLibrary? _lib;
  _LokaraInitDart? _init;
  _LokaraNoArgDart? _ping;
  _LokaraNoArgDart? _productSpec;
  _LokaraNoArgDart? _techInvestigations;
  _LokaraU32Dart? _benchmarkFfi;
  _LokaraU64Dart? _probeMesh;
  _LokaraNoArgDart? _archSpec;
  _LokaraNoArgDart? _buildInfo;
  _LokaraOneStrDart? _beginTask;
  _LokaraU64Dart? _cancelTask;
  _LokaraU64Dart? _pollTask;
  _LokaraNoArgDart? _loggingPolicy;
  _LokaraCreateProjDart? _createProject;
  _LokaraPlanStoryDart? _planStory;
  _LokaraNoArgDart? _listRules;
  _LokaraNoArgDart? _masterLogicSpec;
  _LokaraNoArgDart? _logicStorageStatus;
  _LokaraNoArgDart? _readActiveLogicMd;
  _LokaraOneStrDart? _commitLogicMd;
  _LokaraNoArgDart? _restoreDefaultLogic;
  _LokaraNoArgDart? _rollbackLogicRecovery;
  _LokaraOneStrDart? _validateLogicMd;
  _LokaraOneStrDart? _queryLogicRegistry;
  _LokaraNoArgDart? _rebuildLogicIndex;
  _LokaraOneStrDart? _lookupRuleDeps;
  _LokaraOneStrDart? _analyzeConflicts;
  _LokaraOneStrDart? _generateRuleId;
  _LokaraOneStrDart? _evaluateRuleTests;
  _LokaraNoArgDart? _getSafeExecSpec;
  _LokaraOneStrDart? _execSafeRuleOp;
  _LokaraNoArgDart? _runLogicScenarios;
  _LokaraNoArgDart? _listLogicRevisions;
  _LokaraTwoStrDart? _compareLogicRevisions;
  _LokaraOneStrDart? _restoreLogicRevision;
  _LokaraNoArgDart? _exportLogicMd;
  _LokaraOneStrDart? _importLogicMd;
  _LokaraNoArgDart? _recoverLogic;
  _LokaraNoArgDart? _getSpatialSpec;
  _LokaraNoArgDart? _getMathPrimitivesSpec;
  _LokaraNoArgDart? _getSpatialQueriesSpec;
  _LokaraNoArgDart? _runSpatialValidationSuite;
  _LokaraNoArgDart? _getMeshRepSpec;
  _LokaraNoArgDart? _getMeshOpsSpec;
  _LokaraNoArgDart? _getGenFrameworkSpec;
  _LokaraU64Dart? _runGeoPerfBench;
  _LokaraNoArgDart? _getRendererSelection;
  _LokaraNoArgDart? _getRendererIntegration;
  _LokaraNoArgDart? _getViewportControls;
  _LokaraNoArgDart? _getVisualQuality;
  _LokaraNoArgDart? _getTerrainSpec;
  _LokaraTerrainPreviewDart? _genTerrainPreview;
  _LokaraTerrainProbeDart? _probeTerrainGround;
  _LokaraNoArgDart? _getConnectedTerritoriesSpec;
  _LokaraConnectedTerritoriesDart? _genConnectedTerritories;
  _LokaraNoArgDart? _getWaterSpec;
  _LokaraWaterPreviewDart? _genWaterPreview;
  _LokaraNoArgDart? _getVegSpec;
  _LokaraVegetationPreviewDart? _genVegPreview;
  _LokaraNoArgDart? _getArchSpec;
  _LokaraArchitecturePreviewDart? _genArchPreview;
  _LokaraNoArgDart? _getStreamSpec;
  _LokaraWorldStreamingPreviewDart? _genStreamPreview;
  _LokaraTwoStrDart? _saveWorldState;
  _LokaraOneStrDart? _loadWorldState;
  _LokaraTwoStrDart? _saveTerritoryIdentities;
  _LokaraOneStrDart? _loadTerritoryIdentities;
  _LokaraIntegratedWorldDart? _genIntegratedWorld;
  _LokaraNoArgDart? _getPhysicsSpec;
  _LokaraPhysicsPreviewDart? _runPhysicsPreview;
  _LokaraNoArgDart? _getModelHubSpec;
  _LokaraTwoU32Dart? _resolveAgentPlan;
  _LokaraNoArgDart? _listInstalledModels;
  _LokaraTwoStrDart? _verifyModelSha256;
  _LokaraOneStrDart? _installModelEntry;
  _LokaraStrBoolDart? _deleteInstalledModel;
  _LokaraTwoStrDart? _setModelLastUsed;
  _LokaraNoArgDart? _getRuntimeSpec;
  _LokaraEstimateMemDart? _estimateModelMem;
  _LokaraU64Dart? _runOrchestratorDemo;
  _LokaraNoArgDart? _getDirectorSpec;
  _LokaraDirectorPipelineDart? _runDirectorPipeline;
  _LokaraNoArgDart? _getSceneEditingSpec;
  _LokaraStrU64Dart? _runSceneEditDemo;
  _LokaraNoArgDart? _getCharacterSpec;
  _LokaraU64Dart? _runCharacterDemo;
  _LokaraNoArgDart? _getCinematographySpec;
  _LokaraU64Dart? _runCinematographyDemo;
  _LokaraNoArgDart? _getExportSpec;
  _LokaraStrU64Dart? _validateExportJob;
  _LokaraU64Dart? _runExportDemo;
  _LokaraOneStrDart? _diag;
  _LokaraOneStrDart? _saveUiState;
  _LokaraNoArgDart? _loadUiState;
  _LokaraLifecycleDart? _notifyLifecycle;
  _LokaraNoArgDart? _listProjects;
  _LokaraCreateProjTierDart? _createProjectWithTier;
  _LokaraTwoStrDart? _openProject;
  _LokaraThreeStrDart? _renameProject;
  _LokaraFourStrDart? _duplicateProject;
  _LokaraArchiveProjDart? _archiveProject;
  _LokaraOneStrDart? _deleteProject;
  _LokaraTwoStrDart? _recoverProject;
  _LokaraOneStrDart? _inspectStructure;
  _LokaraOneStrDart? _clearCache;
  _LokaraStrU64Dart? _verifyIntegrity;
  _LokaraOneStrDart? _cleanupTmp;
  _LokaraTwoStrDart? _exportWorldGlb;
  _LokaraFreeDart? _free;

  bool get isNativeLoaded => _lib != null;

  static ffi.DynamicLibrary? _openLibrary() {
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        return ffi.DynamicLibrary.open('liblokara_bridge.so');
      }
      if (Platform.isWindows) {
        return ffi.DynamicLibrary.open('lokara_bridge.dll');
      }
      if (Platform.isMacOS) {
        return ffi.DynamicLibrary.open('liblokara_bridge.dylib');
      }
      if (Platform.isIOS) {
        return ffi.DynamicLibrary.process();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  String? tryInit(String appDataRoot, int freeRamMb) {
    final initFn = _init;
    if (initFn == null) return null;
    final ptr = _allocUtf8(appDataRoot);
    try {
      return _consumeUtf8(initFn(ptr, freeRamMb));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryPing() {
    final pingFn = _ping;
    if (pingFn == null) return null;
    return _consumeUtf8(pingFn());
  }

  String? tryGetProductSpec() {
    final fn = _productSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetTechInvestigations() {
    final fn = _techInvestigations;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryBenchmarkFfi(int iterations) {
    final fn = _benchmarkFfi;
    if (fn == null) return null;
    return _consumeUtf8(fn(iterations));
  }

  String? tryGetProbeMesh(int seed) {
    final fn = _probeMesh;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed));
  }

  String? tryGetArchitectureDecisions() {
    final fn = _archSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetBuildInfo() {
    final fn = _buildInfo;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryBeginTask(String operation) {
    final fn = _beginTask;
    if (fn == null) return null;
    final ptr = _allocUtf8(operation);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryCancelTask(int taskId) {
    final fn = _cancelTask;
    if (fn == null) return null;
    return _consumeUtf8(fn(taskId));
  }

  String? tryPollTaskProgress(int taskId) {
    final fn = _pollTask;
    if (fn == null) return null;
    return _consumeUtf8(fn(taskId));
  }

  String? tryGetLoggingPolicy() {
    final fn = _loggingPolicy;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryCreateProject({
    required String projectId,
    required String title,
    required String description,
    required int seed,
    required String timestampUtc,
  }) {
    final fn = _createProject;
    if (fn == null) return null;
    final pId = _allocUtf8(projectId);
    final pTitle = _allocUtf8(title);
    final pDesc = _allocUtf8(description);
    final pTs = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(pId, pTitle, pDesc, seed, pTs));
    } finally {
      _freeAlloc(pId);
      _freeAlloc(pTitle);
      _freeAlloc(pDesc);
      _freeAlloc(pTs);
    }
  }

  String? tryPlanStory({
    required String projectId,
    required String storyBrief,
    required int seed,
  }) {
    final fn = _planStory;
    if (fn == null) return null;
    final pId = _allocUtf8(projectId);
    final pBrief = _allocUtf8(storyBrief);
    try {
      return _consumeUtf8(fn(pId, pBrief, seed));
    } finally {
      _freeAlloc(pId);
      _freeAlloc(pBrief);
    }
  }

  String? tryListWorldRules() {
    final fn = _listRules;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetMasterLogicSpec() {
    final fn = _masterLogicSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetLogicStorageStatus() {
    final fn = _logicStorageStatus;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryReadActiveWorldLogicMarkdown() {
    final fn = _readActiveLogicMd;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryCommitWorldLogicMarkdown(String nextMarkdown) {
    final fn = _commitLogicMd;
    if (fn == null) return null;
    final ptr = _allocUtf8(nextMarkdown);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryRestoreDefaultWorldLogic() {
    final fn = _restoreDefaultLogic;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRollbackWorldLogicRecovery() {
    final fn = _rollbackLogicRecovery;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryValidateWorldLogicMarkdown(String markdown) {
    final fn = _validateLogicMd;
    if (fn == null) return null;
    final ptr = _allocUtf8(markdown);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryQueryWorldLogicRegistry(String queryJson) {
    final fn = _queryLogicRegistry;
    if (fn == null) return null;
    final ptr = _allocUtf8(queryJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryRebuildWorldLogicIndex() {
    final fn = _rebuildLogicIndex;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryLookupRuleDependencies(String ruleId) {
    final fn = _lookupRuleDeps;
    if (fn == null) return null;
    final ptr = _allocUtf8(ruleId);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryAnalyzeRuleConflicts(String ruleJson) {
    final fn = _analyzeConflicts;
    if (fn == null) return null;
    final ptr = _allocUtf8(ruleJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGenerateRuleId(String category) {
    final fn = _generateRuleId;
    if (fn == null) return null;
    final ptr = _allocUtf8(category);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryEvaluateRuleTests(String ruleJson) {
    final fn = _evaluateRuleTests;
    if (fn == null) return null;
    final ptr = _allocUtf8(ruleJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGetSafeExecutionSpec() {
    final fn = _getSafeExecSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryExecuteSafeRuleOp(String requestJson) {
    final fn = _execSafeRuleOp;
    if (fn == null) return null;
    final ptr = _allocUtf8(requestJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryRunLogicScenarioSuite() {
    final fn = _runLogicScenarios;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryListLogicRevisions() {
    final fn = _listLogicRevisions;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryCompareLogicRevisions(String baseId, String targetId) {
    final fn = _compareLogicRevisions;
    if (fn == null) return null;
    final bPtr = _allocUtf8(baseId);
    final tPtr = _allocUtf8(targetId);
    try {
      return _consumeUtf8(fn(bPtr, tPtr));
    } finally {
      _freeAlloc(bPtr);
      _freeAlloc(tPtr);
    }
  }

  String? tryRestoreLogicRevision(String revisionId) {
    final fn = _restoreLogicRevision;
    if (fn == null) return null;
    final ptr = _allocUtf8(revisionId);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryExportWorldLogicMarkdown() {
    final fn = _exportLogicMd;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryImportWorldLogicMarkdown(String markdown) {
    final fn = _importLogicMd;
    if (fn == null) return null;
    final ptr = _allocUtf8(markdown);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryRecoverWorldLogicIfMalformed() {
    final fn = _recoverLogic;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetSpatialCoordinateSpec() {
    final fn = _getSpatialSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetMathPrimitivesSpec() {
    final fn = _getMathPrimitivesSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetSpatialQueriesSpec() {
    final fn = _getSpatialQueriesSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunSpatialValidationSuite() {
    final fn = _runSpatialValidationSuite;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetMeshRepresentationSpec() {
    final fn = _getMeshRepSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetMeshOperationsSpec() {
    final fn = _getMeshOpsSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetGeneratorFrameworkSpec() {
    final fn = _getGenFrameworkSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunGeometryPerfBenchmark(int seed) {
    final fn = _runGeoPerfBench;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed));
  }

  String? tryGetRendererSelectionReport() {
    final fn = _getRendererSelection;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetRendererIntegrationSpec() {
    final fn = _getRendererIntegration;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetViewportControlsSpec() {
    final fn = _getViewportControls;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetVisualQualitySpec() {
    final fn = _getVisualQuality;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGetTerrainSystemSpec() {
    final fn = _getTerrainSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateTerrainPreview(
    int seed,
    String profileSlug,
    double mountainHeightM,
    int cliffSteps,
    int resolution,
  ) {
    final fn = _genTerrainPreview;
    if (fn == null) return null;
    final ptr = _allocUtf8(profileSlug);
    try {
      return _consumeUtf8(
        fn(seed, ptr, mountainHeightM, cliffSteps, resolution),
      );
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryProbeTerrainGround(
    int seed,
    String profileSlug,
    double mountainHeightM,
    int cliffSteps,
    double worldX,
    double worldZ,
  ) {
    final fn = _probeTerrainGround;
    if (fn == null) return null;
    final ptr = _allocUtf8(profileSlug);
    try {
      return _consumeUtf8(
        fn(seed, ptr, mountainHeightM, cliffSteps, worldX, worldZ),
      );
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGetConnectedTerritoriesSpec() {
    final fn = _getConnectedTerritoriesSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateConnectedTerritoriesPreview(
    int seed,
    double blendWidthM,
    int perChunkRes,
  ) {
    final fn = _genConnectedTerritories;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed, blendWidthM, perChunkRes));
  }

  String? tryGetWaterSystemSpec() {
    final fn = _getWaterSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateWaterSystemPreview(
    int seed,
    double waterLevelOffsetM,
    double flowPhase,
    int gridRes,
  ) {
    final fn = _genWaterPreview;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed, waterLevelOffsetM, flowPhase, gridRes));
  }

  String? tryGetVegetationSystemSpec() {
    final fn = _getVegSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateVegetationPreview(
    int seed,
    String biomeSlug,
    double windStrength,
    double windPhase,
  ) {
    final fn = _genVegPreview;
    if (fn == null) return null;
    final ptr = _allocUtf8(biomeSlug);
    try {
      return _consumeUtf8(fn(seed, ptr, windStrength, windPhase));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGetArchitectureSystemSpec() {
    final fn = _getArchSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateArchitecturePreview(
    int seed,
    String presetSlug,
    int floors,
  ) {
    final fn = _genArchPreview;
    if (fn == null) return null;
    final ptr = _allocUtf8(presetSlug);
    try {
      return _consumeUtf8(fn(seed, ptr, floors));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGetWorldStreamingSpec() {
    final fn = _getStreamSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryGenerateWorldStreamingPreview(
    int seed,
    double camX,
    double camZ,
    String pressureSlug,
  ) {
    final fn = _genStreamPreview;
    if (fn == null) return null;
    final ptr = _allocUtf8(pressureSlug);
    try {
      return _consumeUtf8(fn(seed, camX, camZ, ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryGetPhysicsSystemSpec() {
    final fn = _getPhysicsSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunPhysicsSimulationPreview(
    int seed,
    int fidelityCode,
    int weatherCode,
    double windSpeedMs,
    int bodyCount,
    int steps,
  ) {
    final fn = _runPhysicsPreview;
    if (fn == null) return null;
    return _consumeUtf8(
      fn(seed, fidelityCode, weatherCode, windSpeedMs, bodyCount, steps),
    );
  }

  String? tryGetModelHubSpec() {
    final fn = _getModelHubSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryResolveAgentModelPlan(int totalRamMb, int availRamMb) {
    final fn = _resolveAgentPlan;
    if (fn == null) return null;
    return _consumeUtf8(fn(totalRamMb, availRamMb));
  }

  String? tryListInstalledModels() {
    final fn = _listInstalledModels;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryVerifyModelSha256(String filePath, String expectedSha256) {
    final fn = _verifyModelSha256;
    if (fn == null) return null;
    final p1 = _allocUtf8(filePath);
    final p2 = _allocUtf8(expectedSha256);
    try {
      return _consumeUtf8(fn(p1, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryInstallModelManifestEntry(String recordJson) {
    final fn = _installModelEntry;
    if (fn == null) return null;
    final ptr = _allocUtf8(recordJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryDeleteInstalledModel(String modelId, bool inUse) {
    final fn = _deleteInstalledModel;
    if (fn == null) return null;
    final ptr = _allocUtf8(modelId);
    try {
      return _consumeUtf8(fn(ptr, inUse));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? trySetModelLastUsed(String modelId, String timestampUtc) {
    final fn = _setModelLastUsed;
    if (fn == null) return null;
    final p1 = _allocUtf8(modelId);
    final p2 = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(p1, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryGetRuntimeOrchestratorSpec() {
    final fn = _getRuntimeSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryEstimateModelMemory(
    int weightsMb,
    int contextTokens,
    bool gpuOffload,
  ) {
    final fn = _estimateModelMem;
    if (fn == null) return null;
    return _consumeUtf8(fn(weightsMb, contextTokens, gpuOffload));
  }

  String? tryRunOrchestratorDemo(int freeRamMb) {
    final fn = _runOrchestratorDemo;
    if (fn == null) return null;
    return _consumeUtf8(fn(freeRamMb));
  }

  String? tryGetDirectorProtocolSpec() {
    final fn = _getDirectorSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunAiDirectorPipeline({
    required String projectId,
    required String brief,
    required int seed,
    required int totalRamMb,
    required int availRamMb,
    required bool hasReferences,
    required bool includeAudio,
  }) {
    final fn = _runDirectorPipeline;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    final p2 = _allocUtf8(brief);
    try {
      return _consumeUtf8(
        fn(p1, p2, seed, totalRamMb, availRamMb, hasReferences, includeAudio),
      );
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryGetSceneEditingSpec() {
    final fn = _getSceneEditingSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunSceneEditAcceptanceDemo(String projectId, int seed) {
    final fn = _runSceneEditDemo;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1, seed));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryGetCharacterSystemSpec() {
    final fn = _getCharacterSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunCharacterPathDemo(int seed) {
    final fn = _runCharacterDemo;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed));
  }

  String? tryGetCinematographySpec() {
    final fn = _getCinematographySpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryRunCinematographyDemo(int seed) {
    final fn = _runCinematographyDemo;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed));
  }

  String? tryGetExportPipelineSpec() {
    final fn = _getExportSpec;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryValidateExportJob(String specJson, int availStorageMb) {
    final fn = _validateExportJob;
    if (fn == null) return null;
    final p1 = _allocUtf8(specJson);
    try {
      return _consumeUtf8(fn(p1, availStorageMb));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryRunExportPipelineDemo(int seed) {
    final fn = _runExportDemo;
    if (fn == null) return null;
    return _consumeUtf8(fn(seed));
  }

  String? trySaveWorldState(String projectId, String worldStateJson) {
    final fn = _saveWorldState;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    final p2 = _allocUtf8(worldStateJson);
    try {
      return _consumeUtf8(fn(p1, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryLoadWorldState(String projectId) {
    final fn = _loadWorldState;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? trySaveTerritoryIdentities(String projectId, String territoriesJson) {
    final fn = _saveTerritoryIdentities;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    final p2 = _allocUtf8(territoriesJson);
    try {
      return _consumeUtf8(fn(p1, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryLoadTerritoryIdentities(String projectId) {
    final fn = _loadTerritoryIdentities;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryGenerateIntegratedWorldPreview(
    int seed,
    double waterLevelOffsetM,
    double windStrength,
    int architectureFloors,
  ) {
    final fn = _genIntegratedWorld;
    if (fn == null) return null;
    return _consumeUtf8(
      fn(seed, waterLevelOffsetM, windStrength, architectureFloors),
    );
  }

  String? tryRunDiagnostics(String auditedAtUtc) {
    final diagFn = _diag;
    if (diagFn == null) return null;
    final ptr = _allocUtf8(auditedAtUtc);
    try {
      return _consumeUtf8(diagFn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? trySaveUiState(String stateJson) {
    final fn = _saveUiState;
    if (fn == null) return null;
    final ptr = _allocUtf8(stateJson);
    try {
      return _consumeUtf8(fn(ptr));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryLoadUiState() {
    final fn = _loadUiState;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryNotifyLifecycleEvent(String eventName, bool memoryPressure) {
    final fn = _notifyLifecycle;
    if (fn == null) return null;
    final ptr = _allocUtf8(eventName);
    try {
      return _consumeUtf8(fn(ptr, memoryPressure));
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryListProjects() {
    final fn = _listProjects;
    if (fn == null) return null;
    return _consumeUtf8(fn());
  }

  String? tryCreateProjectWithTier({
    required String projectId,
    required String title,
    required String description,
    required int seed,
    required String qualityTier,
    required String timestampUtc,
  }) {
    final fn = _createProjectWithTier;
    if (fn == null) return null;
    final pId = _allocUtf8(projectId);
    final pTitle = _allocUtf8(title);
    final pDesc = _allocUtf8(description);
    final pTier = _allocUtf8(qualityTier);
    final pTs = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(pId, pTitle, pDesc, seed, pTier, pTs));
    } finally {
      _freeAlloc(pId);
      _freeAlloc(pTitle);
      _freeAlloc(pDesc);
      _freeAlloc(pTier);
      _freeAlloc(pTs);
    }
  }

  String? tryOpenProject(String projectId, String timestampUtc) =>
      _callTwoStr(_openProject, projectId, timestampUtc);

  String? tryRenameProject(
    String projectId,
    String nextTitle,
    String timestampUtc,
  ) {
    final fn = _renameProject;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    final p2 = _allocUtf8(nextTitle);
    final p3 = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(p1, p2, p3));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
      _freeAlloc(p3);
    }
  }

  String? tryDuplicateProject({
    required String sourceId,
    required String newId,
    required String newTitle,
    required String timestampUtc,
  }) {
    final fn = _duplicateProject;
    if (fn == null) return null;
    final p1 = _allocUtf8(sourceId);
    final p2 = _allocUtf8(newId);
    final p3 = _allocUtf8(newTitle);
    final p4 = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(p1, p2, p3, p4));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
      _freeAlloc(p3);
      _freeAlloc(p4);
    }
  }

  String? trySetProjectArchived(
    String projectId,
    bool archived,
    String timestampUtc,
  ) {
    final fn = _archiveProject;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    final p2 = _allocUtf8(timestampUtc);
    try {
      return _consumeUtf8(fn(p1, archived, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? tryDeleteProject(String projectId) {
    final fn = _deleteProject;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryRecoverProject(String projectId, String timestampUtc) =>
      _callTwoStr(_recoverProject, projectId, timestampUtc);

  String? tryInspectProjectStructure(String projectId) {
    final fn = _inspectStructure;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryClearProjectCache(String projectId) {
    final fn = _clearCache;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryVerifyProjectIntegrity(String projectId, int availStorageMb) {
    final fn = _verifyIntegrity;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1, availStorageMb));
    } finally {
      _freeAlloc(p1);
    }
  }

  String? tryCleanupProjectTmp(String projectId) {
    final fn = _cleanupTmp;
    if (fn == null) return null;
    final p1 = _allocUtf8(projectId);
    try {
      return _consumeUtf8(fn(p1));
    } finally {
      _freeAlloc(p1);
    }
  }

  /// Generates a real binary glTF 2.0 (`.glb`) 3D world mesh via Rust `lokara_core`.
  String? tryExportWorldGlb(String requestJson, String outputGlbPath) =>
      _callTwoStr(_exportWorldGlb, requestJson, outputGlbPath);

  String? _callTwoStr(_LokaraTwoStrDart? fn, String a, String b) {
    if (fn == null) return null;
    final p1 = _allocUtf8(a);
    final p2 = _allocUtf8(b);
    try {
      return _consumeUtf8(fn(p1, p2));
    } finally {
      _freeAlloc(p1);
      _freeAlloc(p2);
    }
  }

  String? _consumeUtf8(ffi.Pointer<ffi.Char> ptr) {
    if (ptr == ffi.nullptr) return null;
    try {
      final u8 = ptr.cast<ffi.Uint8>();
      int len = 0;
      while (u8[len] != 0) {
        len++;
      }
      return utf8.decode(u8.asTypedList(len), allowMalformed: true);
    } finally {
      _free?.call(ptr);
    }
  }

  static final ffi.Pointer<ffi.Void> Function(int) _malloc =
      ffi.DynamicLibrary.process().lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Size),
        ffi.Pointer<ffi.Void> Function(int)
      >('malloc');
  static final void Function(ffi.Pointer<ffi.Void>) _cFree =
      ffi.DynamicLibrary.process().lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>),
        void Function(ffi.Pointer<ffi.Void>)
      >('free');

  static ffi.Pointer<ffi.Char> _allocUtf8(String s) {
    final bytes = Uint8List.fromList(utf8.encode(s));
    final mem = _malloc(bytes.length + 1).cast<ffi.Uint8>();
    for (int i = 0; i < bytes.length; i++) {
      mem[i] = bytes[i];
    }
    mem[bytes.length] = 0;
    return mem.cast<ffi.Char>();
  }

  static void _freeAlloc(ffi.Pointer<ffi.Char> ptr) {
    _cFree(ptr.cast<ffi.Void>());
  }
}
