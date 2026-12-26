import 'dart:async';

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
    this.batteryLevelPct,
    this.isCharging = false,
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
  final int? batteryLevelPct;
  final bool isCharging;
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
  static const MethodChannel _notificationsChannel = MethodChannel(
    'com.lokara.studio/notifications',
  );
  static const MethodChannel _backgroundJobsChannel = MethodChannel(
    'com.lokara.studio/background_jobs',
  );
  static const EventChannel _backgroundJobEvents = EventChannel(
    'com.lokara.studio/background_job_events',
  );
  static const MethodChannel _modelStorageChannel = MethodChannel(
    'com.lokara.studio/model_storage',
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
        batteryLevelPct: (raw['batteryLevelPct'] as num?)?.toInt(),
        isCharging: (raw['isCharging'] as bool?) ?? false,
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

  /// Applies Generate World's approved PBR rendering profile, lighting mood,
  /// sun elevation, fog density, shadows, and tone mapping directly to the live viewport.
  static Future<bool> applyWorldPbrBundle({
    required String themeId,
    required String environmentMood,
    required double sunElevationDeg,
    required double fogDensity,
    required String toneMapping,
    bool shadowsEnabled = true,
  }) async {
    try {
      return await _viewportChannel.invokeMethod<bool>('applyWorldPbrBundle', {
            'theme': themeId,
            'environmentMood': environmentMood,
            'sunElevationDeg': sunElevationDeg,
            'fogDensity': fogDensity,
            'toneMapping': toneMapping,
            'shadowsEnabled': shadowsEnabled,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> probeFilamentStatus() async {
    try {
      return await _viewportChannel.invokeMapMethod<String, dynamic>(
        'probeFilamentStatus',
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> loadGlbAssetDetailed(String path) async {
    try {
      return await _viewportChannel.invokeMapMethod<String, dynamic>(
        'loadGlbAsset',
        {'path': path},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? e.code};
    }
  }

  static Future<bool> loadGlbAsset(String path) async {
    final res = await loadGlbAssetDetailed(path);
    return res?['ok'] == true;
  }

  static Future<bool> clearGlbAsset() async {
    try {
      return await _viewportChannel.invokeMethod<bool>('clearGlbAsset') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setFilamentSkyboxPhoto(String? path) async {
    try {
      return await _viewportChannel.invokeMethod<bool>('setSkyboxPhoto', {
            'path': path ?? '',
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Renders a real establishing PBR snapshot PNG from [glbPath] on a dedicated
  /// offscreen Filament 1.82.0 surface — independent of UI widget mount/scroll state.
  static Future<Map<String, dynamic>?> captureGlbVista({
    required String glbPath,
    required String outputPath,
    String environmentMood = 'golden_hour',
    double sunElevationDeg = 28.0,
    double fogDensity = 0.16,
    String toneMapping = 'aces_filmic',
    String? skyboxPhotoPath,
  }) async {
    try {
      return await _viewportChannel.invokeMapMethod<String, dynamic>(
        'captureGlbVista',
        {
          'glbPath': glbPath,
          'outputPath': outputPath,
          'environmentMood': environmentMood,
          'sunElevationDeg': sunElevationDeg,
          'fogDensity': fogDensity,
          'toneMapping': toneMapping,
          if (skyboxPhotoPath != null && skyboxPhotoPath.isNotEmpty)
            'skyboxPhotoPath': skyboxPhotoPath,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? e.code};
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

  static Future<void> disposeFilamentSurface({int? textureId}) async {
    try {
      await _viewportChannel.invokeMethod<void>(
        'disposeSurface',
        textureId != null ? {'textureId': textureId} : null,
      );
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
    String? subtitleText,
    String? fontPath,
    bool subtitleRtl = false,
  }) async {
    try {
      return await _videoExportChannel.invokeMethod<String>('startExport', {
        'outputPath': outputPath,
        'width': width,
        'height': height,
        'fps': fps,
        'durationSeconds': durationSeconds,
        if (subtitleText != null && subtitleText.isNotEmpty)
          'subtitleText': subtitleText,
        if (fontPath != null && fontPath.isNotEmpty) 'fontPath': fontPath,
        'subtitleRtl': subtitleRtl,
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

  /// Saves a sanitized text report directly to public `Download/LOKARA/Reports/`.
  static Future<String?> exportTextReport({
    required String fileName,
    required String content,
  }) async {
    try {
      final res = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'exportTextReport',
        {'fileName': fileName, 'content': content},
      );
      return res?['path'] as String?;
    } on MissingPluginException {
      return null;
    }
  }

  /// Opens the native Android Share Sheet for a diagnostics report.
  static Future<bool> shareTextReport({
    required String title,
    required String content,
  }) async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>('shareTextReport', {
            'title': title,
            'content': content,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> recordIncident({
    required String incidentId,
    required String subsystemName,
    required String timestampUtc,
    required String whatHappened,
    required String whyItHappened,
    required String whatWasAffected,
    required String whatWasDone,
    required String currentStatus,
  }) async {
    try {
      await _runtimeEnvChannel.invokeMethod<bool>('recordIncident', {
        'incidentId': incidentId,
        'subsystemName': subsystemName,
        'timestampUtc': timestampUtc,
        'whatHappened': whatHappened,
        'whyItHappened': whyItHappened,
        'whatWasAffected': whatWasAffected,
        'whatWasDone': whatWasDone,
        'currentStatus': currentStatus,
      });
    } on MissingPluginException {
      // Desktop/test host
    }
  }

  static Future<List<Map<String, dynamic>>> listIncidents() async {
    try {
      final raw = await _runtimeEnvChannel.invokeListMethod<dynamic>(
        'listIncidents',
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }

  static Future<bool> clearIncidents() async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>('clearIncidents') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openBatteryOptimizationSettings() async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>(
            'openBatteryOptimizationSettings',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<({bool granted, int sdkInt})> getNotificationStatus() async {
    try {
      final raw = await _notificationsChannel.invokeMapMethod<String, dynamic>(
        'getStatus',
      );
      return (
        granted: (raw?['granted'] as bool?) ?? false,
        sdkInt: ((raw?['sdkInt'] as num?) ?? 0).toInt(),
      );
    } on MissingPluginException {
      return (granted: false, sdkInt: 0);
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      return await _notificationsChannel.invokeMethod<bool>(
            'requestPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> openNotificationSettings() async {
    try {
      await _notificationsChannel.invokeMethod<bool>('openSettings');
    } on MissingPluginException {
      // Non-Android host
    }
  }

  static Future<void> postLocalAlert({
    required String title,
    required String text,
    int? id,
  }) async {
    try {
      await _notificationsChannel.invokeMethod<bool>('postAlert', {
        'title': title,
        'text': text,
        if (id != null) 'id': id,
      });
    } on MissingPluginException {
      // Non-Android host
    }
  }

  static StreamController<Map<String, dynamic>>? _sharedBgController;

  static Future<({bool ok, String? error})> startBackgroundModelDownload({
    required String modelId,
    required String displayName,
    required String fileFormat,
    required String url,
    required String sha256,
    required int sizeBytes,
    String category = 'shared',
    bool wifiOnly = true,
    String? bundleFilesJson,
  }) async {
    try {
      final ok =
          await _backgroundJobsChannel.invokeMethod<bool>(
            'startModelDownload',
            {
              'modelId': modelId,
              'displayName': displayName,
              'fileFormat': fileFormat,
              'category': category,
              'url': url,
              'sha256': sha256,
              'sizeBytes': sizeBytes,
              'wifiOnly': wifiOnly,
              if (bundleFilesJson != null && bundleFilesJson.isNotEmpty)
                'bundleFilesJson': bundleFilesJson,
            },
          ) ??
          false;
      return (ok: ok, error: ok ? null : 'Background service did not start.');
    } on MissingPluginException {
      return (ok: false, error: null);
    } on PlatformException catch (e) {
      return (ok: false, error: e.message ?? e.code);
    }
  }

  static Future<bool> pauseBackgroundModelDownload(String modelId) async {
    try {
      return await _backgroundJobsChannel.invokeMethod<bool>(
            'pauseModelDownload',
            {'modelId': modelId},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> cancelBackgroundModelDownload(String modelId) async {
    try {
      return await _backgroundJobsChannel.invokeMethod<bool>(
            'cancelModelDownload',
            {'modelId': modelId},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> listActiveBackgroundJobs() async {
    try {
      final raw = await _backgroundJobsChannel.invokeListMethod<dynamic>(
        'listActiveJobs',
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<void> updateBackgroundJob({
    required String jobId,
    required String title,
    required String text,
    int progress = -1,
  }) async {
    try {
      await _backgroundJobsChannel.invokeMethod<bool>('updateJob', {
        'jobId': jobId,
        'title': title,
        'text': text,
        'progress': progress,
      });
    } on MissingPluginException {
      // Non-Android host
    }
  }

  static Future<void> finishBackgroundJob({
    required String jobId,
    required String title,
    required String text,
    bool ok = true,
  }) async {
    try {
      await _backgroundJobsChannel.invokeMethod<bool>('finishJob', {
        'jobId': jobId,
        'title': title,
        'text': text,
        'ok': ok,
      });
    } on MissingPluginException {
      // Non-Android host
    }
  }

  /// Single shared broadcast stream over the native EventChannel.
  /// CRITICAL: Calling `receiveBroadcastStream()` more than once in Flutter
  /// replaces the native `EventSink` and silently disconnects earlier listeners
  /// (which previously starved `modelManager` after `languageManager` subscribed).
  static Stream<Map<String, dynamic>>? _sharedBgStream;

  static Stream<Map<String, dynamic>> backgroundJobEvents() {
    final existing = _sharedBgStream;
    if (existing != null &&
        _sharedBgController != null &&
        !_sharedBgController!.isClosed) {
      return existing;
    }
    final ctrl = StreamController<Map<String, dynamic>>.broadcast();
    final stream = ctrl.stream;
    _sharedBgController = ctrl;
    _sharedBgStream = stream;
    try {
      _backgroundJobEvents.receiveBroadcastStream().listen(
        (e) {
          if (e is Map && !ctrl.isClosed) {
            ctrl.add(e.map((k, v) => MapEntry(k.toString(), v)));
          }
        },
        onError: (Object err, StackTrace st) {
          if (!ctrl.isClosed) ctrl.addError(err, st);
        },
      );
    } on MissingPluginException {
      // Desktop/test host: leave shared stream empty.
    }
    return stream;
  }

  static Future<({bool ok, String path, int sizeBytes})?>
  exportModelToPhoneMemory({
    required String modelId,
    required String category,
    required String fileFormat,
    required String sha256,
  }) async {
    try {
      final raw = await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'exportModel',
        {
          'modelId': modelId,
          'category': category,
          'fileFormat': fileFormat,
          'sha256': sha256,
        },
      );
      if (raw == null) return null;
      return (
        ok: (raw['ok'] as bool?) ?? false,
        path: (raw['path'] as String?) ?? '',
        sizeBytes: ((raw['sizeBytes'] as num?) ?? 0).toInt(),
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> importModelFromPhoneMemory({
    required String category,
    String modelId = '',
  }) async {
    try {
      return await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'importModel',
        {'category': category, 'modelId': modelId},
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<int> resolveIncidentsByPrefix(String prefix) async {
    try {
      return await _runtimeEnvChannel.invokeMethod<int>(
            'resolveIncidentsByPrefix',
            {'prefix': prefix},
          ) ??
          0;
    } on MissingPluginException {
      return 0;
    }
  }

  static Future<({bool hasInternet, bool isWifi, bool isMetered})>
  getNetworkStatus() async {
    try {
      final raw = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'getNetworkStatus',
      );
      if (raw == null) {
        return (hasInternet: true, isWifi: true, isMetered: false);
      }
      return (
        hasInternet: (raw['hasInternet'] as bool?) ?? true,
        isWifi: (raw['isWifi'] as bool?) ?? true,
        isMetered: (raw['isMetered'] as bool?) ?? false,
      );
    } on MissingPluginException {
      // Non-Android desktop/test host
      return (hasInternet: true, isWifi: true, isMetered: false);
    }
  }

  static Future<bool> setDownloadPolicy({required bool wifiOnly}) async {
    try {
      return await _backgroundJobsChannel.invokeMethod<bool>(
            'setDownloadPolicy',
            {'wifiOnly': wifiOnly},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> startBackgroundFileDownload({
    required String jobId,
    required String displayName,
    required String url,
    required String destSubdir,
    required String fileName,
    String sha256 = '',
    int sizeBytes = 0,
    String jobKind = 'language_asset',
    bool wifiOnly = true,
  }) async {
    try {
      return await _backgroundJobsChannel.invokeMethod<bool>(
            'startFileDownload',
            {
              'jobId': jobId,
              'displayName': displayName,
              'url': url,
              'destSubdir': destSubdir,
              'fileName': fileName,
              'sha256': sha256,
              'sizeBytes': sizeBytes,
              'jobKind': jobKind,
              'wifiOnly': wifiOnly,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<String?> pickAndSaveAvatar() async {
    try {
      return await _runtimeEnvChannel.invokeMethod<String>('pickAndSaveAvatar');
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> removeAvatar() async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>('removeAvatar') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens Android SAF picker to import a photoreal binary glTF 2.0 (`.glb`) world/pack.
  /// Returns `{ ok, path, fileName, sizeBytes, gltfVersion }` or `{ ok: false, error }` on failure,
  /// or `null` if cancelled / unavailable.
  static Future<Map<String, dynamic>?> pickAndImportGlbAsset({
    required String projectId,
    required String worldId,
  }) async {
    try {
      final res = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'pickAndImportGlbAsset',
        {'projectId': projectId, 'worldId': worldId},
      );
      return res;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? e.code};
    }
  }

  /// Opens Android Photo Picker to import an equirectangular skybox panorama (`.jpg`/`.png`).
  /// Returns `{ ok, path, fileName, width, height }` or `{ ok: false, error }` on failure,
  /// or `null` if cancelled / unavailable.
  static Future<Map<String, dynamic>?> pickAndImportSkyPhoto({
    required String projectId,
    required String worldId,
  }) async {
    try {
      final res = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'pickAndImportSkyPhoto',
        {'projectId': projectId, 'worldId': worldId},
      );
      return res;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? e.code};
    }
  }

  static Future<
    ({
      bool supported,
      bool hasBiometric,
      bool hasDeviceCredential,
      String reason,
    })
  >
  canUseAppLock() async {
    try {
      final raw = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'canUseAppLock',
      );
      return (
        supported: (raw?['supported'] as bool?) ?? false,
        hasBiometric: (raw?['hasBiometric'] as bool?) ?? false,
        hasDeviceCredential: (raw?['hasDeviceCredential'] as bool?) ?? false,
        reason:
            (raw?['reason'] as String?) ??
            'Biometric or screen lock is unavailable on this platform.',
      );
    } on MissingPluginException {
      return (
        supported: false,
        hasBiometric: false,
        hasDeviceCredential: false,
        reason: 'Biometric unlock is only available on Android devices.',
      );
    }
  }

  static Future<({bool ok, String? error})> authenticateAppLock({
    String title = 'Unlock LOKARA',
    String subtitle = 'Verify your identity to access your projects',
  }) async {
    try {
      final raw = await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'authenticateAppLock',
        {'title': title, 'subtitle': subtitle},
      );
      return (
        ok: (raw?['ok'] as bool?) ?? false,
        error: raw?['error'] as String?,
      );
    } on MissingPluginException {
      return (ok: true, error: null);
    }
  }

  static Future<List<String>> getAvailableTtsLanguages() async {
    try {
      final raw = await _runtimeEnvChannel.invokeListMethod<dynamic>(
        'getAvailableTtsLanguages',
      );
      return raw?.map((e) => e.toString()).toList() ?? const [];
    } on MissingPluginException {
      return const [];
    }
  }

  static Future<bool> speakTtsPreview({
    required String languageCode,
    required String text,
  }) async {
    try {
      return await _runtimeEnvChannel.invokeMethod<bool>('speakTtsPreview', {
            'languageCode': languageCode,
            'text': text,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> stopTts() async {
    try {
      await _runtimeEnvChannel.invokeMethod<bool>('stopTts');
    } on MissingPluginException {
      // Safe no-op
    }
  }

  static Future<Map<String, dynamic>?> rasterizeTextOverlay({
    required String text,
    String? fontPath,
    required String outputPath,
    double fontSizePx = 48.0,
    int maxWidthPx = 1024,
    bool rtl = false,
  }) async {
    try {
      return await _runtimeEnvChannel.invokeMapMethod<String, dynamic>(
        'rasterizeTextOverlay',
        {
          'text': text,
          'fontPath': fontPath,
          'outputPath': outputPath,
          'fontSizePx': fontSizePx,
          'maxWidthPx': maxWidthPx,
          'rtl': rtl,
        },
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<({String uri, String label})?> chooseModelsFolder() async {
    try {
      final raw = await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'chooseModelsFolder',
      );
      if (raw == null) return null;
      return (
        uri: (raw['uri'] as String?) ?? '',
        label: (raw['label'] as String?) ?? 'Download/LOKARA/Models',
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> listModelLocations() async {
    try {
      return await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'listModelLocations',
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> resolveModelLocation(
    String modelId,
  ) async {
    try {
      return await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'resolveModelLocation',
        {'modelId': modelId},
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> removeModelLocation(String modelId) async {
    try {
      return await _modelStorageChannel.invokeMethod<bool>(
            'removeModelLocation',
            {'modelId': modelId},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> importProjectArchiveOrManifest() async {
    try {
      return await _modelStorageChannel.invokeMapMethod<String, dynamic>(
        'importProjectBundle',
      );
    } on MissingPluginException {
      return null;
    }
  }
}
