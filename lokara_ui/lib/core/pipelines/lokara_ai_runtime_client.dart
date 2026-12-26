import 'dart:async';

import 'package:flutter/services.dart';

/// Probe result from Android's `LokaraInferenceService` (`com.lokara.studio/ai_runtime`).
class LokaraAiRuntimeProbe {
  const LokaraAiRuntimeProbe({
    required this.llamaAvailable,
    this.llamaError,
    required this.onnxAvailable,
    this.mnnAvailable = false,
    this.mnnError,
    required this.filamentAvailable,
    required this.busy,
    required this.availRamMb,
    required this.totalRamMb,
    required this.processRssMb,
  });

  final bool llamaAvailable;
  final String? llamaError;
  final bool onnxAvailable;
  final bool mnnAvailable;
  final String? mnnError;
  final bool filamentAvailable;
  final bool busy;
  final int availRamMb;
  final int totalRamMb;
  final int processRssMb;

  factory LokaraAiRuntimeProbe.fromMap(Map<String, dynamic> m) =>
      LokaraAiRuntimeProbe(
        llamaAvailable: (m['llamaAvailable'] as bool?) ?? false,
        llamaError: m['llamaError'] as String?,
        onnxAvailable: (m['onnxAvailable'] as bool?) ?? false,
        mnnAvailable: (m['mnnAvailable'] as bool?) ?? false,
        mnnError: m['mnnError'] as String?,
        filamentAvailable: (m['filamentAvailable'] as bool?) ?? false,
        busy: (m['busy'] as bool?) ?? false,
        availRamMb: ((m['availRamMb'] as num?) ?? 0).toInt(),
        totalRamMb: ((m['totalRamMb'] as num?) ?? 0).toInt(),
        processRssMb: ((m['processRssMb'] as num?) ?? 0).toInt(),
      );
}

/// Real event emitted by `LokaraInferenceService` over `com.lokara.studio/ai_runtime_events`.
class LokaraAiRuntimeEvent {
  const LokaraAiRuntimeEvent({
    required this.type,
    required this.taskId,
    required this.modelId,
    this.phase,
    this.message,
    this.code,
    this.text,
    this.outputText,
    this.outputPath,
    this.tokenIndex = 0,
    this.tokensGenerated = 0,
    this.elapsedMs = 0,
    this.tokPerSec = 0.0,
    this.rssMb = 0,
    this.peakRssMb = 0,
    this.availRamMb = 0,
    this.ramBeforeMb = 0,
    this.ramAfterMb = 0,
  });

  final String type; // phase | token | completed | cancelled | error | unloaded
  final String taskId;
  final String modelId;
  final String? phase;
  final String? message;
  final String? code;
  final String? text;
  final String? outputText;
  final String? outputPath;
  final int tokenIndex;
  final int tokensGenerated;
  final int elapsedMs;
  final double tokPerSec;
  final int rssMb;
  final int peakRssMb;
  final int availRamMb;
  final int ramBeforeMb;
  final int ramAfterMb;

  factory LokaraAiRuntimeEvent.fromMap(Map<dynamic, dynamic> m) =>
      LokaraAiRuntimeEvent(
        type: (m['type'] as String?) ?? '',
        taskId: (m['taskId'] as String?) ?? '',
        modelId: (m['modelId'] as String?) ?? '',
        phase: m['phase'] as String?,
        message: m['message'] as String?,
        code: m['code'] as String?,
        text: m['text'] as String?,
        outputText: m['outputText'] as String?,
        outputPath: m['outputPath'] as String?,
        tokenIndex: ((m['tokenIndex'] as num?) ?? 0).toInt(),
        tokensGenerated: ((m['tokensGenerated'] as num?) ?? 0).toInt(),
        elapsedMs: ((m['elapsedMs'] as num?) ?? 0).toInt(),
        tokPerSec: ((m['tokPerSec'] as num?) ?? 0.0).toDouble(),
        rssMb: ((m['rssMb'] as num?) ?? 0).toInt(),
        peakRssMb: ((m['peakRssMb'] as num?) ?? 0).toInt(),
        availRamMb: ((m['availRamMb'] as num?) ?? 0).toInt(),
        ramBeforeMb: ((m['ramBeforeMb'] as num?) ?? 0).toInt(),
        ramAfterMb: ((m['ramAfterMb'] as num?) ?? 0).toInt(),
      );
}

/// Real Dart client for Android's `LokaraInferenceService` (`llama.cpp v1.2.0` + `ONNX Runtime 1.32.0`).
/// Uses a cached broadcast `EventChannel` so multiple screens can observe safely without starving events.
class LokaraAiRuntimeClient {
  LokaraAiRuntimeClient._();

  static const MethodChannel _method = MethodChannel(
    'com.lokara.studio/ai_runtime',
  );
  static const EventChannel _events = EventChannel(
    'com.lokara.studio/ai_runtime_events',
  );

  static Stream<LokaraAiRuntimeEvent>? _sharedStream;

