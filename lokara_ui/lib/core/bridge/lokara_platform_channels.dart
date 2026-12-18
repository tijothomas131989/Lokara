import 'package:flutter/services.dart';

/// Platform channel wrappers for native Google Filament SurfaceTexture
/// and Android MediaCodec hardware video export.
class LokaraPlatformChannels {
  LokaraPlatformChannels._();

  static const MethodChannel _viewportChannel = MethodChannel(
    'com.lokara.studio/filament_viewport',
  );
  static const MethodChannel _videoExportChannel = MethodChannel(
    'com.lokara.studio/video_export',
  );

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
