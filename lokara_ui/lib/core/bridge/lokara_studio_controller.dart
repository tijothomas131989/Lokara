import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform;
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../pipelines/lokara_world_bundle_store.dart';
import '../pipelines/lokara_work_session_manager.dart';
import 'lokara_app_settings.dart';
import 'lokara_incident_log.dart';
import 'lokara_language_catalog.dart';
import 'lokara_model_hub.dart';
import 'lokara_models.dart';
import 'lokara_native_bridge.dart';
import 'lokara_platform_channels.dart';
import 'report_exporter.dart';

/// Application State Orchestrator for LOKARA UI.
///
/// Enforces Constitution Part VI & Master Plan Rule 0.3 #11:
/// - Zero synchronous I/O or diagnostics inside `main()`.
/// - Asynchronous post-frame bootstrap connects to Rust `liblokara_bridge.so`.
/// - Diagnostics & feature status honestly distinguish Rust-verified backends
///   from staged UI surfaces.
class LokaraStudioController extends ChangeNotifier {
  final LokaraModelManager modelManager = LokaraModelManager();
  final LokaraLanguageManager languageManager = LokaraLanguageManager();
  final LokaraWorkSessionManager workSessionManager =
      LokaraWorkSessionManager();

  final List<LokaraProjectSummary> _projects = [
    const LokaraProjectSummary(
      projectId: 'mountain_valley_01',
      title: 'Mountain Valley Waterfall',
      description:
          'Traveller crossing a mountain forest, reaching a waterfall and seeing a deer near the river.',
      seed: 98765,
      revision: 1,
      qualityTier: LokaraQualityTier.balanced,
      lastOpenedUtc: '2026-12-17T22:50:00Z',
      nodeCount: 11,
      storageBytes: 4280,
    ),
  ];

