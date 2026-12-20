import 'package:flutter/services.dart';

class LokaraAndroidRuntimeEnv {
  const LokaraAndroidRuntimeEnv({
    required this.appDataDir,
    required this.totalRamMb,
    required this.availRamMb,
    this.availStorageMb = 0,
    this.totalStorageMb = 0,
  });

  final String appDataDir;
  final int totalRamMb;
  final int availRamMb;
  final int availStorageMb;
  final int totalStorageMb;
}

class LokaraDeviceTelemetry {
  const LokaraDeviceTelemetry({
    required this.totalRamMb,
    required this.availRamMb,
    required this.appPssMb,
    required this.lowMemory,
    required this.totalStorageMb,
    required this.availStorageMb,
    required this.cpuCores,
    this.cpuUsagePct,
    this.batteryTempC,
    required this.thermalStatus,
    required this.deviceModel,
    required this.androidRelease,
    required this.sdkInt,
    required this.primaryAbi,
  });

  final int totalRamMb;
  final int availRamMb;
  final int appPssMb;
  final bool lowMemory;
  final int totalStorageMb;
  final int availStorageMb;
  final int cpuCores;
  final double? cpuUsagePct;
  final double? batteryTempC;
  final String thermalStatus;
  final String deviceModel;
  final String androidRelease;
  final int sdkInt;
  final String primaryAbi;
}

class LokaraGpuProbeInfo {
  const LokaraGpuProbeInfo({
    required this.vendor,
    required this.renderer,
    required this.version,
    required this.vulkanSupported,
    required this.surfaceAttached,
    required this.vertexCount,
    required this.triangleCount,
    this.frameTimeMs = 0.0,
    this.fps = 0.0,
    this.meshBytes = 0,
  });

  final String vendor;
  final String renderer;
  final String version;
  final bool vulkanSupported;
  final bool surfaceAttached;
  final int vertexCount;
  final int triangleCount;
  final double frameTimeMs;
  final double fps;
  final int meshBytes;
}

class LokaraMediaCodecProbeInfo {
  const LokaraMediaCodecProbeInfo({
    required this.hardwareAvcAvailable,
    required this.colorSurfaceSupported,
    required this.encoderNames,
    required this.maxWidth,
    required this.maxHeight,
  });

  final bool hardwareAvcAvailable;
  final bool colorSurfaceSupported;
  final List<String> encoderNames;
  final int maxWidth;
  final int maxHeight;
}

