import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_world_bundle_store.dart';
import 'phase8_physics_panel.dart';
import 'software_viewport_painter.dart';
import 'world_editor_concept_widgets.dart';

class _SceneNodeAnchor {
  const _SceneNodeAnchor(
    this.id,
    this.label,
    this.icon,
    this.x,
    this.y,
    this.z,
    this.focusDistance,
  );

  final String id;
  final String label;
  final IconData icon;
  final double x;
  final double y;
  final double z;
  final double focusDistance;
}

class WorldEditorScreen extends StatefulWidget {
  const WorldEditorScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onFullscreenChanged,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final ValueChanged<bool>? onFullscreenChanged;

  @override
  State<WorldEditorScreen> createState() => _WorldEditorScreenState();
}

class _WorldEditorScreenState extends State<WorldEditorScreen> {
  static const List<_SceneNodeAnchor> _sceneNodes = [
    _SceneNodeAnchor(
      'terrain_main',
      'Mountain Valley Terrain',
      Icons.terrain_rounded,
      0.0,
      2.5,
      0.0,
      38.0,
    ),
    _SceneNodeAnchor(
      'waterfall_main',
      'Valley Waterfall & River',
      Icons.water_rounded,
      0.0,
      4.2,
      0.0,
      20.0,
    ),
    _SceneNodeAnchor(
      'traveller_01',
      'Traveller (Marker Cube)',
      Icons.directions_walk_rounded,
      0.0,
      3.0,
      0.0,
      14.0,
    ),
    _SceneNodeAnchor(
      'tree_cluster',
      'Pine Forest (East Ridge)',
      Icons.park_rounded,
      7.5,
      3.6,
      -4.5,
      18.0,
    ),
    _SceneNodeAnchor(
      'camera_shot_1',
      'Shot 1: Establishing Orbit',
      Icons.videocam_rounded,
      -6.0,
      4.5,
      6.0,
      28.0,
    ),
  ];

  // Phase 6.3 Camera, Gizmo & Debug View state
  String _cameraMode = 'Orbit'; // Orbit, Pan, Free-Fly
  String _selectedNodeId = 'waterfall_main';
  String _debugView = 'shaded'; // shaded, wireframe, normals
  String _gizmoMode = 'move'; // move, rotate, scale
  // Page 8 (WorldEditor.dc.html) concept UI state
  String _activeWorldTool = 'Select';
  String _brushMode = 'Raise';
  double _brushSizeM = 42.0;
  double _brushStrengthPct = 65.0;
  final Map<String, bool> _layerVisibility = {
    'Terrain': true,
    'Water': true,
    'Vegetation': true,
    'Props': true,
    'Characters': true,
    'Lights': false,
  };
  final GlobalKey _viewportCaptureKey = GlobalKey();
  bool _viewportFullscreen = false;
  final List<String> _pathWaypoints = <String>[
    'Village Square',
    'River Bridge',
    'Waterfall Overlook',
  ];
  final List<String> _semanticAnchors = [
    'waterfall_viewpoint',
    'forest_path_start',
    'ark_deck',
    'village_gate',
    'ridge_lookout',
  ];
  bool _showGrid = true;
  bool _showAxes = true;
  bool _showGizmo = true;
  bool _showDevHud = false;
  bool _isGenerating = false;

  double _yawRad = 0.6;
  double _pitchRad = 0.45;
  double _distanceM = 36.0;
  double _scaleStartDistance = 36.0;
  double _targetX = 0.0;
  double _targetY = 2.5;
  double _targetZ = 0.0;

  // Phase 6.2 Lighting, Environment, Material & Surface Lifecycle state
  double _sunElevationDeg = 32.0;
  double _sunAzimuthDeg = 42.0;
  bool _pointLightEnabled = true;
  bool _spotLightEnabled = false;
  String _environmentMood = 'golden_hour';
  String _materialPreset = 'terrain_pbr';
  bool _surfacePaused = false;
  int _recreationCount = 0;
  int _lastSurfaceWidth = 0;
  int _lastSurfaceHeight = 0;

  // Phase 6.4 Visual Quality state
  String _qualityPreset = 'final'; // preview, final
  String _toneMappingMode = 'aces_filmic'; // aces_filmic, reinhard, linear
  bool _fogEnabled = true;
  double _fogDensity = 0.20;
  bool _shadowsEnabled = true;

  // Phase 7.1 Procedural Terrain state
  String _terrainProfile =
      'alpine_peaks'; // alpine_peaks, terraced_canyons, rolling_valley
  double _mountainHeightM = 15.0;
  int _cliffSteps = 2;
  bool _showChunkSeam = false;
  double _terrainMinH = 0.0;
  double _terrainMaxH = 0.0;
  double _terrainMaxSlope = 0.0;
  double _terrainSeamErr = 0.0;
  String _terrainDominantLayer = 'Valley Meadow';
  String _groundProbeSummary = 'Tap Check Ground to inspect collision slope';

  // Phase 7.2 Connected Territories state
  bool _multiTerritoryMode = false;
  double _biomeBlendWidthM = 6.0;
  int _territorySeamsChecked = 4;
  double _territoryCrackErrM = 0.0;
  String _territoryChecksumHex = 'pending';
  String _territoryPatchId = '';

  // Phase 7.3 Water, River & Waterfall state
  bool _waterMode = false;
  double _waterLevelOffsetM = 0.0;
  double _waterFlowPhase = 0.0;
  bool _waterAnimateFlow = false;
  double _waterfallDropM = 5.4;
  double _meanFlowSpeedMps = 2.6;
  double _waterMaxDepthM = 1.4;
  bool _waterIntersectOk = true;
  Timer? _waterAnimTimer;

  // Phase 7.4 Vegetation, Natural Props, Wind & LOD state
  bool _vegetationMode = false;
  String _vegBiome =
      'alpine_forest'; // alpine_forest, valley_meadow, rocky_canyon
  double _windStrength = 0.65;
  double _windPhase = 0.0;
  bool _animateWind = false;
  int _vegTrees = 0;
  int _vegGrass = 0;
  int _vegRocks = 0;
  int _vegDrawCallsSaved = 0;
  int _vegLod0 = 0;
  int _vegLod1 = 0;
  int _vegLod2 = 0;
  Timer? _windAnimTimer;

  // Phase 7.5 Architecture, Bridge, Path & Props state
  bool _archMode = false;
  String _archPreset =
      'alpine_cabin'; // alpine_cabin, stone_watchtower, bridge_outpost
  int _archFloors = 1;
  int _archObjectCount = 7;
  bool _archConstraintsOk = true;
  String _archChecksumHex = 'pending';

  // Phase 7.6 World Streaming & Memory Pressure state
  bool _streamMode = false;
  double _streamCamX = 0.0;
  double _streamCamZ = 0.0;
  String _memoryPressure = 'normal'; // normal, elevated, critical
  int _streamActive = 0;
  int _streamMax = 25;
  int _streamLod0 = 0;
  int _streamLod1 = 0;
  int _streamLod2 = 0;
  int _streamCacheBytes = 0;

  // P0 Persistent World State & Territory Identity state
  bool _integratedWorldMode = false;
  bool _isSavingPersistence = false;
  String _savedWorldStatus = 'Not yet saved to project storage';
  int _savedTerritoryCount = 0;

  int? _textureId;
  int? _uploadedSeed;
  int _seedOffset = 0;
  LokaraPreviewMesh? _previewMesh;
  int _meshVertices = 0;
  int _meshTriangles = 0;
  int _meshBytes = 0;
  double _nativeFps = 0.0;
  double _nativeFrameMs = 0.0;
  final ValueNotifier<double> _swFrameMs = ValueNotifier<double>(0.0);
  String _gpuBadge = '';
  Timer? _telemetryTimer;

  // Accepted Generate World (.glb + Filament 1.82.0 PBR) state
  String? _activeGlbPath;
  String? _activeSkyPhotoPath;
  String? _activeGeneratedWorldId;
  String? _activeGeneratedWorldName;
  String? _activeGeneratedTheme;
  String? _glbLoadError;
  bool _glbMode = false;
  bool _importingAsset = false;
  int _appliedBundleRevision = -1;

  int get _effectiveSeed => widget.controller.activeProject.seed + _seedOffset;

  _SceneNodeAnchor get _selectedNode => _sceneNodes.firstWhere(
    (n) => n.id == _selectedNodeId,
    orElse: () => _sceneNodes.first,
  );

  void _captureHandoffMetadata(Map<String, dynamic>? handoff) {
    if (handoff == null) {
      _activeGeneratedWorldId = null;
      _activeGeneratedWorldName = null;
      _activeGeneratedTheme = null;
      _activeGlbPath = null;
      _activeSkyPhotoPath = null;
      _glbLoadError = null;
      _glbMode = false;
      return;
    }
    final wid = handoff['world_id']?.toString().trim();
    if (wid != null && wid.isNotEmpty) _activeGeneratedWorldId = wid;
    final name = handoff['world_name']?.toString().trim();
    if (name != null && name.isNotEmpty) _activeGeneratedWorldName = name;
    final theme = handoff['theme']?.toString().trim();
    if (theme != null && theme.isNotEmpty) _activeGeneratedTheme = theme;
    final glbPath = handoff['glb_path']?.toString().trim();
    if (glbPath != null && glbPath.isNotEmpty && File(glbPath).existsSync()) {
      _activeGlbPath = glbPath;
      _glbMode = true;
    } else {
      _activeGlbPath = null;
      _glbMode = false;
    }
    final skyPath = handoff['sky_photo_path']?.toString().trim();
    if (skyPath != null && skyPath.isNotEmpty && File(skyPath).existsSync()) {
      _activeSkyPhotoPath = skyPath;
    } else {
      _activeSkyPhotoPath = null;
    }
    final mood = handoff['environment_mood'] as String?;
    final sunEl = (handoff['sun_elevation_deg'] as num?)?.toDouble();
    final fogD = (handoff['fog_density'] as num?)?.toDouble();
    final tm = handoff['tone_mapping'] as String?;
    final sh = handoff['shadows_enabled'] as bool?;
    if (mood != null && mood.isNotEmpty) _environmentMood = mood;
    if (sunEl != null) _sunElevationDeg = sunEl.clamp(8.0, 85.0);
    if (fogD != null) _fogDensity = fogD.clamp(0.05, 0.55);
    if (tm != null && tm.isNotEmpty) _toneMappingMode = tm;
    if (sh != null) _shadowsEnabled = sh;
    _fogEnabled = true;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final rev = widget.controller.activeWorldBundleRevision;
    if (rev != _appliedBundleRevision) {
      _appliedBundleRevision = rev;
      unawaited(_applyHandoffBundle(widget.controller.activeWorldPbrBundle));
    }
  }