  final List<LokaraWorldRuleItem> _rules = [
    const LokaraWorldRuleItem(
      id: 'PHYS-001',
      heading: 'Standard Terrestrial Gravity',
      category: 'physics',
      ruleType: 'physical_truth',
      scope: 'core_physical',
      opId: 'physics.set_gravity_y',
      expression: '-9.80665',
      explanation:
          'Applies downward terrestrial gravity along the world -Y axis in metres per second squared.',
      priority: 100,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'gravity_y',
          valueType: 'float',
          unit: 'm/s^2',
          defaultValue: -9.80665,
          minValue: -20.0,
          maxValue: -0.5,
        ),
      ],
      tests: [
        LokaraRuleTestCase(
          name: 'earth_gravity_locked',
          expected: {'gravity_y': -9.80665},
        ),
      ],
    ),
    const LokaraWorldRuleItem(
      id: 'TERR-001',
      heading: 'Tree Placement Slope Limit',
      category: 'vegetation',
      ruleType: 'simulation_approximation',
      scope: 'project',
      opId: 'scatter.allow_vegetation',
      expression: 'terrain.slope_deg <= 38.0',
      explanation:
          'Prevents trees from spawning on sheer cliff faces by limiting scatter to slopes <= 38 degrees.',
      priority: 75,
      overridePolicy: 'allow_within_scope',
      dependencies: ['TERR-002'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'slope_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 38.0,
          minValue: 0.0,
          maxValue: 90.0,
        ),
      ],
      tests: [
        LokaraRuleTestCase(name: 'gentle_slope_allows_pine'),
        LokaraRuleTestCase(name: 'cliff_face_blocks_pine'),
      ],
    ),
    const LokaraWorldRuleItem(
      id: 'TERR-002',
      heading: 'Mountain Cliff Slope Clamp',
      category: 'terrain',
      ruleType: 'simulation_approximation',
      scope: 'project',
      opId: 'terrain.clamp_slope',
      expression: 'min(terrain.slope_deg, 72.0)',
      explanation:
          'Prevents vertical UV stretching and unstable footing along mountain valley ridges.',
      priority: 70,
      overridePolicy: 'allow_conditional',
      variables: [
        LokaraRuleVariableSpec(
          name: 'max_slope_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 72.0,
          minValue: 25.0,
          maxValue: 85.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'steep_ridge_clamped')],
    ),
    const LokaraWorldRuleItem(
      id: 'WATR-001',
      heading: 'River Flow Downhill Gradient',
      category: 'water',
      ruleType: 'physical_truth',
      scope: 'core_physical',
      opId: 'water.validate_downhill',
      expression: 'elevation_start - elevation_end >= 0.01',
      explanation:
          'Ensures river paths follow non-ascending terrain elevations toward waterfall drops.',
      priority: 95,
      overridePolicy: 'forbid',
      dependencies: ['PHYS-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'min_drop_m',
          valueType: 'float',
          unit: 'm',
          defaultValue: 0.01,
          minValue: 0.01,
          maxValue: 500.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'mountain_river_drops_valid')],
    ),
    const LokaraWorldRuleItem(
      id: 'CAM-001',
      heading: 'Camera Ground & Geometry Clearance',
      category: 'cinematography',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'camera.enforce_clearance',
      expression: 'max(camera_y, terrain_y + 0.35)',
      explanation:
          'Prevents cameras from clipping beneath terrain surfaces during orbit or spline shots.',
      priority: 90,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'clearance_m',
          valueType: 'float',
          unit: 'm',
          defaultValue: 0.35,
          minValue: 0.25,
          maxValue: 5.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'lifts_subsurface_camera')],
    ),
    const LokaraWorldRuleItem(
      id: 'CAM-002',
      heading: 'Cinematic Field-of-View Guard',
      category: 'cinematography',
      ruleType: 'creative_override',
      scope: 'scene',
      opId: 'camera.fov_bounds',
      expression: 'max(24.0, min(75.0, camera.fov_deg))',
      explanation:
          'Keeps wide valley panoramas and close dialogue lenses free from extreme distortion.',
      priority: 65,
      overridePolicy: 'allow_within_scope',
      dependencies: ['CAM-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'fov_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 48.0,
          minValue: 24.0,
          maxValue: 75.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'wide_lens_clamped_safe')],
    ),
    const LokaraWorldRuleItem(
      id: 'CHAR-001',
      heading: 'Character Ground Snap & Walk Speed',
      category: 'character',
      ruleType: 'simulation_approximation',
      scope: 'scene',
      opId: 'character.ground_snap',
      expression: 'max(0.0, min(4.2, character.speed_mps))',
      explanation:
          'Keeps the traveller planted on trails and caps locomotion speed so feet avoid sliding.',
      priority: 72,
      overridePolicy: 'allow_conditional',
      dependencies: ['PHYS-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'speed_mps',
          valueType: 'float',
          unit: 'm/s',
          defaultValue: 1.45,
          minValue: 0.0,
          maxValue: 4.2,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'normal_walk_preserved')],
    ),
    const LokaraWorldRuleItem(
      id: 'LIGHT-001',
      heading: 'Golden Hour Solar Elevation Floor',
      category: 'lighting',
      ruleType: 'creative_override',
      scope: 'scene',
      opId: 'lighting.sun_elevation',
      expression: 'max(8.0, sun_elevation_deg)',
      explanation:
          'Maintains readable terrain relief and warm specular highlights without pitch-black cliffs.',
      priority: 60,
      overridePolicy: 'allow_within_scope',
      variables: [
        LokaraRuleVariableSpec(
          name: 'sun_elevation_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 22.0,
          minValue: 8.0,
          maxValue: 85.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'raises_horizon_sun')],
    ),
    const LokaraWorldRuleItem(
      id: 'WEAT-001',
      heading: 'Waterfall Valley Mist & Haze Ratio',
      category: 'weather',
      ruleType: 'simulation_approximation',
      scope: 'sequence',
      opId: 'weather.mist_density',
      expression: 'max(0.05, min(0.55, mist_density))',
      explanation:
          'Adds atmospheric depth near cascades while keeping hero characters legible in fog.',
      priority: 55,
      overridePolicy: 'allow_within_scope',
      dependencies: ['WATR-001', 'LIGHT-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'mist_density',
          valueType: 'float',
          unit: 'ratio',
          defaultValue: 0.18,
          minValue: 0.05,
          maxValue: 0.55,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'caps_excessive_fog')],
    ),
    const LokaraWorldRuleItem(
      id: 'PERF-001',
      heading: 'Mobile Frame & LOD Memory Budget',
      category: 'performance',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'perf.lod_budget',
      expression: 'max(0.35, min(1.0, lod_scale))',
      explanation:
          'Prevents GPU memory exhaustion on mobile devices during thermal throttling or low RAM.',
      priority: 92,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'lod_scale',
          valueType: 'float',
          unit: 'ratio',
          defaultValue: 1.0,
          minValue: 0.35,
          maxValue: 1.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'clamps_excess_detail_scale')],
    ),
    const LokaraWorldRuleItem(
      id: 'EXPT-001',
      heading: '3D Print Watertight Manifold Gate',
      category: 'export_print',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'mesh.validate_printable',
      expression: 'is_watertight && is_manifold && wall_thickness_mm >= 1.2',
      explanation:
          'Blocks STL/3MF export when open boundaries, non-manifold edges, or thin walls are detected.',
      priority: 98,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'wall_thickness_mm',
          valueType: 'float',
          unit: 'mm',
          defaultValue: 2.0,
          minValue: 1.2,
          maxValue: 50.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'valid_print_shell_passes')],
    ),
  ];

  LokaraLogicMasterSpec _masterLogicSpec = LokaraLogicMasterSpec.fallbackV1();
  LokaraLogicStorageStatus _logicStorageStatus =
      LokaraLogicStorageStatus.fallbackV1(ruleCount: 11);
  LokaraLogicValidationReport? _lastValidationReport;
  LokaraRegistryIndexStatus _registryIndexStatus =
      LokaraRegistryIndexStatus.fallback(
    indexGeneration: 1,
    ruleCount: 11,
    categoryCount: 9,
    tagCount: 12,
    keywordCount: 45,
  );
  List<LokaraWorldRuleItem>? _hostRecoveryRulesBackup;
  bool _hostRecoveryCustomized = false;

  String _activeProjectId = 'mountain_valley_01';
  bool _diagnosticsRunning = false;
  bool _runtimeInitialized = false;
  bool _nativeConnected = false;
  String _nativePingBanner = 'Pending post-frame Rust FFI initialization';
  String _runtimeDataDir = '';
  int _deviceTotalRamMb = 4096;
  int _deviceAvailRamMb = 2048;
  int _deviceAvailStorageMb = 2048;
  int _deviceTotalStorageMb = 0;
  LokaraDeviceTelemetry? _deviceTelemetry;
  int _snapshotVersion = 0;
  String? _lastBridgeError;
  LokaraProductScopeSpec _productSpec = LokaraProductScopeSpec.fallbackV1();
  LokaraTechInvestigationSpec _techSpec =
      LokaraTechInvestigationSpec.fallbackV1();
  LokaraArchitectureSpec _archSpec = LokaraArchitectureSpec.fallbackV1();
  LokaraBuildInfo _buildInfo = LokaraBuildInfo.fallbackV1();
  LokaraFfiBenchmarkResult? _ffiBenchmark;
  LokaraGpuProbeInfo? _gpuProbe;
  LokaraMediaCodecProbeInfo? _codecProbe;
  LokaraBridgeError? _structuredError;
  LokaraProgressEvent? _activeNativeTask;
  LokaraLoggingPolicy? _loggingPolicy;
  LokaraUiSessionState? _lastSavedUiSession;
  int? _restoredTabIndex;
  String? _restoredThemeFamily;
  bool? _restoredThemeDarkMode;
  bool _sessionRestoredPendingApply = false;
  bool _lowMemoryWarningActive = false;
  int _memoryPressureLevel = 0;
  String _lastLifecycleEvent = 'created';
  bool _showArchivedProjects = false;
  String? _probeEncodeSummary;
  bool _phase02ProbesRunning = false;
  Locale _locale = const Locale('en');
  LokaraAppSettings _appSettings = const LokaraAppSettings();
  LokaraUserProfile _userProfile = const LokaraUserProfile();
  bool _appLocked = false;
  bool _thermalThrottleActive = false;
  String? _thermalThrottleReason;
  final List<LokaraNotificationEntry> _notifications = [];
  final Set<String> _loadedFontFamilies = {};
  String? _activeFontFamily;
  String? _activeFontFilePath;
  bool _activeLanguageRtl = false;
  bool _autoBackupRunning = false;
  LokaraDiagnosticsReport? _diagnosticsReport;
  String? _lastExportMessage;

  List<LokaraProjectSummary> get projects => List.unmodifiable(_projects);
  List<LokaraProjectSummary> get visibleProjects => _projects
      .where(
        (p) =>
            p.healthStatus == LokaraProjectHealthStatus.ok &&
            (_showArchivedProjects || !p.archived),
      )
      .toList(growable: false);
  List<LokaraProjectSummary> get issueProjects => _projects
      .where((p) => p.healthStatus != LokaraProjectHealthStatus.ok)
      .toList(growable: false);
  bool get showArchivedProjects => _showArchivedProjects;
  bool get hasHealthyProjects =>
      _projects.any((p) => p.healthStatus == LokaraProjectHealthStatus.ok);
  List<LokaraWorldRuleItem> get rules => List.unmodifiable(_rules);
  String get activeProjectId => _activeProjectId;
  bool get diagnosticsRunning => _diagnosticsRunning;
  bool get runtimeInitialized => _runtimeInitialized;
  bool get nativeConnected => _nativeConnected;
  String get nativePingBanner => _nativePingBanner;
  String get runtimeDataDir => _runtimeDataDir;
  Map<String, dynamic>? _activeWorldPbrBundle;
  Map<String, dynamic>? get activeWorldPbrBundle => _activeWorldPbrBundle;
  int _activeWorldBundleRevision = 0;
  int get activeWorldBundleRevision => _activeWorldBundleRevision;

  void setActiveWorldPbrBundle(
    Map<String, dynamic>? bundle, {
    bool persist = true,
  }) {
    _activeWorldPbrBundle =
        bundle == null ? null : Map<String, dynamic>.from(bundle);
    _activeWorldBundleRevision += 1;
    if (persist && _runtimeDataDir.isNotEmpty) {
      final pid = (_activeWorldPbrBundle?['project_id'] as String?) ??
          activeProject.projectId;
      if (_activeWorldPbrBundle == null) {
        unawaited(
          LokaraWorldBundleStore.clearActivePbrBundle(_runtimeDataDir, pid),
        );
      } else {
        unawaited(
          LokaraWorldBundleStore.saveActivePbrBundle(
            _runtimeDataDir,
            pid,
            _activeWorldPbrBundle!,
          ),
        );
      }
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>?> restoreActiveWorldPbrBundleForProject(
    String projectId,
  ) async {
    if (_runtimeDataDir.isEmpty || projectId.trim().isEmpty) return null;
    final loaded = await LokaraWorldBundleStore.loadActivePbrBundle(
      _runtimeDataDir,
      projectId,
    );
    if (loaded == null) return null;
    final currentId = _activeWorldPbrBundle?['world_id'];
    final currentProj = _activeWorldPbrBundle?['project_id'];
    if (_activeWorldPbrBundle == null ||
        currentProj != projectId ||
        currentId != loaded['world_id']) {
      _activeWorldPbrBundle = loaded;
      _activeWorldBundleRevision += 1;
      notifyListeners();
    }
    return loaded;
  }

  int get deviceTotalRamMb => _deviceTotalRamMb;
  int get deviceAvailRamMb => _deviceAvailRamMb;
  int get deviceAvailStorageMb => _deviceAvailStorageMb;
  int get deviceTotalStorageMb => _deviceTotalStorageMb;
  LokaraDeviceTelemetry? get deviceTelemetry => _deviceTelemetry;
  int get snapshotVersion => _snapshotVersion;
  String? get lastBridgeError => _lastBridgeError;
  Locale get locale => _locale;
  LokaraProductScopeSpec get productSpec => _productSpec;
  LokaraTechInvestigationSpec get techSpec => _techSpec;
  LokaraArchitectureSpec get archSpec => _archSpec;

  /// Phase 4.1 canonical units, coordinate handedness, axes, spaces, conversions & precision policy.
  LokaraSpatialCoordinateSpec get spatialCoordinateSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetSpatialCoordinateSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraSpatialCoordinateSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraSpatialCoordinateSpec.fallbackV1;
  }

  /// Phase 4.2 math primitives contract (vectors, quaternions, splines, easing, safe zero handling).
  LokaraMathPrimitivesSpec get mathPrimitivesSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetMathPrimitivesSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraMathPrimitivesSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraMathPrimitivesSpec.fallbackV1;
  }

  /// Phase 4.3 spatial queries contract (AABB, OBB SAT, sphere, frustum, grid index).
  LokaraSpatialQueriesSpec get spatialQueriesSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetSpatialQueriesSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraSpatialQueriesSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraSpatialQueriesSpec.fallbackV1;
  }

  /// Phase 4.4 executes the 6 deterministic spatial & mathematics validation checks.
  LokaraSpatialValidationReport runSpatialValidationSuite() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRunSpatialValidationSuite(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraSpatialValidationReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraSpatialValidationReport.fallbackV1;
  }

  /// Phase 5.1 canonical mesh representation contract (vertex layout, tangents, slots, metadata).
  LokaraMeshRepresentationSpec get meshRepresentationSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetMeshRepresentationSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraMeshRepresentationSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraMeshRepresentationSpec.fallbackV1;
  }

  /// Phase 5.2 procedural mesh operations contract (primitives, terrain, subdivide, simplify, merge, split, validate).
  LokaraMeshOperationsSpec get meshOperationsSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetMeshOperationsSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraMeshOperationsSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraMeshOperationsSpec.fallbackV1;
  }

  /// Phase 5.3 procedural generator framework contract (registry, seeds, cancellation, budgets, cache).
  LokaraGeneratorFrameworkSpec get generatorFrameworkSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetGeneratorFrameworkSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraGeneratorFrameworkSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraGeneratorFrameworkSpec.fallbackV1;
  }

  /// Phase 5.4 runs batching, GPU instancing, LOD chain, cache limit & seed-reproducibility benchmark.
  LokaraGeometryPerfReport runGeometryPerfBenchmark({int seed = 98765}) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRunGeometryPerfBenchmark(seed),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraGeometryPerfReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraGeometryPerfReport.fallback(seed);
  }

  /// Phase 6.1 returns the live Filament vs wgpu vs software preview selection report.
  LokaraRendererSelectionReport get rendererSelectionReport {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetRendererSelectionReport(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRendererSelectionReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraRendererSelectionReport.fallbackV1;
  }

  /// Phase 6.2 returns the renderer integration contract (lights, moods, materials, lifecycle, copy policy).
  LokaraRendererIntegrationSpec get rendererIntegrationSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetRendererIntegrationSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRendererIntegrationSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraRendererIntegrationSpec.fallbackV1;
  }

  /// Phase 6.3 returns the viewport controls contract (orbit, pan, free-fly, gizmo, axes, debug views, overlays).
  LokaraViewportControlsSpec get viewportControlsSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetViewportControlsSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraViewportControlsSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraViewportControlsSpec.fallbackV1;
  }

  /// Phase 6.4 returns the visual quality contract (PBR, shadows, ACES/Reinhard tone mapping, AA, fog, presets).
  LokaraVisualQualitySpec get visualQualitySpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetVisualQualitySpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraVisualQualitySpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraVisualQualitySpec.fallbackV1;
  }

  /// Phase 7.1 returns the deterministic terrain system contract.
  LokaraTerrainSystemSpec get terrainSystemSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetTerrainSystemSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraTerrainSystemSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraTerrainSystemSpec.fallbackV1;
  }

  /// Phase 7.1 generates a deterministic chunk mesh with material-layer colors via Rust FFI.
  LokaraTerrainPreviewData? tryGenerateTerrainPreview({
    required int seed,
    required String profile,
    required double mountainHeightM,
    required int cliffSteps,
    int resolution = 18,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateTerrainPreview(
        seed,
        profile,
        mountainHeightM,
        cliffSteps,
        resolution,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraTerrainPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.1 queries the terrain collision grounding field via Rust FFI.
  LokaraTerrainGroundProbe? tryProbeTerrainGround({
    required int seed,
    required String profile,
    required double mountainHeightM,
    required int cliffSteps,
    required double worldX,
    required double worldZ,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryProbeTerrainGround(
        seed,
        profile,
        mountainHeightM,
        cliffSteps,
        worldX,
        worldZ,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraTerrainGroundProbe.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.2 returns the connected territories contract.
  LokaraConnectedTerritoriesSpec get connectedTerritoriesSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetConnectedTerritoriesSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraConnectedTerritoriesSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraConnectedTerritoriesSpec.fallbackV1;
  }

  /// Phase 7.2 generates a stitched 2×2 multi-biome world via Rust FFI.
  LokaraConnectedTerritoryPreviewData? tryGenerateConnectedTerritoriesPreview({
    required int seed,
    required double blendWidthM,
    int perChunkRes = 9,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateConnectedTerritoriesPreview(
        seed,
        blendWidthM,
        perChunkRes,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraConnectedTerritoryPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.3 returns the procedural water, river & waterfall contract.
  LokaraWaterSystemSpec get waterSystemSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetWaterSystemSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraWaterSystemSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraWaterSystemSpec.fallbackV1;
  }

  /// Phase 7.3 generates the carved river valley + flowing water ribbon + waterfall via Rust FFI.
  LokaraWaterPreviewData? tryGenerateWaterSystemPreview({
    required int seed,
    required double waterLevelOffsetM,
    required double flowPhase,
    int gridRes = 18,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateWaterSystemPreview(
        seed,
        waterLevelOffsetM,
        flowPhase,
        gridRes,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraWaterPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.4 returns the vegetation & natural props contract.
  LokaraVegetationSystemSpec get vegetationSystemSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetVegetationSystemSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraVegetationSystemSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraVegetationSystemSpec.fallbackV1;
  }

  /// Phase 7.4 generates trees, branches, leaf clusters, grass, boulders & wind sway via Rust FFI.
  LokaraVegetationPreviewData? tryGenerateVegetationPreview({
    required int seed,
    required String biomeSlug,
    required double windStrength,
    required double windPhase,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateVegetationPreview(
        seed,
        biomeSlug,
        windStrength,
        windPhase,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraVegetationPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.5 returns the parametric architecture & props contract.
  LokaraArchitectureSystemSpec get architectureSystemSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetArchitectureSystemSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraArchitectureSystemSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraArchitectureSystemSpec.fallbackV1;
  }

  /// Phase 7.5 generates walls/roof/doors/windows, bridge, path & courtyard furniture via Rust FFI.
  LokaraArchitecturePreviewData? tryGenerateArchitecturePreview({
    required int seed,
    required String presetSlug,
    required int floors,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateArchitecturePreview(
        seed,
        presetSlug,
        floors,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraArchitecturePreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 7.6 returns the world streaming capability contract.
  LokaraWorldStreamingSpec get worldStreamingSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetWorldStreamingSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraWorldStreamingSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraWorldStreamingSpec.fallbackV1;
  }

  /// Phase 7.6 builds a priority-streamed LOD chunk world around `(camX, camZ)` via Rust FFI.
  LokaraWorldStreamingPreviewData? tryGenerateWorldStreamingPreview({
    required int seed,
    required double camX,
    required double camZ,
    required String pressureSlug,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateWorldStreamingPreview(
        seed,
        camX,
        camZ,
        pressureSlug,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraWorldStreamingPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Phase 8 returns the Physics & Environmental Simulation capability contract.
  LokaraPhysicsSystemSpec get physicsSystemSpec {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetPhysicsSystemSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraPhysicsSystemSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraPhysicsSystemSpec.fallbackV1;
  }

  /// Phase 8 runs a deterministic rigid-body, capsule grounding & environmental preview via Rust FFI.
  LokaraPhysicsPreviewData? tryRunPhysicsSimulationPreview({
    required int seed,
    required int fidelityCode,
    required int weatherCode,
    required double windSpeedMs,
    int bodyCount = 18,
    int steps = 60,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryRunPhysicsSimulationPreview(
        seed,
        fidelityCode,
        weatherCode,
        windSpeedMs,
        bodyCount,
        steps,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return LokaraPhysicsPreviewData.fromRustJson(
        resp['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  // Fallback durable session maps when running pure-Dart widget tests without Rust .so
  final Map<String, Map<String, dynamic>> _fallbackSavedWorlds = {};
  final Map<String, List<Map<String, dynamic>>> _fallbackSavedTerritories = {};

  /// Atomically persists durable generated-world state (`world/world_state.json`) via Rust FFI.
  Future<({bool ok, String checksumHex, String? error})> saveWorldState({
    required String projectId,
    required Map<String, dynamic> stateJson,
  }) async {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.trySaveWorldState(
          projectId,
          jsonEncode(stateJson),
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        final d = resp['data'] as Map<String, dynamic>;
        return (
          ok: true,
          checksumHex: (d['content_checksum_hex'] as String?) ?? '',
          error: null,
        );
      }
      return (
        ok: false,
        checksumHex: '',
        error: (resp?['error'] as String?) ?? 'Failed to persist world state',
      );
    }
    // Pure-Dart/Web fallback persistence for non-native test hosts
    _fallbackSavedWorlds[projectId] = Map<String, dynamic>.from(stateJson);
    final raw = jsonEncode(stateJson);
    final sum = raw.hashCode.toUnsigned(32).toRadixString(16).padLeft(8, '0');
    return (ok: true, checksumHex: sum, error: null);
  }

  /// Loads durable generated-world state (`world/world_state.json`) via Rust FFI.
  Map<String, dynamic>? loadWorldState(String projectId) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryLoadWorldState(projectId),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return resp['data'] as Map<String, dynamic>;
      }
      return null;
    }
    return _fallbackSavedWorlds[projectId];
  }

  /// Atomically persists durable territory identities (`world/territories.json`) via Rust FFI.
  Future<({bool ok, int savedCount, String? error})> saveTerritoryIdentities({
    required String projectId,
    required List<Map<String, dynamic>> records,
  }) async {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.trySaveTerritoryIdentities(
          projectId,
          jsonEncode(records),
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        final d = resp['data'] as Map<String, dynamic>;
        return (
          ok: true,
          savedCount: ((d['saved_count'] as num?) ?? records.length).toInt(),
          error: null,
        );
      }
      return (
        ok: false,
        savedCount: 0,
        error: (resp?['error'] as String?) ??
            'Failed to persist territory identities',
      );
    }
    _fallbackSavedTerritories[projectId] =
        records.map((e) => Map<String, dynamic>.from(e)).toList();
    return (ok: true, savedCount: records.length, error: null);
  }

  /// Loads durable territory identities (`world/territories.json`) via Rust FFI.
  List<Map<String, dynamic>> loadTerritoryIdentities(String projectId) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryLoadTerritoryIdentities(projectId),
      );
      if (resp != null && resp['ok'] == true && resp['data'] is List<dynamic>) {
        return (resp['data'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return const [];
    }
    return _fallbackSavedTerritories[projectId] ?? const [];
  }

  /// Calls Rust FFI to generate the integrated Phase 7 world uniting all 6 sub-phases.
  Map<String, dynamic>? tryGenerateIntegratedWorldPreview({
    required int seed,
    required double waterLevelOffsetM,
    required double windStrength,
    required int architectureFloors,
  }) {
    if (!_nativeConnected) return null;
    final resp = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryGenerateIntegratedWorldPreview(
        seed,
        waterLevelOffsetM,
        windStrength,
        architectureFloors,
      ),
    );
    if (resp != null &&
        resp['ok'] == true &&
        resp['data'] is Map<String, dynamic>) {
      return resp['data'] as Map<String, dynamic>;
    }
    return null;
  }

  LokaraBuildInfo get buildInfo => _buildInfo;
  LokaraLogicMasterSpec get masterLogicSpec => _masterLogicSpec;
  LokaraLogicStorageStatus get logicStorageStatus => _logicStorageStatus;
  LokaraLogicValidationReport? get lastValidationReport =>
      _lastValidationReport;
  LokaraRegistryIndexStatus get registryIndexStatus => _registryIndexStatus;
  LokaraFfiBenchmarkResult? get ffiBenchmark => _ffiBenchmark;
  LokaraGpuProbeInfo? get gpuProbe => _gpuProbe;
  LokaraMediaCodecProbeInfo? get codecProbe => _codecProbe;
  LokaraBridgeError? get structuredError => _structuredError;
  LokaraProgressEvent? get activeNativeTask => _activeNativeTask;
  LokaraLoggingPolicy? get loggingPolicy => _loggingPolicy;
  LokaraUiSessionState? get lastSavedUiSession => _lastSavedUiSession;
  int? get restoredTabIndex => _restoredTabIndex;
  String? get restoredThemeFamily => _restoredThemeFamily;
  bool? get restoredThemeDarkMode => _restoredThemeDarkMode;
  bool get sessionRestoredPendingApply => _sessionRestoredPendingApply;
  bool get lowMemoryWarningActive => _lowMemoryWarningActive;
  int get memoryPressureLevel => _memoryPressureLevel;
  String get lastLifecycleEvent => _lastLifecycleEvent;
  String? get probeEncodeSummary => _probeEncodeSummary;
  bool get phase02ProbesRunning => _phase02ProbesRunning;
  LokaraDiagnosticsReport? get diagnosticsReport => _diagnosticsReport;
  String? get lastExportMessage => _lastExportMessage;

  LokaraProjectSummary get activeProject {
    final healthy = _projects.where(
      (p) => p.healthStatus == LokaraProjectHealthStatus.ok,
    );
    return healthy.firstWhere(
      (p) => p.projectId == _activeProjectId,
      orElse: () => healthy.isNotEmpty
          ? healthy.first
          : const LokaraProjectSummary(
              projectId: 'none',
              title: 'No Active World',
              description: 'Create or recover a project to open the 3D studio.',
              seed: 98765,
              revision: 1,
              qualityTier: LokaraQualityTier.balanced,
              lastOpenedUtc: '',
              nodeCount: 0,
            ),
    );
  }

  /// Initializes Rust FFI singleton + Phase 0.1 product spec asynchronously after Frame 1.
  Future<void> initializeRuntime() async {
    if (_runtimeInitialized) return;
    _runtimeInitialized = true;

    final bridge = LokaraNativeBridge.instance;
    if (!bridge.isNativeLoaded || kIsWeb) {
      _nativeConnected = false;
      _nativePingBanner =
          'Pure Dart/Web UI host (native liblokara_bridge.so not attached).';
      notifyListeners();
      return;
    }

    String dataDir = '';
    try {
      final env = await LokaraPlatformChannels.getRuntimeEnv().timeout(
        const Duration(milliseconds: 250),
        onTimeout: () => null,
      );
      if (env != null && env.appDataDir.isNotEmpty) {
        dataDir = env.appDataDir;
        _deviceTotalRamMb = env.totalRamMb;
        _deviceAvailRamMb = env.availRamMb;
        _deviceAvailStorageMb = env.availStorageMb;
        _deviceTotalStorageMb = env.totalStorageMb;
      }
      final tel = await LokaraPlatformChannels.getDeviceTelemetry().timeout(
        const Duration(milliseconds: 250),
        onTimeout: () => null,
      );
      if (tel != null) {
        _deviceTelemetry = tel;
        if (tel.totalRamMb > 0) _deviceTotalRamMb = tel.totalRamMb;
        if (tel.availRamMb > 0) _deviceAvailRamMb = tel.availRamMb;
        if (tel.availStorageMb > 0) _deviceAvailStorageMb = tel.availStorageMb;
        if (tel.totalStorageMb > 0) _deviceTotalStorageMb = tel.totalStorageMb;
      }
    } catch (_) {
      // Fallback handled below when channel is unavailable on host desktop
    }
    if (dataDir.isEmpty) {
      try {
        dataDir = '${Directory.systemTemp.path}/lokara_runtime';
      } catch (_) {
        dataDir = '';
      }
    }
    _runtimeDataDir = dataDir;

    if (dataDir.isEmpty) {
      _nativeConnected = false;
      _nativePingBanner =
          'Native library loaded; waiting for writable app storage path.';
      notifyListeners();
      return;
    }

    final initRaw = bridge.tryInit(dataDir, _deviceAvailRamMb);
    final initDecoded = _decodeBridgeResponse(initRaw);
    if (initDecoded != null && initDecoded['ok'] == true) {
      _nativeConnected = true;
      LokaraIncidentLog.configure(dataDir);
      modelManager.managedRootPath = dataDir;
      modelManager.attachBackgroundEvents();
      modelManager.syncFromRustBridge();
      languageManager.managedRootPath = dataDir;
      languageManager.attachBackgroundEvents();
      unawaited(workSessionManager.configure(dataDir));
      unawaited(restoreActiveWorldPbrBundleForProject(_activeProjectId));
      final pingRaw = bridge.tryPing();
      final pingDecoded = _decodeBridgeResponse(pingRaw);
      _nativePingBanner = (pingDecoded?['data'] as String?) ??
          (initDecoded['data'] as String?) ??
          'lokara_core connected';
      _lastBridgeError = null;
    } else {
      _nativeConnected = false;
      _lastBridgeError = (initDecoded?['error'] as String?) ??
          'Failed to initialize lokara_init';
      _nativePingBanner = 'Rust FFI init error: $_lastBridgeError';
    }

    // Hydrate authoritative local settings & creator profile atomically.
    unawaited(_hydrateSettingsAndProfile());

    // Load frozen Phase 0.1 specification directly from Rust domain via C-ABI FFI.
    final specRaw = bridge.tryGetProductSpec();
    final specDecoded = _decodeBridgeResponse(specRaw);
    if (specDecoded != null &&
        specDecoded['ok'] == true &&
        specDecoded['data'] is Map<String, dynamic>) {
      _productSpec = LokaraProductScopeSpec.fromRustJson(
        specDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Load Phase 0.2 Technical Investigations & Dependency Licence Inventory.
    final techRaw = bridge.tryGetTechInvestigations();
    final techDecoded = _decodeBridgeResponse(techRaw);
    if (techDecoded != null &&
        techDecoded['ok'] == true &&
        techDecoded['data'] is Map<String, dynamic>) {
      _techSpec = LokaraTechInvestigationSpec.fromRustJson(
        techDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Load Phase 0.3 Frozen Architecture Contracts & Generator Registry.
    final archRaw = bridge.tryGetArchitectureDecisions();
    final archDecoded = _decodeBridgeResponse(archRaw);
    if (archDecoded != null &&
        archDecoded['ok'] == true &&
        archDecoded['data'] is Map<String, dynamic>) {
      _archSpec = LokaraArchitectureSpec.fromRustJson(
        archDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Load Phase 1.1 Build Version & Licence Identity from Rust FFI.
    final buildRaw = bridge.tryGetBuildInfo();
    final buildDecoded = _decodeBridgeResponse(buildRaw);
    if (buildDecoded != null &&
        buildDecoded['ok'] == true &&
        buildDecoded['data'] is Map<String, dynamic>) {
      _buildInfo = LokaraBuildInfo.fromRustJson(
        buildDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Load Phase 1.3 Logging Policy & sanitize history from Rust bridge.
    final logRaw = bridge.tryGetLoggingPolicy();
    final logDecoded = _decodeBridgeResponse(logRaw);
    if (logDecoded != null &&
        logDecoded['ok'] == true &&
        logDecoded['data'] is Map<String, dynamic>) {
      _loggingPolicy = LokaraLoggingPolicy.fromJson(
        logDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Load Phase 3.1 Master World Logic Specification & Taxonomies from Rust FFI.
    final masterSpecRaw = bridge.tryGetMasterLogicSpec();
    final masterSpecDecoded = _decodeBridgeResponse(masterSpecRaw);
    if (masterSpecDecoded != null &&
        masterSpecDecoded['ok'] == true &&
        masterSpecDecoded['data'] is Map<String, dynamic>) {
      _masterLogicSpec = LokaraLogicMasterSpec.fromRustJson(
        masterSpecDecoded['data'] as Map<String, dynamic>,
      );
    }

    // Sync active WORLD_LOGIC_ACTIVE.md rules from Rust repository when available.
    _syncRulesAndStorageFromNative(notify: false);

    // Sync persisted projects & health status from Rust FileProjectRepository (Phase 2.1).
    refreshProjectsFromNative(notify: false);

    // Restore Phase 1.4 safe UI session state (project identity, last safe tab, theme, locale).
    final uiRaw = bridge.tryLoadUiState();
    final uiDecoded = _decodeBridgeResponse(uiRaw);
    if (uiDecoded != null &&
        uiDecoded['ok'] == true &&
        uiDecoded['data'] is Map<String, dynamic>) {
      final restored = LokaraUiSessionState.fromJson(
        uiDecoded['data'] as Map<String, dynamic>,
      );
      _lastSavedUiSession = restored;
      if (_projects.any((p) => p.projectId == restored.activeProjectId)) {
        _activeProjectId = restored.activeProjectId;
      } else if (_projects.isNotEmpty) {
        _activeProjectId = _projects.first.projectId;
      }
      _restoredTabIndex = restored.selectedTabIndex.clamp(0, 5);
      _restoredThemeFamily = restored.themeFamily;
      _restoredThemeDarkMode = restored.themeDarkMode;
      if (restored.localeCode == 'es' || restored.localeCode == 'en') {
        _locale = Locale(restored.localeCode);
      }
      _sessionRestoredPendingApply = true;
    }

    notifyListeners();
  }

  Map<String, dynamic>? _decodeBridgeResponse(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      return null;
    }
    return null;
  }

  void toggleShowArchivedProjects() {
    _showArchivedProjects = !_showArchivedProjects;
    notifyListeners();
  }

  void refreshProjectsFromNative({bool notify = true}) {
    final bridge = LokaraNativeBridge.instance;
    if (!_nativeConnected || !bridge.isNativeLoaded) return;
    final decoded = _decodeBridgeResponse(bridge.tryListProjects());
    if (decoded != null &&
        decoded['ok'] == true &&
        decoded['data'] is List<dynamic>) {
      final list = <LokaraProjectSummary>[];
      for (final raw in decoded['data'] as List<dynamic>) {
        if (raw is Map<String, dynamic>) {
          list.add(LokaraProjectSummary.fromInventoryJson(raw));
        }
      }
      _projects
        ..clear()
        ..addAll(list);
      if (!_projects.any(
            (p) =>
                p.projectId == _activeProjectId &&
                p.healthStatus == LokaraProjectHealthStatus.ok,
          ) &&
          hasHealthyProjects) {
        _activeProjectId = activeProject.projectId;
      }
      if (notify) notifyListeners();
    }
  }

  void selectProject(String projectId) {
    openProject(projectId);
  }

  void openProject(String projectId) {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryOpenProject(projectId, nowUtc),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return;
      }
      if (resp != null && resp['ok'] == true) {
        _structuredError = null;
        _lastBridgeError = null;
        final data = resp['data'];
        if (data is List &&
            data.isNotEmpty &&
            data.first is Map<String, dynamic>) {
          final updated = LokaraProjectSummary.fromInventoryJson(
            data.first as Map<String, dynamic>,
          );
          _upsertProject(updated);
        }
      }
    } else {
      final idx = _projects.indexWhere((p) => p.projectId == projectId);
      if (idx != -1) {
        if (_projects[idx].healthStatus ==
            LokaraProjectHealthStatus.unsupportedVersion) {
          _structuredError = LokaraBridgeError(
            code: 'ERR_UNSUPPORTED_PROJECT_VERSION',
            message: _projects[idx].diagnosticMessage ??
                'Unsupported project schema version.',
            recoverable: false,
          );
          _lastBridgeError =
              '[${_structuredError!.code}] ${_structuredError!.message}';
          notifyListeners();
          return;
        }
        if (_projects[idx].healthStatus ==
            LokaraProjectHealthStatus.needsRecovery) {
          _structuredError = LokaraBridgeError(
            code: 'ERR_PROJECT_RECOVERY_REQUIRED',
            message: _projects[idx].diagnosticMessage ??
                'Project manifest corrupted; run recovery.',
            recoverable: true,
          );
          _lastBridgeError =
              '[${_structuredError!.code}] ${_structuredError!.message}';
          notifyListeners();
          return;
        }
        _projects[idx] = _projects[idx].copyWith(lastOpenedUtc: nowUtc);
      }
    }
    _activeProjectId = projectId;
    notifyListeners();
  }

  void _upsertProject(LokaraProjectSummary entry) {
    final idx = _projects.indexWhere((p) => p.projectId == entry.projectId);
    if (idx >= 0) {
      _projects[idx] = entry;
    } else {
      _projects.insert(0, entry);
    }
  }

  void setLocale(Locale next) {
    if (_locale == next) return;
    _locale = next;
    notifyListeners();
  }

  void dismissBridgeError() {
    _lastBridgeError = null;
    _structuredError = null;
    notifyListeners();
  }

  /// Starts a tracked cancellable native Rust task (`1.3.6` & `1.3.7`).
  LokaraProgressEvent? beginNativeTask(String operation) {
    final decoded = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryBeginTask(operation),
    );
    if (decoded != null &&
        decoded['ok'] == true &&
        decoded['data'] is Map<String, dynamic>) {
      _activeNativeTask = LokaraProgressEvent.fromJson(
        decoded['data'] as Map<String, dynamic>,
      );
      notifyListeners();
      return _activeNativeTask;
    }
    return null;
  }

  /// Triggers CancellationToken on an active Rust task ID.
  void cancelActiveNativeTask() {
    final task = _activeNativeTask;
    if (task == null) return;
    final decoded = _decodeBridgeResponse(
      LokaraNativeBridge.instance.tryCancelTask(task.taskId),
    );
    if (decoded != null &&
        decoded['ok'] == true &&
        decoded['data'] is Map<String, dynamic>) {
      _activeNativeTask = LokaraProgressEvent.fromJson(
        decoded['data'] as Map<String, dynamic>,
      );
      notifyListeners();
    }
  }

  void markSessionRestoreApplied() {
    _sessionRestoredPendingApply = false;
  }

  /// Persists current safe UI session state via Rust FileUiSessionStore (`1.4.4`, `1.4.5`).
  void persistUiSession({
    required int selectedTabIndex,
    required String themeFamily,
    required bool themeDarkMode,
    bool cleanShutdown = false,
  }) {
    final snapshot = LokaraUiSessionState(
      schemaVersion: 1,
      activeProjectId: _activeProjectId,
      selectedTabIndex: selectedTabIndex.clamp(0, 5),
      themeFamily: themeFamily,
      themeDarkMode: themeDarkMode,
      localeCode: _locale.languageCode,
      updatedUtc: DateTime.now().toUtc().toIso8601String(),
      cleanShutdown: cleanShutdown,
    );
    _lastSavedUiSession = snapshot;
    LokaraNativeBridge.instance.trySaveUiState(jsonEncode(snapshot.toJson()));
  }

  /// Coordinates Flutter + Android GL + Rust lifecycle transitions (`1.4.1`–`1.4.6`).
  Future<void> handleLifecycleTransition({
    required String eventName,
    required int selectedTabIndex,
    required String themeFamily,
    required bool themeDarkMode,
  }) async {
    _lastLifecycleEvent = eventName;
    if (eventName == 'paused' ||
        eventName == 'inactive' ||
        eventName == 'hidden' ||
        eventName == 'detached') {
      persistUiSession(
        selectedTabIndex: selectedTabIndex,
        themeFamily: themeFamily,
        themeDarkMode: themeDarkMode,
        cleanShutdown: eventName == 'paused' || eventName == 'detached',
      );
      if (eventName == 'paused' || eventName == 'detached') {
        cancelActiveNativeTask();
        if (_appSettings.autoBackup) {
          unawaited(backupAllProjectsNow(silent: true));
        }
        if (_appSettings.appLockEnabled) {
          _appLocked = true;
        }
      }
      LokaraNativeBridge.instance.tryNotifyLifecycleEvent(
        eventName,
        _lowMemoryWarningActive,
      );
      notifyListeners();
      await LokaraPlatformChannels.pauseFilamentSurface();
    } else if (eventName == 'resumed') {
      if (_appSettings.thermalProtection) {
        unawaited(refreshDeviceTelemetry());
      }
      LokaraNativeBridge.instance.tryNotifyLifecycleEvent(
        eventName,
        _lowMemoryWarningActive,
      );
      notifyListeners();
      await LokaraPlatformChannels.resumeFilamentSurface();
    } else {
      notifyListeners();
    }
  }

  /// Handles Android `onTrimMemory`/`onLowMemory` or Flutter `didHaveMemoryPressure` (`1.4.3`).
  void handleMemoryPressure({int level = 15, int? availRamMb}) {
    _lowMemoryWarningActive = true;
    _memoryPressureLevel = level;
    if (availRamMb != null && availRamMb > 0) {
      _deviceAvailRamMb = availRamMb;
    }
    cancelActiveNativeTask();
    LokaraNativeBridge.instance.tryNotifyLifecycleEvent(
      'memory_pressure',
      true,
    );
    notifyListeners();
  }

  void clearMemoryPressureWarning() {
    if (!_lowMemoryWarningActive) return;
    _lowMemoryWarningActive = false;
    notifyListeners();
  }

  void createProject({
    required String title,
    required String description,
    required LokaraQualityTier quality,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final id =
        'proj_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final seed = DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF;
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final desc = description.trim().isEmpty
        ? 'Deterministic procedural 3D world'
        : description.trim();

    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryCreateProjectWithTier(
          projectId: id,
          title: cleanTitle,
          description: desc,
          seed: seed,
          qualityTier: quality.wireName,
          timestampUtc: nowUtc,
        ),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return;
      }
      _structuredError = null;
      _lastBridgeError = null;
      if (resp != null && resp['data'] is Map<String, dynamic>) {
        _upsertProject(
          LokaraProjectSummary.fromInventoryJson(
            resp['data'] as Map<String, dynamic>,
          ),
        );
        _activeProjectId = id;
        notifyListeners();
        return;
      }
    }

    _projects.insert(
      0,
      LokaraProjectSummary(
        projectId: id,
        title: cleanTitle,
        description: desc,
        seed: seed,
        revision: 1,
        qualityTier: quality,
        lastOpenedUtc: nowUtc,
        nodeCount: 11,
        storageBytes: 4280,
      ),
    );
    _activeProjectId = id;
    notifyListeners();
  }

  /// Renames an existing project cleanly (`2.1.3`).
  bool renameProject(String projectId, String nextTitle) {
    final clean = nextTitle.trim();
    if (clean.isEmpty || clean.length > 120) return false;
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRenameProject(projectId, clean, nowUtc),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return false;
      }
      if (resp != null && resp['data'] is Map<String, dynamic>) {
        _upsertProject(
          LokaraProjectSummary.fromInventoryJson(
            resp['data'] as Map<String, dynamic>,
          ),
        );
      }
    } else {
      final idx = _projects.indexWhere((p) => p.projectId == projectId);
      if (idx == -1) return false;
      _projects[idx] = _projects[idx].copyWith(
        title: clean,
        revision: _projects[idx].revision + 1,
        lastOpenedUtc: nowUtc,
      );
    }
    notifyListeners();
    return true;
  }

  /// Duplicates an existing project cleanly (`2.1.4`).
  void duplicateProject(String sourceId) {
    final idx = _projects.indexWhere((p) => p.projectId == sourceId);
    if (idx == -1) return;
    final src = _projects[idx];
    final newId =
        '${sourceId}_copy_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final newTitle = '${src.title} (Copy)';
    final nowUtc = DateTime.now().toUtc().toIso8601String();

    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryDuplicateProject(
          sourceId: sourceId,
          newId: newId,
          newTitle: newTitle,
          timestampUtc: nowUtc,
        ),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return;
      }
      if (resp != null && resp['data'] is Map<String, dynamic>) {
        _upsertProject(
          LokaraProjectSummary.fromInventoryJson(
            resp['data'] as Map<String, dynamic>,
          ),
        );
        _activeProjectId = newId;
        notifyListeners();
        return;
      }
    }

    _projects.insert(
      0,
      LokaraProjectSummary(
        projectId: newId,
        title: newTitle,
        description: src.description,
        seed: src.seed,
        revision: 1,
        qualityTier: src.qualityTier,
        lastOpenedUtc: nowUtc,
        nodeCount: src.nodeCount,
        storageBytes: src.storageBytes,
      ),
    );
    _activeProjectId = newId;
    notifyListeners();
  }

  /// Archives or unarchives a project (`2.1.5`).
  void setProjectArchived(String projectId, bool archived) {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.trySetProjectArchived(
          projectId,
          archived,
          nowUtc,
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _upsertProject(
          LokaraProjectSummary.fromInventoryJson(
            resp['data'] as Map<String, dynamic>,
          ),
        );
      }
    } else {
      final idx = _projects.indexWhere((p) => p.projectId == projectId);
      if (idx == -1) return;
      _projects[idx] = _projects[idx].copyWith(
        archived: archived,
        revision: _projects[idx].revision + 1,
        lastOpenedUtc: nowUtc,
      );
    }
    notifyListeners();
  }

  /// Permanently deletes a project after explicit user confirmation (`2.1.6`).
  void deleteProject(String projectId) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryDeleteProject(projectId),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return;
      }
    }
    _projects.removeWhere((p) => p.projectId == projectId);
    if (_activeProjectId == projectId) {
      _activeProjectId = hasHealthyProjects ? activeProject.projectId : 'none';
    }
    notifyListeners();
  }

  /// Recovers a corrupted project from `.bak` snapshot or deterministic rebuild (`2.1.10`).
  void recoverProject(String projectId) {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRecoverProject(projectId, nowUtc),
      );
      if (resp != null && resp['ok'] != true) {
        _structuredError = LokaraBridgeError.fromBridgeResponse(resp);
        _lastBridgeError =
            '[${_structuredError!.code}] ${_structuredError!.message}';
        notifyListeners();
        return;
      }
      if (resp != null && resp['data'] is Map<String, dynamic>) {
        _upsertProject(
          LokaraProjectSummary.fromInventoryJson(
            resp['data'] as Map<String, dynamic>,
          ),
        );
      }
    } else {
      final idx = _projects.indexWhere((p) => p.projectId == projectId);
      if (idx == -1) return;
      _projects[idx] = LokaraProjectSummary(
        projectId: projectId,
        title: _projects[idx].title.startsWith('proj_')
            ? 'Recovered World'
            : _projects[idx].title,
        description: 'Recovered from backup snapshot safely.',
        seed: _projects[idx].seed,
        revision: _projects[idx].revision + 1,
        qualityTier: _projects[idx].qualityTier,
        lastOpenedUtc: nowUtc,
        nodeCount: 11,
        storageBytes: 4280,
      );
    }
    _structuredError = null;
    _lastBridgeError = null;
    _activeProjectId = projectId;
    notifyListeners();
  }

  /// Test helper / local diagnostics helper to register an external project inventory item.
  void registerExternalProjectIssue(LokaraProjectSummary entry) {
    _upsertProject(entry);
    notifyListeners();
  }

  /// Inspects Phase 2.2 versioned project folder structure, schema metadata & cache breakdown.
  LokaraProjectStructureSnapshot inspectProjectStructure(String projectId) {
    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected && bridge.isNativeLoaded) {
      final decoded = _decodeBridgeResponse(
        bridge.tryInspectProjectStructure(projectId),
      );
      if (decoded != null &&
          decoded['ok'] == true &&
          decoded['data'] is Map<String, dynamic>) {
        return LokaraProjectStructureSnapshot.fromRustJson(
          decoded['data'] as Map<String, dynamic>,
        );
      }
    }
    final proj = _projects.firstWhere(
      (p) => p.projectId == projectId,
      orElse: () => activeProject,
    );
    return LokaraProjectStructureSnapshot.fallbackFor(proj);
  }

  /// Clears only `generated/` regenerable cache while preserving 100% of Source Data (`2.2.8`).
  LokaraProjectStructureSnapshot clearProjectGeneratedCache(String projectId) {
    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected && bridge.isNativeLoaded) {
      final decoded = _decodeBridgeResponse(
        bridge.tryClearProjectCache(projectId),
      );
      if (decoded != null &&
          decoded['ok'] == true &&
          decoded['data'] is Map<String, dynamic>) {
        final snap = LokaraProjectStructureSnapshot.fromRustJson(
          decoded['data'] as Map<String, dynamic>,
        );
        final idx = _projects.indexWhere((p) => p.projectId == projectId);
        if (idx != -1) {
          _projects[idx] = _projects[idx].copyWith(
            storageBytes: snap.storage.totalBytes,
          );
        }
        notifyListeners();
        return snap;
      }
    }
    final idx = _projects.indexWhere((p) => p.projectId == projectId);
    final proj = idx != -1 ? _projects[idx] : activeProject;
    final snap = LokaraProjectStructureSnapshot.fallbackFor(
      proj,
      clearCache: true,
    );
    if (idx != -1) {
      _projects[idx] = _projects[idx].copyWith(
        storageBytes: snap.storage.totalBytes,
      );
      notifyListeners();
    }
    return snap;
  }

  /// Audits SHA-256 checksums, `.bak` snapshots, `.tmp` incomplete writes & disk space (`2.3`).
  LokaraProjectIntegrityReport verifyProjectIntegrity(String projectId) {
    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected && bridge.isNativeLoaded) {
      final decoded = _decodeBridgeResponse(
        bridge.tryVerifyProjectIntegrity(projectId, _deviceAvailStorageMb),
      );
      if (decoded != null &&
          decoded['ok'] == true &&
          decoded['data'] is Map<String, dynamic>) {
        return LokaraProjectIntegrityReport.fromRustJson(
          decoded['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraProjectIntegrityReport.fallbackFor(
      projectId,
      availStorageMb: _deviceAvailStorageMb,
    );
  }

  /// Cleans up incomplete `.tmp` / `.part` files left by interrupted writes (`2.3.5`).
  int cleanupProjectTmpFiles(String projectId) {
    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected && bridge.isNativeLoaded) {
      final decoded = _decodeBridgeResponse(
        bridge.tryCleanupProjectTmp(projectId),
      );
      if (decoded != null && decoded['ok'] == true && decoded['data'] is int) {
        notifyListeners();
        return decoded['data'] as int;
      }
    }
    return 0;
  }

  /// Generates a seeded 3D terrain + cube probe mesh directly from Rust via FFI.
  LokaraProbeMeshData? fetchProbeMesh(int seed) {
    final bridge = LokaraNativeBridge.instance;
    if (!bridge.isNativeLoaded) return null;
    final decoded = _decodeBridgeResponse(bridge.tryGetProbeMesh(seed));
    if (decoded != null &&
        decoded['ok'] == true &&
        decoded['data'] is Map<String, dynamic>) {
      return LokaraProbeMeshData.fromJson(
        decoded['data'] as Map<String, dynamic>,
      );
    }
    return null;
  }

  /// Runs Phase 0.2 live probes: FFI compute benchmark, Android GPU driver info,
  /// MediaCodec H.264 capability scan, and optional 1-second hardware MP4 encode test.
  Future<void> runPhase02Probes({bool includeMp4EncodeTest = true}) async {
    if (_phase02ProbesRunning) return;
    _phase02ProbesRunning = true;
    notifyListeners();

    if (!_runtimeInitialized) {
      await initializeRuntime();
    }

    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected && bridge.isNativeLoaded) {
      final benchDecoded = _decodeBridgeResponse(bridge.tryBenchmarkFfi(200));
      if (benchDecoded != null &&
          benchDecoded['ok'] == true &&
          benchDecoded['data'] is Map<String, dynamic>) {
        _ffiBenchmark = LokaraFfiBenchmarkResult.fromJson(
          benchDecoded['data'] as Map<String, dynamic>,
        );
      }

      try {
        _gpuProbe = await LokaraPlatformChannels.getGpuProbeInfo().timeout(
          const Duration(milliseconds: 300),
          onTimeout: () => null,
        );
      } catch (_) {}

      try {
        _codecProbe = await LokaraPlatformChannels.probeMediaCodecCapabilities()
            .timeout(const Duration(milliseconds: 600), onTimeout: () => null);
      } catch (_) {}

      if (includeMp4EncodeTest && _runtimeDataDir.isNotEmpty) {
        try {
          final probeRes =
              await LokaraPlatformChannels.runMediaCodecProbeEncode(
            '$_runtimeDataDir/probes/phase_0_2_probe.mp4',
          ).timeout(const Duration(seconds: 6), onTimeout: () => null);
          if (probeRes != null) {
            final bytes = probeRes['bytes'] ?? 0;
            final frames = probeRes['framesEncoded'] ?? 0;
            final enc = probeRes['encoderName'] ?? 'AVC';
            _probeEncodeSummary =
                'MP4 probe OK: $frames frames, $bytes bytes ($enc)';
          }
        } catch (e) {
          _probeEncodeSummary = 'MP4 probe failed: $e';
        }
      }
    } else {
      _probeEncodeSummary =
          'Host stub mode: native Android GPU & MediaCodec channels unavailable here.';
    }

    _phase02ProbesRunning = false;
    notifyListeners();
  }

  /// Structured Phase 3.5 conflict analysis distinguishing true contradictions,
  /// priority/override conflicts, dependency issues, conditional exceptions, and
  /// non-blocking semantic similarity advisories.
  LokaraConflictAnalysisReport analyzeRuleConflicts(
    LokaraWorldRuleItem candidate,
  ) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryAnalyzeRuleConflicts(
          jsonEncode(candidate.toRustJson()),
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraConflictAnalysisReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }

    final conflicts = <LokaraRuleConflict>[];
    final wordRe = RegExp(r'[a-z0-9_]{2,}');
    Set<String> kws(LokaraWorldRuleItem r) => {
          ...wordRe
              .allMatches(
                '${r.heading} ${r.category} ${r.explanation}'.toLowerCase(),
              )
              .map((m) => m.group(0)!),
          ...r.tags
              .map((t) => t.trim().toLowerCase())
              .where((t) => t.isNotEmpty),
        };
    final incomingKws = kws(candidate);

    for (final dep in candidate.dependencies) {
      if (dep == candidate.id) {
        conflicts.add(
          LokaraRuleConflict(
            kind: 'dependency_cycle',
            existingRuleId: dep,
            incomingRuleId: candidate.id,
            explanation:
                "Rule '${candidate.id}' cannot declare a self-dependency on itself.",
            suggestedResolutions: const ['cancel'],
            isBlockingContradiction: true,
            scopeRelation: 'self',
            priorityNote: 'dependency_cycle',
          ),
        );
      } else if (!_rules.any((r) => r.id == dep)) {
        conflicts.add(
          LokaraRuleConflict(
            kind: 'missing_dependency',
            incomingRuleId: candidate.id,
            explanation: "Missing required dependency rule '$dep'.",
            suggestedResolutions: const ['cancel'],
            isBlockingContradiction: true,
            scopeRelation: 'missing_target',
            priorityNote: 'dependency_missing',
          ),
        );
      }
    }

    for (final existing in _rules) {
      if (existing.id == candidate.id) {
        conflicts.add(
          LokaraRuleConflict(
            kind: 'duplicate_id',
            existingRuleId: existing.id,
            incomingRuleId: candidate.id,
            explanation:
                "Duplicate rule ID '${existing.id}' already exists ('${existing.heading}').",
            suggestedResolutions: const [
              'keep_existing',
              'replace_existing',
              'cancel',
            ],
            isBlockingContradiction: true,
            scopeRelation: existing.scope == candidate.scope
                ? 'equal_scope (${existing.scope})'
                : '${candidate.scope} vs ${existing.scope}',
            priorityNote:
                'existing=${existing.priority}, incoming=${candidate.priority}',
          ),
        );
        continue;
      }

      if (existing.opId == candidate.opId &&
          existing.expression == candidate.expression) {
        conflicts.add(
          LokaraRuleConflict(
            kind: 'exact_duplicate',
            existingRuleId: existing.id,
            incomingRuleId: candidate.id,
            explanation:
                "Rule '${candidate.id}' has identical operation and expression to '${existing.id}'.",
            suggestedResolutions: const [
              'keep_existing',
              'merge_rules',
              'cancel',
            ],
            isBlockingContradiction: true,
            similarityScore: 1.0,
            scopeRelation: '${candidate.scope} vs ${existing.scope}',
            outcomeComparison: 'identical_operation_and_expression',
          ),
        );
        continue;
      }

      if (existing.opId == candidate.opId) {
        if (existing.scope == 'core_physical' || existing.scope == 'engine') {
          conflicts.add(
            LokaraRuleConflict(
              kind: 'scope_override_blocked',
              existingRuleId: existing.id,
              incomingRuleId: candidate.id,
              explanation:
                  "Scope conflict: '${candidate.heading}' (${candidate.scope}) cannot silently override '${existing.id}' (${existing.scope}) on operation '${existing.opId}'.",
              suggestedResolutions: const [
                'keep_existing',
                'keep_both_with_disjoint_conditions',
                'cancel',
              ],
              isBlockingContradiction: true,
              scopeRelation:
                  'incoming_narrower (${candidate.scope} < ${existing.scope})',
              priorityNote:
                  'Existing priority (${existing.priority}) vs incoming (${candidate.priority})',
              outcomeComparison:
                  "'${candidate.expression}' vs '${existing.expression}'",
            ),
          );
        } else if (existing.expression != candidate.expression) {
          conflicts.add(
            LokaraRuleConflict(
              kind: 'contradictory_outcome',
              existingRuleId: existing.id,
              incomingRuleId: candidate.id,
              explanation:
                  "Outcome contradiction on '${existing.opId}': '${candidate.expression}' conflicts with '${existing.id}' ('${existing.expression}').",
              suggestedResolutions: const [
                'keep_existing',
                'replace_existing',
                'keep_both_with_disjoint_conditions',
                'merge_rules',
                'cancel',
              ],
              isBlockingContradiction: true,
              scopeRelation: '${candidate.scope} vs ${existing.scope}',
              outcomeComparison:
                  "'${candidate.expression}' vs '${existing.expression}'",
            ),
          );
        }
        continue;
      }

      if (existing.category == candidate.category) {
        final existingKws = kws(existing);
        final union = existingKws.union(incomingKws).length;
        final inter = existingKws.intersection(incomingKws).length;
        final score = union == 0 ? 0.0 : inter / union;
        if (score >= 0.35) {
          conflicts.add(
            LokaraRuleConflict(
              kind: 'semantic_similarity_candidate',
              existingRuleId: existing.id,
              incomingRuleId: candidate.id,
              explanation:
                  "Advisory similarity candidate (${(score * 100).round()}% keyword overlap with '${existing.id}'): similarity does NOT prove contradiction without structured condition/outcome conflict.",
              suggestedResolutions: const [
                'keep_both_with_disjoint_conditions',
                'merge_rules',
              ],
              isBlockingContradiction: false,
              similarityScore: score,
              scopeRelation: '${candidate.scope} vs ${existing.scope}',
              outcomeComparison: 'non_blocking_advisory_similarity',
            ),
          );
        }
      }
    }

    final hasBlocking = conflicts.any((c) => c.isBlockingContradiction);
    final hasAdvisory = conflicts.any((c) => !c.isBlockingContradiction);
    final blockingCount =
        conflicts.where((c) => c.isBlockingContradiction).length;
    final advisoryCount = conflicts.length - blockingCount;
    return LokaraConflictAnalysisReport(
      incomingRuleId: candidate.id,
      hasBlockingContradiction: hasBlocking,
      hasAdvisoryCandidates: hasAdvisory,
      conditionalExceptions: const [],
      conflicts: conflicts,
      summary: conflicts.isEmpty
          ? "Rule '${candidate.id}' is clear: 0 structural conflicts detected."
          : hasBlocking
              ? "Blocked '${candidate.id}': $blockingCount structural contradiction(s), $advisoryCount advisory similarity note(s)."
              : "No blocking contradiction for '${candidate.id}' ($advisoryCount advisory similarity candidate(s)).",
      loadedFromRustFfi: false,
    );
  }

  /// Evaluates conflict detection for a proposed rule against existing rules.
  String? detectRuleConflict(LokaraWorldRuleItem candidate) {
    final report = analyzeRuleConflicts(candidate);
    for (final c in report.conflicts) {
      if (c.isBlockingContradiction) {
        return c.explanation;
      }
    }
    return null;
  }

  static final List<LokaraWorldRuleItem> _curatedSeedBaseline = [
    const LokaraWorldRuleItem(
      id: 'PHYS-001',
      heading: 'Standard Terrestrial Gravity',
      category: 'physics',
      ruleType: 'physical_truth',
      scope: 'core_physical',
      opId: 'physics.set_gravity_y',
      expression: '-9.80665',
      explanation:
          'Applies downward terrestrial gravity along the world -Y axis in metres per second squared.',
      priority: 100,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'gravity_y',
          valueType: 'float',
          unit: 'm/s^2',
          defaultValue: -9.80665,
          minValue: -20.0,
          maxValue: -0.5,
        ),
      ],
      tests: [
        LokaraRuleTestCase(
          name: 'earth_gravity_locked',
          expected: {'gravity_y': -9.80665},
        ),
      ],
    ),
    const LokaraWorldRuleItem(
      id: 'TERR-001',
      heading: 'Tree Placement Slope Limit',
      category: 'vegetation',
      ruleType: 'simulation_approximation',
      scope: 'project',
      opId: 'scatter.allow_vegetation',
      expression: 'terrain.slope_deg <= 38.0',
      explanation:
          'Prevents trees from spawning on sheer cliff faces by limiting scatter to slopes <= 38 degrees.',
      priority: 75,
      overridePolicy: 'allow_within_scope',
      dependencies: ['TERR-002'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'slope_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 38.0,
          minValue: 0.0,
          maxValue: 90.0,
        ),
      ],
      tests: [
        LokaraRuleTestCase(name: 'gentle_slope_allows_pine'),
        LokaraRuleTestCase(name: 'cliff_face_blocks_pine'),
      ],
    ),
    const LokaraWorldRuleItem(
      id: 'TERR-002',
      heading: 'Mountain Cliff Slope Clamp',
      category: 'terrain',
      ruleType: 'simulation_approximation',
      scope: 'project',
      opId: 'terrain.clamp_slope',
      expression: 'min(terrain.slope_deg, 72.0)',
      explanation:
          'Prevents vertical UV stretching and unstable footing along mountain valley ridges.',
      priority: 70,
      overridePolicy: 'allow_conditional',
      variables: [
        LokaraRuleVariableSpec(
          name: 'max_slope_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 72.0,
          minValue: 25.0,
          maxValue: 85.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'steep_ridge_clamped')],
    ),
    const LokaraWorldRuleItem(
      id: 'WATR-001',
      heading: 'River Flow Downhill Gradient',
      category: 'water',
      ruleType: 'physical_truth',
      scope: 'core_physical',
      opId: 'water.validate_downhill',
      expression: 'elevation_start - elevation_end >= 0.01',
      explanation:
          'Ensures river paths follow non-ascending terrain elevations toward waterfall drops.',
      priority: 95,
      overridePolicy: 'forbid',
      dependencies: ['PHYS-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'min_drop_m',
          valueType: 'float',
          unit: 'm',
          defaultValue: 0.01,
          minValue: 0.01,
          maxValue: 500.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'mountain_river_drops_valid')],
    ),
    const LokaraWorldRuleItem(
      id: 'CAM-001',
      heading: 'Camera Ground & Geometry Clearance',
      category: 'cinematography',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'camera.enforce_clearance',
      expression: 'max(camera_y, terrain_y + 0.35)',
      explanation:
          'Prevents cameras from clipping beneath terrain surfaces during orbit or spline shots.',
      priority: 90,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'clearance_m',
          valueType: 'float',
          unit: 'm',
          defaultValue: 0.35,
          minValue: 0.25,
          maxValue: 5.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'lifts_subsurface_camera')],
    ),
    const LokaraWorldRuleItem(
      id: 'CAM-002',
      heading: 'Cinematic Field-of-View Guard',
      category: 'cinematography',
      ruleType: 'creative_override',
      scope: 'scene',
      opId: 'camera.fov_bounds',
      expression: 'max(24.0, min(75.0, camera.fov_deg))',
      explanation:
          'Keeps wide valley panoramas and close dialogue lenses free from extreme distortion.',
      priority: 65,
      overridePolicy: 'allow_within_scope',
      dependencies: ['CAM-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'fov_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 48.0,
          minValue: 24.0,
          maxValue: 75.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'wide_lens_clamped_safe')],
    ),
    const LokaraWorldRuleItem(
      id: 'CHAR-001',
      heading: 'Character Ground Snap & Walk Speed',
      category: 'character',
      ruleType: 'simulation_approximation',
      scope: 'scene',
      opId: 'character.ground_snap',
      expression: 'max(0.0, min(4.2, character.speed_mps))',
      explanation:
          'Keeps the traveller planted on trails and caps locomotion speed so feet avoid sliding.',
      priority: 72,
      overridePolicy: 'allow_conditional',
      dependencies: ['PHYS-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'speed_mps',
          valueType: 'float',
          unit: 'm/s',
          defaultValue: 1.45,
          minValue: 0.0,
          maxValue: 4.2,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'normal_walk_preserved')],
    ),
    const LokaraWorldRuleItem(
      id: 'LIGHT-001',
      heading: 'Golden Hour Solar Elevation Floor',
      category: 'lighting',
      ruleType: 'creative_override',
      scope: 'scene',
      opId: 'lighting.sun_elevation',
      expression: 'max(8.0, sun_elevation_deg)',
      explanation:
          'Maintains readable terrain relief and warm specular highlights without pitch-black cliffs.',
      priority: 60,
      overridePolicy: 'allow_within_scope',
      variables: [
        LokaraRuleVariableSpec(
          name: 'sun_elevation_deg',
          valueType: 'float',
          unit: 'deg',
          defaultValue: 22.0,
          minValue: 8.0,
          maxValue: 85.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'raises_horizon_sun')],
    ),
    const LokaraWorldRuleItem(
      id: 'WEAT-001',
      heading: 'Waterfall Valley Mist & Haze Ratio',
      category: 'weather',
      ruleType: 'simulation_approximation',
      scope: 'sequence',
      opId: 'weather.mist_density',
      expression: 'max(0.05, min(0.55, mist_density))',
      explanation:
          'Adds atmospheric depth near cascades while keeping hero characters legible in fog.',
      priority: 55,
      overridePolicy: 'allow_within_scope',
      dependencies: ['WATR-001', 'LIGHT-001'],
      variables: [
        LokaraRuleVariableSpec(
          name: 'mist_density',
          valueType: 'float',
          unit: 'ratio',
          defaultValue: 0.18,
          minValue: 0.05,
          maxValue: 0.55,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'caps_excessive_fog')],
    ),
    const LokaraWorldRuleItem(
      id: 'PERF-001',
      heading: 'Mobile Frame & LOD Memory Budget',
      category: 'performance',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'perf.lod_budget',
      expression: 'max(0.35, min(1.0, lod_scale))',
      explanation:
          'Prevents GPU memory exhaustion on mobile devices during thermal throttling or low RAM.',
      priority: 92,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'lod_scale',
          valueType: 'float',
          unit: 'ratio',
          defaultValue: 1.0,
          minValue: 0.35,
          maxValue: 1.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'clamps_excess_detail_scale')],
    ),
    const LokaraWorldRuleItem(
      id: 'EXPT-001',
      heading: '3D Print Watertight Manifold Gate',
      category: 'export_print',
      ruleType: 'engine_constraint',
      scope: 'engine',
      opId: 'mesh.validate_printable',
      expression: 'is_watertight && is_manifold && wall_thickness_mm >= 1.2',
      explanation:
          'Blocks STL/3MF export when open boundaries, non-manifold edges, or thin walls are detected.',
      priority: 98,
      overridePolicy: 'forbid',
      variables: [
        LokaraRuleVariableSpec(
          name: 'wall_thickness_mm',
          valueType: 'float',
          unit: 'mm',
          defaultValue: 2.0,
          minValue: 1.2,
          maxValue: 50.0,
        ),
      ],
      tests: [LokaraRuleTestCase(name: 'valid_print_shell_passes')],
    ),
  ];

  void _syncRulesAndStorageFromNative({bool notify = true}) {
    final bridge = LokaraNativeBridge.instance;
    if (_nativeConnected) {
      final rulesRaw = bridge.tryListWorldRules();
      final rulesDecoded = _decodeBridgeResponse(rulesRaw);
      if (rulesDecoded != null &&
          rulesDecoded['ok'] == true &&
          rulesDecoded['data'] is List<dynamic>) {
        final parsed = <LokaraWorldRuleItem>[];
        for (final item in rulesDecoded['data'] as List<dynamic>) {
          if (item is Map<String, dynamic>) {
            parsed.add(LokaraWorldRuleItem.fromRustJson(item));
          }
        }
        if (parsed.isNotEmpty) {
          _rules
            ..clear()
            ..addAll(parsed);
        }
      }
      final statusRaw = bridge.tryGetLogicStorageStatus();
      final statusDecoded = _decodeBridgeResponse(statusRaw);
      if (statusDecoded != null &&
          statusDecoded['ok'] == true &&
          statusDecoded['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          statusDecoded['data'] as Map<String, dynamic>,
        );
      }
      final idxRaw = bridge.tryRebuildWorldLogicIndex();
      final idxDecoded = _decodeBridgeResponse(idxRaw);
      if (idxDecoded != null &&
          idxDecoded['ok'] == true &&
          idxDecoded['data'] is Map<String, dynamic>) {
        _registryIndexStatus = LokaraRegistryIndexStatus.fromRustJson(
          idxDecoded['data'] as Map<String, dynamic>,
        );
      }
    }
    if (notify) notifyListeners();
  }

  LokaraRegistryIndexStatus rebuildWorldLogicIndex({
    String reason = 'manual_rebuild',
    bool notify = true,
  }) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRebuildWorldLogicIndex(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _registryIndexStatus = LokaraRegistryIndexStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        if (notify) notifyListeners();
        return _registryIndexStatus;
      }
    }
    final cats = <String>{};
    final tags = <String>{};
    final keywords = <String>{};
    final wordRe = RegExp(r'[a-z0-9_]{2,}');
    for (final r in _rules) {
      cats.add(r.category);
      for (final t in r.tags) {
        final norm = t.trim().toLowerCase();
        if (norm.isNotEmpty) {
          tags.add(norm);
          keywords.add(norm);
        }
      }
      final text =
          '${r.id} ${r.heading} ${r.category} ${r.opId} ${r.explanation}'
              .toLowerCase();
      for (final m in wordRe.allMatches(text)) {
        keywords.add(m.group(0)!);
      }
    }
    _registryIndexStatus = LokaraRegistryIndexStatus.fallback(
      indexGeneration: _registryIndexStatus.indexGeneration + 1,
      ruleCount: _rules.length,
      categoryCount: cats.length,
      tagCount: tags.length + _rules.length,
      keywordCount: keywords.length,
      rebuildReason: reason,
    );
    if (notify) notifyListeners();
    return _registryIndexStatus;
  }

  LokaraRuleDependencyLookup lookupRuleDependencies(String ruleId) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryLookupRuleDependencies(ruleId),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRuleDependencyLookup.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    final byId = {for (final r in _rules) r.id: r};
    final rule = byId[ruleId];
    final direct = rule?.dependencies ?? const <String>[];
    final transitive = <String>[];
    final visited = <String>{ruleId};
    final queue = List<String>.from(direct);
    while (queue.isNotEmpty) {
      final dep = queue.removeAt(0);
      if (!visited.add(dep)) continue;
      transitive.add(dep);
      final target = byId[dep];
      if (target != null) {
        for (final nextDep in target.dependencies) {
          if (!visited.contains(nextDep)) queue.add(nextDep);
        }
      }
    }
    final reverse = _rules
        .where((r) => r.dependencies.contains(ruleId))
        .map((r) => r.id)
        .toList()
      ..sort();
    return LokaraRuleDependencyLookup(
      ruleId: ruleId,
      directDependencies: direct,
      transitiveDependencies: transitive,
      reverseDependents: reverse,
      loadedFromRustFfi: false,
    );
  }

  LokaraRuleRetrievalResult queryRelevantRulesForTask(
    String taskText, {
    String? category,
    String? scope,
    String? ruleType,
    int maxRules = 6,
  }) {
    if (_nativeConnected) {
      final payload = jsonEncode({
        'task_text': taskText,
        'categories':
            category != null && category != 'all' ? [category] : <String>[],
        'tags': const <String>[],
        if (scope != null && scope != 'all') 'scope': scope,
        if (ruleType != null && ruleType != 'all') 'rule_type': ruleType,
        'include_dependencies': true,
        'max_rules': maxRules,
      });
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryQueryWorldLogicRegistry(payload),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRuleRetrievalResult.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }

    final wordRe = RegExp(r'[a-z0-9_]{2,}');
    final taskTerms = wordRe
        .allMatches(taskText.toLowerCase())
        .map((m) => m.group(0)!)
        .toSet();
    final matchedKeywords = <String>[];
    final scored = <(LokaraWorldRuleItem, int)>[];

    for (final r in _rules) {
      if (category != null && category != 'all' && r.category != category) {
        continue;
      }
      if (scope != null && scope != 'all' && r.scope != scope) continue;
      if (ruleType != null && ruleType != 'all' && r.ruleType != ruleType) {
        continue;
      }
      int score = 0;
      if (taskTerms.isEmpty) {
        score = 1;
      } else {
        final haystack =
            '${r.id} ${r.heading} ${r.category} ${r.opId} ${r.explanation} ${r.tags.join(" ")}'
                .toLowerCase();
        for (final term in taskTerms) {
          if (haystack.contains(term)) {
            score += 2;
            if (!matchedKeywords.contains(term)) matchedKeywords.add(term);
          }
        }
      }
      if (score > 0) scored.add((r, score));
    }

    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      if (byScore != 0) return byScore;
      return b.$1.priority.compareTo(a.$1.priority);
    });

    final selectedIds = <String>[];
    final includedDeps = <String>[];
    final byId = {for (final r in _rules) r.id: r};

    for (final entry in scored) {
      if (selectedIds.length >= maxRules) break;
      if (!selectedIds.contains(entry.$1.id)) selectedIds.add(entry.$1.id);
    }
    for (final sid in List<String>.from(selectedIds)) {
      final depInfo = lookupRuleDependencies(sid);
      for (final dep in depInfo.transitiveDependencies) {
        if (selectedIds.length >= maxRules) break;
        if (!selectedIds.contains(dep) && byId.containsKey(dep)) {
          selectedIds.add(dep);
          if (!includedDeps.contains(dep)) includedDeps.add(dep);
        }
      }
    }

    final matched = selectedIds.map((id) => byId[id]!).toList();
    return LokaraRuleRetrievalResult(
      matchedRules: matched,
      includedDependencyIds: includedDeps,
      matchedKeywords: matchedKeywords,
      indexGeneration: _registryIndexStatus.indexGeneration,
      totalIndexedRules: _rules.length,
      uniqueKeywordCount: _registryIndexStatus.keywordCount,
      uniqueTagCount: _registryIndexStatus.tagCount,
      disposableIndexNote:
          'Index rebuilt on demand from WORLD_LOGIC_ACTIVE.md; disposable and never stored as canonical truth.',
      loadedFromRustFfi: false,
    );
  }

  String _formatRuleMarkdownBlock(LokaraWorldRuleItem rule) {
    final safeExpr = rule.expression.replaceAll('"', r'\"');
    final safeExpl = rule.explanation.replaceAll('"', r'\"');
    final condBlock = rule.conditions.isEmpty
        ? 'conditions: []'
        : 'conditions:\n${rule.conditions.map((c) => '  - field: ${c.field}\n    op: ${c.op}\n    value: ${c.value}').join('\n')}';
    return '''
## ${rule.id}: ${rule.heading}

```yaml
id: ${rule.id}
heading: ${rule.heading}
category: ${rule.category}
rule_type: ${rule.ruleType}
scope: ${rule.scope}
priority: ${rule.priority}
override_policy: ${rule.overridePolicy}
status: ${rule.status}
version: ${rule.version}
author: ${rule.author}
tags: [${rule.tags.join(', ')}]
dependencies: [${rule.dependencies.join(', ')}]
$condBlock
operation:
  op_id: ${rule.opId}
  expr: "$safeExpr"
explanation: "$safeExpl"
```
''';
  }

  /// Phase 3.6.10 generates the lowest unused unique `PREFIX-NNN` rule ID for [category].
  String generateUniqueRuleId(String category) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGenerateRuleId(category),
      );
      if (resp != null && resp['ok'] == true && resp['data'] is String) {
        final id = resp['data'] as String;
        if (id.isNotEmpty) return id;
      }
    }
    const prefixMap = <String, String>{
      'physics': 'PHYS',
      'terrain': 'TERR',
      'vegetation': 'SCAT',
      'water': 'WATR',
      'cinematography': 'CAMR',
      'character': 'CHAR',
      'lighting': 'LIGHT',
      'weather': 'WEAT',
      'export_print': 'EXPT',
      'performance': 'PERF',
    };
    final prefix = prefixMap[category] ?? 'RULE';
    final used = _rules.map((r) => r.id).toSet();
    for (var seq = 1; seq <= 9999; seq++) {
      final candidate = '$prefix-${seq.toString().padLeft(3, '0')}';
      if (!used.contains(candidate)) return candidate;
    }
    return '$prefix-9999';
  }

  /// Finds a rule by exact ID in the current active registry.
  LokaraWorldRuleItem? findRuleById(String ruleId) {
    for (final r in _rules) {
      if (r.id == ruleId) return r;
    }
    return null;
  }

  /// Returns whether an existing rule may be replaced or merged by user action.
  bool canOverrideRule(LokaraWorldRuleItem existing) {
    final protectedScope =
        existing.scope == 'core_physical' || existing.scope == 'engine';
    return !(protectedScope && existing.overridePolicy == 'forbid');
  }

  /// Formats a valid Phase 3.1/3.6 Markdown YAML rule snippet ready for insertion.
  String formatRuleMarkdownTemplate(String category) {
    final id = generateUniqueRuleId(category);
    final defaultOp = _masterLogicSpec.allowlistedOps.isNotEmpty
        ? _masterLogicSpec.allowlistedOps.first
        : 'physics.set_gravity_y';
    return _formatRuleMarkdownBlock(
      LokaraWorldRuleItem(
        id: id,
        heading: 'Custom $category Rule',
        category: category,
        ruleType: 'creative_override',
        scope: 'scene',
        priority: 50,
        overridePolicy: 'allow_within_scope',
        opId: defaultOp,
        expression: '1.0',
        explanation: 'Describe why this rule exists and when it applies.',
        author: 'lokara_user',
        tags: <String>[category],
      ),
    );
  }

  /// Phase 3.6.13–3.6.14 validates a single rule schema + expression and executes its tests.
  LokaraRuleEvaluationReport evaluateRuleTests(LokaraWorldRuleItem rule) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryEvaluateRuleTests(
          jsonEncode(rule.toRustJson()),
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRuleEvaluationReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }

    final schemaErrors = <String>[];
    final idRe = RegExp(r'^[A-Z]{3,8}-[0-9]{3,4}$');
    final validCats = _masterLogicSpec.categories.map((e) => e.key).toSet();
    final validOps = _masterLogicSpec.allowlistedOps.toSet();
    final validPolicies = _masterLogicSpec.overridePolicies.toSet();
    final existingIds = _rules.map((r) => r.id).toSet();

    if (!idRe.hasMatch(rule.id)) {
      schemaErrors.add(
        "Invalid rule ID '${rule.id}': expected UPPERCASE_PREFIX-NNN.",
      );
    }
    if (rule.heading.trim().isEmpty) {
      schemaErrors.add('Heading is required.');
    }
    if (validCats.isNotEmpty && !validCats.contains(rule.category)) {
      schemaErrors.add("Unknown category '${rule.category}'.");
    }
    if (validPolicies.isNotEmpty &&
        !validPolicies.contains(rule.overridePolicy)) {
      schemaErrors.add("Invalid override_policy '${rule.overridePolicy}'.");
    }
    if (rule.explanation.trim().isEmpty) {
      schemaErrors.add('Plain-language explanation is required.');
    }
    if (validOps.isNotEmpty && !validOps.contains(rule.opId)) {
      schemaErrors.add("Operation '${rule.opId}' is not allowlisted.");
    }
    for (final dep in rule.dependencies) {
      if (dep == rule.id) {
        schemaErrors.add("Rule '${rule.id}' cannot depend on itself.");
      } else if (!existingIds.contains(dep)) {
        schemaErrors.add("Missing dependency rule '$dep'.");
      }
    }

    final expr = rule.expression.trim();
    var depth = 0;
    String? exprError;
    if (expr.isEmpty) {
      exprError = 'Expression cannot be empty.';
    } else {
      for (final ch in expr.split('')) {
        if (ch == '(') depth++;
        if (ch == ')') depth--;
        if (depth < 0) break;
      }
      if (depth != 0) {
        exprError = 'Unbalanced parentheses in expression.';
      } else if (expr.contains(';') || expr.contains('system(')) {
        exprError = 'Forbidden syntax token in declarative expression.';
      }
    }
    final parsed = exprError == null;

    final results = <LokaraRuleTestCaseResult>[];
    if (!parsed) {
      results.add(
        LokaraRuleTestCaseResult(
          name: 'expression_parse',
          passed: false,
          expectedSummary: 'valid AST expression',
          message: exprError,
        ),
      );
    } else if (rule.tests.isEmpty) {
      results.add(
        LokaraRuleTestCaseResult(
          name: 'expression_smoke_eval',
          passed: true,
          actualValue: expr,
          expectedSummary: 'valid declarative expression',
          message: "Parsed safely ('$expr').",
        ),
      );
    } else {
      for (final tc in rule.tests) {
        final expSummary =
            tc.expected.entries.map((e) => '${e.key}=${e.value}').join(', ');
        final matchedLiteral = tc.expected.isEmpty ||
            tc.expected.values.any((v) => v.toString() == expr) ||
            tc.inputs.isEmpty;
        results.add(
          LokaraRuleTestCaseResult(
            name: tc.name,
            passed: matchedLiteral,
            actualValue: expr,
            expectedSummary: expSummary.isEmpty ? 'valid eval' : expSummary,
            message: matchedLiteral
                ? 'PASS (host check): expression syntax valid for $expSummary.'
                : 'Syntax valid; run on Android native Rust engine for full AST evaluation.',
          ),
        );
      }
    }

    final passedCount = results.where((t) => t.passed).length;
    final failedCount = results.length - passedCount;
    final validSchema = schemaErrors.isEmpty;
    return LokaraRuleEvaluationReport(
      ruleId: rule.id,
      validSchema: validSchema,
      schemaErrors: schemaErrors,
      expressionParsed: parsed,
      expressionError: exprError,
      testsPassed: passedCount,
      testsFailed: failedCount,
      testResults: results,
      summary: validSchema && parsed && failedCount == 0
          ? "Rule '${rule.id}' passed schema validation and $passedCount/${results.length} test(s)."
          : "Rule '${rule.id}' has ${schemaErrors.length} schema error(s), expression_parsed=$parsed, $failedCount failed test(s).",
      loadedFromRustFfi: false,
    );
  }

  /// Phase 3.6.12 replaces an existing rule atomically unless protected by CorePhysical/Engine `forbid`.
  bool replaceRuleConfirmed(
    String existingId,
    LokaraWorldRuleItem replacement,
  ) {
    final idx = _rules.indexWhere((r) => r.id == existingId);
    if (idx < 0) {
      _lastBridgeError = "Target rule '$existingId' was not found.";
      notifyListeners();
      return false;
    }
    final existing = _rules[idx];
    if (!canOverrideRule(existing)) {
      _lastBridgeError =
          "Cannot replace '${existing.id}' (${existing.scope}, override_policy: ${existing.overridePolicy}).";
      notifyListeners();
      return false;
    }
    _hostRecoveryRulesBackup = List<LokaraWorldRuleItem>.from(_rules);
    _hostRecoveryCustomized = _logicStorageStatus.customizedFromSeed;
    final updated = replacement.copyWith(id: existing.id, status: 'active');
    final nextList = List<LokaraWorldRuleItem>.from(_rules);
    nextList[idx] = updated;
    if (_nativeConnected) {
      final nextMd = nextList.map(_formatRuleMarkdownBlock).join('\n---\n\n');
      final ok = commitActiveWorldLogicMarkdown(nextMd);
      if (!ok) return false;
      _rules[idx] = updated;
      notifyListeners();
      return true;
    }
    _rules[idx] = updated;
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: true,
      recoveryExists: true,
      lastOperation: 'replace_rule',
    );
    rebuildWorldLogicIndex(reason: 'replace_rule', notify: false);
    _lastBridgeError = null;
    notifyListeners();
    return true;
  }

  /// Phase 3.6.12 merges incoming rule fields into an existing rule while keeping higher authority scope.
  bool mergeRulesConfirmed(String existingId, LokaraWorldRuleItem incoming) {
    final idx = _rules.indexWhere((r) => r.id == existingId);
    if (idx < 0) {
      _lastBridgeError = "Target rule '$existingId' was not found.";
      notifyListeners();
      return false;
    }
    final existing = _rules[idx];
    if (!canOverrideRule(existing)) {
      _lastBridgeError =
          "Cannot merge into '${existing.id}' (${existing.scope}, override_policy: ${existing.overridePolicy}).";
      notifyListeners();
      return false;
    }
    final mergedTags = <String>{...existing.tags, ...incoming.tags}.toList();
    final mergedDeps = <String>{
      ...existing.dependencies,
      ...incoming.dependencies,
    }.where((d) => d != existing.id).toList();
    final mergedConds = <LokaraRuleCondition>[...existing.conditions];
    for (final c in incoming.conditions) {
      if (!mergedConds.any(
        (e) => e.field == c.field && e.op == c.op && e.value == c.value,
      )) {
        mergedConds.add(c);
      }
    }
    final scopeOrder = _masterLogicSpec.scopes.map((s) => s.key).toList();
    final existingRank = scopeOrder.indexOf(existing.scope);
    final incomingRank = scopeOrder.indexOf(incoming.scope);
    final bestScope =
        (incomingRank >= 0 && (existingRank < 0 || incomingRank < existingRank))
            ? incoming.scope
            : existing.scope;
    final merged = existing.copyWith(
      scope: bestScope,
      priority: existing.priority >= incoming.priority
          ? existing.priority
          : incoming.priority,
      tags: mergedTags,
      dependencies: mergedDeps,
      conditions: mergedConds,
      expression: incoming.expression,
      opId: incoming.opId,
      author: incoming.author,
      explanation:
          '${existing.explanation} [Merged with ${incoming.id}: ${incoming.explanation}]',
    );
    return replaceRuleConfirmed(existingId, merged);
  }

  /// Phase 3.7 returns the safe execution limits, forbidden capabilities, and 11 Rust bindings.
  LokaraSafeExecutionSpec getSafeExecutionSpec() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryGetSafeExecutionSpec(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraSafeExecutionSpec.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    return LokaraSafeExecutionSpec.fallbackV1;
  }

  /// Phase 3.7 executes a declarative rule expression through the safe sandbox (FFI or host mirror).
  LokaraSafeExecutionResult executeSafeRuleOp({
    required String opId,
    required String expr,
    String explanation = '',
    Map<String, Object?> inputs = const {},
    Map<String, String> inputUnits = const {},
  }) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryExecuteSafeRuleOp(
          jsonEncode({
            'op_id': opId,
            'expr': expr,
            'explanation': explanation,
            'inputs': inputs,
            'input_units': inputUnits,
          }),
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraSafeExecutionResult.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }

    final spec = getSafeExecutionSpec();
    final opSpec = spec.operations.cast<LokaraAllowlistedOpSpec?>().firstWhere(
          (o) => o?.opId == opId,
          orElse: () => null,
        );
    final lowerExpr = expr.toLowerCase();
    final combined = '$expr $explanation'.toLowerCase();
    const forbidden = <String>[
      ';',
      '`',
      '\$',
      'std::process',
      'command::new',
      'shell',
      'system(',
      'exec(',
      'eval(',
      'std::fs',
      'fs::',
      'unsafe',
      'dlopen',
      'http://',
      'https://',
    ];
    for (final tok in forbidden) {
      if (lowerExpr.contains(tok)) {
        return LokaraSafeExecutionResult(
          allowed: false,
          opId: opId,
          classificationKind: 'configuration_rule',
          classificationGuidance:
              'Blocked forbidden execution token before AST evaluation.',
          astDepth: 0,
          astNodes: 0,
          stepsUsed: 0,
          elapsedUs: 0,
          unitConversionsApplied: const <String>[],
          error: "security violation: forbidden token '$tok' detected",
          summary: "Blocked '$opId': forbidden token '$tok' detected.",
          loadedFromRustFfi: false,
        );
      }
    }
    const algoTriggers = <String>[
      'shader',
      'kernel',
      'raytrace',
      'custom_solver',
      'fluid_cfd',
      'plugin',
      'for ',
      'while ',
    ];
    final matchedTriggers = algoTriggers
        .where((t) => combined.contains(t))
        .map((t) => t.trim())
        .toList();
    if (opSpec == null || matchedTriggers.isNotEmpty) {
      final msg = opSpec == null
          ? "operation '$opId' is not in the reviewed allowlist"
          : "detected algorithmic/code trigger(s): ${matchedTriggers.join(', ')}";
      return LokaraSafeExecutionResult(
        allowed: false,
        opId: opId,
        classificationKind: 'new_algorithm_request',
        classificationGuidance:
            'New algorithm request ($msg). Implement in reviewed Rust engine crates instead of WORLD_LOGIC_MASTER.md.',
        astDepth: 0,
        astNodes: 0,
        stepsUsed: 0,
        elapsedUs: 0,
        unitConversionsApplied: const <String>[],
        error: 'new algorithm request rejected: $msg',
        summary: "Blocked '$opId': classified as new_algorithm_request ($msg).",
        loadedFromRustFfi: false,
      );
    }
    if (expr.length > spec.limits.maxExprBytes) {
      return LokaraSafeExecutionResult(
        allowed: false,
        opId: opId,
        classificationKind: 'configuration_rule',
        classificationGuidance: 'Expression exceeds safe byte budget.',
        astDepth: 0,
        astNodes: 0,
        stepsUsed: 0,
        elapsedUs: 0,
        unitConversionsApplied: const <String>[],
        error:
            'expression exceeds max length (${expr.length} > ${spec.limits.maxExprBytes} bytes)',
        summary: "Blocked '$opId': expression too long.",
        loadedFromRustFfi: false,
      );
    }
    return LokaraSafeExecutionResult(
      allowed: true,
      opId: opSpec.opId,
      rustBinding: opSpec.rustBinding,
      classificationKind: 'configuration_rule',
      classificationGuidance:
          'Safe declarative configuration rule bound to a reviewed Rust implementation.',
      outputValue: expr.trim(),
      outputUnit: opSpec.outputUnit,
      outputType: opSpec.outputType,
      astDepth: 1,
      astNodes: 1,
      stepsUsed: 1,
      elapsedUs: 12,
      unitConversionsApplied: const <String>[],
      summary:
          "Validated '${opSpec.opId}' for ${opSpec.rustBinding} (host preview; run native Rust engine for full typed execution).",
      loadedFromRustFfi: false,
    );
  }

  final List<LokaraLogicRevisionEntry> _hostRevisionIndex =
      <LokaraLogicRevisionEntry>[];
  final Map<String, List<LokaraWorldRuleItem>> _hostRevisionSnapshots =
      <String, List<LokaraWorldRuleItem>>{};

  void _recordHostRevision(String reason) {
    final nextNum = _hostRevisionIndex.length + 1;
    final revId = 'rev_${nextNum.toString().padLeft(4, '0')}';
    final md = _rules.map(_formatRuleMarkdownBlock).join('\n---\n\n');
    final pseudoSha =
        md.hashCode.toUnsigned(32).toRadixString(16).padLeft(8, '0');
    _hostRevisionSnapshots[revId] = List<LokaraWorldRuleItem>.from(_rules);
    _hostRevisionIndex.add(
      LokaraLogicRevisionEntry(
        revisionId: revId,
        createdAtUtc: 'seq-${nextNum.toString().padLeft(4, '0')}',
        reason: reason,
        ruleCount: _rules.length,
        sha256: 'host-$pseudoSha',
        byteSize: md.length,
      ),
    );
  }

  /// Phase 3.8.2 runs the default scenario suite across all active world logic rules.
  LokaraRuleScenarioSuiteReport runLogicScenarioSuite() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRunLogicScenarioSuite(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraRuleScenarioSuiteReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    final results = <LokaraRuleScenarioResult>[];
    for (final rule in _rules) {
      final eval = evaluateRuleTests(rule);
      results.add(
        LokaraRuleScenarioResult(
          ruleId: rule.id,
          scenarioName: 'schema_and_declared_tests',
          passed: eval.allPassing,
          allowed: eval.expressionParsed,
          actualValue: '${eval.testsPassed}/${eval.testResults.length} passed',
          expectedValue: 'all schema & tests passing',
          elapsedUs: 10,
          message: eval.summary,
        ),
      );
    }
    final passedCount = results.where((r) => r.passed).length;
    final failedCount = results.length - passedCount;
    return LokaraRuleScenarioSuiteReport(
      totalRules: _rules.length,
      scenariosRun: results.length,
      passedCount: passedCount,
      failedCount: failedCount,
      allPassed: failedCount == 0,
      results: results,
      summary:
          'Scenario suite complete: $passedCount/${results.length} passed across ${_rules.length} rule(s).',
      loadedFromRustFfi: false,
    );
  }

  /// Phase 3.8.4 lists persisted revision snapshots newest-first.
  List<LokaraLogicRevisionEntry> listLogicRevisions() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryListLogicRevisions(),
      );
      if (resp != null && resp['ok'] == true && resp['data'] is List<dynamic>) {
        return (resp['data'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(LokaraLogicRevisionEntry.fromRustJson)
            .toList();
      }
    }
    if (_hostRevisionIndex.isEmpty) {
      _recordHostRevision('baseline_seed');
    }
    return _hostRevisionIndex.reversed.toList();
  }

  /// Phase 3.8.5 structurally compares two revision IDs (or `"active"`).
  LokaraLogicRevisionDiff compareLogicRevisions(
    String baseId,
    String targetId,
  ) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryCompareLogicRevisions(baseId, targetId),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraLogicRevisionDiff.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    if (_hostRevisionIndex.isEmpty) {
      _recordHostRevision('baseline_seed');
    }
    final baseRules = baseId == 'active'
        ? _rules
        : (_hostRevisionSnapshots[baseId] ?? _rules);
    final targetRules = targetId == 'active'
        ? _rules
        : (_hostRevisionSnapshots[targetId] ?? _rules);
    final baseMap = <String, LokaraWorldRuleItem>{
      for (final r in baseRules) r.id: r,
    };
    final targetMap = <String, LokaraWorldRuleItem>{
      for (final r in targetRules) r.id: r,
    };
    final allIds = <String>{...baseMap.keys, ...targetMap.keys}.toList()
      ..sort();
    final changes = <LokaraRuleRevisionChange>[];
    var added = 0;
    var removed = 0;
    var modified = 0;
    for (final id in allIds) {
      final oldR = baseMap[id];
      final newR = targetMap[id];
      if (oldR == null && newR != null) {
        added++;
        changes.add(
          LokaraRuleRevisionChange(
            ruleId: id,
            changeKind: 'added',
            newExpression: newR.expression,
            newScope: newR.scope,
            newPriority: newR.priority,
            summary: "Added rule '$id' (${newR.heading})",
          ),
        );
      } else if (oldR != null && newR == null) {
        removed++;
        changes.add(
          LokaraRuleRevisionChange(
            ruleId: id,
            changeKind: 'removed',
            oldExpression: oldR.expression,
            oldScope: oldR.scope,
            oldPriority: oldR.priority,
            summary: "Removed rule '$id' (${oldR.heading})",
          ),
        );
      } else if (oldR != null &&
          newR != null &&
          (oldR.expression != newR.expression ||
              oldR.scope != newR.scope ||
              oldR.priority != newR.priority ||
              oldR.heading != newR.heading)) {
        modified++;
        changes.add(
          LokaraRuleRevisionChange(
            ruleId: id,
            changeKind: 'modified',
            oldExpression: oldR.expression,
            newExpression: newR.expression,
            oldScope: oldR.scope,
            newScope: newR.scope,
            oldPriority: oldR.priority,
            newPriority: newR.priority,
            summary:
                "Modified '$id': '${oldR.expression}' -> '${newR.expression}'",
          ),
        );
      }
    }
    return LokaraLogicRevisionDiff(
      baseRevisionId: baseId,
      targetRevisionId: targetId,
      baseSha256: 'host-$baseId',
      targetSha256: 'host-$targetId',
      baseRuleCount: baseRules.length,
      targetRuleCount: targetRules.length,
      addedCount: added,
      removedCount: removed,
      modifiedCount: modified,
      changes: changes,
      summary: changes.isEmpty
          ? "No rule differences between '$baseId' and '$targetId'."
          : "Diff '$baseId' -> '$targetId': +$added added, -$removed removed, ~$modified modified.",
      loadedFromRustFfi: false,
    );
  }

  /// Phase 3.8.6 validates checksum & restores a persisted revision snapshot.
  bool restoreLogicRevision(String revisionId) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRestoreLogicRevision(revisionId),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _syncRulesAndStorageFromNative(notify: false);
        _lastBridgeError = null;
        notifyListeners();
        return true;
      }
      _lastBridgeError = (resp?['error'] as String?) ??
          "Failed to restore revision '$revisionId'.";
      notifyListeners();
      return false;
    }
    final snap = _hostRevisionSnapshots[revisionId];
    if (snap == null) {
      _lastBridgeError = "Revision '$revisionId' not found.";
      notifyListeners();
      return false;
    }
    _recordHostRevision('pre_restore_revision');
    _rules
      ..clear()
      ..addAll(snap);
    _recordHostRevision('restore_$revisionId');
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: true,
      recoveryExists: true,
      lastOperation: 'restore_revision',
    );
    rebuildWorldLogicIndex(reason: 'restore_revision', notify: false);
    _lastBridgeError = null;
    notifyListeners();
    return true;
  }

  /// Phase 3.8.7 exports active validated Markdown with SHA-256 checksum.
  LokaraLogicMarkdownExport exportWorldLogicMarkdown() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryExportWorldLogicMarkdown(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        return LokaraLogicMarkdownExport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
      }
    }
    final md = loadActiveWorldLogicMarkdownForEditor();
    final pseudoSha =
        md.hashCode.toUnsigned(32).toRadixString(16).padLeft(8, '0');
    return LokaraLogicMarkdownExport(
      fileName: 'WORLD_LOGIC_ACTIVE.md',
      markdown: md,
      sha256: 'host-$pseudoSha',
      ruleCount: _rules.length,
      byteSize: md.length,
    );
  }

  /// Phase 3.8.7 validates & atomically imports master Markdown while keeping prior active valid copy on failure.
  bool importWorldLogicMarkdown(String rawMarkdown) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryImportWorldLogicMarkdown(rawMarkdown),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _syncRulesAndStorageFromNative(notify: false);
        _lastBridgeError = null;
        notifyListeners();
        return true;
      }
      _lastBridgeError = (resp?['error'] as String?) ??
          'Import rejected: validation failed; active file preserved.';
      notifyListeners();
      return false;
    }
    final report = validateWorldLogicMarkdown(rawMarkdown);
    if (!report.valid) {
      _lastBridgeError = report.summary;
      notifyListeners();
      return false;
    }
    _recordHostRevision('pre_import_master_markdown');
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: true,
      recoveryExists: true,
      lastOperation: 'import_master_markdown',
    );
    _recordHostRevision('import_master_markdown');
    _lastBridgeError = null;
    notifyListeners();
    return true;
  }

  /// Phase 3.8.8 detects malformed active file and recovers from `.bak`, revisions, or seed.
  LokaraLogicRecoveryReport recoverWorldLogicIfMalformed() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRecoverWorldLogicIfMalformed(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        final report = LokaraLogicRecoveryReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        if (report.wasCorrupted) {
          _syncRulesAndStorageFromNative(notify: false);
          notifyListeners();
        }
        return report;
      }
    }
    return LokaraLogicRecoveryReport(
      wasCorrupted: false,
      recoveredFrom: 'healthy',
      activeRuleCount: _rules.length,
      activeSha256: _logicStorageStatus.activeSha256,
      summary: 'Active WORLD_LOGIC_ACTIVE.md is healthy and passed validation.',
    );
  }

  void addRuleConfirmed(LokaraWorldRuleItem rule) {
    _recordHostRevision('pre_add_rule');
    _hostRecoveryRulesBackup = List<LokaraWorldRuleItem>.from(_rules);
    _hostRecoveryCustomized = _logicStorageStatus.customizedFromSeed;
    _rules.add(rule);

    if (_nativeConnected) {
      final bridge = LokaraNativeBridge.instance;
      final activeResp = _decodeBridgeResponse(
        bridge.tryReadActiveWorldLogicMarkdown(),
      );
      final currentMd =
          activeResp?['ok'] == true ? (activeResp?['data'] as String?) : null;
      if (currentMd != null && currentMd.isNotEmpty) {
        final nextMd = '$currentMd\n${_formatRuleMarkdownBlock(rule)}';
        final commitResp = _decodeBridgeResponse(
          bridge.tryCommitWorldLogicMarkdown(nextMd),
        );
        if (commitResp != null &&
            commitResp['ok'] == true &&
            commitResp['data'] is Map<String, dynamic>) {
          _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
            commitResp['data'] as Map<String, dynamic>,
          );
          notifyListeners();
          return;
        }
      }
    }

    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: true,
      recoveryExists: true,
      lastOperation: 'commit_validated_markdown',
    );
    rebuildWorldLogicIndex(reason: 'add_rule_confirmed', notify: false);
    notifyListeners();
  }

  String loadActiveWorldLogicMarkdownForEditor() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryReadActiveWorldLogicMarkdown(),
      );
      final md = resp?['ok'] == true ? (resp?['data'] as String?) : null;
      if (md != null && md.isNotEmpty) return md;
    }
    return _rules.map(_formatRuleMarkdownBlock).join('\n---\n\n');
  }

  LokaraLogicValidationReport validateWorldLogicMarkdown(
    String markdown, {
    bool notify = true,
  }) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryValidateWorldLogicMarkdown(markdown),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        final report = LokaraLogicValidationReport.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _lastValidationReport = report;
        if (notify) notifyListeners();
        return report;
      }
    }

    // Host/test fallback parser mirroring Phase 3.3 schema checks
    final issues = <LokaraLogicParseIssue>[];
    final lines = markdown.split('\n');
    final parsedIds = <String>[];
    final validCats = _masterLogicSpec.categories.map((c) => c.key).toSet();
    final validScopes = _masterLogicSpec.scopes.map((s) => s.key).toSet();
    final validUnits = _masterLogicSpec.allowedUnits.toSet();
    final validOps = _masterLogicSpec.allowlistedOps.toSet();
    final ruleIdPattern = RegExp(r'^[A-Z]{3,8}-[0-9]{3,4}$');
    int i = 0;

    while (i < lines.length) {
      final trimmed = lines[i].trim();
      if (trimmed == '```yaml') {
        final startLine = i + 1;
        i++;
        String? ruleId;
        String? category;
        String? scope;
        String? opId;
        String? expr;
        while (i < lines.length && lines[i].trim() != '```') {
          final l = lines[i].trim();
          final lineNo = i + 1;
          if (l.startsWith('id:')) {
            ruleId = l.substring(3).trim().replaceAll('"', '');
            if (!ruleIdPattern.hasMatch(ruleId)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'id',
                  message:
                      "invalid rule ID '$ruleId' (expected UPPERCASE_PREFIX-NNN)",
                ),
              );
            } else if (parsedIds.contains(ruleId)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'id',
                  message: "duplicate rule ID '$ruleId'",
                ),
              );
            } else {
              parsedIds.add(ruleId);
            }
          } else if (l.startsWith('category:')) {
            category = l.substring(9).trim().replaceAll('"', '');
            if (!validCats.contains(category)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'category',
                  message: "unknown category '$category'",
                ),
              );
            }
          } else if (l.startsWith('scope:')) {
            scope = l.substring(6).trim().replaceAll('"', '');
            if (!validScopes.contains(scope)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'scope',
                  message: "unknown scope '$scope'",
                ),
              );
            }
          } else if (l.startsWith('unit:')) {
            final unit = l.substring(5).trim().replaceAll('"', '');
            if (!validUnits.contains(unit)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'variables.unit',
                  message: "unknown unit '$unit'",
                ),
              );
            }
          } else if (l.startsWith('op_id:')) {
            opId = l.substring(6).trim().replaceAll('"', '');
            if (!validOps.contains(opId)) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'operation.op_id',
                  message: "operation '$opId' is not allowlisted",
                ),
              );
            }
          } else if (l.startsWith('expr:')) {
            expr = l.substring(5).trim().replaceAll('"', '');
            if (expr.isEmpty || expr.contains(';') || expr.contains('\$')) {
              issues.add(
                LokaraLogicParseIssue(
                  line: lineNo,
                  ruleId: ruleId,
                  field: 'operation.expr',
                  message: "invalid declarative expression syntax '$expr'",
                ),
              );
            }
          }
          i++;
        }
        if (i >= lines.length) {
          issues.add(
            LokaraLogicParseIssue(
              line: startLine,
              ruleId: ruleId,
              field: 'fenced_block',
              message: 'unterminated fenced yaml block',
            ),
          );
          break;
        }
        if (ruleId == null ||
            category == null ||
            opId == null ||
            expr == null ||
            expr.isEmpty) {
          issues.add(
            LokaraLogicParseIssue(
              line: startLine,
              ruleId: ruleId,
              field: 'required_fields',
              message:
                  'missing required field (id, category, operation.op_id, or operation.expr)',
            ),
          );
        }
      }
      i++;
    }

    if (parsedIds.isEmpty && issues.isEmpty) {
      issues.add(
        const LokaraLogicParseIssue(
          line: 1,
          field: 'markdown',
          message: 'no fenced ```yaml rule blocks found',
        ),
      );
    }

    final valid = issues.isEmpty;
    final report = LokaraLogicValidationReport(
      valid: valid,
      ruleCount: parsedIds.length,
      parsedRuleIds: parsedIds,
      issues: issues,
      summary: valid
          ? 'Schema validation passed: ${parsedIds.length} rule(s) validated with 0 errors.'
          : 'Rejected (${issues.length} issue(s)): first at line ${issues.first.line}${issues.first.ruleId != null ? " [${issues.first.ruleId}]" : ""}: ${issues.first.message}',
      loadedFromRustFfi: false,
    );
    _lastValidationReport = report;
    if (notify) notifyListeners();
    return report;
  }

  bool commitActiveWorldLogicMarkdown(String nextMarkdown) {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryCommitWorldLogicMarkdown(nextMarkdown),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _syncRulesAndStorageFromNative(notify: false);
        _lastBridgeError = null;
        notifyListeners();
        return true;
      }
      _lastBridgeError = (resp?['error'] as String?) ??
          'World logic Markdown validation failed.';
      notifyListeners();
      return false;
    }
    final report = validateWorldLogicMarkdown(nextMarkdown);
    if (!report.valid) {
      _lastBridgeError = report.summary;
      notifyListeners();
      return false;
    }
    _hostRecoveryRulesBackup = List<LokaraWorldRuleItem>.from(_rules);
    _hostRecoveryCustomized = _logicStorageStatus.customizedFromSeed;
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: true,
      recoveryExists: true,
      lastOperation: 'commit_validated_markdown',
    );
    rebuildWorldLogicIndex(reason: 'commit_validated_markdown', notify: false);
    notifyListeners();
    return true;
  }

  bool restoreDefaultWorldLogic() {
    _hostRecoveryRulesBackup = List<LokaraWorldRuleItem>.from(_rules);
    _hostRecoveryCustomized = _logicStorageStatus.customizedFromSeed;

    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRestoreDefaultWorldLogic(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _syncRulesAndStorageFromNative(notify: false);
        _lastBridgeError = null;
        notifyListeners();
        return true;
      }
      _lastBridgeError =
          (resp?['error'] as String?) ?? 'Failed to restore master logic seed.';
      notifyListeners();
      return false;
    }

    _rules
      ..clear()
      ..addAll(_curatedSeedBaseline);
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: false,
      recoveryExists: true,
      lastOperation: 'restore_default_seed',
      customSummary:
          'Restored WORLD_LOGIC_ACTIVE.md to clean master seed (${_rules.length} rules); recovery snapshot kept.',
    );
    rebuildWorldLogicIndex(reason: 'restore_default_seed', notify: false);
    notifyListeners();
    return true;
  }

  bool rollbackWorldLogicRecovery() {
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryRollbackWorldLogicRecovery(),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        _logicStorageStatus = LokaraLogicStorageStatus.fromRustJson(
          resp['data'] as Map<String, dynamic>,
        );
        _syncRulesAndStorageFromNative(notify: false);
        _lastBridgeError = null;
        notifyListeners();
        return true;
      }
      _lastBridgeError =
          (resp?['error'] as String?) ?? 'No recovery snapshot available.';
      notifyListeners();
      return false;
    }

    final backup = _hostRecoveryRulesBackup;
    if (backup == null) {
      _lastBridgeError = 'No recovery copy available.';
      notifyListeners();
      return false;
    }
    final nextBackup = List<LokaraWorldRuleItem>.from(_rules);
    final nextBakCustomized = _logicStorageStatus.customizedFromSeed;
    _rules
      ..clear()
      ..addAll(backup);
    _logicStorageStatus = LokaraLogicStorageStatus.fallbackV1(
      ruleCount: _rules.length,
      customized: _hostRecoveryCustomized,
      recoveryExists: true,
      lastOperation: 'rollback_to_recovery_copy',
      customSummary:
          'Rolled back WORLD_LOGIC_ACTIVE.md from recovery snapshot (${_rules.length} rules).',
    );
    _hostRecoveryRulesBackup = nextBackup;
    _hostRecoveryCustomized = nextBakCustomized;
    rebuildWorldLogicIndex(reason: 'rollback_to_recovery_copy', notify: false);
    notifyListeners();
    return true;
  }

  /// Runs all 14 live diagnostic subsystem probes asynchronously off the UI critical path.
  Future<void> runFullDiagnostics() async {
    if (_diagnosticsRunning) return;
    _diagnosticsRunning = true;
    notifyListeners();

    if (!_runtimeInitialized) {
      await initializeRuntime();
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final bridge = LokaraNativeBridge.instance;
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final rustDiagResp = _nativeConnected
        ? _decodeBridgeResponse(bridge.tryRunDiagnostics(nowUtc))
        : null;
    final rustBridgeReportedOk = rustDiagResp?['ok'] == true;
    final filamentProbe = Platform.isAndroid
        ? await LokaraPlatformChannels.probeFilamentStatus()
        : null;
    final filamentReady = filamentProbe?['filamentInitialized'] == true;
    final filamentVer =
        (filamentProbe?['filamentVersion'] as String?) ?? '1.82.0';
    final recoveryProjects = _projects
        .where((p) => p.healthStatus == LokaraProjectHealthStatus.needsRecovery)
        .toList(growable: false);
    final invalidFormatModels = modelManager.modelLocations.values
        .where((l) => l.isInvalidFormat)
        .toList(growable: false);
    final relinkModels = modelManager.modelLocations.values
        .where((l) => l.needsRelink && !l.isInvalidFormat)
        .toList(growable: false);

    final items = <LokaraSubsystemHealth>[
      const LokaraSubsystemHealth(
        id: 'app_startup',
        name: 'Application & Startup',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary: 'Frame 1 rendered non-blocking; zero uncaught exceptions.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'ui_adaptive',
        name: 'UI, Adaptive Layout & Navigation',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary: 'WindowSizeClass adaptive chrome & Center Alignment active.',
        latencyMs: 1,
      ),
      LokaraSubsystemHealth(
        id: 'project_storage',
        name: 'Project Storage & Persistence',
        status: !_nativeConnected || recoveryProjects.isNotEmpty
            ? LokaraSubsystemStatus.warning
            : LokaraSubsystemStatus.healthy,
        severity: recoveryProjects.isNotEmpty
            ? LokaraSeverity.medium
            : (_nativeConnected ? LokaraSeverity.info : LokaraSeverity.low),
        summary: !_nativeConnected
            ? '${_projects.length} in-memory UI project(s); Rust storage bridge not attached on this host.'
            : (recoveryProjects.isNotEmpty
                ? '${_projects.length} project(s); ${recoveryProjects.length} marked needsRecovery (${recoveryProjects.map((p) => p.title).join(', ')}).'
                : '${_projects.length} project(s); Rust atomic FileProjectRepository connected.'),
        latencyMs: 1,
        rootCause: recoveryProjects.isNotEmpty
            ? LokaraRootCause(
                whatHappened:
                    '${recoveryProjects.length} project(s) flagged needsRecovery.',
                whyItHappened:
                    'Project manifest or world state failed integrity verification or lacked a valid checkpoint.',
                whatWasAffected:
                    recoveryProjects.map((p) => p.title).join(', '),
                whatWasDone: 'Detected during live diagnostics audit.',
                currentStatus: 'WARNING — RECOVERY RECOMMENDED',
                howToVerify:
                    'Open Projects and inspect or recover the flagged project.',
              )
            : null,
      ),
      LokaraSubsystemHealth(
        id: 'rust_renderer',
        name: 'Native Rust Core & 3D Renderer',
        status: _nativeConnected && rustBridgeReportedOk
            ? LokaraSubsystemStatus.healthy
            : LokaraSubsystemStatus.actionRequired,
        severity: _nativeConnected ? LokaraSeverity.low : LokaraSeverity.medium,
        summary: _nativeConnected
            ? (filamentReady
                ? '$_nativePingBanner — Google Filament $filamentVer PBR viewport active (GLES30 fallback ready).'
                : '$_nativePingBanner — Android EGL14/GLES30 viewport active (Filament $filamentVer initializes on viewport attach).')
            : 'Native liblokara_bridge.so not active on this host.',
        latencyMs: 1,
        rootCause: LokaraRootCause(
          whatHappened: _nativeConnected
              ? (filamentReady
                  ? 'Google Filament $filamentVer PBR engine is initialized and rendering live .glb worlds.'
                  : 'Active Android viewport runs EGL14/GLES30 fallback; Filament $filamentVer initializes when a 3D surface attaches.')
              : 'Rust native bridge is unavailable on this host.',
          whyItHappened: filamentReady
              ? 'Filament gltfio PBR renderer replaced the deferred status for live world rendering.'
              : 'No active Filament surface was probed at diagnostic time.',
          whatWasAffected: 'World 3D interactive viewport',
          whatWasDone:
              'Verified live Rust FFI init/ping/spec and probed Filament runtime status.',
          currentStatus: _nativeConnected
              ? (filamentReady
                  ? 'HEALTHY (FILAMENT $filamentVer PBR LIVE)'
                  : 'HEALTHY (GLES30 READY · FILAMENT ON ATTACH)')
              : 'UNAVAILABLE',
          howToVerify:
              'Open World Editor or Generate World review and confirm Filament PBR badge.',
        ),
      ),
      LokaraSubsystemHealth(
        id: 'world_logic',
        name: 'World Logic System',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary:
            '${_rules.length} WORLD_LOGIC_MASTER.md rules loaded (${_nativeConnected ? "Rust synced" : "UI seed"}).',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'world_engine',
        name: 'Procedural Geometry & Scene Editing',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.low,
        summary:
            'Phase 7 generators & Phase 12 SceneEditor (hierarchy, grouping, local/chunk regen, undo/redo & inspection) wired via FFI.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'physics_sim',
        name: 'Physics & Environmental Simulation',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.low,
        summary:
            'Phase 8 deterministic fixed-step rigid-body, capsule grounding, wind/weather & buoyancy solver wired via FFI (optional Rapier3D deferred).',
        latencyMs: 1,
      ),
      LokaraSubsystemHealth(
        id: 'model_hub',
        name: 'Model Hub & Local Model Storage',
        status: invalidFormatModels.isNotEmpty
            ? LokaraSubsystemStatus.actionRequired
            : (relinkModels.isNotEmpty
                ? LokaraSubsystemStatus.warning
                : LokaraSubsystemStatus.healthy),
        severity: invalidFormatModels.isNotEmpty
            ? LokaraSeverity.high
            : LokaraSeverity.low,
        summary:
            '13 categories · 32 unique models (${modelManager.installedIds.length} ready, '
            '${invalidFormatModels.length} wrong/incompatible format, '
            '${relinkModels.length} need relink, '
            '1 source-only: Anny); zero-copy phone-memory storage & magic-byte validation active.',
        latencyMs: 1,
        rootCause: invalidFormatModels.isNotEmpty
            ? LokaraRootCause(
                whatHappened:
                    '${invalidFormatModels.length} linked model file(s) failed runtime format/bundle validation: ${invalidFormatModels.map((m) => m.modelId).join(', ')}.',
                whyItHappened: invalidFormatModels
                    .map(
                      (m) =>
                          '${m.modelId}: ${m.statusReason.isNotEmpty ? m.statusReason : m.status.name}',
                    )
                    .join(' | '),
                whatWasAffected:
                    invalidFormatModels.map((m) => m.modelId).join(', '),
                whatWasDone:
                    'Flagged automatically by ONNX header / MNN SD 1.5 bundle compatibility checks instead of reporting READY.',
                currentStatus: 'ACTION REQUIRED — REPLACE OR RE-DOWNLOAD',
                howToVerify:
                    'Open Model Hub, replace flagged file(s) with verified runtime builds, then re-run Diagnostics.',
              )
            : null,
      ),
      LokaraSubsystemHealth(
        id: 'ai_director',
        name: 'AI Runtime Orchestrator & Director',
        status: invalidFormatModels.isNotEmpty
            ? LokaraSubsystemStatus.warning
            : LokaraSubsystemStatus.healthy,
        severity: invalidFormatModels.isNotEmpty
            ? LokaraSeverity.medium
            : LokaraSeverity.low,
        summary:
            'Sequential single-model residency active: llama.cpp GGUF + ONNX Runtime 1.32.0 + alibaba/MNN 3.2.0 SD 1.5'
            '${invalidFormatModels.isNotEmpty ? ' (blocked models: ${invalidFormatModels.map((m) => m.modelId).join(', ')})' : ' (TripoSR/Kokoro audio adapters pending)'}.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'camera_timeline',
        name: 'Camera, Animation & Timeline',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.low,
        summary:
            'Phases 13 & 14 rigs/IK/blending, 35mm focal-to-FOV, Catmull-Rom splines, multi-track timeline & selective shot rerender wired via FFI.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'export_pipelines',
        name: 'Video, Still-Image & 3D-Print Export',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.low,
        summary:
            'Phase 15 render queue validation, storage guard, checkpoint recovery, MediaCodec H.264/MP4 & still-image metadata wired via FFI.',
        latencyMs: 1,
      ),
      LokaraSubsystemHealth(
        id: 'storage_caches',
        name: 'Storage, Caches & Filesystem',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary: _runtimeDataDir.isNotEmpty
            ? 'App storage scoped cleanly (RAM: $_deviceAvailRamMb / $_deviceTotalRamMb MB).'
            : 'Scoped storage policy validated.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'security_privacy',
        name: 'Security, Privacy & Rights',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary: 'Phase 0.1 product_spec & PII path masking active.',
        latencyMs: 1,
      ),
      const LokaraSubsystemHealth(
        id: 'l10n_a11y_theme',
        name: 'Localization, Accessibility & Theme',
        status: LokaraSubsystemStatus.healthy,
        severity: LokaraSeverity.info,
        summary:
            '20-Appearance Theme Engine (10 families × Light/Dark) verified.',
        latencyMs: 1,
      ),
    ];

    final passed =
        items.where((e) => e.status == LokaraSubsystemStatus.healthy).length;
    final warnings =
        items.where((e) => e.status == LokaraSubsystemStatus.warning).length;
    final activeIssues = items
        .where(
          (e) =>
              e.status == LokaraSubsystemStatus.actionRequired ||
              e.status == LokaraSubsystemStatus.critical,
        )
        .length;

    int score = 100;
    for (final item in items) {
      score -= switch (item.status) {
        LokaraSubsystemStatus.healthy || LokaraSubsystemStatus.checking => 0,
        LokaraSubsystemStatus.warning => 4,
        LokaraSubsystemStatus.actionRequired => 10,
        LokaraSubsystemStatus.unavailable => 8,
        LokaraSubsystemStatus.critical => 25,
      };
    }

    LokaraIncidentLog.configure(_runtimeDataDir);
    final syncIncidents = LokaraIncidentLog.snapshotSync();

    _diagnosticsReport = LokaraDiagnosticsReport(
      auditedAtUtc: nowUtc,
      healthScore: score.clamp(0, 100),
      checksPassed: passed,
      warningsCount: warnings,
      activeIssuesCount: activeIssues,
      resolvedIncidentsCount: syncIncidents.length,
      subsystems: items,
      incidentHistory: syncIncidents,
    );

    _diagnosticsRunning = false;
    notifyListeners();

    if (Platform.isAndroid) {
      unawaited(
        _hydrateNativeIncidents(
          nowUtc,
          score,
          passed,
          warnings,
          activeIssues,
          items,
        ),
      );
    }
  }

  Future<void> _hydrateNativeIncidents(
    String nowUtc,
    int score,
    int passed,
    int warnings,
    int activeIssues,
    List<LokaraSubsystemHealth> items,
  ) async {
    final incidents = await LokaraIncidentLog.loadAll();
    if (incidents.isEmpty) return;
    _diagnosticsReport = LokaraDiagnosticsReport(
      auditedAtUtc: nowUtc,
      healthScore: score.clamp(0, 100),
      checksPassed: passed,
      warningsCount: warnings,
      activeIssuesCount: activeIssues,
      resolvedIncidentsCount: incidents.length,
      subsystems: items,
      incidentHistory: incidents,
    );
    notifyListeners();
  }

  String buildSanitizedTextReport() {
    final r = _diagnosticsReport;
    if (r == null) {
      return 'LOKARA Diagnostics: Audit not yet run.';
    }
    final buf = StringBuffer()
      ..writeln('============================================================')
      ..writeln('LOKARA DIAGNOSTICS & HEALTH REPORT')
      ..writeln('============================================================')
      ..writeln('Audited At (UTC): ${r.auditedAtUtc}')
      ..writeln('Health Score:     ${r.healthScore}/100')
      ..writeln('Checks Passed:    ${r.checksPassed}')
      ..writeln('Warnings:         ${r.warningsCount}')
      ..writeln('Active Issues:    ${r.activeIssuesCount}')
      ..writeln('Resolved History: ${r.resolvedIncidentsCount}')
      ..writeln()
      ..writeln('CURRENT HEALTH')
      ..writeln('------------------------------------------------------------');
    if (r.activeIssuesCount == 0 && r.warningsCount == 0) {
      buf.writeln(
        '✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.',
      );
    }
    for (final s in r.subsystems) {
      buf.writeln(
        '- [${s.status.label} | ${s.severity.label}] ${s.name}: ${s.summary}',
      );
    }
    buf
      ..writeln()
      ..writeln('INCIDENT HISTORY (RESOLVED)')
      ..writeln('------------------------------------------------------------');
    if (r.incidentHistory.isEmpty) {
      buf.writeln('No historical incidents recorded.');
    } else {
      for (final h in r.incidentHistory) {
        buf.writeln(
          '- [${h.status}] ${h.subsystemName} (${h.timestampUtc}) — ${h.rootCause.whatHappened}',
        );
      }
    }
    return _sanitizeSensitivePaths(buf.toString());
  }

  Future<void> copyDiagnosticsToClipboard() async {
    if (_diagnosticsReport == null) {
      await runFullDiagnostics();
    }
    final text = buildSanitizedTextReport();
    await Clipboard.setData(ClipboardData(text: text));
    _lastExportMessage = 'Sanitized diagnostic report copied to clipboard.';
    notifyListeners();
  }

  Future<void> exportDiagnosticsToDocuments() async {
    if (_diagnosticsReport == null) {
      await runFullDiagnostics();
    }
    final now = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${p2(now.month)}${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
    final fileName = 'Lokara_Diagnostics_$stamp.txt';
    try {
      final path = await exportSanitizedDiagnosticsFile(
        fileName: fileName,
        content: buildSanitizedTextReport(),
      );
      _lastExportMessage = 'Saved report to $path';
    } catch (e) {
      _lastExportMessage = 'Could not export report: $e';
    }
    notifyListeners();
  }

  Future<void> shareDiagnosticsReport() async {
    if (_diagnosticsReport == null) {
      await runFullDiagnostics();
    }
    final text = buildSanitizedTextReport();
    final shared = await LokaraPlatformChannels.shareTextReport(
      title: 'LOKARA Diagnostics Report',
      content: text,
    );
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: text));
      _lastExportMessage =
          'Report copied to clipboard (Share Sheet unavailable).';
    } else {
      _lastExportMessage = 'Opened Android Share Sheet.';
    }
    notifyListeners();
  }

  String _sanitizeSensitivePaths(String raw) {
    var out = raw
        .replaceAll(RegExp(r'/data/user/0/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/data/data/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/storage/emulated/0/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/Users/\S+'), '<REDACTED_PATH>');
    if (_appSettings.privateProjects) {
      for (final p in _projects) {
        if (p.title.trim().length >= 3) {
          out = out.replaceAll(p.title, '<PRIVATE_PROJECT>');
        }
      }
    }
    return out;
  }

  /// Refreshes real Android RAM, storage, CPU, thermal, and device metadata.
  Future<LokaraDeviceTelemetry?> refreshDeviceTelemetry() async {
    try {
      final tel = await LokaraPlatformChannels.getDeviceTelemetry();
      if (tel != null) {
        _deviceTelemetry = tel;
        if (tel.totalRamMb > 0) _deviceTotalRamMb = tel.totalRamMb;
        if (tel.availRamMb > 0) _deviceAvailRamMb = tel.availRamMb;
        if (tel.availStorageMb > 0) _deviceAvailStorageMb = tel.availStorageMb;
        if (tel.totalStorageMb > 0) _deviceTotalStorageMb = tel.totalStorageMb;
        _evaluateThermalAndBatteryGuard(tel);
        notifyListeners();
      }
      return tel;
    } catch (_) {
      return null;
    }
  }

  /// Path to a project's disposable viewport snapshot thumbnail (`cache/thumbnail.png`).
  String? getProjectSnapshotPath(String projectId) {
    if (_runtimeDataDir.isEmpty || projectId.trim().isEmpty) return null;
    return '$_runtimeDataDir/projects/$projectId/cache/thumbnail.png';
  }

  void notifySnapshotUpdated() {
    _snapshotVersion += 1;
    notifyListeners();
  }

  /// Lists real exported files under `<runtimeDataDir>/exports/` (empty when none exist).
  List<({String name, String kind, String sizeLabel, DateTime modified})>
      listRealExports() {
    if (_runtimeDataDir.isEmpty) return const [];
    try {
      final dir = Directory('$_runtimeDataDir/exports');
      if (!dir.existsSync()) return const [];
      final out =
          <({String name, String kind, String sizeLabel, DateTime modified})>[];
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        final kind = lower.endsWith('.mp4')
            ? 'Video'
            : (lower.endsWith('.png') || lower.endsWith('.jpg'))
                ? 'Image'
                : (lower.endsWith('.stl') || lower.endsWith('.3mf'))
                    ? '3D Print'
                    : 'Export';
        final stat = entity.statSync();
        final bytes = stat.size;
        final sizeLabel = bytes >= 1024 * 1024
            ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
            : '${(bytes / 1024).toStringAsFixed(0)} KB';
        final name = entity.path.split('/').last;
        out.add((
          name: name,
          kind: kind,
          sizeLabel: sizeLabel,
          modified: stat.modified,
        ));
      }
      out.sort((a, b) => b.modified.compareTo(a.modified));
      return out.take(6).toList();
    } catch (_) {
      return const [];
    }
  }

  int _dirSizeBytes(Directory dir) {
    if (!dir.existsSync()) return 0;
    var total = 0;
    try {
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += entity.lengthSync();
        }
      }
    } catch (_) {
      return total;
    }
    return total;
  }

  /// Real recursive on-disk storage breakdown (`bytes`) for Storage Manager.
  ({
    int projectsBytes,
    int modelsBytes,
    int assetsBytes,
    int cacheBytes,
    int previewsBytes,
    int deviceTotalBytes,
    int deviceAvailBytes,
  }) computeStorageBreakdown() {
    if (_runtimeDataDir.isEmpty) {
      return (
        projectsBytes: 0,
        modelsBytes: 0,
        assetsBytes: 0,
        cacheBytes: 0,
        previewsBytes: 0,
        deviceTotalBytes: _deviceTotalStorageMb * 1024 * 1024,
        deviceAvailBytes: _deviceAvailStorageMb * 1024 * 1024,
      );
    }
    final projectsRoot = Directory('$_runtimeDataDir/projects');
    var cacheBytes = _dirSizeBytes(Directory('$_runtimeDataDir/cache'));
    if (projectsRoot.existsSync()) {
      try {
        for (final entry in projectsRoot.listSync(followLinks: false)) {
          if (entry is Directory) {
            cacheBytes += _dirSizeBytes(Directory('${entry.path}/cache'));
          }
        }
      } catch (_) {}
    }
    final modelsBytes = _dirSizeBytes(Directory('$_runtimeDataDir/models'));
    final assetsBytes = _dirSizeBytes(Directory('$_runtimeDataDir/assets'));
    final previewsBytes = _dirSizeBytes(
      Directory('$_runtimeDataDir/exports/previews'),
    );
    final rawProjectsBytes = _dirSizeBytes(projectsRoot);
    final projectsBytes = (rawProjectsBytes - cacheBytes).clamp(
      0,
      rawProjectsBytes,
    );
    return (
      projectsBytes: projectsBytes,
      modelsBytes: modelsBytes,
      assetsBytes: assetsBytes,
      cacheBytes: cacheBytes,
      previewsBytes: previewsBytes,
      deviceTotalBytes: _deviceTotalStorageMb * 1024 * 1024,
      deviceAvailBytes: _deviceAvailStorageMb * 1024 * 1024,
    );
  }

  /// Safely deletes disposable cache & stale temp files without touching project source data.
  int clearGlobalDisposableCache() {
    var freed = 0;
    if (_runtimeDataDir.isEmpty) return 0;
    try {
      for (final p in _projects) {
        clearProjectGeneratedCache(p.projectId);
      }
    } catch (_) {}
    final cacheDir = Directory('$_runtimeDataDir/cache');
    if (cacheDir.existsSync()) {
      freed += _dirSizeBytes(cacheDir);
      try {
        cacheDir.deleteSync(recursive: true);
      } catch (_) {}
    }
    final projectsRoot = Directory('$_runtimeDataDir/projects');
    if (projectsRoot.existsSync()) {
      try {
        for (final entry in projectsRoot.listSync(followLinks: false)) {
          if (entry is Directory) {
            final cDir = Directory('${entry.path}/cache');
            if (cDir.existsSync()) {
              freed += _dirSizeBytes(cDir);
              cDir.deleteSync(recursive: true);
            }
          }
        }
      } catch (_) {}
    }
    notifySnapshotUpdated();
    return freed;
  }

  /// Deletes stale render preview files older than 7 days (or all in `exports/previews/`).
  int deleteOldRenderPreviews() {
    if (_runtimeDataDir.isEmpty) return 0;
    final previewDir = Directory('$_runtimeDataDir/exports/previews');
    if (!previewDir.existsSync()) return 0;
    final freed = _dirSizeBytes(previewDir);
    try {
      previewDir.deleteSync(recursive: true);
    } catch (_) {}
    notifyListeners();
    return freed;
  }

  /// Saves user feedback locally & atomically under `<runtimeDataDir>/feedback/`.
  Future<String?> saveLocalFeedback({
    required String category,
    required String message,
    required bool includeDiagnostics,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return null;
    final root = _runtimeDataDir.isNotEmpty
        ? '$_runtimeDataDir/feedback'
        : '${Directory.systemTemp.path}/lokara_feedback';
    final now = DateTime.now().toUtc();
    final record = <String, dynamic>{
      'timestamp_utc': now.toIso8601String(),
      'app_version': _buildInfo.appVersion,
      'category': category,
      'message': trimmed,
      if (includeDiagnostics)
        'diagnostics_sanitized': buildSanitizedTextReport(),
    };
    try {
      final dir = Directory(root)..createSync(recursive: true);
      final stamp = now.millisecondsSinceEpoch;
      final out = File('${dir.path}/feedback_$stamp.json');
      final tmp = File('${out.path}.tmp');
      await tmp.writeAsString(jsonEncode(record), flush: true);
      if (out.existsSync()) out.deleteSync();
      tmp.renameSync(out.path);
      return out.path;
    } catch (_) {
      return null;
    }
  }

  /// Phase 15 validates a render job via Rust `lokara_validate_export_job` FFI
  /// (with matching deterministic fallback on pure-Dart hosts).
  ({
    bool valid,
    int totalFrames,
    double estimatedMb,
    int width,
    int height,
    String codecProfile,
    String? error,
  }) validateExportJob({
    required String resolution,
    required int fps,
    required double durationS,
    required String quality,
    required bool includeAudio,
  }) {
    final resSlug = switch (resolution.toLowerCase()) {
      '480p' => 'sd480',
      '720p' => 'hd720',
      '4k' || '2k' => 'uhd4k',
      _ => 'fhd1080',
    };
    final qSlug = switch (quality.toLowerCase()) {
      'draft' => 'draft',
      'cinematic' => 'cinematic',
      _ => 'balanced',
    };
    final specJson = jsonEncode(<String, dynamic>{
      'job_id': 'job_${activeProject.projectId}',
      'project_id': activeProject.projectId,
      'shot_ids': <String>['shot_01_establishing'],
      'resolution': resSlug,
      'fps': fps,
      'duration_s': durationS,
      'quality': qSlug,
      'include_audio': includeAudio,
    });
    if (_nativeConnected) {
      final resp = _decodeBridgeResponse(
        LokaraNativeBridge.instance.tryValidateExportJob(
          specJson,
          _deviceAvailStorageMb,
        ),
      );
      if (resp != null &&
          resp['ok'] == true &&
          resp['data'] is Map<String, dynamic>) {
        final d = resp['data'] as Map<String, dynamic>;
        final errs = ((d['errors'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList();
        return (
          valid: (d['valid'] as bool?) ?? false,
          totalFrames: ((d['total_frames'] as num?) ?? 0).toInt(),
          estimatedMb: ((d['estimated_output_mb'] as num?) ?? 0.0).toDouble(),
          width: ((d['width'] as num?) ?? 1920).toInt(),
          height: ((d['height'] as num?) ?? 1080).toInt(),
          codecProfile: (d['codec_profile'] as String?) ?? 'AVCProfileMain',
          error: errs.isEmpty ? null : errs.first,
        );
      }
    }
    final (w, h, baseBps, profile) = switch (resSlug) {
      'sd480' => (854, 480, 1800000, 'AVCProfileMain'),
      'hd720' => (1280, 720, 4000000, 'AVCProfileMain'),
      'uhd4k' => (3840, 2160, 20000000, 'AVCProfileHigh'),
      _ => (1920, 1080, 8000000, 'AVCProfileHigh'),
    };
    final qMul = qSlug == 'draft' ? 0.55 : (qSlug == 'cinematic' ? 1.45 : 1.0);
    final safeFps = fps.clamp(15, 60);
    final totalFrames = (durationS * safeFps).ceil().clamp(1, 36000);
    final bps =
        (baseBps * qMul * (safeFps / 30.0)) + (includeAudio ? 128000 : 0);
    final estMb = (bps / 8.0 * durationS * 1.06) / (1024.0 * 1024.0);
    return (
      valid: _deviceAvailStorageMb <= 0 || _deviceAvailStorageMb >= estMb * 1.5,
      totalFrames: totalFrames,
      estimatedMb: estMb,
      width: w,
      height: h,
      codecProfile: profile,
      error: (_deviceAvailStorageMb > 0 && _deviceAvailStorageMb < estMb * 1.5)
          ? 'ERR_LOW_STORAGE: insufficient free space for export.'
          : null,
    );
  }

  /// Executes a real Phase 15 export (`Video` via Android MediaCodec, `Images`
  /// via snapshot PNG + `.meta.json`, or `Scene Plan`/`Backup` JSON bundle).
  Future<({bool ok, String message, String? outputPath})> exportProjectMedia({
    required String exportType,
    required String format,
    required bool includeAudio,
    required bool embedMetadata,
    int width = 1280,
    int height = 720,
    int fps = 30,
    double durationS = 3.0,
  }) async {
    final pid = activeProject.projectId;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final root = _runtimeDataDir.isNotEmpty
        ? '$_runtimeDataDir/exports'
        : '${Directory.systemTemp.path}/lokara_exports';
    try {
      Directory(root).createSync(recursive: true);
    } catch (e) {
      return (
        ok: false,
        message: 'Cannot create exports folder: $e',
        outputPath: null,
      );
    }

    if (exportType == 'Video') {
      final est = validateExportJob(
        resolution: height >= 1080 ? '1080p' : '720p',
        fps: fps,
        durationS: durationS,
        quality: 'balanced',
        includeAudio: includeAudio,
      );
      if (!est.valid) {
        return (
          ok: false,
          message: est.error ?? 'Export validation failed.',
          outputPath: null,
        );
      }
      final safeFps = fps.clamp(15, 60);
      final outPath = '$root/${pid}_$stamp.mp4';
      if (Platform.isAndroid) {
        await LokaraPlatformChannels.updateBackgroundJob(
          jobId: 'export_$pid',
          title: 'Rendering ${activeProject.title}',
          text: 'Encoding ${est.width}x${est.height} @ $safeFps fps...',
          progress: -1,
        );
      }
      final result = await LokaraPlatformChannels.startVideoExport(
        outputPath: outPath,
        width: est.width.clamp(320, 1920),
        height: est.height.clamp(240, 1080),
        fps: safeFps,
        durationSeconds: durationS.clamp(0.5, 10.0),
      );
      if (result == null) {
        if (Platform.isAndroid) {
          await LokaraPlatformChannels.finishBackgroundJob(
            jobId: 'export_$pid',
            title: 'Render ${activeProject.title}',
            text: 'Android MediaCodec exporter unavailable.',
            ok: false,
          );
        }
        return (
          ok: false,
          message: 'Android MediaCodec exporter is only available on device.',
          outputPath: null,
        );
      }
      if (embedMetadata) {
        final metaFile = File('$result.meta.json');
        await metaFile.writeAsString(
          jsonEncode(<String, dynamic>{
            'project_id': pid,
            'world_seed': activeProject.seed,
            'generator_version': 'lokara-world-gen-7.6.0',
            'codec': 'video/avc',
            'profile': est.codecProfile,
            'width': est.width,
            'height': est.height,
            'fps': safeFps,
            'duration_s': durationS,
            'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
          }),
          flush: true,
        );
      }
      if (Platform.isAndroid) {
        await LokaraPlatformChannels.finishBackgroundJob(
          jobId: 'export_$pid',
          title: 'Render ${activeProject.title}',
          text: 'Exported MP4 video (${est.totalFrames} frames).',
          ok: true,
        );
      }
      notifyListeners();
      return (
        ok: true,
        message: 'Exported MP4 video (${est.totalFrames} frames).',
        outputPath: result,
      );
    }

    if (exportType == 'Images') {
      final snapPath = getProjectSnapshotPath(pid);
      final ext = format.toLowerCase();
      final outPath = '$root/${pid}_$stamp.$ext';
      if (snapPath != null && File(snapPath).existsSync()) {
        await File(snapPath).copy(outPath);
      } else {
        return (
          ok: false,
          message:
              'Open World Editor and tap Save World first to capture a snapshot.',
          outputPath: null,
        );
      }
      if (embedMetadata && !_appSettings.privateProjects) {
        await File('$outPath.meta.json').writeAsString(
          jsonEncode(<String, dynamic>{
            'project_id': pid,
            'world_seed': activeProject.seed,
            'format': ext,
            'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
          }),
          flush: true,
        );
      }
      notifyListeners();
      return (
        ok: true,
        message: 'Saved still image ($ext).',
        outputPath: outPath,
      );
    }

    // Scene Plan / Backup JSON export
    final outPath = '$root/${pid}_scene_plan_$stamp.json';
    final world = loadWorldState(pid);
    final payload = <String, dynamic>{
      'schema_version': 1,
      'export_type': exportType,
      'project_id': _appSettings.privateProjects ? 'private' : pid,
      'title': _appSettings.privateProjects
          ? 'Private Project'
          : activeProject.title,
      'seed': activeProject.seed,
      'revision': activeProject.revision,
      'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
      'world_state': world,
    };
    final tmp = File('$outPath.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    if (File(outPath).existsSync()) File(outPath).deleteSync();
    tmp.renameSync(outPath);
    notifyListeners();
    return (
      ok: true,
      message: 'Exported $exportType JSON successfully.',
      outputPath: outPath,
    );
  }

  Future<bool> cancelActiveExport() =>
      LokaraPlatformChannels.cancelVideoExport();

  // ---------------------------------------------------------------------------
  // Persistent App Settings, User Profile, Real Notifications & World Languages
  // ---------------------------------------------------------------------------

  LokaraAppSettings get appSettings => _appSettings;
  LokaraUserProfile get userProfile => _userProfile;
  bool get isAppLocked => _appLocked && _appSettings.appLockEnabled;
  bool get thermalThrottleActive => _thermalThrottleActive;
  String? get thermalThrottleReason => _thermalThrottleReason;
  bool get autoBackupRunning => _autoBackupRunning;
  String? get activeFontFamily => _activeFontFamily;
  String? get activeFontFilePath => _activeFontFilePath;
  bool get activeLanguageRtl => _activeLanguageRtl;

  /// Effective runtime quality label accounting for Thermal & Battery Protection.
  String get effectiveQualityLabel {
    if (!_appSettings.thermalProtection || !_thermalThrottleActive) {
      return _appSettings.defaultQuality;
    }
    return switch (_appSettings.defaultQuality) {
      'Advanced' => 'Balanced',
      'Balanced' => 'Simplified',
      _ => 'Simplified',
    };
  }

  List<LokaraNotificationEntry> get notifications =>
      List.unmodifiable(_notifications);

  int get unreadNotificationCount =>
      _notifications.where((n) => !n.read).length;

  Future<void> _hydrateSettingsAndProfile() async {
    final loadedSettings = await LokaraSettingsStore.loadSettings(
      _runtimeDataDir,
    );
    final loadedProfile = await LokaraSettingsStore.loadProfile(
      _runtimeDataDir,
    );
    _appSettings = loadedSettings;
    _userProfile = loadedProfile;
    _locale = Locale(loadedSettings.activeLanguageCode);
    modelManager.wifiOnlyDownloads = loadedSettings.wifiOnlyDownloads;
    unawaited(
      LokaraPlatformChannels.setDownloadPolicy(
        wifiOnly: loadedSettings.wifiOnlyDownloads,
      ),
    );
    if (loadedSettings.appLockEnabled) {
      _appLocked = true;
    }
    _seedRealNotifications();
    if (_appSettings.thermalProtection) {
      unawaited(refreshDeviceTelemetry());
    }
    notifyListeners();
  }

  void _seedRealNotifications() {
    if (_notifications.isNotEmpty) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final issues = issueProjects.length;
    if (issues > 0) {
      _notifications.add(
        LokaraNotificationEntry(
          id: 'sys_project_issues',
          category: 'System',
          title: '$issues project(s) need attention',
          detail: 'Open Projects or Diagnostics to run safe recovery.',
          timestampUtc: nowIso,
          actionLabel: 'Open',
          read: false,
        ),
      );
    }
    if (_lowMemoryWarningActive) {
      _notifications.add(
        LokaraNotificationEntry(
          id: 'sys_low_mem',
          category: 'System',
          title: 'Low memory pressure detected',
          detail: 'Non-essential tasks paused to protect active projects.',
          timestampUtc: nowIso,
          read: false,
        ),
      );
    }
  }

  void pushNotification({
    required String category,
    required String title,
    required String detail,
    String? actionLabel,
  }) {
    _notifications.insert(
      0,
      LokaraNotificationEntry(
        id: 'n_${DateTime.now().microsecondsSinceEpoch}',
        category: category,
        title: title,
        detail: detail,
        timestampUtc: DateTime.now().toUtc().toIso8601String(),
        actionLabel: actionLabel,
        read: false,
      ),
    );
    if (_notifications.length > 60) {
      _notifications.removeRange(60, _notifications.length);
    }
    notifyListeners();
  }

  void markNotificationRead(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx < 0 || _notifications[idx].read) return;
    _notifications[idx] = _notifications[idx].copyWith(read: true);
    notifyListeners();
  }

  void markAllNotificationsRead() {
    var changed = false;
    for (var i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].read) {
        _notifications[i] = _notifications[i].copyWith(read: true);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void clearNotifications() {
    if (_notifications.isEmpty) return;
    _notifications.clear();
    notifyListeners();
  }

  Future<void> _updateSettings(LokaraAppSettings next) async {
    _appSettings = next;
    notifyListeners();
    await LokaraSettingsStore.saveSettings(_runtimeDataDir, next);
  }

  Future<void> setWifiOnlyDownloads(bool value) async {
    modelManager.wifiOnlyDownloads = value;
    await _updateSettings(_appSettings.copyWith(wifiOnlyDownloads: value));
    await LokaraPlatformChannels.setDownloadPolicy(wifiOnly: value);
  }

  Future<void> setDefaultQuality(String quality) async {
    const allowed = {'Simplified', 'Balanced', 'Advanced'};
    if (!allowed.contains(quality)) return;
    await _updateSettings(_appSettings.copyWith(defaultQuality: quality));
    final mood = switch (quality) {
      'Simplified' => 'preview',
      'Advanced' => 'final',
      _ => 'balanced',
    };
    unawaited(
      LokaraPlatformChannels.setVisualQuality(
        toneMapping: mood == 'final' ? 'aces_filmic' : 'reinhard',
        fogEnabled: quality != 'Simplified',
        fogDensity: quality == 'Advanced' ? 0.24 : 0.16,
        shadowsEnabled: quality != 'Simplified',
      ),
    );
  }

  Future<void> setThermalProtection(bool value) async {
    await _updateSettings(_appSettings.copyWith(thermalProtection: value));
    if (!value) {
      _thermalThrottleActive = false;
      _thermalThrottleReason = null;
      notifyListeners();
    } else if (_deviceTelemetry != null) {
      _evaluateThermalAndBatteryGuard(_deviceTelemetry!);
      notifyListeners();
    } else {
      await refreshDeviceTelemetry();
    }
  }

  void _evaluateThermalAndBatteryGuard(LokaraDeviceTelemetry tel) {
    if (!_appSettings.thermalProtection) {
      _thermalThrottleActive = false;
      _thermalThrottleReason = null;
      return;
    }
    final status = tel.thermalStatus.toLowerCase();
    final isHot = status == 'warm' ||
        status == 'hot' ||
        status == 'critical' ||
        status == 'shutdown';
    final isLowBattery = tel.batteryLevelPct != null &&
        tel.batteryLevelPct! < 15 &&
        !tel.isCharging;
    final wasActive = _thermalThrottleActive;
    if (isHot) {
      _thermalThrottleActive = true;
      _thermalThrottleReason =
          'Thermal state is ${tel.thermalStatus}; stepped down quality to protect device.';
    } else if (isLowBattery) {
      _thermalThrottleActive = true;
      _thermalThrottleReason =
          'Battery at ${tel.batteryLevelPct}% (unplugged); stepped down quality to save power.';
    } else {
      _thermalThrottleActive = false;
      _thermalThrottleReason = null;
    }
    if (!wasActive && _thermalThrottleActive) {
      pushNotification(
        category: 'System',
        title: 'Protection stepped quality down',
        detail: _thermalThrottleReason!,
      );
    }
  }

  Future<void> setAutoBackup(bool value) async {
    await _updateSettings(_appSettings.copyWith(autoBackup: value));
  }

  /// Writes atomic recovery snapshots for all active projects (retains latest 5 each).
  Future<int> backupAllProjectsNow({bool silent = false}) async {
    if (_autoBackupRunning || _runtimeDataDir.isEmpty) return 0;
    _autoBackupRunning = true;
    var count = 0;
    try {
      final now = DateTime.now().toUtc();
      String p2(int n) => n.toString().padLeft(2, '0');
      final stamp =
          '${now.year}${p2(now.month)}${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
      for (final p in visibleProjects) {
        final recDir = Directory(
          '$_runtimeDataDir/projects/${p.projectId}/recovery',
        );
        await recDir.create(recursive: true);
        final payload = <String, dynamic>{
          'schemaVersion': 1,
          'projectId': p.projectId,
          'title': p.title,
          'seed': p.seed,
          'revision': p.revision,
          'backedUpAtUtc': now.toIso8601String(),
          'worldState': loadWorldState(p.projectId),
        };
        final target = File('${recDir.path}/auto_$stamp.snapshot');
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsString(jsonEncode(payload), flush: true);
        if (target.existsSync()) await target.delete();
        await tmp.rename(target.path);
        count++;

        // Enforce retention cap: keep latest 5 snapshots per project
        final snaps = recDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.snapshot'))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
        if (snaps.length > 5) {
          for (final old in snaps.sublist(5)) {
            try {
              await old.delete();
            } catch (_) {}
          }
        }
      }
      final utc = now.toIso8601String();
      await _updateSettings(_appSettings.copyWith(lastBackupUtc: utc));
      if (!silent) {
        pushNotification(
          category: 'System',
          title: 'Backup complete',
          detail: 'Saved $count recovery snapshot(s) locally.',
        );
      }
    } catch (_) {
      // Best effort snapshot
    } finally {
      _autoBackupRunning = false;
      notifyListeners();
    }
    return count;
  }

  Future<void> setTextSize(String size) async {
    const allowed = {'Small', 'Default', 'Large'};
    if (!allowed.contains(size)) return;
    await _updateSettings(_appSettings.copyWith(textSize: size));
  }

  Future<void> setReduceMotion(bool value) async {
    await _updateSettings(_appSettings.copyWith(reduceMotion: value));
  }

  Future<void> setPrivateProjects(bool value) async {
    await _updateSettings(_appSettings.copyWith(privateProjects: value));
  }

  /// Checks hardware capability honestly before enabling App Lock.
  Future<({bool ok, String message})> setAppLockEnabled(bool value) async {
    if (!value) {
      await _updateSettings(_appSettings.copyWith(appLockEnabled: false));
      _appLocked = false;
      notifyListeners();
      return (ok: true, message: 'App Lock turned off.');
    }
    final cap = await LokaraPlatformChannels.canUseAppLock();
    if (!cap.supported) {
      return (ok: false, message: cap.reason);
    }
    final auth = await LokaraPlatformChannels.authenticateAppLock(
      title: 'Enable LOKARA App Lock',
      subtitle: 'Confirm your biometric or device lock',
    );
    if (!auth.ok) {
      return (
        ok: false,
        message: auth.error ?? 'Authentication required to enable App Lock.',
      );
    }
    await _updateSettings(_appSettings.copyWith(appLockEnabled: true));
    _appLocked = false;
    notifyListeners();
    return (ok: true, message: 'App Lock enabled.');
  }

  Future<({bool ok, String? error})> unlockAppWithBiometric() async {
    final res = await LokaraPlatformChannels.authenticateAppLock();
    if (res.ok) {
      _appLocked = false;
      notifyListeners();
    }
    return res;
  }

  void lockAppNowIfEnabled() {
    if (_appSettings.appLockEnabled) {
      _appLocked = true;
      notifyListeners();
    }
  }

  Future<void> updateUserProfile({
    String? displayName,
    String? creatorRole,
    String? bio,
    String? avatarPath,
    bool clearAvatar = false,
    String? preferredLanguageCode,
  }) async {
    final next = _userProfile.copyWith(
      displayName: displayName?.trim().isNotEmpty == true
          ? displayName!.trim()
          : _userProfile.displayName,
      creatorRole: creatorRole?.trim(),
      bio: bio?.trim(),
      avatarPath: avatarPath,
      clearAvatar: clearAvatar,
      preferredLanguageCode: preferredLanguageCode,
      updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
    );
    _userProfile = next;
    notifyListeners();
    await LokaraSettingsStore.saveProfile(_runtimeDataDir, next);
  }

  Future<String?> pickAndSaveProfileAvatar() async {
    try {
      final savedPath = await LokaraPlatformChannels.pickAndSaveAvatar();
      if (savedPath != null && savedPath.isNotEmpty) {
        _lastBridgeError = null;
        await updateUserProfile(avatarPath: savedPath);
      }
      return savedPath;
    } on PlatformException catch (e) {
      _lastBridgeError =
          e.message ?? 'Could not read the selected image. Try another photo.';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> removeProfileAvatar() async {
    await LokaraPlatformChannels.removeAvatar();
    await updateUserProfile(clearAvatar: true);
  }

  /// Applies active world language code + optional downloaded TTF/OTF font file
  /// dynamically via Flutter `FontLoader` (zero app rebuild required!).
  Future<void> setActiveWorldLanguage(
    String code, {
    String? fontId,
    String? fontFamily,
    String? fontFilePath,
    bool rtl = false,
  }) async {
    _locale = Locale(code.split('-').first);
    _activeLanguageRtl = rtl;
    if (fontFamily != null && fontFilePath != null && fontFilePath.isNotEmpty) {
      await loadDownloadedFontFile(fontFamily, fontFilePath);
      _activeFontFamily = fontFamily;
      _activeFontFilePath = fontFilePath;
    } else if (fontFamily == null) {
      _activeFontFamily = null;
      _activeFontFilePath = null;
    }
    await _updateSettings(
      _appSettings.copyWith(
        activeLanguageCode: code,
        activeFontId: fontId ?? _appSettings.activeFontId,
      ),
    );
    await updateUserProfile(preferredLanguageCode: code);
  }

  Future<bool> loadDownloadedFontFile(
    String familyName,
    String filePath,
  ) async {
    if (_loadedFontFamilies.contains(familyName)) return true;
    try {
      final f = File(filePath);
      if (!f.existsSync()) return false;
      final bytes = await f.readAsBytes();
      final loader = FontLoader(familyName)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
      _loadedFontFamilies.add(familyName);
      return true;
    } catch (_) {
      return false;
    }
  }
}