  static Stream<LokaraAiRuntimeEvent> events() {
    if (_sharedStream != null) return _sharedStream!;
    final controller = StreamController<LokaraAiRuntimeEvent>.broadcast();
    _events.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          controller.add(LokaraAiRuntimeEvent.fromMap(event));
        }
      },
      onError: (_) {},
      cancelOnError: false,
    );
    _sharedStream = controller.stream;
    return _sharedStream!;
  }

  static Future<LokaraAiRuntimeProbe?> probe() async {
    try {
      final raw = await _method.invokeMapMethod<String, dynamic>(
        'probeRuntime',
      );
      if (raw == null) return null;
      return LokaraAiRuntimeProbe.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Starts a real foreground `llama.cpp` inference task on Android.
  /// Resolves when the service accepts the job; tokens & final text arrive on [events()].
  static Future<String> runLlm({
    required String taskId,
    required String modelId,
    required String systemPrompt,
    required String userPrompt,
    String grammar = '',
    int maxTokens = 1600,
    int contextTokens = 4096,
    double temperature = 0.35,
  }) async {
    try {
      await _method.invokeMethod<bool>('runLlm', {
        'taskId': taskId,
        'modelId': modelId,
        'systemPrompt': systemPrompt,
        'userPrompt': userPrompt,
        'grammar': grammar,
        'maxTokens': maxTokens,
        'contextTokens': contextTokens,
        'temperature': temperature,
      });
      return taskId;
    } on MissingPluginException {
      throw StateError(
        'Native llama.cpp runtime is only available on Android builds with liblokara_llama.so.',
      );
    }
  }

  static Future<String> runOnnxDepth({
    required String taskId,
    required String modelId,
    required String inputImagePath,
    required String outputPath,
  }) async {
    try {
      await _method.invokeMethod<bool>('runOnnxDepth', {
        'taskId': taskId,
        'modelId': modelId,
        'inputImagePath': inputImagePath,
        'outputPath': outputPath,
      });
      return taskId;
    } on MissingPluginException {
      throw StateError(
        'Native ONNX Runtime is only available on Android builds.',
      );
    }
  }

  static Future<String> runOnnxUpscale({
    required String taskId,
    required String modelId,
    required String inputImagePath,
    required String outputPath,
  }) async {
    try {
      await _method.invokeMethod<bool>('runOnnxUpscale', {
        'taskId': taskId,
        'modelId': modelId,
        'inputImagePath': inputImagePath,
        'outputPath': outputPath,
      });
      return taskId;
    } on MissingPluginException {
      throw StateError(
        'Native ONNX Runtime is only available on Android builds.',
      );
    }
  }

  /// Stage 6: runs native MNN SD 1.5 diffusion when `libMNN.so` / `liblokara_mnn_diffusion.so`
  /// are bundled, or honestly emits `MNN_RUNTIME_PENDING` with verified archive status.
  static Future<String> runMnnDiffusion({
    required String taskId,
    required String modelId,
    required String prompt,
    required String outputPath,
    int steps = 4,
  }) async {
    try {
      await _method.invokeMethod<bool>('runMnnDiffusion', {
        'taskId': taskId,
        'modelId': modelId,
        'prompt': prompt,
        'outputPath': outputPath,
        'steps': steps,
      });
      return taskId;
    } on MissingPluginException {
      throw StateError(
        'Native MNN diffusion runtime is only available on Android builds.',
      );
    }
  }

  /// Inspects a downloaded `.zip` MNN SD 1.5 archive on phone memory safely off the UI thread.
  static Future<Map<String, dynamic>?> inspectMnnBundle(String modelId) async {
    if (modelId.isEmpty) return null;
    try {
      return await _method.invokeMapMethod<String, dynamic>(
        'inspectMnnBundle',
        {'modelId': modelId},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> cancelActive() async {
    try {
      await _method.invokeMethod<bool>('cancel');
    } on MissingPluginException {
      // No-op on non-Android host
    }
  }

  /// Queries Android `LokaraInferenceService`'s atomic disk checkpoint for the latest task.
  static Future<Map<String, dynamic>?> getActiveTaskState() async {
    try {
      final raw = await _method.invokeMapMethod<String, dynamic>(
        'getActiveTaskState',
      );
      return raw;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Keeps Android's `LokaraInferenceService` alive in foreground across sequential
  /// multi-model steps so Android 12+ never throws ForegroundServiceStartNotAllowedException
  /// if the screen locks or the user switches apps between models.
  static Future<bool> beginPipelineSession({
    String label = 'LOKARA 3D World Pipeline',
  }) async {
    try {
      final ok = await _method.invokeMethod<bool>(
        'beginPipelineSession',
        {'label': label},
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Releases the continuous pipeline foreground session once all steps finish or cancel.
  static Future<void> endPipelineSession() async {
    try {
      await _method.invokeMethod<bool>('endPipelineSession');
    } on MissingPluginException {
      // No-op on non-Android host
    } on PlatformException {
      // No-op if service already stopped
    }
  }

  /// Queries Android `LokaraInferenceService`'s atomic disk checkpoint for a specific [taskId].
  static Future<Map<String, dynamic>?> getTaskState(String taskId) async {
    if (taskId.isEmpty) return null;
    try {
      final raw = await _method.invokeMapMethod<String, dynamic>(
        'getTaskState',
        {'taskId': taskId},
      );
      return raw;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
