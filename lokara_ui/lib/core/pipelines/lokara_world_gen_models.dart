import 'dart:convert';

import 'package:flutter/material.dart';

import '../bridge/lokara_model_hub.dart';

/// The 6 visual style theme cards shown on the Generate World screen.
///
/// `photorealistic` is the default and explicitly instructs both the Story LLM
/// and the renderer to forbid flat low-poly/cartoon geometry or lighting.
enum LokaraWorldTheme {
  photorealistic(
    id: 'photorealistic',
    title: 'Photorealistic',
    subtitle: 'True PBR · Natural light',
    icon: Icons.photo_camera_outlined,
    renderingProfile: 'pbr_photorealistic',
    disallowLowPoly: true,
    defaultLightingMood: 'golden_hour',
    defaultFogDensity: 0.16,
    defaultToneMapping: 'aces_filmic',
    promptDirective: 'Ultra-detailed photorealistic physical environment: real rock strata, damp soil, moss, natural vegetation variation, physical sky bounce, ACES filmic lighting, realistic weathering, zero low-poly or cartoon shapes.',
  ),
  realistic(
    id: 'realistic',
    title: 'Realistic',
    subtitle: 'Balanced PBR · Daylight',
    icon: Icons.landscape_outlined,
    renderingProfile: 'pbr_balanced',
    disallowLowPoly: true,
    defaultLightingMood: 'morning_mist',
    defaultFogDensity: 0.18,
    defaultToneMapping: 'aces_filmic',
    promptDirective: 'Grounded real-world environment with authentic material roughness, balanced daylight, believable terrain erosion, and natural prop placement.',
  ),
  cinematic(
    id: 'cinematic',
    title: 'Cinematic',
    subtitle: 'Dramatic key & haze',
    icon: Icons.movie_filter_outlined,
    renderingProfile: 'pbr_cinematic',
    disallowLowPoly: true,
    defaultLightingMood: 'blue_hour',
    defaultFogDensity: 0.24,
    defaultToneMapping: 'aces_filmic',
    promptDirective: 'Feature-film atmospheric composition with dramatic directional key light, subtle volumetric haze, deep shadow contrast, rim-lit silhouettes, and rich wet specular surfaces.',
  ),
  scifi(
    id: 'scifi',
    title: 'Sci-Fi',
    subtitle: 'Metallic · Emissive tech',
    icon: Icons.rocket_launch_outlined,
    renderingProfile: 'pbr_scifi',
    disallowLowPoly: true,
    defaultLightingMood: 'cyber_night',
    defaultFogDensity: 0.22,
    defaultToneMapping: 'aces_filmic',
    promptDirective: 'High-detail grounded sci-fi world with brushed titanium, weathered concrete, wet reflections, functional panels, atmospheric haze, and controlled emissive accent lighting.',
  ),
  fantasy(
    id: 'fantasy',
    title: 'Fantasy',
    subtitle: 'Mythic · Sun shafts',
    icon: Icons.auto_awesome_outlined,
    renderingProfile: 'pbr_fantasy',
    disallowLowPoly: true,
    defaultLightingMood: 'golden_hour',
    defaultFogDensity: 0.28,
    defaultToneMapping: 'aces_filmic',
    promptDirective: 'Rich cinematic fantasy world rooted in believable stone, timber, moss, water, and sweeping atmospheric light shafts — detailed realism with mythic scale.',
  ),
  cartoon(
    id: 'cartoon',
    title: 'Cartoon',
    subtitle: 'Stylized · Crisp color',
    icon: Icons.palette_outlined,
    renderingProfile: 'stylized_toon',
    disallowLowPoly: false,
    defaultLightingMood: 'noon_clear',
    defaultFogDensity: 0.10,
    defaultToneMapping: 'reinhard',
    promptDirective: 'Clean stylized animated world with expressive silhouettes, vibrant color harmony, soft shaded bands, and readable charming props.',
  );

