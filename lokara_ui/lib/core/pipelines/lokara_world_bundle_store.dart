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

  static Future<File?> _writeJson(
    File target,
    Map<String, dynamic> data,
  ) async {
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    if (target.existsSync()) await target.delete();
    return tmp.rename(target.path);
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
}