  Future<void> _applyHandoffBundle(Map<String, dynamic>? handoff) async {
    if (!mounted) return;
    setState(() {
      _captureHandoffMetadata(handoff);
      _glbLoadError = null;
    });
    if (handoff == null) {
      if (_textureId != null) {
        await LokaraPlatformChannels.setFilamentSkyboxPhoto(null);
        await LokaraPlatformChannels.clearGlbAsset();
      }
      await _syncMeshForSeed(_effectiveSeed, forceUpload: true);
      return;
    }
    final glbPath = _activeGlbPath;
    if (glbPath == null || glbPath.isEmpty) {
      setState(() {
        _glbMode = false;
        _glbLoadError =
            'No scene/world.glb file found for "${_activeGeneratedWorldName ?? "world"}". Build the 3D mesh in Generate World or import a .glb pack.';
      });
      await _syncMeshForSeed(_effectiveSeed, forceUpload: true);
      return;
    }
    if (_textureId == null) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final texId = await LokaraPlatformChannels.attachFilamentSurface(
          width: _lastSurfaceWidth > 0 ? _lastSurfaceWidth : 1280,
          height: _lastSurfaceHeight > 0 ? _lastSurfaceHeight : 720,
        );
        if (!mounted) return;
        if (texId != null) {
          setState(() {
            _textureId = texId;
            _surfacePaused = false;
          });
        }
      }
    }
    if (_textureId == null) {
      setState(() {
        _glbLoadError = 'GLB exported to world.glb (open on Android arm64 for live Google Filament 1.82.0 PBR).';
      });
      return;
    }
    await LokaraPlatformChannels.setFilamentSkyboxPhoto(_activeSkyPhotoPath);
    await LokaraPlatformChannels.applyWorldPbrBundle(
      themeId: _activeGeneratedTheme ?? 'photorealistic',
      environmentMood: _environmentMood,
      sunElevationDeg: _sunElevationDeg,
      fogDensity: _fogDensity,
      toneMapping: _toneMappingMode,
      shadowsEnabled: _shadowsEnabled,
    );
    final loaded = await LokaraPlatformChannels.loadGlbAssetDetailed(glbPath);
    if (!mounted) return;
    if (loaded != null && loaded['ok'] == true) {
      final orbit = loaded['recommendedOrbit'];
      if (orbit is Map) {
        _yawRad = (orbit['yaw'] as num?)?.toDouble() ?? 0.52;
        _pitchRad = ((orbit['pitch'] as num?)?.toDouble() ?? 0.22).clamp(
          0.08,
          1.42,
        );
        _distanceM = ((orbit['distance'] as num?)?.toDouble() ?? 62.0).clamp(
          1.5,
          320.0,
        );
        _targetX = (orbit['targetX'] as num?)?.toDouble() ?? 0.0;
        _targetY = (orbit['targetY'] as num?)?.toDouble() ?? 3.2;
        _targetZ = (orbit['targetZ'] as num?)?.toDouble() ?? 0.0;
        await LokaraPlatformChannels.updateOrbit(
          yawRad: _yawRad,
          pitchRad: _pitchRad,
          distanceMeters: _distanceM,
          targetX: _targetX,
          targetY: _targetY,
          targetZ: _targetZ,
        );
      }
      if (!mounted) return;
      setState(() {
        _glbMode = true;
        _glbLoadError = null;
        _gpuBadge =
            'Filament 1.82.0 PBR • ${_activeGeneratedTheme ?? "photorealistic"}';
      });
      _startNativeTelemetryPolling();
    } else {
      final err =
          loaded?['error']?.toString() ??
          'Filament could not load scene/world.glb on this GPU.';
      setState(() {
        _glbMode = false;
        _glbLoadError = 'Filament GLB load failed: $err';
      });
      await _syncMeshForSeed(_effectiveSeed, forceUpload: true);
    }
  }

  Future<void> _importGlbWorldPack() async {
    if (_importingAsset) return;
    final messenger = ScaffoldMessenger.of(context);
    final pid = widget.controller.activeProject.projectId;
    final wid =
        _activeGeneratedWorldId ??
        'imported_${DateTime.now().millisecondsSinceEpoch % 100000}';
    setState(() => _importingAsset = true);
    try {
      final res = await LokaraPlatformChannels.pickAndImportGlbAsset(
        projectId: pid,
        worldId: wid,
      );
      if (!mounted || res == null) return;
      if (res['ok'] != true) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              res['error']?.toString() ??
                  'Could not import selected .glb file.',
            ),
          ),
        );
        return;
      }
      final path = res['path']?.toString() ?? '';
      final fileName = res['fileName']?.toString() ?? 'imported_world.glb';
      final sizeBytes = (res['sizeBytes'] as num?)?.toInt() ?? 0;
      final baseName = fileName
          .replaceAll(RegExp(r'\.glb$', caseSensitive: false), '')
          .replaceAll('_', ' ')
          .trim();
      final worldTitle = baseName.isNotEmpty ? baseName : 'Imported World';
      final bundle = await LokaraWorldBundleStore.saveImportedGlbBundle(
        dataRoot: widget.controller.runtimeDataDir,
        projectId: pid,
        worldId: wid,
        worldName: worldTitle,
        glbPath: path,
        sourceFileName: fileName,
        sizeBytes: sizeBytes,
        skyPhotoPath: _activeSkyPhotoPath,
      );
      if (!mounted || bundle == null) return;
      widget.controller.setActiveWorldPbrBundle(bundle);
      final mb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Loaded photoreal GLB "$worldTitle" ($mb MB) in Filament.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _importingAsset = false);
    }
  }

  Future<void> _importSkyPhoto() async {
    if (_importingAsset) return;
    final messenger = ScaffoldMessenger.of(context);
    final pid = widget.controller.activeProject.projectId;
    final wid = _activeGeneratedWorldId ?? 'imported_sky';
    setState(() => _importingAsset = true);
    try {
      final res = await LokaraPlatformChannels.pickAndImportSkyPhoto(
        projectId: pid,
        worldId: wid,
      );
      if (!mounted || res == null) return;
      if (res['ok'] != true) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              res['error']?.toString() ??
                  'Could not import selected sky photo.',
            ),
          ),
        );
        return;
      }
      final skyPath = res['path']?.toString() ?? '';
      final fileName = res['fileName']?.toString() ?? 'sky_env.jpg';
      final ok = await LokaraPlatformChannels.setFilamentSkyboxPhoto(skyPath);
      if (!mounted) return;
      setState(() => _activeSkyPhotoPath = skyPath);
      final current = widget.controller.activeWorldPbrBundle;
      if (current != null) {
        final updated = Map<String, dynamic>.from(current)
          ..['sky_photo_path'] = skyPath
          ..['updated_at_utc'] = DateTime.now().toUtc().toIso8601String();
        widget.controller.setActiveWorldPbrBundle(updated);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Applied skybox panorama "$fileName" with matched IBL lighting.'
                : 'Saved sky photo "$fileName" (activates on Android Filament view).',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _importingAsset = false);
    }
  }

  Future<void> _clearSkyPhoto() async {
    await LokaraPlatformChannels.setFilamentSkyboxPhoto(null);
    if (!mounted) return;
    setState(() => _activeSkyPhotoPath = null);
    final current = widget.controller.activeWorldPbrBundle;
    if (current != null) {
      final updated = Map<String, dynamic>.from(current)
        ..remove('sky_photo_path')
        ..['updated_at_utc'] = DateTime.now().toUtc().toIso8601String();
      widget.controller.setActiveWorldPbrBundle(updated);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reset to procedural atmospheric sun sky.')),
    );
  }

  @override
  void initState() {
    super.initState();
    final initialSeed = _effectiveSeed;
    final initTerrain = LokaraPreviewMesh.generateTerrain71Preview(
      seed: initialSeed,
      profile: _terrainProfile,
      mountainHeightM: _mountainHeightM,
      cliffSteps: _cliffSteps,
    );
    _previewMesh = initTerrain.mesh;
    _terrainMinH = initTerrain.minHeightM;
    _terrainMaxH = initTerrain.maxHeightM;
    _terrainMaxSlope = initTerrain.maxSlopeDeg;
    _terrainSeamErr = initTerrain.seamErrorM;
    _terrainDominantLayer = initTerrain.dominantLayer;
    _meshVertices = _previewMesh!.vertexCount;
    _meshTriangles = _previewMesh!.triangleCount;
    _meshBytes =
        (_previewMesh!.positions.length +
            _previewMesh!.colors.length +
            _previewMesh!.indices.length) *
        4;
    _gpuBadge =
        '3D Preview Rasterizer • $_meshVertices verts / $_meshTriangles tris';
    _appliedBundleRevision = widget.controller.activeWorldBundleRevision;
    _captureHandoffMetadata(widget.controller.activeWorldPbrBundle);
    widget.controller.addListener(_onControllerChanged);
    _restoreSavedWorldAndTerritories(silent: true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _attachAndSyncWorld();
    });
  }

  String _currentActiveModeSlug() {
    if (_integratedWorldMode) return 'integrated';
    if (_streamMode) return 'stream';
    if (_archMode) return 'architecture';
    if (_vegetationMode) return 'vegetation';
    if (_waterMode) return 'water';
    if (_multiTerritoryMode) return 'territories';
    return 'terrain';
  }

  Future<void> _saveCurrentTerritoryIdentities() async {
    if (_isSavingPersistence) return;
    setState(() => _isSavingPersistence = true);
    unawaited(_captureProjectSnapshot());
    final pid = widget.controller.activeProject.projectId;
    final seed = _effectiveSeed;
    final now = DateTime.now().toUtc().toIso8601String();
    const biomes = [
      ('0_0', 'Alpine Ridge NW', 'alpine_ridge', -18.0, 0.0, -18.0, 0.0),
      ('1_0', 'Canyon Terrace NE', 'canyon_terrace', 0.0, 18.0, -18.0, 0.0),
      ('0_1', 'Forest Valley SW', 'forest_valley', -18.0, 0.0, 0.0, 18.0),
      ('1_1', 'Meadow Basin SE', 'meadow_basin', 0.0, 18.0, 0.0, 18.0),
    ];
    final records = biomes
        .map(
          (b) => <String, dynamic>{
            'schema_version': 1,
            'territory_id': 'terr_${seed}_${b.$1}_${b.$3}',
            'project_id': pid,
            'region_id': 'region_${pid}_main',
            'name': b.$2,
            'biome_type': b.$3,
            'generation_seed': seed,
            'blend_width_m': _biomeBlendWidthM,
            'min_x': b.$4,
            'max_x': b.$5,
            'min_z': b.$6,
            'max_z': b.$7,
            'neighbor_ids': <String>[],
            'generator_version': 'lokara-world-gen-7.6.0',
            'identity_checksum_hex': _territoryChecksumHex,
            'created_utc': now,
            'updated_utc': now,
          },
        )
        .toList();
    final res = await widget.controller.saveTerritoryIdentities(
      projectId: pid,
      records: records,
    );
    if (!mounted) return;
    setState(() {
      _isSavingPersistence = false;
      if (res.ok) {
        _multiTerritoryMode = true;
        _savedTerritoryCount = res.savedCount;
        _savedWorldStatus = 'Saved ${res.savedCount} territories to project';
      } else {
        _savedWorldStatus = 'Save failed: ${res.error ?? "unknown error"}';
      }
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? 'Persisted ${res.savedCount} territory identities to world/territories.json'
              : 'Territory save failed: ${res.error ?? "unknown"}',
        ),
      ),
    );
    if (res.ok) {
      await _syncMeshForSeed(seed, forceUpload: true);
    }
  }

  void _toggleFullscreen() {
    final next = !_viewportFullscreen;
    setState(() => _viewportFullscreen = next);
    widget.onFullscreenChanged?.call(next);
  }

  Future<void> _captureProjectSnapshot() async {
    final pid = widget.controller.activeProject.projectId;
    final outPath = widget.controller.getProjectSnapshotPath(pid);
    if (outPath == null || outPath.isEmpty) return;
    try {
      bool saved = false;
      if (_textureId != null) {
        saved = await LokaraPlatformChannels.captureViewportSnapshot(outPath);
      }
      if (!saved) {
        final boundary =
            _viewportCaptureKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary != null &&
            boundary.size.width > 8 &&
            boundary.size.height > 8) {
          final img = await boundary.toImage(pixelRatio: 1.0);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          img.dispose();
          if (data != null) {
            final bytes = data.buffer.asUint8List();
            final file = File(outPath);
            file.parent.createSync(recursive: true);
            final tmp = File('$outPath.tmp');
            await tmp.writeAsBytes(bytes, flush: true);
            if (file.existsSync()) file.deleteSync();
            tmp.renameSync(file.path);
            saved = true;
          }
        }
      }
      if (saved && mounted) {
        widget.controller.notifySnapshotUpdated();
      }
    } catch (_) {
      // Snapshot capture is strictly best-effort cache generation.
    }
  }

  Future<void> _saveCurrentWorldState() async {
    if (_isSavingPersistence) return;
    setState(() => _isSavingPersistence = true);
    unawaited(_captureProjectSnapshot());
    final pid = widget.controller.activeProject.projectId;
    final now = DateTime.now().toUtc().toIso8601String();
    final stateJson = <String, dynamic>{
      'schema_version': 1,
      'project_id': pid,
      'world_id': 'world_${pid}_$_effectiveSeed',
      'world_seed': _effectiveSeed,
      'generator_version': 'lokara-world-gen-7.6.0',
      'active_mode': _currentActiveModeSlug(),
      'terrain_profile': _terrainProfile,
      'mountain_height_m': _mountainHeightM,
      'cliff_steps': _cliffSteps,
      'biome_blend_width_m': _biomeBlendWidthM,
      'water_level_offset_m': _waterLevelOffsetM,
      'vegetation_biome': _vegBiome,
      'wind_strength': _windStrength,
      'architecture_preset': _archPreset,
      'architecture_floors': _archFloors,
      'quality_profile': _qualityPreset == 'preview'
          ? 'MOBILE_SAFE'
          : 'BALANCED',
      'memory_pressure': _memoryPressure,
      'stable_object_ids': _sceneNodes.map((n) => n.id).toList(),
      'territory_ids': <String>[
        'terr_${_effectiveSeed}_0_0_alpine_ridge',
        'terr_${_effectiveSeed}_1_0_canyon_terrace',
        'terr_${_effectiveSeed}_0_1_forest_valley',
        'terr_${_effectiveSeed}_1_1_meadow_basin',
      ],
      'camera': <String, dynamic>{
        'yaw_rad': _yawRad,
        'pitch_rad': _pitchRad,
        'distance_m': _distanceM,
        'target_x': _targetX,
        'target_y': _targetY,
        'target_z': _targetZ,
      },
      'saved_at_utc': now,
      'content_checksum_hex': '',
    };
    final res = await widget.controller.saveWorldState(
      projectId: pid,
      stateJson: stateJson,
    );
    if (!mounted) return;
    setState(() {
      _isSavingPersistence = false;
      _savedWorldStatus = res.ok
          ? 'World saved (#${res.checksumHex})'
          : 'Save failed: ${res.error ?? "unknown"}';
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? 'World saved to world/world_state.json (#${res.checksumHex})'
              : 'World save failed: ${res.error ?? "unknown"}',
        ),
      ),
    );
  }

  void _restoreSavedWorldAndTerritories({bool silent = false}) {
    final pid = widget.controller.activeProject.projectId;
    final terrs = widget.controller.loadTerritoryIdentities(pid);
    final ws = widget.controller.loadWorldState(pid);
    if (terrs.isNotEmpty) {
      _savedTerritoryCount = terrs.length;
    }
    if (ws == null) {
      if (!silent && mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'No saved world_state.json found for this project yet.',
            ),
          ),
        );
      }
      return;
    }
    final mode = (ws['active_mode'] as String?) ?? 'terrain';
    final cam = (ws['camera'] as Map<String, dynamic>?) ?? const {};
    void applyState() {
      _integratedWorldMode = mode == 'integrated';
      _streamMode = mode == 'stream';
      _archMode = mode == 'architecture';
      _vegetationMode = mode == 'vegetation';
      _waterMode = mode == 'water';
      _multiTerritoryMode = mode == 'territories';
      _terrainProfile = (ws['terrain_profile'] as String?) ?? _terrainProfile;
      _mountainHeightM = ((ws['mountain_height_m'] as num?) ?? _mountainHeightM)
          .toDouble();
      _cliffSteps = ((ws['cliff_steps'] as num?) ?? _cliffSteps).toInt();
      _biomeBlendWidthM =
          ((ws['biome_blend_width_m'] as num?) ?? _biomeBlendWidthM).toDouble();
      _waterLevelOffsetM =
          ((ws['water_level_offset_m'] as num?) ?? _waterLevelOffsetM)
              .toDouble();
      _vegBiome = (ws['vegetation_biome'] as String?) ?? _vegBiome;
      _windStrength = ((ws['wind_strength'] as num?) ?? _windStrength)
          .toDouble();
      _archPreset = (ws['architecture_preset'] as String?) ?? _archPreset;
      _archFloors = ((ws['architecture_floors'] as num?) ?? _archFloors)
          .toInt();
      _memoryPressure = (ws['memory_pressure'] as String?) ?? _memoryPressure;
      _yawRad = ((cam['yaw_rad'] as num?) ?? _yawRad).toDouble();
      _pitchRad = ((cam['pitch_rad'] as num?) ?? _pitchRad).toDouble();
      _distanceM = ((cam['distance_m'] as num?) ?? _distanceM).toDouble();
      _targetX = ((cam['target_x'] as num?) ?? _targetX).toDouble();
      _targetY = ((cam['target_y'] as num?) ?? _targetY).toDouble();
      _targetZ = ((cam['target_z'] as num?) ?? _targetZ).toDouble();
      final sum = (ws['content_checksum_hex'] as String?) ?? '';
      _savedWorldStatus =
          'Restored mode=$mode (#$sum) • $_savedTerritoryCount territories';
    }

    if (silent) {
      applyState();
    } else if (mounted) {
      setState(applyState);
      _syncMeshForSeed(_effectiveSeed, forceUpload: true);
    }
  }

  @override
  void didUpdateWidget(covariant WorldEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _onControllerChanged();
    } else if (!_glbMode && _uploadedSeed != _effectiveSeed) {
      _syncMeshForSeed(_effectiveSeed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _telemetryTimer?.cancel();
    _waterAnimTimer?.cancel();
    _windAnimTimer?.cancel();
    _swFrameMs.dispose();
    if (_textureId != null) {
      LokaraPlatformChannels.disposeFilamentSurface(textureId: _textureId);
    }
    super.dispose();
  }

  Future<void> _attachAndSyncWorld() async {
    if (!mounted) return;
    final seed = _effectiveSeed;
    var handoff = widget.controller.activeWorldPbrBundle;
    handoff ??= await widget.controller.restoreActiveWorldPbrBundleForProject(
      widget.controller.activeProject.projectId,
    );
    if (!mounted) return;
    if (handoff != null) {
      _appliedBundleRevision = widget.controller.activeWorldBundleRevision;
      _captureHandoffMetadata(handoff);
      final glbPath = _activeGlbPath;
      if (glbPath != null && glbPath.isNotEmpty) {
        await _applyHandoffBundle(handoff);
        return;
      }
      setState(() {
        _glbLoadError =
            'No scene/world.glb file found for "${_activeGeneratedWorldName ?? "world"}". Build the 3D mesh in Generate World first.';
      });
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final texId = await LokaraPlatformChannels.attachFilamentSurface(
        width: _lastSurfaceWidth > 0 ? _lastSurfaceWidth : 1280,
        height: _lastSurfaceHeight > 0 ? _lastSurfaceHeight : 720,
      );
      if (!mounted) return;
      if (texId != null) {
        setState(() {
          _textureId = texId;
          _surfacePaused = false;
        });
        await _syncMeshForSeed(seed, forceUpload: true);
        _startNativeTelemetryPolling();
        return;
      }
    }

    _syncMeshForSeed(seed);
  }

  void _startNativeTelemetryPolling() {
    _telemetryTimer?.cancel();
    _telemetryTimer = Timer.periodic(const Duration(milliseconds: 500), (
      _,
    ) async {
      if (!mounted || _textureId == null || _surfacePaused) return;
      final gpu = await LokaraPlatformChannels.getGpuProbeInfo();
      if (!mounted || gpu == null) return;
      setState(() {
        _nativeFps = gpu.fps;
        _nativeFrameMs = gpu.frameTimeMs;
        if (!_glbMode && gpu.meshBytes > 0) _meshBytes = gpu.meshBytes;
        final fpsStr = _nativeFps > 0
            ? ' • ${_nativeFps.toStringAsFixed(0)} fps (${_nativeFrameMs.toStringAsFixed(1)} ms)'
            : '';
        if (_glbMode) {
          _gpuBadge = 'Filament 1.82.0 PBR • ${gpu.renderer}$fpsStr';
        } else {
          _gpuBadge =
              '${gpu.renderer}$fpsStr • $_meshVertices verts / $_meshTriangles tris';
        }
      });
    });
  }

  Future<void> _syncMeshForSeed(
    int seed, {
    bool forceUpload = false,
    bool allowExitGlbMode = false,
  }) async {
    if (_glbMode && !allowExitGlbMode) return;
    if (!forceUpload && _uploadedSeed == seed && _previewMesh != null) {
      return;
    }
    if (forceUpload && mounted) {
      setState(() => _isGenerating = true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    late final LokaraPreviewMesh mesh;
    if (_integratedWorldMode) {
      final rustInt = widget.controller.tryGenerateIntegratedWorldPreview(
        seed: seed,
        waterLevelOffsetM: _waterLevelOffsetM,
        windStrength: _windStrength,
        architectureFloors: _archFloors,
      );
      if (rustInt != null) {
        mesh = LokaraPreviewMesh(
          positions: ((rustInt['positions'] as List<dynamic>?) ?? const [])
              .map((e) => (e as num).toDouble())
              .toList(),
          colors: ((rustInt['colors'] as List<dynamic>?) ?? const [])
              .map((e) => (e as num).toDouble())
              .toList(),
          indices: ((rustInt['indices'] as List<dynamic>?) ?? const [])
              .map((e) => (e as num).toInt())
              .toList(),
        );
      } else {
        // Unified fallback reusing our real Phase 7.4 vegetation + terrain generator
        mesh = LokaraPreviewMesh.generateVegetation74Preview(
          seed: seed,
          biomeSlug: _vegBiome,
          windStrength: _windStrength,
          windPhase: _windPhase,
        ).mesh;
      }
      _terrainDominantLayer = 'Integrated Phase 7 World';
    } else if (_streamMode) {
      final rustStream = widget.controller.tryGenerateWorldStreamingPreview(
        seed: seed,
        camX: _streamCamX,
        camZ: _streamCamZ,
        pressureSlug: _memoryPressure,
      );
      if (rustStream != null) {
        mesh = LokaraPreviewMesh(
          positions: rustStream.positions,
          colors: rustStream.colors,
          indices: rustStream.indices,
        );
        _streamActive = rustStream.activeChunks;
        _streamMax = rustStream.maxCacheChunks;
        _streamLod0 = rustStream.lod0Chunks;
        _streamLod1 = rustStream.lod1Chunks;
        _streamLod2 = rustStream.lod2Chunks;
        _streamCacheBytes = rustStream.cacheBytes;
      } else {
        final fb = LokaraPreviewMesh.generateWorldStreaming76Preview(
          seed: seed,
          camX: _streamCamX,
          camZ: _streamCamZ,
          pressureSlug: _memoryPressure,
        );
        mesh = fb.mesh;
        _streamActive = fb.activeChunks;
        _streamMax = fb.maxCacheChunks;
        _streamLod0 = fb.lod0Chunks;
        _streamLod1 = fb.lod1Chunks;
        _streamLod2 = fb.lod2Chunks;
        _streamCacheBytes = fb.cacheBytes;
      }
      _terrainDominantLayer = 'Streamed LOD Chunks';
    } else if (_archMode) {
      final rustArch = widget.controller.tryGenerateArchitecturePreview(
        seed: seed,
        presetSlug: _archPreset,
        floors: _archFloors,
      );
      if (rustArch != null) {
        mesh = LokaraPreviewMesh(
          positions: rustArch.positions,
          colors: rustArch.colors,
          indices: rustArch.indices,
        );
        _archObjectCount = rustArch.objectCount;
        _archConstraintsOk = rustArch.constraintsPassed;
        _archChecksumHex = rustArch.checksumHex;
      } else {
        final fb = LokaraPreviewMesh.generateArchitecture75Preview(
          seed: seed,
          presetSlug: _archPreset,
          floors: _archFloors,
        );
        mesh = fb.mesh;
        _archObjectCount = fb.objectCount;
        _archConstraintsOk = fb.constraintsPassed;
        _archChecksumHex = fb.checksumHex;
      }
      _terrainDominantLayer = 'Architecture & Props';
    } else if (_vegetationMode) {
      final rustVeg = widget.controller.tryGenerateVegetationPreview(
        seed: seed,
        biomeSlug: _vegBiome,
        windStrength: _windStrength,
        windPhase: _windPhase,
      );
      if (rustVeg != null) {
        mesh = LokaraPreviewMesh(
          positions: rustVeg.positions,
          colors: rustVeg.colors,
          indices: rustVeg.indices,
        );
        _vegTrees = rustVeg.treeCount;
        _vegGrass = rustVeg.grassCount;
        _vegRocks = rustVeg.rockCount;
        _vegDrawCallsSaved = rustVeg.drawCallsSaved;
        _vegLod0 = rustVeg.lod0Count;
        _vegLod1 = rustVeg.lod1Count;
        _vegLod2 = rustVeg.lod2Count;
      } else {
        final fb = LokaraPreviewMesh.generateVegetation74Preview(
          seed: seed,
          biomeSlug: _vegBiome,
          windStrength: _windStrength,
          windPhase: _windPhase,
        );
        mesh = fb.mesh;
        _vegTrees = fb.treeCount;
        _vegGrass = fb.grassCount;
        _vegRocks = fb.rockCount;
        _vegDrawCallsSaved = fb.drawCallsSaved;
        _vegLod0 = fb.lod0Count;
        _vegLod1 = fb.lod1Count;
        _vegLod2 = fb.lod2Count;
      }
      _terrainDominantLayer = 'Forest & Props';
    } else if (_waterMode) {
      final rustWater = widget.controller.tryGenerateWaterSystemPreview(
        seed: seed,
        waterLevelOffsetM: _waterLevelOffsetM,
        flowPhase: _waterFlowPhase,
      );
      if (rustWater != null) {
        mesh = LokaraPreviewMesh(
          positions: rustWater.positions,
          colors: rustWater.colors,
          indices: rustWater.indices,
        );
        _waterfallDropM = rustWater.waterfallDropHeightM;
        _meanFlowSpeedMps = rustWater.meanFlowSpeedMps;
        _waterMaxDepthM = rustWater.maxDepthM;
        _waterIntersectOk = rustWater.intersectedCleanly;
      } else {
        final fb = LokaraPreviewMesh.generateWaterSystem73Preview(
          seed: seed,
          waterLevelOffsetM: _waterLevelOffsetM,
          flowPhase: _waterFlowPhase,
        );
        mesh = fb.mesh;
        _waterfallDropM = fb.waterfallDropM;
        _meanFlowSpeedMps = fb.meanFlowSpeedMps;
        _waterMaxDepthM = fb.maxDepthM;
        _waterIntersectOk = fb.intersectedCleanly;
      }
      _terrainDominantLayer = 'River & Waterfall';
    } else if (_multiTerritoryMode) {
      final rustPatch = widget.controller
          .tryGenerateConnectedTerritoriesPreview(
            seed: seed,
            blendWidthM: _biomeBlendWidthM,
          );
      if (rustPatch != null) {
        mesh = LokaraPreviewMesh(
          positions: rustPatch.positions,
          colors: rustPatch.colors,
          indices: rustPatch.indices,
        );
        _terrainMinH = rustPatch.minHeightM;
        _terrainMaxH = rustPatch.maxHeightM;
        _territorySeamsChecked = rustPatch.seamsChecked;
        _territoryCrackErrM = rustPatch.maxCrackErrorM;
        _territoryChecksumHex = rustPatch.checksumHex;
        _territoryPatchId = rustPatch.patchId;
      } else {
        final fb = LokaraPreviewMesh.generateConnectedTerritories72Preview(
          seed: seed,
          blendWidthM: _biomeBlendWidthM,
        );
        mesh = fb.mesh;
        _terrainMinH = fb.minHeightM;
        _terrainMaxH = fb.maxHeightM;
        _territorySeamsChecked = fb.seamsChecked;
        _territoryCrackErrM = fb.maxCrackErrorM;
        _territoryChecksumHex = fb.checksumHex;
        _territoryPatchId = fb.patchId;
      }
      _terrainDominantLayer = '4-Biome Patch';
      _terrainSeamErr = _territoryCrackErrM;
    } else {
      final rustTerrain = widget.controller.tryGenerateTerrainPreview(
        seed: seed,
        profile: _terrainProfile,
        mountainHeightM: _mountainHeightM,
        cliffSteps: _cliffSteps,
      );
      if (rustTerrain != null) {
        mesh = LokaraPreviewMesh(
          positions: rustTerrain.positions,
          colors: rustTerrain.colors,
          indices: rustTerrain.indices,
        );
        _terrainMinH = rustTerrain.minHeightM;
        _terrainMaxH = rustTerrain.maxHeightM;
        _terrainMaxSlope = rustTerrain.maxSlopeDeg;
        _terrainSeamErr = rustTerrain.boundarySeamErrorM;
        final sorted = [...rustTerrain.layerPercentages]
          ..sort((a, b) => b.percent.compareTo(a.percent));
        _terrainDominantLayer = sorted.isNotEmpty
            ? sorted.first.layer
            : 'Valley Meadow';
      } else {
        final fallback = LokaraPreviewMesh.generateTerrain71Preview(
          seed: seed,
          profile: _terrainProfile,
          mountainHeightM: _mountainHeightM,
          cliffSteps: _cliffSteps,
        );
        mesh = fallback.mesh;
        _terrainMinH = fallback.minHeightM;
        _terrainMaxH = fallback.maxHeightM;
        _terrainMaxSlope = fallback.maxSlopeDeg;
        _terrainSeamErr = fallback.seamErrorM;
        _terrainDominantLayer = fallback.dominantLayer;
      }
    }

    _uploadedSeed = seed;
    _previewMesh = mesh;
    _meshVertices = mesh.vertexCount;
    _meshTriangles = mesh.triangleCount;
    _meshBytes =
        (mesh.positions.length + mesh.colors.length + mesh.indices.length) * 4;

    if (_textureId != null) {
      await LokaraPlatformChannels.uploadSceneMesh(
        positions: mesh.positions,
        colors: mesh.colors,
        indices: mesh.indices,
      );
      await _pushAllStateToNative();
    }

    if (mounted) {
      setState(() {
        _isGenerating = false;
        _gpuBadge = _textureId != null
            ? 'GLES3 SurfaceTexture • $_meshVertices verts / $_meshTriangles tris'
            : '3D Preview Rasterizer • $_meshVertices verts / $_meshTriangles tris';
      });
    }
  }

  Future<void> _pushAllStateToNative() async {
    if (_textureId == null) return;
    await LokaraPlatformChannels.updateOrbit(
      yawRad: _yawRad,
      pitchRad: _pitchRad,
      distanceMeters: _distanceM,
      targetX: _targetX,
      targetY: _targetY,
      targetZ: _targetZ,
    );
    await LokaraPlatformChannels.setShowGrid(_showGrid);
    await LokaraPlatformChannels.setShowAxes(_showAxes);
    await LokaraPlatformChannels.setDebugView(_debugView);
    final node = _selectedNode;
    await LokaraPlatformChannels.setGizmoState(
      showGizmo: _showGizmo,
      x: node.x,
      y: node.y,
      z: node.z,
    );
    await LokaraPlatformChannels.setSceneLighting(
      sunElevationDeg: _sunElevationDeg,
      sunAzimuthDeg: _sunAzimuthDeg,
      pointLightEnabled: _pointLightEnabled,
      spotLightEnabled: _spotLightEnabled,
      environmentMood: _environmentMood,
      materialPreset: _materialPreset,
    );
    await LokaraPlatformChannels.setVisualQuality(
      toneMapping: _toneMappingMode,
      fogEnabled: _fogEnabled,
      fogDensity: _fogDensity,
      shadowsEnabled: _shadowsEnabled,
    );
    await LokaraPlatformChannels.setShowChunkSeam(
      _showChunkSeam,
      isMultiTerritory: _multiTerritoryMode,
    );
  }

  void _checkGroundAtTarget() {
    final probe = widget.controller.tryProbeTerrainGround(
      seed: _effectiveSeed,
      profile: _terrainProfile,
      mountainHeightM: _mountainHeightM,
      cliffSteps: _cliffSteps,
      worldX: _targetX,
      worldZ: _targetZ,
    );
    if (probe != null) {
      setState(() {
        final w = probe.walkable ? 'Walkable' : 'Too Steep';
        _groundProbeSummary =
            '(${probe.worldX.toStringAsFixed(1)}, ${probe.worldZ.toStringAsFixed(1)}) -> Y=${probe.heightY.toStringAsFixed(1)}m • Slope ${probe.slopeDeg.toStringAsFixed(1)}° • ${probe.materialLayer} • $w';
      });
      return;
    }
    final fallback = LokaraPreviewMesh.generateTerrain71Preview(
      seed: _effectiveSeed,
      profile: _terrainProfile,
      mountainHeightM: _mountainHeightM,
      cliffSteps: _cliffSteps,
    );
    setState(() {
      final w = fallback.centerWalkable ? 'Walkable' : 'Too Steep';
      _groundProbeSummary =
          '(0.0, 0.0) -> Y=${fallback.centerHeightY.toStringAsFixed(1)}m • Slope ${fallback.centerSlopeDeg.toStringAsFixed(1)}° • ${fallback.dominantLayer} • $w';
    });
  }

  void _toggleWaterFlowAnimation(bool enabled) {
    _waterAnimTimer?.cancel();
    _windAnimTimer?.cancel();
    setState(() {
      _waterAnimateFlow = enabled;
      if (enabled) {
        _waterMode = true;
        _vegetationMode = false;
        _animateWind = false;
        _streamMode = false;
        _archMode = false;
        _multiTerritoryMode = false;
      }
    });
    if (enabled) {
      _waterAnimTimer = Timer.periodic(const Duration(milliseconds: 140), (_) {
        if (!mounted || !_waterMode || !_waterAnimateFlow) return;
        _waterFlowPhase = (_waterFlowPhase + 0.14) % 100.0;
        _syncMeshForSeed(_effectiveSeed, forceUpload: true);
      });
    }
    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
  }

  void _toggleWindAnimation(bool enabled) {
    _windAnimTimer?.cancel();
    _waterAnimTimer?.cancel();
    setState(() {
      _animateWind = enabled;
      if (enabled) {
        _vegetationMode = true;
        _waterMode = false;
        _waterAnimateFlow = false;
        _streamMode = false;
        _archMode = false;
        _multiTerritoryMode = false;
      }
    });
    if (enabled) {
      _windAnimTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
        if (!mounted || !_vegetationMode || !_animateWind) return;
        _windPhase = (_windPhase + 0.18) % 100.0;
        _syncMeshForSeed(_effectiveSeed, forceUpload: true);
      });
    }
    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
  }

  void _pushQualityToNative() {
    if (_textureId == null) return;
    LokaraPlatformChannels.setVisualQuality(
      toneMapping: _toneMappingMode,
      fogEnabled: _fogEnabled,
      fogDensity: _fogDensity,
      shadowsEnabled: _shadowsEnabled,
    );
  }

  void _applyQualityPreset(String preset) {
    setState(() {
      _qualityPreset = preset;
      if (preset == 'preview') {
        _toneMappingMode = 'reinhard';
        _shadowsEnabled = false;
        _fogEnabled = true;
        _fogDensity = 0.14;
      } else {
        _toneMappingMode = 'aces_filmic';
        _shadowsEnabled = true;
        _fogEnabled = true;
        _fogDensity = 0.22;
      }
    });
    _pushQualityToNative();
  }

  void _pushLightingToNative() {
    if (_textureId == null) return;
    LokaraPlatformChannels.setSceneLighting(
      sunElevationDeg: _sunElevationDeg,
      sunAzimuthDeg: _sunAzimuthDeg,
      pointLightEnabled: _pointLightEnabled,
      spotLightEnabled: _spotLightEnabled,
      environmentMood: _environmentMood,
      materialPreset: _materialPreset,
    );
  }

  void _pushGizmoToNative() {
    if (_textureId == null) return;
    final node = _selectedNode;
    LokaraPlatformChannels.setGizmoState(
      showGizmo: _showGizmo,
      x: node.x,
      y: node.y,
      z: node.z,
    );
  }

  void _updateCamera({
    double? yaw,
    double? pitch,
    double? distance,
    double? tx,
    double? ty,
    double? tz,
  }) {
    setState(() {
      if (yaw != null) _yawRad = yaw;
      if (pitch != null) _pitchRad = pitch.clamp(0.08, 1.42);
      if (distance != null) _distanceM = distance.clamp(1.5, 320.0);
      if (tx != null) _targetX = tx.clamp(-120.0, 120.0);
      if (ty != null) _targetY = ty.clamp(-12.0, 80.0);
      if (tz != null) _targetZ = tz.clamp(-120.0, 120.0);
    });
    if (_textureId != null) {
      LokaraPlatformChannels.updateOrbit(
        yawRad: _yawRad,
        pitchRad: _pitchRad,
        distanceMeters: _distanceM,
        targetX: _targetX,
        targetY: _targetY,
        targetZ: _targetZ,
      );
    }
  }

  void _focusSelectedObject() {
    final node = _selectedNode;
    _updateCamera(
      tx: node.x,
      ty: node.y,
      tz: node.z,
      distance: node.focusDistance,
    );
  }

  void _resetView() {
    _updateCamera(
      yaw: 0.6,
      pitch: 0.45,
      distance: 36.0,
      tx: 0.0,
      ty: 2.5,
      tz: 0.0,
    );
  }

  void _handleGestureDrag(Offset delta) {
    if (_cameraMode == 'Pan') {
      final scale = _distanceM * 0.0022;
      final rightX = math.cos(_yawRad);
      final rightZ = -math.sin(_yawRad);
      _updateCamera(
        tx: _targetX - delta.dx * rightX * scale,
        tz: _targetZ - delta.dx * rightZ * scale,
        ty: _targetY + delta.dy * scale,
      );
    } else if (_cameraMode == 'Free-Fly') {
      const step = 0.08;
      final fwdX = -math.sin(_yawRad);
      final fwdZ = -math.cos(_yawRad);
      _updateCamera(
        yaw: _yawRad + delta.dx * 0.008,
        tx: _targetX - delta.dy * fwdX * step,
        tz: _targetZ - delta.dy * fwdZ * step,
      );
    } else {
      _updateCamera(
        yaw: _yawRad + delta.dx * 0.012,
        pitch: _pitchRad + delta.dy * 0.012,
      );
    }
  }

  Future<void> _togglePauseSurface() async {
    final nextPaused = !_surfacePaused;
    setState(() => _surfacePaused = nextPaused);
    if (_textureId != null) {
      if (nextPaused) {
        await LokaraPlatformChannels.pauseFilamentSurface();
      } else {
        await LokaraPlatformChannels.resumeFilamentSurface();
      }
    }
  }

  Future<void> _recreateSurface() async {
    setState(() {
      _recreationCount += 1;
      _surfacePaused = false;
    });
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final newTexId = await LokaraPlatformChannels.recreateFilamentSurface(
        width: _lastSurfaceWidth > 0 ? _lastSurfaceWidth : 1280,
        height: _lastSurfaceHeight > 0 ? _lastSurfaceHeight : 720,
      );
      if (mounted && newTexId != null) {
        setState(() => _textureId = newTexId);
        if (_glbMode && _activeGlbPath != null) {
          await _applyHandoffBundle(widget.controller.activeWorldPbrBundle);
        } else {
          await _pushAllStateToNative();
        }
      }
    }
  }

  void _openRendererComparisonSheet(BuildContext context) {
    final report = widget.controller.rendererSelectionReport;
    final integ = widget.controller.rendererIntegrationSpec;
    final ctrlSpec = widget.controller.viewportControlsSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceStart,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.80,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (sheetCtx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Phase 6.1 — Renderer Selection Prototype',
              textAlign: TextAlign.center,
              style: Theme.of(sheetCtx).textTheme.titleLarge
                  ?.copyWith(color: c.heading),
            ),
            const SizedBox(height: 6),
            Text(
              'Selected: ${report.selectedPrimaryBackend} • Mobile: ${report.activeMobilePrototype}',
              textAlign: TextAlign.center,
              style: Theme.of(sheetCtx).textTheme.bodySmall
                  ?.copyWith(color: c.success, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              child: Text(
                report.decisionRationale,
                style: Theme.of(sheetCtx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Text(
                'Phase 6.2 Integration (v${integ.specVersion}):\n'
                'Lights: ${integ.lightTypes.join(" • ")}\n'
                'Moods: ${integ.environmentMoods.join(", ")}\n'
                'Materials: ${integ.materialPresets.join(", ")}\n\n'
                'Phase 6.3 Viewport Controls (v${ctrlSpec.specVersion}):\n'
                'Cameras: ${ctrlSpec.cameraModes.join(", ")}\n'
                'Gizmos: ${ctrlSpec.gizmoModes.join(", ")}\n'
                'Debug Views: ${ctrlSpec.debugViews.join(", ")}\n'
                'Overlays: ${ctrlSpec.overlays.join(", ")}',
                style: Theme.of(sheetCtx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary, height: 1.4),
              ),
            ),
            for (final cand in report.candidates) ...[
              const SizedBox(height: 10),
              LokaraCard(
                type: cand.backendId == report.selectedPrimaryBackend
                    ? LokaraCardType.highlight
                    : LokaraCardType.standard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${cand.displayName} (${cand.licenceSpdx})',
                      style: Theme.of(sheetCtx).textTheme.titleSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Status: ${cand.prototypeStatus}\n'
                      'GPU Support: ${cand.androidGpuSupport}\n'
                      'Memory / Frame Time: ${cand.memoryAndFrameTime}\n'
                      'Flutter Surface: ${cand.flutterSurfaceIntegration}\n'
                      'Materials & Lighting: ${cand.materialAndLighting}\n'
                      'Licence Compatible: ${cand.licenceCompatible ? "Yes" : "No"}',
                      style: Theme.of(sheetCtx).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final project = widget.controller.activeProject;
    final activeMesh = _previewMesh;
    final selectedNode = _selectedNode;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    if (!_glbMode && _uploadedSeed != null && _uploadedSeed != _effectiveSeed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncMeshForSeed(_effectiveSeed);
      });
    }

    final viewportPane = LokaraBevelCard(
      highlight: true,
      goldTrim: true,
      borderRadius: 20,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: _viewportFullscreen
            ? double.infinity
            : (metrics.isMultiPane ? 500 : 390),
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final pxW = (constraints.maxWidth * dpr).round().clamp(64, 4096);
            final pxH = (constraints.maxHeight * dpr).round().clamp(64, 4096);
            if (_textureId != null &&
                (pxW != _lastSurfaceWidth || pxH != _lastSurfaceHeight)) {
              _lastSurfaceWidth = pxW;
              _lastSurfaceHeight = pxH;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _textureId != null) {
                  LokaraPlatformChannels.resizeFilamentSurface(
                    width: pxW,
                    height: pxH,
                  );
                }
              });
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _textureId != null
                        ? Texture(textureId: _textureId!)
                        : (activeMesh != null
                              ? RepaintBoundary(
                                  key: _viewportCaptureKey,
                                  child: CustomPaint(
                                    painter: LokaraSoftware3dPainter(
                                      mesh: activeMesh,
                                      yawRad: _yawRad,
                                      pitchRad: _pitchRad,
                                      distanceM: _distanceM,
                                      targetX: _targetX,
                                      targetY: _targetY,
                                      targetZ: _targetZ,
                                      showGrid: _showGrid,
                                      showAxes: _showAxes,
                                      showGizmo: _showGizmo,
                                      gizmoMode: _gizmoMode,
                                      gizmoX: selectedNode.x,
                                      gizmoY: selectedNode.y,
                                      gizmoZ: selectedNode.z,
                                      wireframe: _debugView == 'wireframe',
                                      debugView: _debugView,
                                      tokens: c,
                                      sunElevationDeg: _sunElevationDeg,
                                      sunAzimuthDeg: _sunAzimuthDeg,
                                      pointLightEnabled: _pointLightEnabled,
                                      spotLightEnabled: _spotLightEnabled,
                                      environmentMood: _environmentMood,
                                      materialPreset: _materialPreset,
                                      qualityPreset: _qualityPreset,
                                      toneMappingMode: _toneMappingMode,
                                      fogEnabled: _fogEnabled,
                                      fogDensity: _fogDensity,
                                      shadowsEnabled: _shadowsEnabled,
                                      showChunkSeam: _showChunkSeam,
                                      isMultiTerritory: _multiTerritoryMode,
                                      onFrameStats: (ms) {
                                        if ((ms - _swFrameMs.value).abs() >
                                            0.25) {
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                                if (mounted) {
                                                  _swFrameMs.value = ms;
                                                }
                                              });
                                        }
                                      },
                                    ),
                                  ),
                                )
                              : Center(
                                  child: CircularProgressIndicator(
                                    color: c.accent,
                                  ),
                                )),
                  ),

                  // Unified Drag (Orbit/Pan/Free-Fly), Pinch-Zoom & Mouse-Wheel Zoom
                  Positioned.fill(
                    child: Listener(
                      onPointerSignal: (event) {
                        if (event is PointerScrollEvent) {
                          _updateCamera(
                            distance: _distanceM + event.scrollDelta.dy * 0.04,
                          );
                        }
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onScaleStart: (_) {
                          _scaleStartDistance = _distanceM;
                        },
                        onScaleUpdate: (details) {
                          if (details.pointerCount >= 2) {
                            _updateCamera(
                              distance:
                                  _scaleStartDistance /
                                  details.scale.clamp(0.3, 4.0),
                            );
                          } else {
                            _handleGestureDrag(details.focalPointDelta);
                          }
                        },
                      ),
                    ),
                  ),

                  // Generation Progress Overlay
                  if (_isGenerating)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: c.backgroundEnd.withValues(alpha: 0.35),
                          child: Center(
                            child: LokaraCard(
                              type: LokaraCardType.hudGlass,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: c.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Generating seed $_effectiveSeed...',
                                    style: Theme.of(ctx).textTheme.labelLarge
                                        ?.copyWith(color: c.textPrimary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Paused overlay badge
                  if (_surfacePaused)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: c.backgroundEnd.withValues(alpha: 0.45),
                          child: Center(
                            child: LokaraCard(
                              type: LokaraCardType.hudGlass,
                              child: Text(
                                'Surface Paused (lifecycle safe)',
                                style: Theme.of(ctx).textTheme.labelLarge
                                    ?.copyWith(color: c.warning),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Top Status Pill (leave room for top-right fullscreen circle button)
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 54,
                    child: Center(
                      child: LokaraCard(
                        type: LokaraCardType.hudGlass,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        borderRadius: 14,
                        child: ValueListenableBuilder<double>(
                          valueListenable: _swFrameMs,
                          builder: (badgeCtx, swMs, _) {
                            final timing = _textureId == null && swMs > 0
                                ? ' • ${swMs.toStringAsFixed(1)} ms/frame'
                                : '';
                            final titleLabel = _activeGeneratedWorldName != null
                                ? (_glbMode
                                      ? _activeGeneratedWorldName!
                                      : '${_activeGeneratedWorldName!} (GLB pending)')
                                : '${project.title} (Seed $_effectiveSeed)';
                            return Text(
                              '$titleLabel • $_gpuBadge$timing',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(badgeCtx).textTheme.labelSmall
                                  ?.copyWith(color: c.textPrimary),
                            );
                          },
                        ),
                      ),
                    ),
                  ),

                  if (_glbLoadError != null)
                    Positioned(
                      top: 48,
                      left: 14,
                      right: 14,
                      child: Center(
                        child: LokaraCard(
                          type: LokaraCardType.hudGlass,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          borderRadius: 12,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 15,
                                color: c.warning,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _glbLoadError!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.labelSmall
                                      ?.copyWith(
                                        color: c.warning,
                                        fontSize: 10.5,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Developer Performance & Memory Overlay (6.3.12)
                  if (_showDevHud)
                    Positioned(
                      top: 46,
                      left: 10,
                      child: IgnorePointer(
                        child: LokaraCard(
                          type: LokaraCardType.hudGlass,
                          padding: const EdgeInsets.all(8),
                          borderRadius: 12,
                          child: ValueListenableBuilder<double>(
                            valueListenable: _swFrameMs,
                            builder: (devCtx, swMs, _) {
                              final kb = (_meshBytes / 1024.0).toStringAsFixed(
                                1,
                              );
                              final frameText = _textureId != null
                                  ? '${_nativeFps.toStringAsFixed(0)} fps (${_nativeFrameMs.toStringAsFixed(1)} ms)'
                                  : '${swMs.toStringAsFixed(1)} ms (SW)';
                              return Text(
                                'DEV PERF HUD\n'
                                'Frame: $frameText\n'
                                'Mesh: $_meshVertices v / $_meshTriangles t ($kb KB)\n'
                                'Mode: $_cameraMode • View: $_debugView\n'
                                'Target: (${_targetX.toStringAsFixed(1)}, ${_targetY.toStringAsFixed(1)}, ${_targetZ.toStringAsFixed(1)})\n'
                                'Selected: ${selectedNode.id} • Recreates: $_recreationCount',
                                style: Theme.of(devCtx).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.textPrimary,
                                      fontFamily: 'monospace',
                                      height: 1.3,
                                    ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),

                  // Subtle top-right Fullscreen button (controls live OUTSIDE viewport)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Tooltip(
                      message: _viewportFullscreen
                          ? 'Exit Fullscreen'
                          : 'Fullscreen',
                      child: Material(
                        color: c.hudGlassSurface.withValues(alpha: 0.72),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _toggleFullscreen,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              _viewportFullscreen
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                              size: 19,
                              color: c.hudGlassText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    final viewportOverlaysPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Overlays, Gizmo & Debug Views (6.3)',
            subtitle: 'Toggle grid, XYZ axes, transform gizmo, debug shading & developer performance HUD',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('shaded', 'Shaded'),
                ('wireframe', 'Wireframe'),
                ('normals', 'Normals'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _debugView == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _debugView = key);
                    if (_textureId != null) {
                      LokaraPlatformChannels.setDebugView(key);
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Grid'),
                selected: _showGrid,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _showGrid = v);
                  if (_textureId != null) {
                    LokaraPlatformChannels.setShowGrid(v);
                  }
                },
              ),
              FilterChip(
                label: const Text('Axes'),
                selected: _showAxes,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _showAxes = v);
                  if (_textureId != null) {
                    LokaraPlatformChannels.setShowAxes(v);
                  }
                },
              ),
              FilterChip(
                label: const Text('Gizmo'),
                selected: _showGizmo,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _showGizmo = v);
                  _pushGizmoToNative();
                },
              ),
              FilterChip(
                label: const Text('Dev HUD'),
                selected: _showDevHud,
                selectedColor: c.chipSelected,
                onSelected: (v) => setState(() => _showDevHud = v),
              ),
            ],
          ),
          if (_showGizmo) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (key, label) in [
                  ('move', 'Move Gizmo'),
                  ('rotate', 'Rotate Gizmo'),
                  ('scale', 'Scale Gizmo'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _gizmoMode == key,
                    selectedColor: c.chipSelected,
                    backgroundColor: c.chipBackground,
                    onSelected: (_) => setState(() => _gizmoMode = key),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    final lightingAndLifecyclePane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Lights, Environment & Surface Lifecycle (6.2)',
            subtitle: 'Live directional sun, point & spot lights, moods, materials & zero-copy upload guards',
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('golden_hour', 'Golden Hour'),
                ('daylight', 'Daylight'),
                ('dusk', 'Dusk'),
                ('alpine_mist', 'Alpine Mist'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _environmentMood == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _environmentMood = key);
                    _pushLightingToNative();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('terrain_pbr', 'Terrain PBR'),
                ('clay_matte', 'Clay Matte'),
                ('metallic', 'Metallic'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _materialPreset == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _materialPreset = key);
                    _pushLightingToNative();
                  },
                ),
              FilterChip(
                label: const Text('Point Light'),
                selected: _pointLightEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _pointLightEnabled = v);
                  _pushLightingToNative();
                },
              ),
              FilterChip(
                label: const Text('Spot Light'),
                selected: _spotLightEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _spotLightEnabled = v);
                  _pushLightingToNative();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Sun Elevation: ${_sunElevationDeg.round()}° (LIGHT-001 floor 8°) • Azimuth: ${_sunAzimuthDeg.round()}°',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _sunElevationDeg,
            min: 8,
            max: 85,
            divisions: 77,
            onChanged: (v) {
              setState(() => _sunElevationDeg = v);
              _pushLightingToNative();
            },
          ),
          Slider(
            value: _sunAzimuthDeg,
            min: 0,
            max: 360,
            divisions: 72,
            onChanged: (v) {
              setState(() => _sunAzimuthDeg = v);
              _pushLightingToNative();
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _togglePauseSurface,
                icon: Icon(
                  _surfacePaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                label: Text(
                  _surfacePaused ? 'Resume Surface' : 'Pause Surface',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _recreateSurface,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(
                  _recreationCount > 0
                      ? 'Recreate Surface ($_recreationCount)'
                      : 'Recreate Surface',
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final terrainSystemPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Procedural Terrain System (7.1)',
            subtitle: 'Ridged peaks, rolling hills, valley carving, cliff terraces, 5-layer material splats & crack-free chunk seams',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (slug, label) in const [
                ('alpine_peaks', 'Alpine Peaks'),
                ('terraced_canyons', 'Terraced Canyons'),
                ('rolling_valley', 'Rolling Valley'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _terrainProfile == slug,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    _waterAnimTimer?.cancel();
                    _windAnimTimer?.cancel();
                    setState(() {
                      _waterMode = false;
                      _waterAnimateFlow = false;
                      _vegetationMode = false;
                      _animateWind = false;
                      _integratedWorldMode = false;
                      _streamMode = false;
                      _archMode = false;
                      _terrainProfile = slug;
                      if (slug == 'terraced_canyons') {
                        _cliffSteps = 5;
                        _mountainHeightM = 13.0;
                      } else if (slug == 'rolling_valley') {
                        _cliffSteps = 0;
                        _mountainHeightM = 6.5;
                      } else {
                        _cliffSteps = 2;
                        _mountainHeightM = 15.0;
                      }
                    });
                    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mountain Height: ${_mountainHeightM.toStringAsFixed(1)}m • Cliff Terraces: $_cliffSteps',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _mountainHeightM,
            min: 6.0,
            max: 28.0,
            divisions: 22,
            onChanged: (v) => setState(() => _mountainHeightM = v),
            onChangeEnd: (_) =>
                _syncMeshForSeed(_effectiveSeed, forceUpload: true),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Chunk Seam'),
                selected: _showChunkSeam,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _showChunkSeam = v);
                  if (_textureId != null) {
                    LokaraPlatformChannels.setShowChunkSeam(
                      v,
                      isMultiTerritory: _multiTerritoryMode,
                    );
                  }
                },
              ),
              ActionChip(
                label: const Text('Check Ground'),
                onPressed: _checkGroundAtTarget,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Range ${_terrainMinH.toStringAsFixed(1)}m..${_terrainMaxH.toStringAsFixed(1)}m • Max Slope ${_terrainMaxSlope.toStringAsFixed(1)}° • $_terrainDominantLayer • Seam Δ ${_terrainSeamErr.toStringAsFixed(3)}m',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
          const SizedBox(height: 4),
          Text(
            _groundProbeSummary,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textMuted),
          ),
        ],
      ),
    );

    final connectedTerritoriesPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Connected Territories (7.2)',
            subtitle: '2×2 multi-biome world (Alpine Ridge, Canyon Terrace, Forest Valley, Meadow Basin) with blended boundaries & saved identity',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Single Chunk (7.1)'),
                selected: !_multiTerritoryMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _vegetationMode = false;
                    _animateWind = false;
                    _integratedWorldMode = false;
                    _streamMode = false;
                    _archMode = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
              ChoiceChip(
                label: const Text('2×2 Territories (7.2)'),
                selected: _multiTerritoryMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _vegetationMode = false;
                    _animateWind = false;
                    _integratedWorldMode = false;
                    _streamMode = false;
                    _archMode = false;
                    _multiTerritoryMode = true;
                    _showChunkSeam = true;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Biome Blend Width: ${_biomeBlendWidthM.toStringAsFixed(1)}m',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _biomeBlendWidthM,
            min: 2.0,
            max: 12.0,
            divisions: 20,
            onChanged: (v) => setState(() => _biomeBlendWidthM = v),
            onChangeEnd: (_) {
              if (_multiTerritoryMode) {
                _syncMeshForSeed(_effectiveSeed, forceUpload: true);
              }
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Boundary Lines'),
                selected: _showChunkSeam,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _showChunkSeam = v);
                  if (_textureId != null) {
                    LokaraPlatformChannels.setShowChunkSeam(
                      v,
                      isMultiTerritory: _multiTerritoryMode,
                    );
                  }
                },
              ),
              ActionChip(
                label: const Text('Save Identity'),
                onPressed: _saveCurrentTerritoryIdentities,
              ),
              ActionChip(
                label: const Text('Save Snapshot'),
                onPressed: _saveCurrentWorldState,
              ),
              ActionChip(
                label: const Text('Reopen World'),
                onPressed: () =>
                    _restoreSavedWorldAndTerritories(silent: false),
              ),
              ChoiceChip(
                label: const Text('Integrated World (7.1–7.6)'),
                selected: _integratedWorldMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _integratedWorldMode = true;
                    _streamMode = false;
                    _archMode = false;
                    _vegetationMode = false;
                    _animateWind = false;
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _savedWorldStatus,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            _multiTerritoryMode
                ? '$_territorySeamsChecked/4 seams • max Δ ${_territoryCrackErrM.toStringAsFixed(3)}m • ${_territoryCrackErrM < 1e-4 ? "CRACK-FREE" : "CHECK"} • ID $_territoryPatchId (#$_territoryChecksumHex) • $_savedTerritoryCount saved'
                : 'Switch to 2×2 Territories (7.2) to inspect multi-biome blending & zero-crack stitching',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
        ],
      ),
    );

    final waterSystemPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'River, Waterfall & Flow Animation (7.3)',
            subtitle: 'Carved riverbed, IOR 1.333 river ribbon, parabolic waterfall cascade, flow ripples & flood-level offset',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('River & Waterfall (7.3)'),
                selected: _waterMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _windAnimTimer?.cancel();
                  setState(() {
                    _waterMode = true;
                    _vegetationMode = false;
                    _animateWind = false;
                    _integratedWorldMode = false;
                    _streamMode = false;
                    _archMode = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
              FilterChip(
                label: const Text('Animate Flow'),
                selected: _waterAnimateFlow,
                selectedColor: c.chipSelected,
                onSelected: _toggleWaterFlowAnimation,
              ),
              ActionChip(
                label: const Text('Back to Terrain'),
                onPressed: () {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _vegetationMode = false;
                    _animateWind = false;
                    _integratedWorldMode = false;
                    _streamMode = false;
                    _archMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Water Level / Flood Offset: ${_waterLevelOffsetM >= 0 ? "+" : ""}${_waterLevelOffsetM.toStringAsFixed(1)}m',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _waterLevelOffsetM,
            min: -0.8,
            max: 3.2,
            divisions: 20,
            onChanged: (v) => setState(() => _waterLevelOffsetM = v),
            onChangeEnd: (_) {
              setState(() {
                _waterMode = true;
                _multiTerritoryMode = false;
              });
              _syncMeshForSeed(_effectiveSeed, forceUpload: true);
            },
          ),
          Text(
            'Drop ${_waterfallDropM.toStringAsFixed(1)}m • Flow ${_meanFlowSpeedMps.toStringAsFixed(1)} m/s • Max Depth ${_waterMaxDepthM.toStringAsFixed(1)}m • ${_waterIntersectOk ? "BED OK" : "CHECK"}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
        ],
      ),
    );

    final vegetationSystemPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Vegetation, Props, Wind & LOD (7.4)',
            subtitle: 'Multi-branch trees, leaf clusters, grass tufts, boulders, slope-aware density scatter, wind sway & instanced LOD',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Forest & Props (7.4)'),
                selected: _vegetationMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  setState(() {
                    _vegetationMode = true;
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
              FilterChip(
                label: const Text('Animate Wind'),
                selected: _animateWind,
                selectedColor: c.chipSelected,
                onSelected: _toggleWindAnimation,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (slug, label) in const [
                ('alpine_forest', 'Alpine Forest'),
                ('valley_meadow', 'Valley Meadow'),
                ('rocky_canyon', 'Rocky Canyon'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _vegBiome == slug,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    _waterAnimTimer?.cancel();
                    setState(() {
                      _vegBiome = slug;
                      _vegetationMode = true;
                      _waterMode = false;
                      _waterAnimateFlow = false;
                      _multiTerritoryMode = false;
                    });
                    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Wind Strength: ${_windStrength.toStringAsFixed(2)}×',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _windStrength,
            min: 0.0,
            max: 2.0,
            divisions: 20,
            onChanged: (v) => setState(() => _windStrength = v),
            onChangeEnd: (_) {
              _waterAnimTimer?.cancel();
              setState(() {
                _vegetationMode = true;
                _waterMode = false;
                _waterAnimateFlow = false;
                _multiTerritoryMode = false;
              });
              _syncMeshForSeed(_effectiveSeed, forceUpload: true);
            },
          ),
          Text(
            _vegetationMode
                ? 'Trees $_vegTrees • Grass $_vegGrass • Rocks $_vegRocks • LOD $_vegLod0/$_vegLod1/$_vegLod2 • Saved $_vegDrawCallsSaved draws'
                : 'Select Forest & Props (7.4) to scatter slope-aware trees, grass & boulders',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
        ],
      ),
    );

    final architectureSystemPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Architecture, Bridge & Props (7.5)',
            subtitle: 'Parametric walls/roof/doors/windows, arched bridge, stepping-stone path, courtyard furniture & stable IDs',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Architecture (7.5)'),
                selected: _archMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _archMode = true;
                    _vegetationMode = false;
                    _animateWind = false;
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
              for (final (slug, label) in const [
                ('alpine_cabin', 'Alpine Cabin'),
                ('stone_watchtower', 'Watchtower'),
                ('bridge_outpost', 'Bridge Outpost'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _archMode && _archPreset == slug,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    _waterAnimTimer?.cancel();
                    _windAnimTimer?.cancel();
                    setState(() {
                      _archMode = true;
                      _archPreset = slug;
                      _archFloors = slug == 'stone_watchtower' ? 2 : 1;
                      _vegetationMode = false;
                      _animateWind = false;
                      _waterMode = false;
                      _waterAnimateFlow = false;
                      _multiTerritoryMode = false;
                    });
                    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Floors: $_archFloors',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _archFloors.toDouble(),
            min: 1.0,
            max: 3.0,
            divisions: 2,
            onChanged: (v) => setState(() => _archFloors = v.round()),
            onChangeEnd: (_) {
              _waterAnimTimer?.cancel();
              _windAnimTimer?.cancel();
              setState(() {
                _archMode = true;
                _vegetationMode = false;
                _animateWind = false;
                _waterMode = false;
                _waterAnimateFlow = false;
                _multiTerritoryMode = false;
              });
              _syncMeshForSeed(_effectiveSeed, forceUpload: true);
            },
          ),
          Text(
            _archMode
                ? '$_archObjectCount objects • ${_archConstraintsOk ? "CONSTRAINTS OK" : "CHECK"} • IDs #$_archChecksumHex'
                : 'Select Architecture (7.5) to inspect building, bridge, path & courtyard props',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
        ],
      ),
    );

    final streamingSystemPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'World Streaming & Memory Pressure (7.6)',
            subtitle: 'Bounded LRU chunk cache, camera-distance priority queue, LOD0/LOD1/LOD2 rings & Low-RAM trimming',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('World Stream (7.6)'),
                selected: _streamMode,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) {
                  _waterAnimTimer?.cancel();
                  _windAnimTimer?.cancel();
                  setState(() {
                    _streamMode = true;
                    _archMode = false;
                    _vegetationMode = false;
                    _animateWind = false;
                    _waterMode = false;
                    _waterAnimateFlow = false;
                    _multiTerritoryMode = false;
                  });
                  _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                },
              ),
              for (final (slug, label) in const [
                ('normal', 'Normal RAM'),
                ('elevated', 'Elevated'),
                ('critical', 'Low RAM Trim'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _streamMode && _memoryPressure == slug,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    _waterAnimTimer?.cancel();
                    _windAnimTimer?.cancel();
                    setState(() {
                      _streamMode = true;
                      _memoryPressure = slug;
                      _archMode = false;
                      _vegetationMode = false;
                      _animateWind = false;
                      _waterMode = false;
                      _waterAnimateFlow = false;
                      _multiTerritoryMode = false;
                    });
                    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (label, dx, dz) in const [
                ('Pan N', 0.0, -12.0),
                ('Pan S', 0.0, 12.0),
                ('Pan W', -12.0, 0.0),
                ('Pan E', 12.0, 0.0),
                ('Center', 0.0, 0.0),
              ])
                ActionChip(
                  label: Text(label),
                  onPressed: () {
                    _waterAnimTimer?.cancel();
                    _windAnimTimer?.cancel();
                    setState(() {
                      _streamMode = true;
                      _archMode = false;
                      _vegetationMode = false;
                      _animateWind = false;
                      _waterMode = false;
                      _waterAnimateFlow = false;
                      _multiTerritoryMode = false;
                      if (label == 'Center') {
                        _streamCamX = 0.0;
                        _streamCamZ = 0.0;
                      } else {
                        _streamCamX += dx;
                        _streamCamZ += dz;
                      }
                    });
                    _syncMeshForSeed(_effectiveSeed, forceUpload: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _streamMode
                ? 'Chunks $_streamActive/$_streamMax • LOD $_streamLod0/$_streamLod1/$_streamLod2 • ${(_streamCacheBytes / 1024).toStringAsFixed(1)} KB • Focus (${_streamCamX.toInt()}, ${_streamCamZ.toInt()})'
                : 'Select World Stream (7.6) to test chunk streaming, LOD rings & Low-RAM cache trim',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.accentLight),
          ),
        ],
      ),
    );

    final visualQualityPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Visual Quality, Tone Mapping & Fog (6.4)',
            subtitle: 'Preview vs Final presets, ACES Filmic/Reinhard tone mapping, valley shadows & distance fog',
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('preview', 'Preview Quality'),
                ('final', 'Final Quality'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _qualityPreset == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) => _applyQualityPreset(key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('aces_filmic', 'ACES Filmic'),
                ('reinhard', 'Reinhard'),
                ('linear', 'Linear'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _toneMappingMode == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _toneMappingMode = key);
                    _pushQualityToNative();
                  },
                ),
              FilterChip(
                label: const Text('Shadows'),
                selected: _shadowsEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _shadowsEnabled = v);
                  _pushQualityToNative();
                },
              ),
              FilterChip(
                label: const Text('Distance Fog'),
                selected: _fogEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _fogEnabled = v);
                  _pushQualityToNative();
                },
              ),
            ],
          ),
          if (_fogEnabled) ...[
            const SizedBox(height: 6),
            Text(
              'Fog Density (WEAT-001 0.05–0.55): ${_fogDensity.toStringAsFixed(2)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary),
            ),
            Slider(
              value: _fogDensity,
              min: 0.05,
              max: 0.55,
              divisions: 50,
              onChanged: (v) {
                setState(() => _fogDensity = v);
                _pushQualityToNative();
              },
            ),
          ],
        ],
      ),
    );

    final hierarchyPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          const LokaraSectionHeader(
            title: 'Scene Hierarchy & Inspector',
            subtitle: 'Select an object to move the 3D gizmo, then tap Focus',
          ),
          const SizedBox(height: 8),
          ..._sceneNodes.map((node) {
            final selected = _selectedNodeId == node.id;
            return ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: selected,
              selectedTileColor: c.navigationSelected,
              leading: Icon(
                node.icon,
                color: selected ? c.iconSelected : c.iconPrimary,
              ),
              title: Text(
                node.label,
                textAlign: TextAlign.start,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: c.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              onTap: () {
                setState(() => _selectedNodeId = node.id);
                _pushGizmoToNative();
              },
            );
          }),
        ],
      ),
    );

    final viewportIconBar = WorldEditorViewportIconBar(
      cameraMode: _cameraMode,
      isFullscreen: _viewportFullscreen,
      onSelectCameraMode: (mode) => setState(() => _cameraMode = mode),
      onFocus: _focusSelectedObject,
      onReset: _resetView,
      onReseed: () {
        setState(() => _seedOffset += 1);
        _syncMeshForSeed(_effectiveSeed, forceUpload: true);
        unawaited(_captureProjectSnapshot());
      },
      onCompare: () => _openRendererComparisonSheet(context),
      onToggleFullscreen: _toggleFullscreen,
    );

    final photorealImportPane = LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Optional: External 3D Pack & Sky Photo',
            subtitle: 'Attach your own .glb scan (Blender / Poly Haven / TRELLIS.2) or 360° sky photo — not an AI model download',
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _importingAsset ? null : _importGlbWorldPack,
                icon: const Icon(Icons.view_in_ar_rounded, size: 17),
                label: const Text('Import .glb Pack'),
              ),
              OutlinedButton.icon(
                onPressed: _importingAsset ? null : _importSkyPhoto,
                icon: const Icon(Icons.landscape_rounded, size: 17),
                label: Text(
                  _activeSkyPhotoPath != null
                      ? 'Replace Sky Photo'
                      : 'Import Sky Photo',
                ),
              ),
              if (_activeSkyPhotoPath != null)
                TextButton.icon(
                  onPressed: _importingAsset ? null : _clearSkyPhoto,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Procedural Sky'),
                ),
            ],
          ),
          if (_activeSkyPhotoPath != null) ...[
            const SizedBox(height: 6),
            Text(
              'Active skybox photo: ${_activeSkyPhotoPath!.split('/').last} (matched SH lighting bounce)',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.accentLight),
            ),
          ],
        ],
      ),
    );

    final activeToolPanel = switch (_activeWorldTool) {
      'Terrain' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionTitleBar(title: 'Terrain Brush'),
          const SizedBox(height: 8),
          WorldEditorBrushCard(
            brushMode: _brushMode,
            brushSizeM: _brushSizeM,
            strengthPct: _brushStrengthPct,
            onBrushModeChanged: (v) => setState(() => _brushMode = v),
            onBrushSizeChanged: (v) => setState(() => _brushSizeM = v),
            onStrengthChanged: (v) => setState(() => _brushStrengthPct = v),
          ),
          const SizedBox(height: 12),
          terrainSystemPane,
          const SizedBox(height: 12),
          connectedTerritoriesPane,
        ],
      ),
      'Paint' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          photorealImportPane,
          const SizedBox(height: 12),
          lightingAndLifecyclePane,
          const SizedBox(height: 12),
          viewportOverlaysPane,
          const SizedBox(height: 12),
          visualQualityPane,
        ],
      ),
      'Objects' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          photorealImportPane,
          const SizedBox(height: 12),
          architectureSystemPane,
          const SizedBox(height: 12),
          streamingSystemPane,
          const SizedBox(height: 12),
          Phase8PhysicsPanel(
            controller: widget.controller,
            seed: _effectiveSeed,
          ),
        ],
      ),
      'Water' => waterSystemPane,
      'Foliage' => vegetationSystemPane,
      'Paths' => WorldEditorPathsCard(
        waypoints: _pathWaypoints,
        onAddWaypoint: () async {
          final textCtrl = TextEditingController();
          final next = await showDialog<String>(
            context: context,
            builder: (ctx) {
              final dc = LokaraColors.of(ctx);
              return AlertDialog(
                backgroundColor: dc.elevatedSurfaceMiddle,
                title: Text(
                  'Add Path Waypoint',
                  style: TextStyle(color: dc.heading),
                ),
                content: TextField(
                  controller: textCtrl,
                  autofocus: true,
                  style: TextStyle(color: dc.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Waypoint name',
                    hintText: 'e.g. East Watchtower',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(ctx).pop(textCtrl.text.trim()),
                    child: const Text('Add'),
                  ),
                ],
              );
            },
          );
          textCtrl.dispose();
          if (!mounted || next == null || next.isEmpty) return;
          setState(() => _pathWaypoints.add(next));
        },
        onRemoveWaypoint: (idx) => setState(() => _pathWaypoints.removeAt(idx)),
        onFocusWaypoint: (wp) {
          _focusSelectedObject();
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text('Focused path waypoint "$wp".')),
          );
        },
        onRebuildPath: () {
          setState(() => _seedOffset += 1);
          _syncMeshForSeed(_effectiveSeed, forceUpload: true);
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                'Rebuilt connected path across ${_pathWaypoints.length} waypoints.',
              ),
            ),
          );
        },
      ),
      'Anchors' => WorldEditorAnchorsCard(
        anchors: _semanticAnchors,
        onSelectAnchor: (anchor) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text('Focused anchor "$anchor".')));
          _focusSelectedObject();
        },
        onAddAnchor: () async {
          final textCtrl = TextEditingController();
          final next = await showDialog<String>(
            context: context,
            builder: (ctx) {
              final dc = LokaraColors.of(ctx);
              return AlertDialog(
                backgroundColor: dc.elevatedSurfaceMiddle,
                title: Text(
                  'Add Semantic Anchor',
                  style: TextStyle(color: dc.heading),
                ),
                content: TextField(
                  controller: textCtrl,
                  autofocus: true,
                  style: TextStyle(color: dc.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Anchor name',
                    hintText: 'e.g. temple_courtyard',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(ctx).pop(textCtrl.text.trim()),
                    child: const Text('Add'),
                  ),
                ],
              );
            },
          );
          textCtrl.dispose();
          if (!mounted || next == null || next.isEmpty) return;
          setState(() => _semanticAnchors.add(next));
        },
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionTitleBar(title: 'Selected Object'),
          const SizedBox(height: 8),
          WorldEditorSelectedObjectCard(
            name: selectedNode.label,
            typeLabel: 'Scene Node · ${_gizmoMode.toUpperCase()}',
            x: selectedNode.x,
            y: selectedNode.y,
            z: selectedNode.z,
            onDuplicate: () {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  content: Text('Duplicated "${selectedNode.label}" anchor.'),
                ),
              );
            },
            onSnap: _focusSelectedObject,
            onDelete: () {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(
                  content: Text('Protected core world node kept intact.'),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          const LokaraSectionTitleBar(title: 'World Layers'),
          const SizedBox(height: 8),
          WorldEditorLayersCard(
            visibility: _layerVisibility,
            onToggle: (layer) => setState(
              () =>
                  _layerVisibility[layer] = !(_layerVisibility[layer] ?? true),
            ),
          ),
          const SizedBox(height: 12),
          hierarchyPane,
        ],
      ),
    };

    final conceptControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorldEditorTransformBar(
          selectedName: (_glbMode && _activeGeneratedWorldName != null)
              ? '${_activeGeneratedWorldName!} (GLB)'
              : selectedNode.label,
          gizmoMode: _gizmoMode,
          onSelectGizmo: (mode) {
            setState(() => _gizmoMode = mode);
            _pushGizmoToNative();
          },
        ),
        const SizedBox(height: 14),
        const LokaraSectionTitleBar(title: 'World Tools'),
        const SizedBox(height: 8),
        WorldEditorToolsGrid(
          activeTool: _activeWorldTool,
          onSelectTool: (tool) {
            setState(() => _activeWorldTool = tool);
            if (tool == 'Water') {
              _focusSelectedObject();
            }
          },
        ),
        const SizedBox(height: 12),
        activeToolPanel,
        const SizedBox(height: 14),
        const LokaraSectionTitleBar(title: 'Scene Budget'),
        const SizedBox(height: 8),
        WorldEditorSceneBudgetCard(
          triangleCount: _meshTriangles,
          maxTriangles: _qualityPreset == 'final' ? 2000000 : 1200000,
          usedRamMb:
              (widget.controller.deviceTotalRamMb -
                      widget.controller.deviceAvailRamMb)
                  .clamp(256, widget.controller.deviceTotalRamMb),
          totalRamMb: widget.controller.deviceTotalRamMb,
          objectCount: 209 + _semanticAnchors.length,
          qualityLabel: project.qualityTier.label,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  foregroundColor: c.heading,
                  side: BorderSide(
                    color: LokaraConceptPalette.goldMid(context),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () {
                  _focusSelectedObject();
                  unawaited(_captureProjectSnapshot());
                },
                icon: Icon(
                  Icons.visibility_rounded,
                  size: 16,
                  color: LokaraConceptPalette.goldMid(context),
                ),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Preview World'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LokaraBevelButton(
                label: 'Save World',
                icon: Icons.save_rounded,
                minHeight: 46,
                borderRadius: 15,
                onPressed: _saveCurrentWorldState,
              ),
            ),
          ],
        ),
        if (_savedWorldStatus.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _savedWorldStatus,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );

    if (_viewportFullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _toggleFullscreen();
        },
        child: Scaffold(
          backgroundColor: c.backgroundStart,
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                    child: viewportPane,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: viewportIconBar,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              WorldEditorHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: metrics.horizontalPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    viewportPane,
                    const SizedBox(height: 10),
                    viewportIconBar,
                    const SizedBox(height: 12),
                    conceptControls,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
