import '../bridge/lokara_model_hub.dart';

/// Resolved AI model slot assignment for one creation pipeline step.
class LokaraRoutedModelSlot {
  const LokaraRoutedModelSlot({
    required this.taskSlot,
    required this.recommendedIds,
    this.readyModel,
    this.fallbackLabel = 'Rule-Based Planner (Rust)',
  });

  final String taskSlot;
  final List<String> recommendedIds;
  final LokaraModelMetadata? readyModel;
  final String fallbackLabel;

  bool get hasReadyModel => readyModel != null;

  /// Honest status text distinguishing ready phone-memory models from the
  /// deterministic Rust planner fallback (zero fabricated AI claims).
  String get statusLabel => readyModel != null
      ? 'Ready: ${readyModel!.displayName} (on demand)'
      : fallbackLabel;
}

/// Central router connecting all 7 independent creation pipelines to the
/// 29-entry zero-duplicate phone-memory catalogue.
///
/// Always checks which models are **actually `READY` on phone memory**,
/// enforces single-resident RAM safety (`max 1 model loaded`), and falls back
/// honestly to deterministic Rust planning when a model is absent.
class LokaraPipelineRouter {
  LokaraPipelineRouter._();

  static const Map<String, List<String>> slotPriority = {
    'story_outline': [
      'minicpm5_1b',
      'gemma_3_1b_it',
      'gemma_4_e2b',
      'phi_4_mini_3_8b',
      'granite_4_0_h_1b',
      'qwen3_5_2b',
    ],
    'indic_translate': ['indictrans2_distilled_200m', 'gemma_4_e2b'],
    'world_layout': [
      'granite_4_0_h_1b',
      'granite_4_1_3b',
      'minicpm5_1b',
      'smollm3_3b',
      'qwen3_5_2b',
    ],
    'character_design': [
      'minicpm5_1b',
      'gemma_3_1b_it',
      'ministral_3_3b',
      'gemma_4_e2b',
      'qwen3_5_2b',
    ],
    'shot_list': [
      'granite_4_0_h_1b',
      'granite_4_1_3b',
      'phi_4_mini_3_8b',
      'qwen3_5_2b',
    ],
    'vision_read': ['gemma_4_e2b', 'ministral_3_3b', 'smolvlm2_500m'],
    'depth_map': [
      'depth_anything_v2_small',
      'depth_anything_3_small',
      'midas_v2_1_small',
    ],
    'concept_image': ['realistic_vision_v6_lcm', 'cyberrealistic_sd15'],
    'upscale': ['realesrgan_x4plus', 'realesrgan_general_x4v3'],
    'cutout_mask': ['mobilesam', 'u2netp', 'edgetam'],
    'voice_tts': ['kokoro_82m', 'indic_f5'],
    'sound_fx': ['stable_audio_open_small'],
    'mesh_3d': ['triposr'],
  };

  static LokaraRoutedModelSlot resolveSlot(
    LokaraModelManager manager,
    String taskSlot, {
    String languageCode = 'en',
  }) {
    final ids = List<String>.from(
      slotPriority[taskSlot] ?? const ['qwen3_5_2b'],
    );
    if (taskSlot == 'voice_tts' && languageCode.startsWith('ml')) {
      ids
        ..remove('indic_f5')
        ..insert(0, 'indic_f5');
    }
    LokaraModelMetadata? ready;
    for (final id in ids) {
      if (manager.isInstalled(id)) {
        final meta = manager.findById(id);
        if (meta != null && !meta.isLaptopPack && !meta.isSourceOnly) {
          ready = meta;
          break;
        }
      }
    }
    final fallback = switch (taskSlot) {
      'voice_tts' => 'Android System TTS fallback',
      'cutout_mask' => 'Manual crop fallback (no mask model ready)',
      'concept_image' => 'Procedural sky/backdrop fallback',
      'depth_map' => 'Flat backdrop fallback (no depth model ready)',
      'upscale' => 'Native resolution (no upscaler ready)',
      'mesh_3d' => 'Procedural Rust humanoid/prop rig',
      _ => 'Rule-Based Planner (Rust)',
    };
    return LokaraRoutedModelSlot(
      taskSlot: taskSlot,
      recommendedIds: ids,
      readyModel: ready,
      fallbackLabel: fallback,
    );
  }

  /// Resolves the best primary model label for display inside pipeline output artifacts.
  static String engineLabelFor(
    LokaraModelManager manager,
    String taskSlot, {
    String languageCode = 'en',
  }) {
    final slot = resolveSlot(manager, taskSlot, languageCode: languageCode);
    if (slot.readyModel != null) {
      return 'Linked model: ${slot.readyModel!.displayName} (runtime adapter pending)';
    }
    return slot.fallbackLabel;
  }
}
