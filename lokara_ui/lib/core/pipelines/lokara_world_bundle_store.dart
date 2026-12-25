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
    // Keep top-level worlds/<worldId>.json summary updated for ProjectDetailScreen live counts.
    await LokaraPipelineWorkspaceStore.saveWorld(
      dataRoot,
      LokaraWorldArtifact(
        worldId: plan.worldId,
        projectId: projectId,
        title: plan.worldName,
        prompt: plan.logline.isNotEmpty ? plan.logline : plan.storyTitle,
        seed: plan.worldId.hashCode.abs() % 99999 + 1,
        layoutMode: plan.theme.title,
        terrainProfile:
            ((plan.worldSpecs['terrain'] as Map<String, dynamic>?)?['profile']
                as String?) ??
            'Photoreal Terrain',
        hydrologyMode:
            ((plan.worldSpecs['hydrology'] as Map<String, dynamic>?)?['type']
                as String?) ??
            'River & Waterfall',
        biome:
            ((plan.worldSpecs['biome'] as Map<String, dynamic>?)?['primary']
                as String?) ??
            'Temperate Forest',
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

  static Future<File?> savePbrBundle(
    String dataRoot,
    String projectId,
    LokaraWorldGenPlan plan,
  ) async {
    if (dataRoot.isEmpty) return null;
    final dir = bundleDir(dataRoot, projectId, plan.worldId);
    final lighting =
        (plan.worldSpecs['lighting'] as Map<String, dynamic>?) ?? const {};
    final terrain =
        (plan.worldSpecs['terrain'] as Map<String, dynamic>?) ?? const {};
    final bundle = {
      'schema_version': 'lokara.world_pbr_bundle.v1',
      'world_id': plan.worldId,
      'world_name': plan.worldName,
      'theme': plan.theme.id,
      'rendering_profile': plan.theme.renderingProfile,
      'disallow_low_poly': plan.theme.disallowLowPoly,
      'environment_mood':
          (lighting['time_of_day'] as String?) ??
          plan.theme.defaultLightingMood,
      'sun_elevation_deg':
          ((lighting['sun_elevation_deg'] as num?)?.toDouble()) ?? 28.0,
      'fog_density':
          ((lighting['fog_density'] as num?)?.toDouble()) ??
          plan.theme.defaultFogDensity,
      'tone_mapping': plan.theme.defaultToneMapping,
      'shadows_enabled': true,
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
      'updated_at_utc': DateTime.now().toUtc().toIso8601String(),
    };
    return _writeJson(File('${dir.path}/scene/world_pbr_bundle.json'), bundle);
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
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final story = (j['story'] as Map<String, dynamic>?) ?? const {};
      final specs = (j['world_specs'] as Map<String, dynamic>?) ?? const {};
      final els = ((j['minute_elements'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final rawSteps = (j['execution_steps'] as List<dynamic>?) ?? const [];
      final steps = <LokaraWorldExecutionStep>[];
      for (var i = 0; i < rawSteps.length; i++) {
        final s = rawSteps[i];
        if (s is Map<String, dynamic>) {
          steps.add(LokaraWorldExecutionStep.fromJson(s, fallbackIndex: i + 1));
        }
      }
      return LokaraWorldGenPlan(
        worldId: (j['world_id'] as String?) ?? 'world',
        worldName: (j['world_name'] as String?) ?? 'Untitled World',
        theme: LokaraWorldTheme.fromId(j['theme'] as String?),
        storyTitle:
            (story['title'] as String?) ??
            (j['world_name'] as String?) ??
            'World Story',
        logline: (story['logline'] as String?) ?? '',
        fullNarrative: (story['full_narrative'] as String?) ?? '',
        atmosphereNotes: (story['atmosphere_notes'] as String?) ?? '',
        worldSpecs: specs,
        minuteElements: els,
        executionSteps: steps,
        storyModelId: (j['story_model_id'] as String?) ?? 'unknown',
        rawJson: const JsonEncoder.withIndent('  ').convert(j),
        approved: (j['approved'] as bool?) ?? false,
        createdAtUtc: (j['created_at_utc'] as String?) ?? '',
        tokensGenerated: ((j['tokens_generated'] as num?) ?? 0).toInt(),
        storyElapsedMs: ((j['story_elapsed_ms'] as num?) ?? 0).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