  const LokaraWorldTheme({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.renderingProfile,
    required this.disallowLowPoly,
    required this.defaultLightingMood,
    required this.defaultFogDensity,
    required this.defaultToneMapping,
    required this.promptDirective,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final String renderingProfile;
  final bool disallowLowPoly;
  final String defaultLightingMood;
  final double defaultFogDensity;
  final String defaultToneMapping;
  final String promptDirective;

  static LokaraWorldTheme fromId(String? raw) => values.firstWhere(
    (t) => t.id == (raw ?? '').toLowerCase(),
    orElse: () => LokaraWorldTheme.photorealistic,
  );
}

/// Real availability state of a catalog model inside the JSON roster sent to the Story LLM.
class LokaraRosterModelEntry {
  const LokaraRosterModelEntry({
    required this.modelId,
    required this.name,
    required this.primaryCategory,
    required this.capabilities,
    required this.ramMb,
    required this.runtimeId,
    required this.status,
    required this.note,
  });

  final String modelId;
  final String name;
  final String primaryCategory;
  final List<String> capabilities;
  final int ramMb;
  final String runtimeId;
  final String status; // READY | NOT_DOWNLOADED | NEEDS_RELINK | FORMAT_ADAPTER_PENDING | LAPTOP_PACK | SOURCE_ONLY
  final String note;

  Map<String, dynamic> toJson() => {
    'model_id': modelId,
    'name': name,
    'category': primaryCategory,
    'capabilities': capabilities,
    'ram_mb': ramMb,
    'runtime': runtimeId,
    'status': status,
    'note': note,
  };

  factory LokaraRosterModelEntry.fromJson(Map<String, dynamic> j) =>
      LokaraRosterModelEntry(
        modelId: (j['model_id'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        primaryCategory: (j['category'] as String?) ?? 'Story',
        capabilities: ((j['capabilities'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        ramMb: ((j['ram_mb'] as num?) ?? 1024).toInt(),
        runtimeId: (j['runtime'] as String?) ?? 'llama.cpp',
        status: (j['status'] as String?) ?? 'NOT_DOWNLOADED',
        note: (j['note'] as String?) ?? '',
      );
}

/// Structured request JSON sent from the Generate World screen to the loaded Story LLM.
class LokaraWorldGenRequest {
  const LokaraWorldGenRequest({
    required this.worldId,
    required this.worldName,
    required this.concept,
    required this.theme,
    required this.languageCode,
    required this.totalRamMb,
    required this.availRamMb,
    required this.qualityTier,
    required this.roster,
    required this.createdAtUtc,
  });

  final String worldId;
  final String worldName;
  final String concept;
  final LokaraWorldTheme theme;
  final String languageCode;
  final int totalRamMb;
  final int availRamMb;
  final String qualityTier;
  final List<LokaraRosterModelEntry> roster;
  final String createdAtUtc;

  Map<String, dynamic> toJson() => {
    'schema_version': 'lokara.world_gen.request.v1',
    'world_id': worldId,
    'created_at_utc': createdAtUtc,
    'user_input': {
      'world_name': worldName,
      'concept': concept,
      'theme': theme.id,
      'rendering_profile': theme.renderingProfile,
      'disallow_low_poly': theme.disallowLowPoly,
      'style_directive': theme.promptDirective,
      'language': languageCode,
    },
    'device_budget': {
      'total_ram_mb': totalRamMb,
      'available_ram_mb': availRamMb,
      'max_concurrent_resident_models': 1,
      'quality_tier': qualityTier,
    },
    'available_model_roster': roster.map((r) => r.toJson()).toList(),
    'instructions':
        'Write a deeply detailed, professional world story, world bible, and minute physical element breakdown matching user_input and theme. '
        'Respect disallow_low_poly=${theme.disallowLowPoly}. '
        'Then emit an ordered execution_steps array assigning every world-creation layer (terrain/hydrology layout, micro materials/flora/props, lighting/atmosphere, optional photoreal plate & depth map, and final PBR scene assembly) strictly to model_id values from available_model_roster.',
  };

  factory LokaraWorldGenRequest.fromJson(Map<String, dynamic> j) {
    final user = (j['user_input'] as Map<String, dynamic>?) ?? const {};
    final budget = (j['device_budget'] as Map<String, dynamic>?) ?? const {};
    final rawRoster =
        (j['available_model_roster'] as List<dynamic>?) ?? const [];
    return LokaraWorldGenRequest(
      worldId: (j['world_id'] as String?) ?? 'world_draft',
      worldName: (user['world_name'] as String?) ?? 'Untitled World',
      concept: (user['concept'] as String?) ?? '',
      theme: LokaraWorldTheme.fromId(user['theme'] as String?),
      languageCode: (user['language'] as String?) ?? 'en',
      totalRamMb: ((budget['total_ram_mb'] as num?) ?? 8192).toInt(),
      availRamMb: ((budget['available_ram_mb'] as num?) ?? 3072).toInt(),
      qualityTier: (budget['quality_tier'] as String?) ?? 'Balanced',
      roster: rawRoster
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (e) =>
                LokaraRosterModelEntry.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
      createdAtUtc:
          (j['created_at_utc'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
    );
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Compact, token-budgeted JSON sent directly to on-device `llama.cpp` models.
  ///
  /// Keeps prompt under ~450–650 tokens (10× smaller than pretty-printed
  /// audit JSON) so mobile LLMs never hit context overflow (`-3`) and
  /// prefill fast on phone CPUs while leaving room for rich output.
  String toLlmPromptJson() {
    const worldRelevantIds = {
      'minicpm5_1b',
      'gemma_3_1b_it',
      'granite_4_0_h_1b',
      'qwen3_5_2b',
      'gemma_4_e2b',
      'granite_4_1_3b',
      'phi_4_mini_3_8b',
      'ministral_3_3b',
      'smollm3_3b',
      'realistic_vision_v6_lcm',
      'cyberrealistic_sd15',
      'realesrgan_x4plus',
      'realesrgan_general_x4v3',
      'depth_anything_v2_small',
      'midas_v2_1_small',
      'triposr',
      'kokoro_82m',
      'stable_audio_open_small',
      'z_image_turbo_pack',
      'trellis_2_pack',
    };
    final compactModels = <List<String>>[];
    for (final r in roster) {
      if (r.status == 'READY' || worldRelevantIds.contains(r.modelId)) {
        compactModels.add([
          r.modelId,
          r.capabilities.take(2).join(','),
          r.status,
        ]);
      }
    }
    return jsonEncode({
      'schema': 'lokara.world_gen.request.v1',
      'world_name': worldName,
      'concept': concept,
      'theme': theme.id,
      'rendering_profile': theme.renderingProfile,
      'disallow_low_poly': theme.disallowLowPoly,
      'style_directive': theme.promptDirective,
      'language': languageCode,
      'free_ram_mb': availRamMb,
      'max_resident_models': 1,
      'models_id_caps_status': compactModels,
      'output_keys': [
        'world_name',
        'story{title,logline,full_narrative,atmosphere_notes}',
        'world_specs{terrain,hydrology,biome,architecture,hero_props,lighting}',
        'minute_elements[]',
        'execution_steps[{step_index,layer_id,title,assigned_model_id,fallback_model_ids,prompt_payload,depends_on,output_target}]',
      ],
    });
  }

  /// Builds the exact honest roster straight from [LokaraModelManager]'s catalog models.
  static List<LokaraRosterModelEntry> buildRoster(LokaraModelManager manager) {
    final out = <LokaraRosterModelEntry>[];
    for (final m in manager.catalog) {
      final loc = manager.locationFor(m.modelId);
      final isRunnableFormat = _isMobileFormatReady(m);
      String status;
      if (m.isSourceOnly) {
        status = 'SOURCE_ONLY';
      } else if (m.isLaptopPack) {
        status = 'LAPTOP_PACK';
      } else if (!isRunnableFormat) {
        status = 'FORMAT_ADAPTER_PENDING';
      } else if (manager.isInstalled(m.modelId)) {
        status = 'READY';
      } else if (loc != null && loc.needsRelink) {
        status = 'NEEDS_RELINK';
      } else {
        status = 'NOT_DOWNLOADED';
      }

      out.add(
        LokaraRosterModelEntry(
          modelId: m.modelId,
          name: m.displayName,
          primaryCategory: m.taskCategory,
          capabilities: _capabilitiesFor(m),
          ramMb: m.estimatedRamMb,
          runtimeId: m.runtimeId,
          status: status,
          note: m.recommendationReason,
        ),
      );
    }
    return out;
  }

  static bool _isMobileFormatReady(LokaraModelMetadata m) {
    final id = m.modelId;
    if (id == 'triposr' ||
        id == 'depth_anything_3_small' ||
        id == 'whisper_small_ml') {
      return false; // Raw PyTorch / safetensors checkpoint needs ONNX/NCNN conversion
    }
    if (m.runtimeId == 'llama.cpp' ||
        m.runtimeId == 'onnx_runtime' ||
        m.runtimeId == 'mnn_diffusion' ||
        m.runtimeId == 'sherpa_onnx' ||
        m.runtimeId == 'whisper.cpp') {
      return true;
    }
    return false;
  }

  static List<String> _capabilitiesFor(LokaraModelMetadata m) =>
      switch (m.modelId) {
        'minicpm5_1b' => [
          'story',
          'world_layout',
          'character_design',
          'shot_list',
          'fast_mobile_story',
        ],
        'gemma_3_1b_it' => [
          'story',
          'narration_script',
          'dialogue',
          'multilingual',
          'fast_mobile_story',
        ],
        'granite_4_0_h_1b' => [
          'structured_world_layout',
          'story',
          'shot_list',
          'fast_mobile_json',
        ],
        'gemma_4_e2b' => [
          'story',
          'world_bible',
          'dialogue',
          'multilingual',
          'micro_elements',
        ],
        'phi_4_mini_3_8b' => ['story', 'logic_reasoning', 'shot_list'],
        'qwen3_5_2b' => [
          'story',
          'world_layout',
          'character_design',
          'shot_list',
          'light_fallback',
        ],
        'granite_4_1_3b' => [
          'structured_world_layout',
          'terrain_rules',
          'element_coordinates',
          'pbr_materials',
        ],
        'smollm3_3b' => ['world_layout', 'environment_description'],
        'ministral_3_3b' => ['character_design', 'props_and_moods', 'dialogue'],
        'smolvlm2_500m' => ['vision_reference_reader'],
        'realistic_vision_v6_lcm' ||
        'cyberrealistic_sd15' => ['photoreal_key_vista', 'texture_plate'],
        'realesrgan_x4plus' ||
        'realesrgan_general_x4v3' => ['upscale_4x_2048px'],
        'depth_anything_v2_small' ||
        'midas_v2_1_small' ||
        'depth_anything_3_small' => ['depth_relief_map', 'parallax_2_5d'],
        'triposr' => ['image_to_3d_prop_glb'],
        'mobilesam' || 'u2netp' || 'edgetam' => ['cutout_mask', 'tracking'],
        'kokoro_82m' => ['narration_tts'],
        'stable_audio_open_small' => ['ambient_sfx'],
        'z_image_turbo_pack' => ['laptop_photoreal_stills'],
        'trellis_2_pack' => ['laptop_pbr_glb_assets'],
        'wan_2_1_t2v_1_3b_pack' => ['laptop_video_clips'],
        _ => [m.taskCategory.toLowerCase()],
      };
}

/// System prompt & GBNF grammar for llama.cpp v1.2.0 constrained JSON output.
class LokaraWorldGenGrammar {
  LokaraWorldGenGrammar._();

  static const String storyArchitectSystemPrompt =
      'You are LOKARA World Architect, a veteran film production designer and environment director. '
      'You receive a JSON request describing a user\'s world name, concept, visual theme, device RAM budget, '
      'and the exact list of AI models available in LOKARA (`available_model_roster`). '
      'Respond with ONLY a valid COMPACT (minified, no indentation or blank lines) JSON object matching schema_version "lokara.world_gen.plan.v1". '
      'Make the story, atmosphere, geology, hydrology, flora, architecture, hero props, and micro surface details deeply rich and photorealistic when disallow_low_poly is true. '
      'Emit 3 to 4 focused steps in execution_steps assigned strictly to real model_id values from available_model_roster (or "pbr_world_assembler" for final 3D PBR scene assembly). '
      'Keep fallback_model_ids concise (at most 2 model IDs per step).';

  /// Compact GBNF grammar guaranteeing syntactically valid JSON object output on 2B–3.8B models.
  static const String jsonObjectGbnf = r'''
root   ::= object
value  ::= object | array | string | number | ("true" | "false" | "null") ws
object ::= "{" ws ( string ":" ws value ("," ws string ":" ws value)* )? "}" ws
array  ::= "[" ws ( value ("," ws value)* )? "]" ws
string ::= "\"" ( [^"\\\x7F\x00-\x1F] | "\\" (["\\bfnrt] | "u" [0-9a-fA-F]{4}) )* "\"" ws
number ::= ("-"? ([0-9] | [1-9] [0-9]*)) ("." [0-9]+)? ([eE] [-+]? [0-9]+)? ws
ws     ::= ([ \t\n\r])*
''';
}

/// One sequential model-executed world creation step inside the approved schema.
class LokaraWorldExecutionStep {
  const LokaraWorldExecutionStep({
    required this.stepIndex,
    required this.layerId,
    required this.title,
    required this.assignedModelId,
    required this.fallbackModelIds,
    required this.promptPayload,
    required this.dependsOn,
    required this.outputTarget,
    this.status = LokaraWorldStepStatus.pending,
    this.outputSummary,
    this.outputPath,
    this.elapsedMs,
    this.peakRssMb,
    this.usedModelId,
    this.error,
  });

  final int stepIndex;
  final String layerId;
  final String title;
  final String assignedModelId;
  final List<String> fallbackModelIds;
  final String promptPayload;
  final List<String> dependsOn;
  final String outputTarget;
  final LokaraWorldStepStatus status;
  final String? outputSummary;
  final String? outputPath;
  final int? elapsedMs;
  final int? peakRssMb;
  final String? usedModelId;
  final String? error;

  LokaraWorldExecutionStep copyWith({
    String? assignedModelId,
    LokaraWorldStepStatus? status,
    String? outputSummary,
    String? outputPath,
    int? elapsedMs,
    int? peakRssMb,
    String? usedModelId,
    String? error,
  }) => LokaraWorldExecutionStep(
    stepIndex: stepIndex,
    layerId: layerId,
    title: title,
    assignedModelId: assignedModelId ?? this.assignedModelId,
    fallbackModelIds: fallbackModelIds,
    promptPayload: promptPayload,
    dependsOn: dependsOn,
    outputTarget: outputTarget,
    status: status ?? this.status,
    outputSummary: outputSummary ?? this.outputSummary,
    outputPath: outputPath ?? this.outputPath,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    peakRssMb: peakRssMb ?? this.peakRssMb,
    usedModelId: usedModelId ?? this.usedModelId,
    error: error,
  );

  Map<String, dynamic> toJson() => {
    'step_index': stepIndex,
    'layer_id': layerId,
    'title': title,
    'assigned_model_id': assignedModelId,
    'fallback_model_ids': fallbackModelIds,
    'prompt_payload': promptPayload,
    'depends_on': dependsOn,
    'output_target': outputTarget,
    'status': status.name,
    'output_summary': outputSummary,
    'output_path': outputPath,
    'elapsed_ms': elapsedMs,
    'peak_rss_mb': peakRssMb,
    'used_model_id': usedModelId,
    'error': error,
  };

  factory LokaraWorldExecutionStep.fromJson(
    Map<String, dynamic> j, {
    int fallbackIndex = 1,
  }) {
    List<String> toStringList(dynamic raw) {
      if (raw is List) {
        return raw
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .map((e) => e.toString().trim())
            .toList();
      }
      if (raw is String && raw.trim().isNotEmpty) {
        return [raw.trim()];
      }
      return const [];
    }

    String toCleanString(dynamic raw, String fallback) {
      if (raw == null) return fallback;
      if (raw is String) {
        final t = raw.trim();
        return t.isEmpty ? fallback : t;
      }
      if (raw is Map || raw is List) return jsonEncode(raw);
      return raw.toString();
    }

    final rawIdx = j['step_index'];
    final parsedIdx = rawIdx is num
        ? rawIdx.toInt()
        : int.tryParse(rawIdx?.toString() ?? '') ?? fallbackIndex;

    return LokaraWorldExecutionStep(
      stepIndex: parsedIdx,
      layerId: toCleanString(j['layer_id'], 'layer_$fallbackIndex'),
      title: toCleanString(j['title'], 'World Layer $fallbackIndex'),
      assignedModelId: toCleanString(j['assigned_model_id'], 'granite_4_1_3b'),
      fallbackModelIds: toStringList(j['fallback_model_ids']),
      promptPayload: toCleanString(j['prompt_payload'], ''),
      dependsOn: toStringList(j['depends_on']),
      outputTarget: toCleanString(
        j['output_target'],
        'layers/0$fallbackIndex.json',
      ),
      status: LokaraWorldStepStatus.values.firstWhere(
        (s) => s.name == (j['status']?.toString()),
        orElse: () => LokaraWorldStepStatus.pending,
      ),
      outputSummary: j['output_summary']?.toString(),
      outputPath: j['output_path']?.toString(),
      elapsedMs: j['elapsed_ms'] is num
          ? (j['elapsed_ms'] as num).toInt()
          : int.tryParse(j['elapsed_ms']?.toString() ?? ''),
      peakRssMb: j['peak_rss_mb'] is num
          ? (j['peak_rss_mb'] as num).toInt()
          : int.tryParse(j['peak_rss_mb']?.toString() ?? ''),
      usedModelId: j['used_model_id']?.toString(),
      error: j['error']?.toString(),
    );
  }
}

enum LokaraWorldStepStatus {
  pending,
  waitingModel,
  loading,
  running,
  checkpointed,
  skipped,
  failed,
}

/// Complete approved Story + World Bible + Minute Element Schema returned by the Story LLM.
class LokaraWorldGenPlan {
  const LokaraWorldGenPlan({
    required this.worldId,
    required this.worldName,
    required this.theme,
    required this.storyTitle,
    required this.logline,
    required this.fullNarrative,
    required this.atmosphereNotes,
    required this.worldSpecs,
    required this.minuteElements,
    required this.executionSteps,
    required this.storyModelId,
    required this.rawJson,
    required this.approved,
    required this.createdAtUtc,
    this.tokensGenerated = 0,
    this.storyElapsedMs = 0,
  });

  final String worldId;
  final String worldName;
  final LokaraWorldTheme theme;
  final String storyTitle;
  final String logline;
  final String fullNarrative;
  final String atmosphereNotes;
  final Map<String, dynamic> worldSpecs;
  final List<String> minuteElements;
  final List<LokaraWorldExecutionStep> executionSteps;
  final String storyModelId;
  final String rawJson;
  final bool approved;
  final String createdAtUtc;
  final int tokensGenerated;
  final int storyElapsedMs;

  LokaraWorldGenPlan copyWith({
    List<LokaraWorldExecutionStep>? executionSteps,
    bool? approved,
  }) => LokaraWorldGenPlan(
    worldId: worldId,
    worldName: worldName,
    theme: theme,
    storyTitle: storyTitle,
    logline: logline,
    fullNarrative: fullNarrative,
    atmosphereNotes: atmosphereNotes,
    worldSpecs: worldSpecs,
    minuteElements: minuteElements,
    executionSteps: executionSteps ?? this.executionSteps,
    storyModelId: storyModelId,
    rawJson: rawJson,
    approved: approved ?? this.approved,
    createdAtUtc: createdAtUtc,
    tokensGenerated: tokensGenerated,
    storyElapsedMs: storyElapsedMs,
  );

  Map<String, dynamic> toJson() => {
    'schema_version': 'lokara.world_gen.plan.v1',
    'world_id': worldId,
    'world_name': worldName,
    'theme': theme.id,
    'story_model_id': storyModelId,
    'tokens_generated': tokensGenerated,
    'story_elapsed_ms': storyElapsedMs,
    'approved': approved,
    'created_at_utc': createdAtUtc,
    'story': {
      'title': storyTitle,
      'logline': logline,
      'full_narrative': fullNarrative,
      'atmosphere_notes': atmosphereNotes,
    },
    'world_specs': worldSpecs,
    'minute_elements': minuteElements,
    'execution_steps': executionSteps.map((s) => s.toJson()).toList(),
  };

  /// Parses raw text streamed from `llama.cpp` into a strictly validated [LokaraWorldGenPlan].
  /// Extracts the outermost JSON object if a model wraps it in markdown fences, and
  /// deterministically salvages truncated JSON (closing open brackets after dropping an
  /// incomplete trailing token) so minutes of mobile CPU generation are never discarded.
  static Map<String, dynamic> _decodeJsonObjectWithRepair(String rawText) {
    final trimmed = rawText.trim();
    final start = trimmed.indexOf('{');
    if (start < 0) {
      throw const FormatException(
        'Story model output did not contain a valid JSON object.',
      );
    }
    // 1. Strict decode of outermost `{ ... }` when output closed cleanly.
    final lastClose = trimmed.lastIndexOf('}');
    if (lastClose > start) {
      final strictSlice = trimmed.substring(start, lastClose + 1);
      try {
        final decoded = jsonDecode(strictSlice);
        if (decoded is Map<String, dynamic>) return decoded;
      } on FormatException {
        // Fall through to truncated-JSON repair below.
      }
    }

    // 2. Truncation salvage: track string state, bracket stack, and safe cut points.
    final body = trimmed.substring(start);
    final candidateCuts = <int>[];
    final stackAtEnd = <String>[];
    var inString = false;
    var escaped = false;
    for (var i = 0; i < body.length; i++) {
      final ch = body[i];
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }
      if (ch == '"') {
        inString = true;
      } else if (ch == '{' || ch == '[') {
        stackAtEnd.add(ch == '{' ? '}' : ']');
      } else if (ch == '}' || ch == ']') {
        if (stackAtEnd.isNotEmpty) stackAtEnd.removeLast();
        // Cutting right after a completed object/array element is usually safest.
        candidateCuts.add(i + 1);
      } else if (ch == ',') {
        candidateCuts.add(i);
      }
    }

    String closeOpenBrackets(String prefix) {
      final stack = <String>[];
      var str = false;
      var esc = false;
      for (var i = 0; i < prefix.length; i++) {
        final c = prefix[i];
        if (str) {
          if (esc) {
            esc = false;
          } else if (c == r'\') {
            esc = true;
          } else if (c == '"') {
            str = false;
          }
          continue;
        }
        if (c == '"') {
          str = true;
        } else if (c == '{') {
          stack.add('}');
        } else if (c == '[') {
          stack.add(']');
        } else if (c == '}' || c == ']') {
          if (stack.isNotEmpty) stack.removeLast();
        }
      }
      final sb = StringBuffer(prefix);
      if (str) sb.write('"');
      // Drop dangling trailing comma or whitespace before closing brackets.
      var s = sb.toString().trimRight();
      while (s.endsWith(',')) {
        s = s.substring(0, s.length - 1).trimRight();
      }
      final out = StringBuffer(s);
      for (var i = stack.length - 1; i >= 0; i--) {
        out.write(stack[i]);
      }
      return out.toString();
    }

    // Strip trailing commas before } or ] outside strings (common 1B LLM quirk).
    String stripTrailingCommas(String input) {
      final out = StringBuffer();
      var str = false;
      var esc = false;
      for (var i = 0; i < input.length; i++) {
        final c = input[i];
        if (str) {
          out.write(c);
          if (esc) {
            esc = false;
          } else if (c == r'\') {
            esc = true;
          } else if (c == '"') {
            str = false;
          }
          continue;
        }
        if (c == '"') {
          str = true;
          out.write(c);
        } else if (c == ',') {
          var j = i + 1;
          while (j < input.length && ' \t\r\n'.contains(input[j])) {
            j++;
          }
          if (j < input.length && (input[j] == '}' || input[j] == ']')) {
            continue; // skip dangling comma
          }
          out.write(c);
        } else {
          out.write(c);
        }
      }
      return out.toString();
    }

    // Try full body first, then walk backwards through safe element boundaries.
    final attempts = <String>[closeOpenBrackets(body)];
    for (
      var i = candidateCuts.length - 1;
      i >= 0 && attempts.length < 24;
      i--
    ) {
      attempts.add(closeOpenBrackets(body.substring(0, candidateCuts[i])));
    }
    for (final candidate in attempts) {
      for (final variant in [candidate, stripTrailingCommas(candidate)]) {
        try {
          final decoded = jsonDecode(variant);
          if (decoded is Map && decoded.isNotEmpty) {
            return Map<String, dynamic>.from(decoded);
          }
        } on FormatException {
          continue;
        }
      }
    }
    throw const FormatException(
      'Story model output ended unexpectedly and could not be repaired into valid JSON.',
    );
  }

  static LokaraWorldGenPlan parseFromLlmOutput({
    required String rawText,
    required LokaraWorldGenRequest request,
    required String storyModelId,
    int tokensGenerated = 0,
    int storyElapsedMs = 0,
  }) {
    final trimmed = rawText.trim();
    final decoded = _decodeJsonObjectWithRepair(trimmed);

    final rawStory = decoded['story'];
    final Map<String, dynamic> storyObj = rawStory is Map
        ? Map<String, dynamic>.from(rawStory)
        : (rawStory is String && rawStory.trim().isNotEmpty
              ? <String, dynamic>{'full_narrative': rawStory.trim()}
              : const <String, dynamic>{});

    final rawSpecs = decoded['world_specs'];
    final Map<String, dynamic> specsObj = rawSpecs is Map
        ? Map<String, dynamic>.from(rawSpecs)
        : (rawSpecs != null && rawSpecs.toString().trim().isNotEmpty
              ? <String, dynamic>{'summary': rawSpecs.toString().trim()}
              : const <String, dynamic>{});

    final minuteEls = <String>[];
    final rawEls = decoded['minute_elements'];
    if (rawEls is List) {
      for (final e in rawEls) {
        if (e == null) continue;
        if (e is Map) {
          final label = e['name'] ?? e['element'] ?? e['title'];
          final detail = e['detail'] ?? e['description'] ?? e['material'];
          final joined = [
            if (label != null && label.toString().trim().isNotEmpty)
              label.toString().trim(),
            if (detail != null && detail.toString().trim().isNotEmpty)
              detail.toString().trim(),
          ].join(': ');
          minuteEls.add(joined.isNotEmpty ? joined : jsonEncode(e));
        } else if (e.toString().trim().isNotEmpty) {
          minuteEls.add(e.toString().trim());
        }
      }
    } else if (rawEls is String && rawEls.trim().isNotEmpty) {
      minuteEls.add(rawEls.trim());
    }
    if (minuteEls.isEmpty && specsObj.isNotEmpty) {
      for (final entry in specsObj.entries) {
        final v = entry.value is Map || entry.value is List
            ? jsonEncode(entry.value)
            : '${entry.value}';
        minuteEls.add('${entry.key}: $v');
      }
    }

    final validModelIds = request.roster.map((r) => r.modelId).toSet()
      ..add('pbr_world_assembler');
    final rawSteps = decoded['execution_steps'];
    final stepsList = rawSteps is List ? rawSteps : const <dynamic>[];
    final steps = <LokaraWorldExecutionStep>[];
    for (var i = 0; i < stepsList.length; i++) {
      final s = stepsList[i];
      if (s is! Map) continue;
      final parsed = LokaraWorldExecutionStep.fromJson(
        Map<String, dynamic>.from(s),
        fallbackIndex: i + 1,
      );
      final normalizedModel = validModelIds.contains(parsed.assignedModelId)
          ? parsed.assignedModelId
          : 'granite_4_1_3b';
      final cleanFallbacks = parsed.fallbackModelIds
          .where((id) => validModelIds.contains(id) && id != normalizedModel)
          .toSet()
          .take(3)
          .toList();
      steps.add(
        LokaraWorldExecutionStep(
          stepIndex: parsed.stepIndex,
          layerId: parsed.layerId,
          title: parsed.title,
          assignedModelId: normalizedModel,
          fallbackModelIds: cleanFallbacks,
          promptPayload: parsed.promptPayload,
          dependsOn: parsed.dependsOn,
          outputTarget: parsed.outputTarget,
          status: parsed.status,
          outputSummary: parsed.outputSummary,
          outputPath: parsed.outputPath,
          elapsedMs: parsed.elapsedMs,
          peakRssMb: parsed.peakRssMb,
          usedModelId: parsed.usedModelId,
          error: parsed.error,
        ),
      );
    }

    // Always ensure the plan ends with the real PBR world assembler so the viewport receives every layer.
    if (!steps.any((s) => s.assignedModelId == 'pbr_world_assembler')) {
      steps.add(
        LokaraWorldExecutionStep(
          stepIndex: steps.length + 1,
          layerId: 'pbr_world_assembly',
          title: 'Assemble PBR 3D World & Lighting',
          assignedModelId: 'pbr_world_assembler',
          fallbackModelIds: const [],
          promptPayload:
              'Assemble all generated layers using ${request.theme.renderingProfile} PBR shading, shadows, sky IBL, and water reflections.',
          dependsOn: steps.map((s) => s.layerId).toList(),
          outputTarget: 'worlds/${request.worldId}/scene/world_pbr_bundle.json',
        ),
      );
    }

    return LokaraWorldGenPlan(
      worldId: request.worldId,
      worldName: (decoded['world_name'] as String?)?.trim().isNotEmpty == true
          ? (decoded['world_name'] as String).trim()
          : request.worldName,
      theme: request.theme,
      storyTitle: (storyObj['title'] as String?)?.trim().isNotEmpty == true
          ? (storyObj['title'] as String).trim()
          : request.worldName,
      logline: (storyObj['logline'] as String?) ?? '',
      fullNarrative: (storyObj['full_narrative'] as String?) ?? trimmed,
      atmosphereNotes:
          (storyObj['atmosphere_notes'] as String?) ??
          request.theme.promptDirective,
      worldSpecs: specsObj,
      minuteElements: minuteEls,
      executionSteps: steps,
      storyModelId: storyModelId,
      rawJson: const JsonEncoder.withIndent('  ').convert(decoded),
      approved: false,
      createdAtUtc: DateTime.now().toUtc().toIso8601String(),
      tokensGenerated: tokensGenerated,
      storyElapsedMs: storyElapsedMs,
    );
  }
}
