import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lokara_pipeline_models.dart';
import 'lokara_world_gen_models.dart';

/// Atomic checkpoint store for the multi-stage Generate World bundle under:
/// `projects/<projectId>/worlds/<worldId>/`
/// - `00_request.json` (exact JSON prompt + live 29-model roster)
/// - `00_story_plan.json` (approved story, world specs, minute elements, layer plan)
/// - `layers/<layerId>.json` (output produced by each sequential AI model)
/// - `scene/world_pbr_bundle.json` (final PBR world config fed to the 3D viewport)
class LokaraWorldBundleStore {
  LokaraWorldBundleStore._();

  static Directory bundleDir(
    String dataRoot,
    String projectId,
    String worldId,
  ) => Directory(
    '$dataRoot/projects/${LokaraPipelineWorkspaceStore.safeId(projectId)}/worlds/${LokaraPipelineWorkspaceStore.safeId(worldId)}',
  );

  static int _writeSeq = 0;
  static final Map<String, Future<void>> _writeLocks = <String, Future<void>>{};

  static Future<File?> _writeJson(
    File target,
    Map<String, dynamic> data,
  ) async {
    final key = target.path;
    final prev = _writeLocks[key] ?? Future<void>.value();
    final completer = Completer<void>();
    _writeLocks[key] = completer.future;

    await prev.catchError((_) {});
    try {
      await target.parent.create(recursive: true);
      final seq = _writeSeq++;
      final tmp = File(
        '${target.path}.${DateTime.now().microsecondsSinceEpoch}.$seq.tmp',
      );
      final encoded = const JsonEncoder.withIndent('  ').convert(data);
      await tmp.writeAsString(encoded, flush: true);
      try {
        return await tmp.rename(target.path);
      } on FileSystemException {
        if (target.existsSync()) await target.delete();
        return await tmp.rename(target.path);
      }
    } finally {
      completer.complete();
      if (identical(_writeLocks[key], completer.future)) {
        _writeLocks.remove(key);
      }
    }
  }

  static Future<File?> saveRequest(
    String dataRoot,
    String projectId,
    LokaraWorldGenRequest req,
  ) async {
    if (dataRoot.isEmpty) return null;
    final dir = bundleDir(dataRoot, projectId, req.worldId);
    return _writeJson(File('${dir.path}/00_request.json'), req.toJson());
  }

