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
    this.categories = const [],
    this.hasVerifiedPin = false,
  });

  final String modelId;
  final String name;
  final String primaryCategory;
  final List<String> categories;
  final List<String> capabilities;
  final int ramMb;
  final String runtimeId;
  final String status; // READY | NOT_DOWNLOADED | NEEDS_RELINK | FORMAT_ADAPTER_PENDING | LAPTOP_PACK | SOURCE_ONLY
  final String note;
  final bool hasVerifiedPin;

  List<String> get allCategories =>
      categories.isNotEmpty ? categories : [primaryCategory];

  bool servesCategory(String category) {
    final target = category.toLowerCase();
    return allCategories.any((c) => c.toLowerCase() == target);
  }

  Map<String, dynamic> toJson() => {
    'model_id': modelId,
    'name': name,
    'category': primaryCategory,
    'categories': allCategories,
    'capabilities': capabilities,
    'ram_mb': ramMb,
    'runtime': runtimeId,
    'status': status,
    'has_verified_pin': hasVerifiedPin,
    'note': note,
  };

  factory LokaraRosterModelEntry.fromJson(Map<String, dynamic> j) {
    final primary = (j['category'] as String?) ?? 'Story';
    final rawCats = j['categories'];
    final cats = rawCats is List
        ? rawCats.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[primary];
    return LokaraRosterModelEntry(
      modelId: (j['model_id'] as String?) ?? '',
      name: (j['name'] as String?) ?? '',
      primaryCategory: primary,
      categories: cats.isEmpty ? [primary] : cats,
      capabilities: ((j['capabilities'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      ramMb: ((j['ram_mb'] as num?) ?? 1024).toInt(),
      runtimeId: (j['runtime'] as String?) ?? 'llama.cpp',
      status: (j['status'] as String?) ?? 'NOT_DOWNLOADED',
      note: (j['note'] as String?) ?? '',
      hasVerifiedPin: (j['has_verified_pin'] as bool?) ?? false,
    );
  }
}

/// Built-in on-device engine step IDs that never require downloading an AI model file.
const Set<String> kLokaraBuiltInWorldEngineIds = {
  'rust_world_builder',
  'filament_vista_capture',
  'system_tts_rig',
  'pbr_world_assembler',
};

/// Single-choice resolution result for one model category on phone memory.
class LokaraCategoryModelChoice {
  const LokaraCategoryModelChoice({
    required this.category,
    required this.isMobileRunnable,
    required this.readyCount,
    this.selectedModelId,
    this.selectedModelName,
    this.selectedRamMb,
    this.runtimeId,
    this.recommendedDownloadId,
    this.recommendedDownloadName,
  });

  final String category;
  final bool isMobileRunnable;
  final int readyCount;
  final String? selectedModelId;
  final String? selectedModelName;
  final int? selectedRamMb;
  final String? runtimeId;
  final String? recommendedDownloadId;
  final String? recommendedDownloadName;

  bool get isReady => selectedModelId != null && selectedModelId!.isNotEmpty;
  String get key =>
      category.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
}

/// Authoritative sorted offline-ready model selector (exactly **1** best `READY` model per category).
///
/// Never prompts to download extra models in a category that already has at least 1 `READY` model
/// on phone memory. Only flags a category as needing download when **0** models in it are `READY`.
class LokaraCategoryModelResolver {
  LokaraCategoryModelResolver._();

  static const List<String> orderedCategories = [
    'Story',
    'World',
    'Character',
    'Camera',
    'Vision',
    'Depth',
    'Voice',
    'Image',
    'Upscale',
    '3D',
    'Cut-outs',
    'Indian',
    'Studio Packs',
  ];

  /// Core categories included in `unavailable_categories` when empty.
  static const Set<String> coreWorldCategoryKeys = {
    'story',
    'world',
    'upscale',
    'depth',
    'voice',
  };

  /// Resolves every category from a live [LokaraModelManager].
  static List<LokaraCategoryModelChoice> resolve(LokaraModelManager manager) =>
      resolveFromRoster(LokaraWorldGenRequest.buildRoster(manager));

  /// Resolves every category deterministically from a snapshot [roster].
  static List<LokaraCategoryModelChoice> resolveFromRoster(
    List<LokaraRosterModelEntry> roster,
  ) {
    final out = <LokaraCategoryModelChoice>[];
    for (final cat in orderedCategories) {
      final matching = roster
          .where((r) => r.servesCategory(cat))
          .toList(growable: false);
      final mobileRunnable = matching
          .where(
            (r) =>
                r.status != 'LAPTOP_PACK' &&
                r.status != 'SOURCE_ONLY' &&
                r.status != 'FORMAT_ADAPTER_PENDING',
          )
          .toList();
      final ready = mobileRunnable.where((r) => r.status == 'READY').toList()
        ..sort((a, b) {
          final rankCmp = _qualityRank(b.modelId)
              .compareTo(_qualityRank(a.modelId));
          if (rankCmp != 0) return rankCmp;
          final ramCmp = b.ramMb.compareTo(a.ramMb);
          if (ramCmp != 0) return ramCmp;
          return a.modelId.compareTo(b.modelId);
        });

      if (ready.isNotEmpty) {
        final pick = ready.first;
        out.add(
          LokaraCategoryModelChoice(
            category: cat,
            isMobileRunnable: true,
            readyCount: ready.length,
            selectedModelId: pick.modelId,
            selectedModelName: pick.name,
            selectedRamMb: pick.ramMb,
            runtimeId: pick.runtimeId,
          ),
        );
        continue;
      }

      // Only recommend a download when 0 models in this category are READY.
      final downloadable =
          mobileRunnable
              .where((r) => r.hasVerifiedPin && r.status == 'NOT_DOWNLOADED')
              .toList()
            ..sort((a, b) => a.ramMb.compareTo(b.ramMb));
      final candidate = downloadable.isNotEmpty
          ? downloadable.first
          : (mobileRunnable.isNotEmpty ? mobileRunnable.first : null);

      out.add(
        LokaraCategoryModelChoice(
          category: cat,
          isMobileRunnable: mobileRunnable.isNotEmpty,
          readyCount: 0,
          recommendedDownloadId: candidate?.modelId,
          recommendedDownloadName: candidate?.name,
        ),
      );
    }
    return out;
  }

  /// Returns a compact lowercase map of `{category_key: best_ready_model_id}`.
  static Map<String, String> offlineReadyByCategory(
    List<LokaraRosterModelEntry> roster,
  ) {
    final map = <String, String>{};
    for (final choice in resolveFromRoster(roster)) {
      if (choice.isReady) {
        map[choice.key] = choice.selectedModelId!;
      }
    }
    return map;
  }

  /// Returns lowercase keys of core mobile-runnable world categories with **0** `READY` models.
  static List<String> unavailableCategories(
    List<LokaraRosterModelEntry> roster,
  ) {
    final missing = <String>[];
    for (final choice in resolveFromRoster(roster)) {
      if (choice.isMobileRunnable &&
          !choice.isReady &&
          coreWorldCategoryKeys.contains(choice.key)) {
        missing.add(choice.key);
      }
    }
    return missing;
  }

  /// Finds the best single `READY` model ID for [category], or null if empty.
  static String? readyModelForCategory(
    List<LokaraRosterModelEntry> roster,
    String category,
  ) {
    final target = category.toLowerCase();
    for (final choice in resolveFromRoster(roster)) {
      if (choice.category.toLowerCase() == target && choice.isReady) {
        return choice.selectedModelId;
      }
    }
    return null;
  }

  /// Finds the best fallback download model ID for an empty [category].
  static String? recommendedDownloadForCategory(
    List<LokaraRosterModelEntry> roster,
    String category,
  ) {
    final target = category.toLowerCase();
    for (final choice in resolveFromRoster(roster)) {
      if (choice.category.toLowerCase() == target) {
        return choice.recommendedDownloadId;
      }
    }
    return null;
  }

  /// Higher score = stronger photoreal/reasoning fidelity on mobile when multiple
  /// `READY` models exist in the same category (so 3B/2B LLMs beat 1B LLMs and
  /// 518 px Depth Anything V2 beats 256 px MiDaS v2.1 Small).
  static int _qualityRank(String modelId) => switch (modelId) {
    // Story / World / Character LLMs
    'phi_4_mini_3_8b' => 95,
    'granite_4_1_3b' => 90,
    'ministral_3_3b' => 86,
    'smollm3_3b' => 82,
    'gemma_4_e2b' => 76,
    'qwen3_5_2b' => 74,
    'granite_4_0_h_1b' => 52,
    'gemma_3_1b_it' => 48,
    'minicpm5_1b' => 46,
    // Depth relief (higher input res & sharper silhouettes first)
    'depth_anything_v2_small' => 90,
    'midas_v2_1_small' => 50,
    // Upscale (higher fidelity x4plus over light x4v3)
    'realesrgan_x4plus' => 90,
    'realesrgan_general_x4v3' => 70,
    // Photoreal image diffusion
    'realistic_vision_v6_lcm' => 90,
    'cyberrealistic_sd15' => 84,
    _ => 40,
  };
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
  /// Uses [LokaraCategoryModelResolver] so the LLM sees **at most 1 `READY` model
  /// per category** plus the explicit [LokaraSpecialistRoleContract] role/purpose
  /// of every downstream specialist engine and the concept-expansion mandate.
  String toLlmPromptJson() {
    final offlineByCategory =
        LokaraCategoryModelResolver.offlineReadyByCategory(roster);
    final unavailable = LokaraCategoryModelResolver.unavailableCategories(
      roster,
    );
    final specialistRoles = LokaraSpecialistRoleContract.buildManifestForRoster(
      roster: roster,
      theme: theme,
    );
    return jsonEncode({
      'schema': 'lokara.world_gen.request.v2',
      'world_name': worldName,
      'concept': concept,
      'theme': theme.id,
      'rendering_profile': theme.renderingProfile,
      'disallow_low_poly': theme.disallowLowPoly,
      'style_directive': theme.promptDirective,
      'expand': 'Expand into film-grade bible: elevation, strata, hydrology/foam, multi-tier flora/bark/roots/moss, wetness, PBR roughness/albedo hex, sun/fog/lens; zero low-poly/cartoon.',
      'language': languageCode,
      'free_ram_mb': availRamMb,
      'max_resident_models': 1,
      'offline_ready_by_category': offlineByCategory,
      'unavailable_categories': unavailable,
      'roles': specialistRoles,
      'output_keys': [
        'story{title,logline,full_narrative,atmosphere_notes}',
        'world_specs{terrain,hydrology,biome,flora,geology,hero_props,materials_pbr,lighting,camera}',
        'minute_elements[]',
        'execution_steps[{step_index,layer_id,title,assigned_model_id,prompt_payload,output_target}]',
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
      } else if (loc?.status == LokaraModelLocationStatus.wrongFormat) {
        status = 'WRONG_FORMAT';
      } else if (loc?.status == LokaraModelLocationStatus.incompatibleBundle) {
        status = 'INCOMPATIBLE_BUNDLE';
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
          categories: m.allCategories,
          capabilities: _capabilitiesFor(m),
          ramMb: m.estimatedRamMb,
          runtimeId: m.runtimeId,
          status: status,
          note: m.recommendationReason,
          hasVerifiedPin: m.hasVerifiedPin,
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

/// Authoritative role, purpose, and hyper-detail directive contract for every
/// sequential stage in the LOKARA photoreal world pipeline.
///
/// Ensures both the Story Architect LLM and every downstream specialist agent
/// receive explicit responsibilities, concrete parameter targets, and an
/// exaggeration/detail-expansion mandate instead of vague 1-line prompts.
class LokaraSpecialistRoleContract {
  const LokaraSpecialistRoleContract({
    required this.layerId,
    required this.roleTitle,
    required this.purpose,
    required this.requiredDetails,
    required this.outputFormat,
    required this.llmOnly,
  });

  final String layerId;
  final String roleTitle;
  final String purpose;
  final String requiredDetails;
  final String outputFormat;
  final bool llmOnly;

  static const Map<String, LokaraSpecialistRoleContract> byLayerId = {
    'world_spec': LokaraSpecialistRoleContract(
      layerId: 'world_spec',
      roleTitle: 'Geological & Macro World Architect (LLM)',
      purpose: 'Translates the expanded story into concrete metric terrain, elevation, hydrology, cliff strata, lighting angle, and atmospheric fog parameters consumed by Rust lokara_core.',
      requiredDetails: 'Include numeric terrain.elevation_m (120..360), terrain.slope_erosion (0..1), geology.strata_types[], hydrology.water_level_m, hydrology.type, lighting.time_of_day, lighting.sun_elevation_deg (8..65), lighting.fog_density (0.08..0.38), and camera.focal_length_mm.',
      outputFormat: 'Compact JSON object persisted to layers/world_spec.json',
      llmOnly: true,
    ),
    'micro_detail_director': LokaraSpecialistRoleContract(
      layerId: 'micro_detail_director',
      roleTitle: 'Botanical, Rock & Micro-Surface Director (LLM)',
      purpose: 'Expands the environment with exaggerated, lifelike micro-detail densities, botanical tiers, rock fracture weathering, moss/wetness coverage, and PBR albedo/roughness palettes consumed by Rust lokara_core and SD 1.5.',
      requiredDetails: 'Include tree_count (80..150 for dense forests/jungles), boulder_count (36..80), canopy_density (0..1), undergrowth_density (0..1), moss_factor (0..1), wetness (0..1), foliage_palette[], rock_palette[], micro_props[], and surface_weathering_notes.',
      outputFormat:
          'Compact JSON object persisted to layers/micro_detail_director.json',
      llmOnly: true,
    ),
    'rust_terrain_pbr': LokaraSpecialistRoleContract(
      layerId: 'rust_terrain_pbr',
      roleTitle:
          'Procedural 3D Mesh & PBR Texture Synthesizer (Rust lokara_core)',
      purpose: 'Consumes world_spec.json and micro_detail_director.json to build high-tessellation smooth-normal binary glTF 2.0 geometry with embedded seamless 256px PBR maps.',
      requiredDetails: 'Stratified terrain, flared roots, multi-tier organic canopy crowns, ferns/shrubs/grass undergrowth, fractured boulders, shoreline foam, and wet specular roughness.',
      outputFormat: 'Binary glTF 2.0 (scene/world.glb)',
      llmOnly: false,
    ),
    'vista_plate': LokaraSpecialistRoleContract(
      layerId: 'vista_plate',
      roleTitle: 'Establishing PBR Vista Renderer (Google Filament 1.82.0)',
      purpose: 'Captures an upright ACES filmic establishing frame from world.glb to feed concept finishing, 4× upscaling, and monocular depth relief extraction.',
      requiredDetails: 'Match sun elevation, fog density, and horizon framing from world_spec.json.',
      outputFormat: 'PNG image (plates/key_vista.png)',
      llmOnly: false,
    ),
    'photoreal_plate_diffusion': LokaraSpecialistRoleContract(
      layerId: 'photoreal_plate_diffusion',
      roleTitle: 'Photoreal Concept Plate Diffusion (SD 1.5 MNN)',
      purpose: 'Runs sequentially alone in RAM to paint a film-grade photoreal establishing mood and surface texture reference plate matching the expanded world bible.',
      requiredDetails: 'Synthesize crisp 77-token-budgeted descriptors: biome, hero geology, canopy/flora, water optics, sun lighting, atmospheric haze, 35mm lens, natural weathering, zero cartoon/CGI look.',
      outputFormat: 'PNG image (plates/sd15_plate.png)',
      llmOnly: false,
    ),
    'upscale_plate': LokaraSpecialistRoleContract(
      layerId: 'upscale_plate',
      roleTitle: '4× Super-Resolution Plate Finisher (ONNX)',
      purpose: 'Runs tiled 4× super-resolution over the captured/generated establishing plate to sharpen fine foliage, bark, rock grain, and water ripples, then unloads immediately.',
      requiredDetails: 'Verify ONNX protobuf header before staging; avoid PyTorch .pth archives.',
      outputFormat: 'High-res PNG (plates/key_vista_4x.png)',
      llmOnly: false,
    ),
    'depth_relief': LokaraSpecialistRoleContract(
      layerId: 'depth_relief',
      roleTitle: 'Monocular 2.5D Depth Relief Extractor (ONNX)',
      purpose: 'Computes a normalized depth relief map from the upright key vista strictly for atmospheric depth auditing and 2.5D parallax preview (never generates 3D meshes).',
      requiredDetails: 'Release ONNX session RAM immediately after saving PNG.',
      outputFormat: 'Normalized PNG (maps/depth_relief.png)',
      llmOnly: false,
    ),
    'animation_narration': LokaraSpecialistRoleContract(
      layerId: 'animation_narration',
      roleTitle: 'Camera Path, Rust IK & Narration Cue',
      purpose: 'Validates grounded Traveller camera/character motion curves in Rust lokara_core and records the narration cue derived from the expanded story logline.',
      requiredDetails:
          'Keep audio_synthesized honest until the native TTS adapter runs.',
      outputFormat: 'JSON cue (layers/animation_narration.json)',
      llmOnly: false,
    ),
    'pbr_world_assembly': LokaraSpecialistRoleContract(
      layerId: 'pbr_world_assembly',
      roleTitle: 'Final Google Filament PBR Scene Assembler',
      purpose: 'Binds scene/world.glb, ACES filmic tone mapping, directional PCF shadows, 3-band SH sky IBL, and height fog into the interactive live 3D viewport.',
      requiredDetails: 'Apply exact lighting mood, sun elevation, fog density, and disallow_low_poly profile from the approved world plan.',
      outputFormat: 'JSON scene bundle (scene/world_pbr_bundle.json)',
      llmOnly: false,
    ),
  };

  static LokaraSpecialistRoleContract? forLayer(String layerId) =>
      byLayerId[layerId];

  static String buildDirectivePayload({
    required String layerId,
    required LokaraWorldGenRequest request,
    String? llmProvidedPayload,
  }) {
    final contract = byLayerId[layerId];
    final llmText = (llmProvidedPayload ?? '').trim();
    if (contract == null) return llmText;
    final base =
        'Role: ${contract.roleTitle}. Purpose: ${contract.purpose} '
        'World "${request.worldName}" (${request.theme.title}, disallow_low_poly=${request.theme.disallowLowPoly}). '
        'Required micro-details: ${contract.requiredDetails}';
    if (llmText.isEmpty) return base;
    // Preserve model-specific instructions written by the Story LLM while keeping
    // the role's mandatory hyper-detail checklist attached.
    if (llmText.toLowerCase().contains('required micro-details:')) {
      return llmText;
    }
    return '$llmText | $base';
  }

  static List<Map<String, String>> buildManifestForRoster({
    required List<LokaraRosterModelEntry> roster,
    required LokaraWorldTheme theme,
  }) {
    final worldModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'World') ??
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Story') ??
        'unassigned';
    final detailModel =
        LokaraCategoryModelResolver.readyModelForCategory(
          roster,
          'Character',
        ) ??
        worldModel;
    final imageModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Image') ??
        'realistic_vision_v6_lcm';
    final upscaleModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Upscale') ??
        'realesrgan_x4plus';
    final depthModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Depth') ??
        'depth_anything_v2_small';

    String assignedFor(String layerId) => switch (layerId) {
      'world_spec' => worldModel,
      'micro_detail_director' => detailModel,
      'rust_terrain_pbr' => 'rust_world_builder',
      'vista_plate' => 'filament_vista_capture',
      'photoreal_plate_diffusion' => imageModel,
      'upscale_plate' => upscaleModel,
      'depth_relief' => depthModel,
      'animation_narration' => 'system_tts_rig',
      _ => 'pbr_world_assembler',
    };

    return byLayerId.values
        .map(
          (c) => {
            'l': c.layerId,
            'm': assignedFor(c.layerId),
            'r': c.roleTitle,
          },
        )
        .toList();
  }
}

/// System prompt & GBNF grammar for llama.cpp v1.2.0 constrained JSON output.
class LokaraWorldGenGrammar {
  LokaraWorldGenGrammar._();

  static const String storyArchitectSystemPrompt =
      'You are LOKARA World Architect, a veteran feature-film production designer, geologist, botanist, and lighting supervisor. '
      'You receive a compact JSON request with world_name, concept, theme, rendering_profile, expand (detail expansion mandate), '
      '`offline_ready_by_category`, and `roles` (l=layer_id, m=assigned model_id, r=specialist role/purpose). '
      'Respond with ONLY a valid COMPACT (minified, no indentation or blank lines) JSON object matching schema_version "lokara.world_gen.plan.v2". '
      'EXAGGERATE AND EXPAND the user\'s brief into rich, hyper-detailed, physically believable production specifications — never produce sparse or generic descriptions. '
      'Keep story.full_narrative evocative pure prose — NEVER echo JSON keys or model rosters inside story.full_narrative. '
      'Populate world_specs with concrete terrain elevation, slope erosion, geology strata, hydrology flow/foam/wetness, multi-tier flora/bark/roots/undergrowth, hero props, PBR materials (roughness/metallic/albedo hex), lighting (time_of_day, sun_elevation_deg, fog_density), and camera lens/framing. '
      'Emit execution_steps matching roles in order: NEVER assign a depth/upscale/image model (e.g. depth_anything_v2_small) to world_spec or micro_detail_director! '
      'For EVERY step in execution_steps, write a tailored, dense prompt_payload explaining the exact world-specific details that specialist model must generate or apply.';

  static const String specialistLayerSystemPrompt =
      'You are a senior specialist 3D environment director contributing one concrete production layer to an approved LOKARA photoreal world. '
      'Expand the scene aggressively with believable physical micro-details (zero low-poly, cartoon, or vague placeholders when disallow_low_poly=true). '
      'Respond strictly with a single compact valid JSON object matching the requested numeric and material fields.';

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
    this.rolePurpose = '',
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
  final String rolePurpose;

  String get effectiveRolePurpose {
    if (rolePurpose.trim().isNotEmpty) return rolePurpose.trim();
    return LokaraSpecialistRoleContract.forLayer(layerId)?.purpose ?? '';
  }

  LokaraWorldExecutionStep copyWith({
    String? assignedModelId,
    String? promptPayload,
    String? rolePurpose,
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
    promptPayload: promptPayload ?? this.promptPayload,
    dependsOn: dependsOn,
    outputTarget: outputTarget,
    status: status ?? this.status,
    outputSummary: outputSummary ?? this.outputSummary,
    outputPath: outputPath ?? this.outputPath,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    peakRssMb: peakRssMb ?? this.peakRssMb,
    usedModelId: usedModelId ?? this.usedModelId,
    error: error,
    rolePurpose: rolePurpose ?? this.rolePurpose,
  );

  Map<String, dynamic> toJson() => {
    'step_index': stepIndex,
    'layer_id': layerId,
    'title': title,
    'assigned_model_id': assignedModelId,
    'fallback_model_ids': fallbackModelIds,
    'role_purpose': effectiveRolePurpose,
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
    final layerId = toCleanString(j['layer_id'], 'layer_$fallbackIndex');

    return LokaraWorldExecutionStep(
      stepIndex: parsedIdx,
      layerId: layerId,
      title: toCleanString(j['title'], 'World Layer $fallbackIndex'),
      assignedModelId: toCleanString(j['assigned_model_id'], 'granite_4_1_3b'),
      fallbackModelIds: toStringList(j['fallback_model_ids']),
      rolePurpose: toCleanString(
        j['role_purpose'],
        LokaraSpecialistRoleContract.forLayer(layerId)?.purpose ?? '',
      ),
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

  /// True for older saved plans generated before the 7-layer Rust `.glb` +
  /// Google Filament PBR pipeline (e.g. a single `pbr_world_assembler` step),
  /// OR plans where a small 1B LLM scheduled `filament_vista_capture` before
  /// `rust_world_builder` / appended a slow LLM step after `pbr_world_assembler`.
  bool get isLegacyOneStepPlan {
    if (executionSteps.isEmpty) return true;
    final rustIdx = executionSteps.indexWhere(
      (s) => s.assignedModelId == 'rust_world_builder',
    );
    if (rustIdx < 0) return true;
    final vistaIdx = executionSteps.indexWhere(
      (s) => s.assignedModelId == 'filament_vista_capture',
    );
    if (vistaIdx >= 0 && vistaIdx < rustIdx) return true;
    final pbrIdx = executionSteps.indexWhere(
      (s) => s.assignedModelId == 'pbr_world_assembler',
    );
    if (pbrIdx >= 0 && pbrIdx < executionSteps.length - 1) return true;
    return false;
  }

  /// Upgrades a legacy 1-step plan to the full 7-layer Rust `.glb` + Filament PBR
  /// pipeline while preserving the user's existing story, world specs, and minute elements.
  LokaraWorldGenPlan upgradeLegacyPlanIfNeeded({
    required List<LokaraRosterModelEntry> roster,
    String? conceptFallback,
    int totalRamMb = 8192,
    int availRamMb = 3072,
    String qualityTier = 'Balanced',
  }) {
    if (!isLegacyOneStepPlan) return this;
    final req = LokaraWorldGenRequest(
      worldId: worldId,
      worldName: worldName,
      concept: (conceptFallback != null && conceptFallback.trim().isNotEmpty)
          ? conceptFallback.trim()
          : (logline.isNotEmpty ? logline : fullNarrative),
      theme: theme,
      languageCode: 'en',
      totalRamMb: totalRamMb,
      availRamMb: availRamMb,
      qualityTier: qualityTier,
      roster: roster,
      createdAtUtc: createdAtUtc.isNotEmpty
          ? createdAtUtc
          : DateTime.now().toUtc().toIso8601String(),
    );
    final upgradedSteps = buildDefaultExecutionSteps(
      req,
      storyModelId: storyModelId,
    );
    return copyWith(executionSteps: upgradedSteps, approved: false);
  }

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

  /// Safely extracts and repairs a JSON object emitted by a local LLM layer.
  static Map<String, dynamic>? decodeJsonObjectSafe(String rawText) {
    try {
      return _decodeJsonObjectWithRepair(rawText);
    } catch (_) {
      return null;
    }
  }

  /// Deterministic cross-platform FNV-1a seed from [id] (unlike `String.hashCode`,
  /// which is not guaranteed stable across Dart VM restarts or architectures).
  static int stableSeedFromId(String id) {
    var hash = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return (hash % 99999) + 1;
  }

  /// Strips echoed JSON roster dumps / nested `execution_steps` arrays that
  /// compact 1B models occasionally repeat inside `story.full_narrative`.
  static String stripEchoedJsonNoise(String input) {
    var s = input.trim();
    const markers = [
      'models_id_caps_status',
      'offline_ready_by_category',
      'unavailable_categories',
      '"execution_steps"',
      'execution_steps:',
      '"output_keys"',
    ];
    for (final marker in markers) {
      final idx = s.indexOf(marker);
      if (idx > 0) {
        // Trim back to the last sentence boundary before the echoed JSON key.
        var cut = idx;
        final backBrace = s.lastIndexOf('{', idx);
        if (backBrace >= 0 && idx - backBrace < 8) {
          cut = backBrace;
        }
        final backBracket = s.lastIndexOf('[', idx);
        if (backBracket >= 0 && idx - backBracket < 8 && backBracket < cut) {
          cut = backBracket;
        }
        s = s.substring(0, cut).trimRight();
      } else if (idx == 0) {
        return '';
      }
    }
    return s.replaceAll(RegExp(r'[\s,\{\[\:]+$'), '').trim();
  }

  /// Builds the full deterministic **9-layer sequential specialized-model**
  /// photoreal world pipeline using the highest-quality `READY` model per
  /// category from [request.roster] (one model loaded → work → checkpoint → unload).
  static List<LokaraWorldExecutionStep> buildDefaultExecutionSteps(
    LokaraWorldGenRequest request, {
    required String storyModelId,
  }) {
    final roster = request.roster;
    final worldReady =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'World') ??
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Story') ??
        (roster.any((r) => r.modelId == storyModelId && r.status == 'READY')
            ? storyModelId
            : LokaraCategoryModelResolver.recommendedDownloadForCategory(
                    roster,
                    'World',
                  ) ??
                  storyModelId);
    final detailReady =
        LokaraCategoryModelResolver.readyModelForCategory(
          roster,
          'Character',
        ) ??
        worldReady;
    final imageModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Image') ??
        roster
            .where(
              (r) =>
                  r.servesCategory('Image') &&
                  r.status == 'INCOMPATIBLE_BUNDLE',
            )
            .map((r) => r.modelId)
            .firstOrNull ??
        LokaraCategoryModelResolver.recommendedDownloadForCategory(
          roster,
          'Image',
        ) ??
        'realistic_vision_v6_lcm';
    final upscaleModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Upscale') ??
        roster
            .where(
              (r) => r.servesCategory('Upscale') && r.status == 'WRONG_FORMAT',
            )
            .map((r) => r.modelId)
            .firstOrNull ??
        LokaraCategoryModelResolver.recommendedDownloadForCategory(
          roster,
          'Upscale',
        ) ??
        'realesrgan_x4plus';
    final depthModel =
        LokaraCategoryModelResolver.readyModelForCategory(roster, 'Depth') ??
        LokaraCategoryModelResolver.recommendedDownloadForCategory(
          roster,
          'Depth',
        ) ??
        'depth_anything_v2_small';
    final wid = request.worldId;

    return [
      LokaraWorldExecutionStep(
        stepIndex: 1,
        layerId: 'world_spec',
        title: 'World Spec & Geological Layout',
        assignedModelId: worldReady,
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer('world_spec')!
            .purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'world_spec',
          request: request,
        ),
        dependsOn: const [],
        outputTarget: 'worlds/$wid/layers/world_spec.json',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 2,
        layerId: 'micro_detail_director',
        title: 'Botanical, Rock & Micro-Detail Pass',
        assignedModelId: detailReady,
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer(
          'micro_detail_director',
        )!.purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'micro_detail_director',
          request: request,
        ),
        dependsOn: const ['world_spec'],
        outputTarget: 'worlds/$wid/layers/micro_detail_director.json',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 3,
        layerId: 'rust_terrain_pbr',
        title: 'Generate High-Detail Rust 3D Mesh (.glb)',
        assignedModelId: 'rust_world_builder',
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer('rust_terrain_pbr')!
            .purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'rust_terrain_pbr',
          request: request,
        ),
        dependsOn: const ['world_spec', 'micro_detail_director'],
        outputTarget: 'worlds/$wid/scene/world.glb',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 4,
        layerId: 'vista_plate',
        title: 'Capture Filament Key-Vista Plate',
        assignedModelId: 'filament_vista_capture',
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer('vista_plate')!
            .purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'vista_plate',
          request: request,
        ),
        dependsOn: const ['rust_terrain_pbr'],
        outputTarget: 'worlds/$wid/plates/key_vista.png',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 5,
        layerId: 'photoreal_plate_diffusion',
        title: 'Photoreal Concept Plate (SD 1.5 MNN)',
        assignedModelId: imageModel,
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer(
          'photoreal_plate_diffusion',
        )!.purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'photoreal_plate_diffusion',
          request: request,
        ),
        dependsOn: const ['vista_plate'],
        outputTarget: 'worlds/$wid/plates/sd15_plate.png',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 6,
        layerId: 'upscale_plate',
        title: '4× Photoreal Plate Finish (ONNX)',
        assignedModelId: upscaleModel,
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer('upscale_plate')!
            .purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'upscale_plate',
          request: request,
        ),
        dependsOn: const ['vista_plate'],
        outputTarget: 'worlds/$wid/plates/key_vista_4x.png',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 7,
        layerId: 'depth_relief',
        title: 'Extract Depth Relief Map (ONNX)',
        assignedModelId: depthModel,
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer('depth_relief')!
            .purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'depth_relief',
          request: request,
        ),
        dependsOn: const ['vista_plate'],
        outputTarget: 'worlds/$wid/maps/depth_relief.png',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 8,
        layerId: 'animation_narration',
        title: 'Motion Path & Narration Cue (Rust IK)',
        assignedModelId: 'system_tts_rig',
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer(
          'animation_narration',
        )!.purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'animation_narration',
          request: request,
        ),
        dependsOn: const ['rust_terrain_pbr'],
        outputTarget: 'worlds/$wid/layers/animation_narration.json',
      ),
      LokaraWorldExecutionStep(
        stepIndex: 9,
        layerId: 'pbr_world_assembly',
        title: 'Assemble Google Filament PBR 3D World',
        assignedModelId: 'pbr_world_assembler',
        fallbackModelIds: const [],
        rolePurpose: LokaraSpecialistRoleContract.forLayer(
          'pbr_world_assembly',
        )!.purpose,
        promptPayload: LokaraSpecialistRoleContract.buildDirectivePayload(
          layerId: 'pbr_world_assembly',
          request: request,
        ),
        dependsOn: const [
          'rust_terrain_pbr',
          'photoreal_plate_diffusion',
          'upscale_plate',
          'depth_relief',
          'animation_narration',
        ],
        outputTarget: 'worlds/$wid/scene/world_pbr_bundle.json',
      ),
    ];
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

    final rosterById = {for (final r in request.roster) r.modelId: r};
    final validModelIds = {...rosterById.keys, ...kLokaraBuiltInWorldEngineIds};

    String resolveToReadyInSameCategory(String modelId) {
      if (kLokaraBuiltInWorldEngineIds.contains(modelId)) return modelId;
      final entry = rosterById[modelId];
      if (entry != null && entry.status == 'READY') return modelId;
      if (entry != null) {
        final replacement = LokaraCategoryModelResolver.readyModelForCategory(
          request.roster,
          entry.primaryCategory,
        );
        if (replacement != null) return replacement;
      }
      // If unknown ID, fall back to a READY World/Story model before a hard-coded ID.
      return entry != null
          ? modelId
          : (LokaraCategoryModelResolver.readyModelForCategory(
                  request.roster,
                  'World',
                ) ??
                LokaraCategoryModelResolver.readyModelForCategory(
                  request.roster,
                  'Story',
                ) ??
                storyModelId);
    }

    final rawSteps = decoded['execution_steps'];
    final stepsList = rawSteps is List ? rawSteps : const <dynamic>[];
    final parsedSteps = <LokaraWorldExecutionStep>[];
    for (var i = 0; i < stepsList.length; i++) {
      final s = stepsList[i];
      if (s is! Map) continue;
      final parsed = LokaraWorldExecutionStep.fromJson(
        Map<String, dynamic>.from(s),
        fallbackIndex: i + 1,
      );
      final normalizedModel = resolveToReadyInSameCategory(
        parsed.assignedModelId,
      );
      final cleanFallbacks = parsed.fallbackModelIds
          .where((id) => validModelIds.contains(id) && id != normalizedModel)
          .toSet()
          .take(3)
          .toList();
      parsedSteps.add(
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

    // Always enforce the authoritative LOKARA execution DAG order so a compact 1B LLM
    // can never schedule `filament_vista_capture` before `rust_world_builder` (which
    // caused "Add sea and forest" to skip with "no active Android GPU surface") or
    // append a slow 2B LLM step after `pbr_world_assembler`.
    final canonicalSteps = buildDefaultExecutionSteps(
      request,
      storyModelId: storyModelId,
    );
    // Strictly enforce runtime + category compatibility so a small Story LLM can
    // never route an ONNX depth/upscale model (e.g. depth_anything_v2_small) onto
    // an LLM world-planning layer, while preserving the LLM's tailored per-layer
    // prompt_payload instructions merged with the mandatory role checklist.
    bool isWorldOrStoryLlm(LokaraRosterModelEntry? entry) =>
        entry != null &&
        entry.runtimeId == 'llama.cpp' &&
        (entry.servesCategory('World') || entry.servesCategory('Story'));

    final parsedByLayer = <String, LokaraWorldExecutionStep>{
      for (final s in parsedSteps) s.layerId.toLowerCase(): s,
    };
    final firstWorldLlmStep = parsedSteps
        .where(
          (s) =>
              !kLokaraBuiltInWorldEngineIds.contains(s.assignedModelId) &&
              isWorldOrStoryLlm(rosterById[s.assignedModelId]),
        )
        .cast<LokaraWorldExecutionStep?>()
        .firstWhere((_) => true, orElse: () => null);
    final preferredSpecModel =
        (firstWorldLlmStep != null &&
            rosterById[firstWorldLlmStep.assignedModelId]?.status == 'READY')
        ? firstWorldLlmStep.assignedModelId
        : '';
    final List<LokaraWorldExecutionStep> steps = canonicalSteps.map((st) {
      final matched = parsedByLayer[st.layerId.toLowerCase()];
      final enrichedPayload =
          (matched != null && matched.promptPayload.trim().isNotEmpty)
          ? LokaraSpecialistRoleContract.buildDirectivePayload(
              layerId: st.layerId,
              request: request,
              llmProvidedPayload: matched.promptPayload,
            )
          : st.promptPayload;
      if (st.layerId == 'world_spec' && firstWorldLlmStep != null) {
        return LokaraWorldExecutionStep(
          stepIndex: st.stepIndex,
          layerId: st.layerId,
          title: st.title,
          assignedModelId: preferredSpecModel.isNotEmpty
              ? preferredSpecModel
              : st.assignedModelId,
          fallbackModelIds: firstWorldLlmStep.fallbackModelIds,
          rolePurpose: st.rolePurpose,
          promptPayload: enrichedPayload,
          dependsOn: st.dependsOn,
          outputTarget: st.outputTarget,
        );
      }
      if (matched != null && matched.promptPayload.trim().isNotEmpty) {
        return st.copyWith(promptPayload: enrichedPayload);
      }
      return st;
    }).toList();

    final rawNarrative =
        (storyObj['full_narrative'] as String?) ??
        (storyObj['logline'] as String?) ??
        trimmed;
    final cleanNarrative = stripEchoedJsonNoise(rawNarrative);
    final cleanLogline = stripEchoedJsonNoise(
      (storyObj['logline'] as String?) ?? '',
    );

    return LokaraWorldGenPlan(
      worldId: request.worldId,
      worldName: (decoded['world_name'] as String?)?.trim().isNotEmpty == true
          ? (decoded['world_name'] as String).trim()
          : request.worldName,
      theme: request.theme,
      storyTitle: (storyObj['title'] as String?)?.trim().isNotEmpty == true
          ? (storyObj['title'] as String).trim()
          : request.worldName,
      logline: cleanLogline,
      fullNarrative: cleanNarrative.isNotEmpty
          ? cleanNarrative
          : (cleanLogline.isNotEmpty ? cleanLogline : request.concept),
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

/// Computes weighted overall progress (`0.0..1.0`) and honest dynamic ETA from
/// real measured device throughput (never fabricated hardcoded countdowns).
class LokaraWorldBuildEtaEstimator {
  LokaraWorldBuildEtaEstimator._();

  static double weightForStep(LokaraWorldExecutionStep step) {
    final id = step.assignedModelId;
    if (id == 'rust_world_builder') return 0.10;
    if (id == 'filament_vista_capture') return 0.08;
    if (id == 'pbr_world_assembler') return 0.08;
    if (id == 'system_tts_rig' ||
        id == 'kokoro_82m' ||
        step.layerId == 'animation_narration') {
      return 0.07;
    }
    if (id == 'realesrgan_x4plus' || id == 'realesrgan_general_x4v3') {
      return 0.17;
    }
    if (id == 'depth_anything_v2_small' || id == 'midas_v2_1_small') {
      return 0.12;
    }
    return 0.38; // On-device llama.cpp LLM layer
  }

  static double overallProgress({
    required List<LokaraWorldExecutionStep> steps,
    int activeStepIndex = -1,
    double activeStepFraction = 0.0,
  }) {
    if (steps.isEmpty) return 0.0;
    var totalWeight = 0.0;
    var doneWeight = 0.0;
    for (var i = 0; i < steps.length; i++) {
      final w = weightForStep(steps[i]);
      totalWeight += w;
      final st = steps[i].status;
      if (st == LokaraWorldStepStatus.checkpointed ||
          st == LokaraWorldStepStatus.skipped ||
          st == LokaraWorldStepStatus.failed) {
        doneWeight += w;
      } else if (i == activeStepIndex) {
        doneWeight += w * activeStepFraction.clamp(0.0, 0.96);
      }
    }
    if (totalWeight <= 0) return 0.0;
    return (doneWeight / totalWeight).clamp(0.0, 1.0);
  }

  /// Returns remaining seconds once real device timing evidence exists,
  /// or `null` when the UI should honestly show `"Estimating..."`.
  static int? estimateRemainingSeconds({
    required List<LokaraWorldExecutionStep> steps,
    required int elapsedMs,
    int activeStepIndex = -1,
    double activeStepFraction = 0.0,
    double liveTokPerSec = 0.0,
    int activeExpectedTokens = 640,
  }) {
    final progress = overallProgress(
      steps: steps,
      activeStepIndex: activeStepIndex,
      activeStepFraction: activeStepFraction,
    );
    if (progress >= 0.999) return 0;

    final completedTimedSteps = steps
        .where(
          (s) =>
              s.status == LokaraWorldStepStatus.checkpointed &&
              (s.elapsedMs ?? 0) > 0,
        )
        .length;

    // If an LLM layer is actively generating tokens with measured tok/s, combine
    // exact remaining LLM time + proportional estimate for subsequent non-LLM layers.
    if (activeStepIndex >= 0 &&
        activeStepIndex < steps.length &&
        liveTokPerSec > 0.1) {
      final activeFrac = activeStepFraction.clamp(0.0, 0.98);
      final remainingActiveTokens = (activeExpectedTokens * (1.0 - activeFrac))
          .clamp(0.0, 2000.0);
      final activeRemSec = remainingActiveTokens / liveTokPerSec;
      var remWeightAfter = 0.0;
      for (var i = 0; i < steps.length; i++) {
        if (i == activeStepIndex) continue;
        final st = steps[i].status;
        if (st != LokaraWorldStepStatus.checkpointed &&
            st != LokaraWorldStepStatus.skipped &&
            st != LokaraWorldStepStatus.failed) {
          remWeightAfter += weightForStep(steps[i]);
        }
      }
      final estPerUnitSec =
          (elapsedMs / 1000.0).clamp(1.0, 3600.0) / progress.clamp(0.08, 1.0);
      final tailSec = remWeightAfter * (estPerUnitSec * 0.45).clamp(4.0, 45.0);
      return (activeRemSec + tailSec).round().clamp(1, 3600);
    }

    if (elapsedMs < 2000 || (completedTimedSteps == 0 && progress < 0.08)) {
      return null;
    }
    final elapsedSec = elapsedMs / 1000.0;
    final totalEstSec = elapsedSec / progress.clamp(0.05, 1.0);
    return (totalEstSec - elapsedSec).round().clamp(1, 3600);
  }

  static String formatDuration(int totalSeconds) {
    final s = totalSeconds.clamp(0, 86400);
    final mins = s ~/ 60;
    final secs = s % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}
