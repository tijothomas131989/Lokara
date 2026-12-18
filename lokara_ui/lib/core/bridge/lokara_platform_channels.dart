import 'package:flutter/services.dart';

class LokaraAndroidRuntimeEnv {
  const LokaraAndroidRuntimeEnv({
    required this.appDataDir,
    required this.totalRamMb,
    required this.availRamMb,
  });

  final String appDataDir;
  final int totalRamMb;
  final int availRamMb;
}

/// Platform channel wrappers for native Google Filament SurfaceTexture,
/// runtime storage/RAM telemetry, and Android MediaCodec hardware video export.
class LokaraPlatformChannels {
  LokaraPlatformChannels._();

  static const MethodChannel _viewportChannel = MethodChannel(
    'com.lokara.studio/filament_viewport',
  );
  static const MethodChannel _videoExportChannel = MethodChannel(
    'com.lokara.studio/video_export',
  );
  static const MethodChannel _runtimeEnvChannel = MethodChannel(
    'com.lokara.studio/runtime_env',
  );

  static Future<LokaraAndroidRuntimeEnv?> getRuntimeEnv() async {
    try {
      final raw = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'getRuntimeEnv',
      );
      if (raw == null) return null;
      return LokaraAndroidRuntimeEnv(
        appDataDir: (raw['appDataDir'] as String?) ?? '',
        totalRamMb: (raw['totalRamMb'] as num?)?.toInt() ?? 4096,
        availRamMb: (raw['availRamMb'] as num?)?.toInt() ?? 2048,
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<int?> attachFilamentSurface({
    required int width,
    required int height,
  }) async {
    try {
      return await _viewportChannel.invokeMethod<int>('createSurface', {
        'width': width,
        'height': height,
      });
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> updateOrbit({
    required double yawRad,
    required double pitchRad,
    required double distanceMeters,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setCameraOrbit', {
        'yaw': yawRad,
        'pitch': pitchRad,
        'distance': distanceMeters,
      });
    } on MissingPluginException {
      // Safe no-op on platforms without native plugin attached yet
    }
  }

  static Future<String?> startVideoExport({
    required String outputPath,
    required int width,
    required int height,
    required int fps,
    required double durationSeconds,
  }) async {
    try {
      return await _videoExportChannel.invokeMethod<String>('startExport', {
        'outputPath': outputPath,
        'width': width,
        'height': height,
        'fps': fps,
        'durationSeconds': durationSeconds,
      });
    } on MissingPluginException {
      return null;
    }
  }
}