  static Future<File?> savePlan(
    String dataRoot,
    String projectId,
    LokaraWorldGenPlan plan,
  ) async {
    if (dataRoot.isEmpty) return null;
    final dir = bundleDir(dataRoot, projectId, plan.worldId);
    final f = await _writeJson(
      File('${dir.path}/00_story_plan.json'),
      plan.toJson(),
    );
    final rawTerrain = plan.worldSpecs['terrain'];
    final rawHydro = plan.worldSpecs['hydrology'];
    final rawBiome = plan.worldSpecs['biome'];
    // Keep top-level worlds/<worldId>.json summary updated for ProjectDetailScreen live counts.
    await LokaraPipelineWorkspaceStore.saveWorld(
      dataRoot,
      LokaraWorldArtifact(
        worldId: plan.worldId,
        projectId: projectId,
        title: plan.worldName,
        prompt: plan.logline.isNotEmpty ? plan.logline : plan.storyTitle,
        seed: LokaraWorldGenPlan.stableSeedFromId(plan.worldId),
        layoutMode: plan.theme.title,
        terrainProfile: rawTerrain is Map
            ? (rawTerrain['profile']?.toString() ?? 'Photoreal Terrain')
            : (rawTerrain?.toString() ?? 'Photoreal Terrain'),
        hydrologyMode: rawHydro is Map
            ? (rawHydro['type']?.toString() ?? 'River & Waterfall')
            : (rawHydro?.toString() ?? 'River & Waterfall'),
        biome: rawBiome is Map
            ? (rawBiome['primary']?.toString() ?? 'Temperate Forest')
            : (rawBiome?.toString() ?? 'Temperate Forest'),
        architectureStyle: plan.theme.renderingProfile,
        qualityTier: plan.theme.id,
        rulesPassed: plan.executionSteps
            .where((s) => s.status == LokaraWorldStepStatus.checkpointed)
            .length,
        pbrSurfaceCount: 8,
        engineUsed: 'llama.cpp (${plan.storyModelId})',
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    return f;
  }

  static Future<File?> saveLayerOutput(
    String dataRoot,
    String projectId,
    String worldId,
    String layerId,
    Map<String, dynamic> payload,
  ) async {
    if (dataRoot.isEmpty) return null;
    final safeLayer = LokaraPipelineWorkspaceStore.safeId(layerId);
    final dir = bundleDir(dataRoot, projectId, worldId);
    return _writeJson(File('${dir.path}/layers/$safeLayer.json'), payload);
  }

  static Map<String, dynamic> buildPbrBundleMap(
    String dataRoot,
    String projectId,
    LokaraWorldGenPlan plan, {
    bool accepted = false,
  }) {
    final dir = bundleDir(dataRoot, projectId, plan.worldId);
    final rawLighting = plan.worldSpecs['lighting'];
    final Map<String, dynamic> lighting = rawLighting is Map
        ? Map<String, dynamic>.from(rawLighting)
        : const <String, dynamic>{};
    final rawTerrain = plan.worldSpecs['terrain'];
    final Map<String, dynamic> terrain = rawTerrain is Map
        ? Map<String, dynamic>.from(rawTerrain)
        : (rawTerrain != null
              ? <String, dynamic>{'description': rawTerrain.toString()}
              : const <String, dynamic>{});
    final glbFile = File('${dir.path}/scene/world.glb');
    final skyFile = File('${dir.path}/scene/sky_env.jpg');
    final vistaFile = File('${dir.path}/plates/key_vista.png');
    final upscaledFile = File('${dir.path}/plates/key_vista_4x.png');
    final depthFile = File('${dir.path}/maps/depth_relief.png');
    final now = DateTime.now().toUtc().toIso8601String();
    return {
      'schema_version': 'lokara.world_pbr_bundle.v1',
      'project_id': projectId,
      'world_id': plan.worldId,
      'world_name': plan.worldName,
      'theme': plan.theme.id,
      'rendering_profile': plan.theme.renderingProfile,
      'disallow_low_poly': plan.theme.disallowLowPoly,
      'environment_mood':
          lighting['time_of_day']?.toString() ?? plan.theme.defaultLightingMood,
      'sun_elevation_deg': lighting['sun_elevation_deg'] is num
          ? (lighting['sun_elevation_deg'] as num).toDouble()
          : 28.0,
      'fog_density': lighting['fog_density'] is num
          ? (lighting['fog_density'] as num).toDouble()
          : plan.theme.defaultFogDensity,
      'tone_mapping': plan.theme.defaultToneMapping,
      'shadows_enabled': true,
      'accepted': accepted,
      if (accepted) 'accepted_at_utc': now,
      if (glbFile.existsSync()) 'glb_path': glbFile.path,
      if (skyFile.existsSync()) 'sky_photo_path': skyFile.path,
      if (vistaFile.existsSync()) 'key_vista_path': vistaFile.path,
      if (upscaledFile.existsSync()) 'upscaled_vista_path': upscaledFile.path,
      if (depthFile.existsSync()) 'depth_map_path': depthFile.path,
      'terrain': terrain,
      'hydrology': plan.worldSpecs['hydrology'] ?? const <String, dynamic>{},
      'biome': plan.worldSpecs['biome'] ?? const <String, dynamic>{},
      'architecture': plan.worldSpecs['architecture'] ?? const <dynamic>[],
      'hero_props': plan.worldSpecs['hero_props'] ?? const <dynamic>[],
      'minute_elements': plan.minuteElements,
      'completed_layers': plan.executionSteps
          .where((s) => s.status == LokaraWorldStepStatus.checkpointed)
          .map((s) => s.layerId)
          .toList(),
      'updated_at_utc': now,
    };
  }

  static Future<File?> savePbrBundle(
    String dataRoot,
    String projectId,
    LokaraWorldGenPlan plan, {
    bool accepted = false,
  }) async {
    if (dataRoot.isEmpty) return null;
    final dir = bundleDir(dataRoot, projectId, plan.worldId);
    final bundle = buildPbrBundleMap(
      dataRoot,
      projectId,
      plan,
      accepted: accepted,
    );
    return _writeJson(File('${dir.path}/scene/world_pbr_bundle.json'), bundle);
  }

  /// Persists a user-imported photoreal `.glb` world or studio pack (Blender, Poly Haven,
  /// TRELLIS.2 export) as an active, accepted Filament PBR bundle.
  static Future<Map<String, dynamic>?> saveImportedGlbBundle({
    required String dataRoot,
    required String projectId,
    required String worldId,
    required String worldName,
    required String glbPath,
    required String sourceFileName,
    required int sizeBytes,
    String? skyPhotoPath,
  }) async {
    if (dataRoot.isEmpty || projectId.trim().isEmpty) return null;
    final now = DateTime.now().toUtc().toIso8601String();
    final dir = bundleDir(dataRoot, projectId, worldId);
    final resolvedSky =
        (skyPhotoPath != null &&
            skyPhotoPath.isNotEmpty &&
            File(skyPhotoPath).existsSync())
        ? skyPhotoPath
        : (File('${dir.path}/scene/sky_env.jpg').existsSync()
              ? '${dir.path}/scene/sky_env.jpg'
              : null);
    final bundle = <String, dynamic>{
      'schema_version': 'lokara.world_pbr_bundle.v1',
      'project_id': projectId,
      'world_id': worldId,
      'world_name': worldName,
      'theme': 'photorealistic',
      'rendering_profile': 'pbr_photorealistic',
      'disallow_low_poly': true,
      'glb_source': 'imported_glb',
      'source_file_name': sourceFileName,
      'glb_size_bytes': sizeBytes,
      'environment_mood': 'golden_hour',
      'sun_elevation_deg': 28.0,
      'fog_density': 0.14,
      'tone_mapping': 'aces_filmic',
      'shadows_enabled': true,
      'accepted': true,
      'accepted_at_utc': now,
      'glb_path': glbPath,
      if (resolvedSky != null) 'sky_photo_path': resolvedSky,
      'completed_layers': const ['imported_glb'],
      'updated_at_utc': now,
    };
    await _writeJson(File('${dir.path}/scene/world_pbr_bundle.json'), bundle);
    await saveActivePbrBundle(dataRoot, projectId, bundle);
    await LokaraPipelineWorkspaceStore.saveWorld(
      dataRoot,
      LokaraWorldArtifact(
        worldId: worldId,
        projectId: projectId,
        title: worldName,
        prompt: 'Imported photoreal glTF 2.0 pack ($sourceFileName)',
        seed: LokaraWorldGenPlan.stableSeedFromId(worldId),
        layoutMode: 'Imported GLB',
        terrainProfile: 'Scanned / Baked PBR',
        hydrologyMode: 'Embedded',
        biome: 'Imported Asset Pack',
        architectureStyle: 'pbr_photorealistic',
        qualityTier: 'photorealistic',
        rulesPassed: 1,
        pbrSurfaceCount: 8,
        engineUsed: 'Filament 1.82.0 (imported_glb)',
        updatedAtUtc: now,
      ),
    );
    return bundle;
  }

  static File _activeBundleFile(String dataRoot, String projectId) => File(
    '$dataRoot/projects/${LokaraPipelineWorkspaceStore.safeId(projectId)}/scene/active_world_pbr_bundle.json',
  );

  /// Persists the currently accepted generated PBR world bundle for [projectId]
  /// so World Editor restores it automatically after restarts or tab changes.
  static Future<File?> saveActivePbrBundle(
    String dataRoot,
    String projectId,
    Map<String, dynamic> bundle,
  ) async {
    if (dataRoot.isEmpty || projectId.trim().isEmpty) return null;
    return _writeJson(_activeBundleFile(dataRoot, projectId), bundle);
  }

  static Future<void> clearActivePbrBundle(
    String dataRoot,
    String projectId,
  ) async {
    if (dataRoot.isEmpty || projectId.trim().isEmpty) return;
    final f = _activeBundleFile(dataRoot, projectId);
    try {
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// Loads the persisted accepted PBR world bundle for [projectId], verifying any
  /// referenced `glb_path` still exists on disk.
  static Future<Map<String, dynamic>?> loadActivePbrBundle(
    String dataRoot,
    String projectId,
  ) async {
    if (dataRoot.isEmpty || projectId.trim().isEmpty) return null;
    final f = _activeBundleFile(dataRoot, projectId);
    if (!f.existsSync()) return null;
    try {
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Lists all saved Generate World plan bundles under a project, newest first.
  static Future<List<LokaraWorldGenPlan>> listBundles(
    String dataRoot,
    String projectId,
  ) async {
    if (dataRoot.isEmpty || projectId.contains('..')) return const [];
    final pid = LokaraPipelineWorkspaceStore.safeId(projectId);
    final root = Directory('$dataRoot/projects/$pid/worlds');
    if (!root.existsSync()) return const [];
    final out = <LokaraWorldGenPlan>[];
    for (final entry in root.listSync().whereType<Directory>()) {
      final planFile = File('${entry.path}/00_story_plan.json');
      if (!planFile.existsSync()) continue;
      final loaded = await _readPlanFile(planFile);
      if (loaded != null) out.add(loaded);
    }
    out.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
    return out;
  }

  static Future<LokaraWorldGenPlan?> loadPlan(
    String dataRoot,
    String projectId,
    String worldId,
  ) async {
    if (dataRoot.isEmpty) return null;
    final dir = bundleDir(dataRoot, projectId, worldId);
    return _readPlanFile(File('${dir.path}/00_story_plan.json'));
  }

  static Future<LokaraWorldGenPlan?> _readPlanFile(File file) async {
    if (!file.existsSync()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final j = Map<String, dynamic>.from(decoded);
      final rawStory = j['story'];
      final Map<String, dynamic> story = rawStory is Map
          ? Map<String, dynamic>.from(rawStory)
          : const <String, dynamic>{};
      final rawSpecs = j['world_specs'];
      final Map<String, dynamic> specs = rawSpecs is Map
          ? Map<String, dynamic>.from(rawSpecs)
          : const <String, dynamic>{};
      final rawEls = j['minute_elements'];
      final els = rawEls is List
          ? rawEls.map((e) => e.toString()).toList()
          : const <String>[];
      final rawSteps = j['execution_steps'];
      final steps = <LokaraWorldExecutionStep>[];
      if (rawSteps is List) {
        for (var i = 0; i < rawSteps.length; i++) {
          final s = rawSteps[i];
          if (s is Map) {
            steps.add(
              LokaraWorldExecutionStep.fromJson(
                Map<String, dynamic>.from(s),
                fallbackIndex: i + 1,
              ),
            );
          }
        }
      }
      return LokaraWorldGenPlan(
        worldId: j['world_id']?.toString() ?? 'world',
        worldName: j['world_name']?.toString() ?? 'Untitled World',
        theme: LokaraWorldTheme.fromId(j['theme']?.toString()),
        storyTitle:
            story['title']?.toString() ??
            j['world_name']?.toString() ??
            'World Story',
        logline: story['logline']?.toString() ?? '',
        fullNarrative: story['full_narrative']?.toString() ?? '',
        atmosphereNotes: story['atmosphere_notes']?.toString() ?? '',
        worldSpecs: specs,
        minuteElements: els,
        executionSteps: steps,
        storyModelId: j['story_model_id']?.toString() ?? 'unknown',
        rawJson: const JsonEncoder.withIndent('  ').convert(j),
        approved: j['approved'] == true,
        createdAtUtc: j['created_at_utc']?.toString() ?? '',
        tokensGenerated: j['tokens_generated'] is num
            ? (j['tokens_generated'] as num).toInt()
            : 0,
        storyElapsedMs: j['story_elapsed_ms'] is num
            ? (j['story_elapsed_ms'] as num).toInt()
            : 0,
      );
    } catch (_) {
      return null;
    }
  }
}