/// Platform channel wrappers for native SurfaceTexture / GLES3 / Filament viewport,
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

  static void setMemoryPressureHandler(
    void Function(int level, int availRamMb)? onPressure,
  ) {
    if (onPressure == null) {
      _runtimeEnvChannel.setMethodCallHandler(null);
      return;
    }
    _runtimeEnvChannel.setMethodCallHandler((call) async {
      if (call.method == 'onMemoryPressure' && call.arguments is Map) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final level = (args['level'] as num?)?.toInt() ?? 15;
        final availMb = (args['availRamMb'] as num?)?.toInt() ?? 256;
        onPressure(level, availMb);
      }
    });
  }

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
        availStorageMb: (raw['availStorageMb'] as num?)?.toInt() ?? 0,
        totalStorageMb: (raw['totalStorageMb'] as num?)?.toInt() ?? 0,
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<LokaraDeviceTelemetry?> getDeviceTelemetry() async {
    try {
      final raw = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'getDeviceTelemetry',
      );
      if (raw == null) return null;
      return LokaraDeviceTelemetry(
        totalRamMb: (raw['totalRamMb'] as num?)?.toInt() ?? 0,
        availRamMb: (raw['availRamMb'] as num?)?.toInt() ?? 0,
        appPssMb: (raw['appPssMb'] as num?)?.toInt() ?? 0,
        lowMemory: (raw['lowMemory'] as bool?) ?? false,
        totalStorageMb: (raw['totalStorageMb'] as num?)?.toInt() ?? 0,
        availStorageMb: (raw['availStorageMb'] as num?)?.toInt() ?? 0,
        cpuCores: (raw['cpuCores'] as num?)?.toInt() ?? 0,
        cpuUsagePct: (raw['cpuUsagePct'] as num?)?.toDouble(),
        batteryTempC: (raw['batteryTempC'] as num?)?.toDouble(),
        thermalStatus: (raw['thermalStatus'] as String?) ?? 'Normal',
        deviceModel: (raw['deviceModel'] as String?) ?? 'Android device',
        androidRelease: (raw['androidRelease'] as String?) ?? '',
        sdkInt: (raw['sdkInt'] as num?)?.toInt() ?? 0,
        primaryAbi: (raw['primaryAbi'] as String?) ?? 'unknown',
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> openFeedbackEmail({
    required String subject,
    required String body,
  }) async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>('openFeedbackEmail', {
            'subject': subject,
            'body': body,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> captureViewportSnapshot(String outputPath) async {
    try {
      return await _viewportChannel.invokeMethod<bool>('captureSnapshot', {
            'outputPath': outputPath,
          }) ??
          false;
    } on MissingPluginException {
      return false;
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

  static Future<void> uploadSceneMesh({
    required List<double> positions,
    required List<double> colors,
    required List<int> indices,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('uploadSceneMesh', {
        'positions': positions,
        'colors': colors,
        'indices': indices,
      });
    } on MissingPluginException {
      // Safe no-op on non-Android host
    }
  }

  static Future<void> setShowGrid(bool showGrid) async {
    try {
      await _viewportChannel.invokeMethod<void>('setShowGrid', {
        'showGrid': showGrid,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setWireframe(bool wireframe) async {
    try {
      await _viewportChannel.invokeMethod<void>('setWireframe', {
        'wireframe': wireframe,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setShowAxes(bool showAxes) async {
    try {
      await _viewportChannel.invokeMethod<void>('setShowAxes', {
        'showAxes': showAxes,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setDebugView(String debugView) async {
    try {
      await _viewportChannel.invokeMethod<void>('setDebugView', {
        'debugView': debugView,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setGizmoState({
    required bool showGizmo,
    required double x,
    required double y,
    required double z,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setGizmoState', {
        'showGizmo': showGizmo,
        'x': x,
        'y': y,
        'z': z,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> resizeFilamentSurface({
    required int width,
    required int height,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('resizeSurface', {
        'width': width,
        'height': height,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<int?> recreateFilamentSurface({
    required int width,
    required int height,
  }) async {
    try {
      return await _viewportChannel.invokeMethod<int>('recreateSurface', {
        'width': width,
        'height': height,
      });
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> setSceneLighting({
    required double sunElevationDeg,
    required double sunAzimuthDeg,
    required bool pointLightEnabled,
    required bool spotLightEnabled,
    required String environmentMood,
    required String materialPreset,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setSceneLighting', {
        'sunElevationDeg': sunElevationDeg,
        'sunAzimuthDeg': sunAzimuthDeg,
        'pointLightEnabled': pointLightEnabled,
        'spotLightEnabled': spotLightEnabled,
        'environmentMood': environmentMood,
        'materialPreset': materialPreset,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setVisualQuality({
    required String toneMapping,
    required bool fogEnabled,
    required double fogDensity,
    required bool shadowsEnabled,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setVisualQuality', {
        'toneMapping': toneMapping,
        'fogEnabled': fogEnabled,
        'fogDensity': fogDensity,
        'shadowsEnabled': shadowsEnabled,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> setShowChunkSeam(
    bool showChunkSeam, {
    bool isMultiTerritory = false,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setShowChunkSeam', {
        'showChunkSeam': showChunkSeam,
        'isMultiTerritory': isMultiTerritory,
      });
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> updateOrbit({
    required double yawRad,
    required double pitchRad,
    required double distanceMeters,
    double targetX = 0.0,
    double targetY = 2.5,
    double targetZ = 0.0,
  }) async {
    try {
      await _viewportChannel.invokeMethod<void>('setCameraOrbit', {
        'yaw': yawRad,
        'pitch': pitchRad,
        'distance': distanceMeters,
        'targetX': targetX,
        'targetY': targetY,
        'targetZ': targetZ,
      });
    } on MissingPluginException {
      // Safe no-op on platforms without native plugin attached yet
    }
  }

  static Future<void> disposeFilamentSurface() async {
    try {
      await _viewportChannel.invokeMethod<void>('disposeSurface');
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<void> pauseFilamentSurface() async {
    try {
      await _viewportChannel.invokeMethod<void>('pauseSurface');
    } on MissingPluginException {
      // Safe no-op on non-Android host
    }
  }

  static Future<void> resumeFilamentSurface() async {
    try {
      await _viewportChannel.invokeMethod<void>('resumeSurface');
    } on MissingPluginException {
      // Safe no-op on non-Android host
    }
  }

  static Future<LokaraGpuProbeInfo?> getGpuProbeInfo() async {
    try {
      final raw = await _viewportChannel.invokeMapMethod<String, dynamic>(
        'getGpuProbeInfo',
      );
      if (raw == null) return null;
      return LokaraGpuProbeInfo(
        vendor: (raw['vendor'] as String?) ?? 'Unknown',
        renderer: (raw['renderer'] as String?) ?? 'Unknown',
        version: (raw['version'] as String?) ?? 'GLES 3.0',
        vulkanSupported: (raw['vulkanSupported'] as bool?) ?? false,
        surfaceAttached: (raw['surfaceAttached'] as bool?) ?? false,
        vertexCount: (raw['vertexCount'] as num?)?.toInt() ?? 0,
        triangleCount: (raw['triangleCount'] as num?)?.toInt() ?? 0,
        frameTimeMs: (raw['frameTimeMs'] as num?)?.toDouble() ?? 0.0,
        fps: (raw['fps'] as num?)?.toDouble() ?? 0.0,
        meshBytes: (raw['meshBytes'] as num?)?.toInt() ?? 0,
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<LokaraMediaCodecProbeInfo?>
  probeMediaCodecCapabilities() async {
    try {
      final raw = await _videoExportChannel.invokeMapMethod<String, dynamic>(
        'probeCapabilities',
      );
      if (raw == null) return null;
      return LokaraMediaCodecProbeInfo(
        hardwareAvcAvailable: (raw['hardwareAvcAvailable'] as bool?) ?? false,
        colorSurfaceSupported: (raw['colorSurfaceSupported'] as bool?) ?? false,
        encoderNames: ((raw['encoderNames'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        maxWidth: (raw['maxWidth'] as num?)?.toInt() ?? 0,
        maxHeight: (raw['maxHeight'] as num?)?.toInt() ?? 0,
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> runMediaCodecProbeEncode(
    String outputPath,
  ) async {
    try {
      return await _videoExportChannel.invokeMapMethod<String, dynamic>(
        'runProbeEncode',
        {'outputPath': outputPath},
      );
    } on MissingPluginException {
      return null;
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

  static Future<bool> cancelVideoExport() async {
    try {
      return await _videoExportChannel.invokeMethod<bool>('cancelExport') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }
}
