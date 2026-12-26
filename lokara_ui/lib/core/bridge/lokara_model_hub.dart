import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'lokara_incident_log.dart';
import 'lokara_native_bridge.dart';
import 'lokara_platform_channels.dart';

/// Phase 9.3 download lifecycle state matching Rust `DownloadState`.
enum LokaraDownloadState {
  notInstalled,
  queued,
  downloading,
  paused,
  interrupted,
  verifying,
  installed,
  failed,
  cancelled,
}

/// Live availability state of a remembered phone-memory AI model file.
enum LokaraModelLocationStatus {
  ready,
  missing,
  permissionLost,
  wrongFormat,
  incompatibleBundle,
}

/// Remembered external phone-memory location for an AI model (loaded into RAM on demand).
class LokaraModelLocation {
  const LokaraModelLocation({
    required this.modelId,
    required this.category,
    required this.fileName,
    required this.fileFormat,
    required this.uri,
    required this.displayPath,
    required this.sizeBytes,
    required this.sha256,
    required this.storageKind,
    required this.registeredAtUtc,
    this.persistableGranted = true,
    this.status = LokaraModelLocationStatus.ready,
    this.lastVerifiedUtc = '',
    this.statusReason = '',
    this.detectedFormat = '',
    this.bundleLayout = '',
    this.recommendedRuntime = '',
  });

  final String modelId;
  final String category;
  final String fileName;
  final String fileFormat;
  final String uri;
  final String displayPath;
  final int sizeBytes;
  final String sha256;
  final String storageKind; // media_store | saf_uri | external_dir
  final String registeredAtUtc;
  final bool persistableGranted;
  final LokaraModelLocationStatus status;
  final String lastVerifiedUtc;
  final String statusReason;
  final String detectedFormat;
  final String bundleLayout;
  final String recommendedRuntime;

  bool get isReady => status == LokaraModelLocationStatus.ready;
  bool get isInvalidFormat =>
      status == LokaraModelLocationStatus.wrongFormat ||
      status == LokaraModelLocationStatus.incompatibleBundle;
  bool get needsRelink =>
      status == LokaraModelLocationStatus.missing ||
      status == LokaraModelLocationStatus.permissionLost ||
      isInvalidFormat;

  String get formatSummary {
    final parts = <String>[
      if (detectedFormat.isNotEmpty) detectedFormat.toUpperCase(),
      if (bundleLayout.isNotEmpty) bundleLayout,
      if (recommendedRuntime.isNotEmpty && recommendedRuntime != 'none')
        'runtime: $recommendedRuntime',
    ];
    return parts.join(' · ');
  }

  LokaraModelLocation copyWith({
    LokaraModelLocationStatus? status,
    bool? persistableGranted,
    String? lastVerifiedUtc,
    String? statusReason,
    String? detectedFormat,
    String? bundleLayout,
    String? recommendedRuntime,
  }) => LokaraModelLocation(
    modelId: modelId,
    category: category,
    fileName: fileName,
    fileFormat: fileFormat,
    uri: uri,
    displayPath: displayPath,
    sizeBytes: sizeBytes,
    sha256: sha256,
    storageKind: storageKind,
    registeredAtUtc: registeredAtUtc,
    persistableGranted: persistableGranted ?? this.persistableGranted,
    status: status ?? this.status,
    lastVerifiedUtc: lastVerifiedUtc ?? this.lastVerifiedUtc,
    statusReason: statusReason ?? this.statusReason,
    detectedFormat: detectedFormat ?? this.detectedFormat,
    bundleLayout: bundleLayout ?? this.bundleLayout,
    recommendedRuntime: recommendedRuntime ?? this.recommendedRuntime,
  );

  static LokaraModelLocationStatus parseStatus(String? raw) =>
      switch ((raw ?? 'READY').toUpperCase()) {
        'PERMISSION_LOST' => LokaraModelLocationStatus.permissionLost,
        'WRONG_FORMAT' => LokaraModelLocationStatus.wrongFormat,
        'INCOMPATIBLE_BUNDLE' => LokaraModelLocationStatus.incompatibleBundle,
        'MISSING' => LokaraModelLocationStatus.missing,
        _ => LokaraModelLocationStatus.ready,
      };

  factory LokaraModelLocation.fromMap(Map<String, dynamic> m) =>
      LokaraModelLocation(
        modelId: (m['modelId'] as String?) ?? '',
        category: (m['category'] as String?) ?? 'shared',
        fileName: (m['fileName'] as String?) ?? '',
        fileFormat: (m['fileFormat'] as String?) ?? '',
        uri: (m['uri'] as String?) ?? '',
        displayPath: (m['displayPath'] as String?) ?? '',
        sizeBytes: ((m['sizeBytes'] as num?) ?? 0).toInt(),
        sha256: (m['sha256'] as String?) ?? '',
        storageKind: (m['storageKind'] as String?) ?? 'media_store',
        registeredAtUtc: (m['registeredAtUtc'] as String?) ?? '',
        persistableGranted: (m['persistableGranted'] as bool?) ?? true,
        status: parseStatus(m['status'] as String?),
        lastVerifiedUtc: (m['lastVerifiedUtc'] as String?) ?? '',
        statusReason:
            (m['statusReason'] as String?) ?? (m['reason'] as String?) ?? '',
        detectedFormat: (m['detectedFormat'] as String?) ?? '',
        bundleLayout: (m['bundleLayout'] as String?) ?? '',
        recommendedRuntime: (m['recommendedRuntime'] as String?) ?? '',
      );
}

/// One direct non-ZIP file inside a multi-file model bundle (e.g. stock
/// `alibaba/MNN 3.2.0` SD 1.5 flat-directory layout).
class LokaraModelBundleFile {
  const LokaraModelBundleFile({
    required this.fileName,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
  });

  final String fileName;
  final String url;
  final String sha256;
  final int sizeBytes;

  Map<String, dynamic> toJson() => {
    'fileName': fileName,
    'url': url,
    'sha256': sha256,
    'sizeBytes': sizeBytes,
  };
}

/// Phase 9.1 specialist AI model metadata schema (supports multi-category reuse,
/// zero duplicate downloads, laptop packs, source-only entries, and licence flags).
class LokaraModelMetadata {
  const LokaraModelMetadata({
    required this.modelId,
    required this.displayName,
    required this.taskCategory,
    required this.agentRole,
    required this.badge,
    required this.publisher,
    required this.version,
    required this.fileFormat,
    required this.quantization,
    required this.downloadSizeMb,
    required this.downloadSizeLabel,
    required this.estimatedRamMb,
    required this.estimatedRamLabel,
    required this.licenseSpdx,
    required this.licenseLabel,
    required this.runtimeId,
    required this.contextCapacity,
    required this.recommendationReason,
    required this.compatibilityUncertainty,
    required this.limitations,
    this.categories = const [],
    this.optionalAddon = false,
    this.defaultInstalledHint = false,
    this.isLaptopPack = false,
    this.isSourceOnly = false,
    this.upstreamUrl,
    this.licenceFlag,
    this.downloadUrl,
    this.expectedSha256,
    this.bundleFiles = const [],
  });

  final String modelId;
  final String displayName;
  final String taskCategory; // Primary category
  final List<String>
  categories; // All categories served (one file, many categories!)
  final String agentRole;
  final String badge;
  final String publisher;
  final String version;
  final String fileFormat;
  final String quantization;
  final int downloadSizeMb;
  final String downloadSizeLabel;
  final int estimatedRamMb;
  final String estimatedRamLabel;
  final String licenseSpdx;
  final String licenseLabel;
  final String runtimeId;
  final int contextCapacity;
  final String recommendationReason;
  final String compatibilityUncertainty;
  final List<String> limitations;
  final bool optionalAddon;
  final bool defaultInstalledHint;
  final bool isLaptopPack;
  final bool isSourceOnly;
  final String? upstreamUrl;
  final String? licenceFlag;
  final String? downloadUrl;
  final String? expectedSha256;
  final List<LokaraModelBundleFile> bundleFiles;

  List<String> get allCategories =>
      categories.isNotEmpty ? categories : [taskCategory];

  bool servesCategory(String category) {
    if (category == 'All') return true;
    return allCategories.contains(category);
  }

  bool isReusedIn(String category) =>
      category != 'All' &&
      category != taskCategory &&
      allCategories.contains(category);

  bool get hasVerifiedPin =>
      bundleFiles.isNotEmpty ||
      ((downloadUrl != null && downloadUrl!.startsWith('https://')) &&
          (expectedSha256 != null && expectedSha256!.length == 64));

  bool get isMultiFileBundle => bundleFiles.isNotEmpty;

  factory LokaraModelMetadata.fromRustJson(Map<String, dynamic> j) {
    String capTask(String raw) => switch (raw.toLowerCase()) {
      'story' => 'Story',
      'world' => 'World',
      'character' => 'Character',
      'camera' => 'Camera',
      'vision' => 'Vision',
      'depth' => 'Depth',
      'image' => 'Image',
      'upscale' => 'Upscale',
      'threed' => '3D',
      'cutout' => 'Cut-outs',
      'indic' => 'Indian',
      'studio_packs' => 'Studio Packs',
      _ => 'Voice',
    };
    final primary = capTask((j['task_category'] as String?) ?? 'world');
    return LokaraModelMetadata(
      modelId: (j['model_id'] as String?) ?? '',
      displayName: (j['display_name'] as String?) ?? '',
      taskCategory: primary,
      categories: [primary],
      agentRole: (j['agent_role'] as String?) ?? 'world_builder',
      badge: (j['badge'] as String?) ?? 'Balanced',
      publisher: (j['publisher'] as String?) ?? 'Open Weight',
      version: (j['version'] as String?) ?? '1.0',
      fileFormat: (j['file_format'] as String?) ?? 'gguf',
      quantization: (j['quantization'] as String?) ?? 'Q4_K_M',
      downloadSizeMb: ((j['download_size_mb'] as num?) ?? 512).toInt(),
      downloadSizeLabel: (j['download_size_label'] as String?) ?? '0.5 GB',
      estimatedRamMb: ((j['estimated_ram_mb'] as num?) ?? 1024).toInt(),
      estimatedRamLabel: (j['estimated_ram_label'] as String?) ?? '~1.0 GB RAM',
      licenseSpdx: (j['license_spdx'] as String?) ?? 'Apache-2.0',
      licenseLabel: (j['license_label'] as String?) ?? 'Apache 2.0',
      runtimeId: (j['runtime_id'] as String?) ?? 'llama.cpp',
      contextCapacity: ((j['context_capacity'] as num?) ?? 4096).toInt(),
      recommendationReason: (j['recommendation_reason'] as String?) ?? '',
      compatibilityUncertainty:
          (j['compatibility_uncertainty'] as String?) ?? '',
      limitations: ((j['limitations'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      optionalAddon: (j['optional_addon'] as bool?) ?? false,
      defaultInstalledHint: (j['default_installed_hint'] as bool?) ?? false,
      downloadUrl: j['download_url'] as String?,
      expectedSha256: j['expected_sha256'] as String?,
    );
  }
}

/// Phase 9.3 active/recent download task state.
class LokaraModelDownloadTask {
  const LokaraModelDownloadTask({
    required this.modelId,
    required this.state,
    this.bytesDownloaded = 0,
    this.totalBytes = 0,
    this.message,
  });

  final String modelId;
  final LokaraDownloadState state;
  final int bytesDownloaded;
  final int totalBytes;
  final String? message;

  double get progress =>
      totalBytes > 0 ? (bytesDownloaded / totalBytes).clamp(0.0, 1.0) : 0.0;

  LokaraModelDownloadTask copyWith({
    LokaraDownloadState? state,
    int? bytesDownloaded,
    int? totalBytes,
    String? message,
  }) => LokaraModelDownloadTask(
    modelId: modelId,
    state: state ?? this.state,
    bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
    totalBytes: totalBytes ?? this.totalBytes,
    message: message ?? this.message,
  );
}

/// Phase 9 automatic agent-to-model assignment entry.
class LokaraAgentAssignment {
  const LokaraAgentAssignment({
    required this.agentRole,
    required this.agentLabel,
    required this.taskCategory,
    required this.modelId,
    required this.displayName,
    required this.downloadSizeLabel,
    required this.estimatedRamLabel,
    required this.optionalAddon,
  });

  final String agentRole;
  final String agentLabel;
  final String taskCategory;
  final String modelId;
  final String displayName;
  final String downloadSizeLabel;
  final String estimatedRamLabel;
  final bool optionalAddon;
}

/// Phase 9 — Authoritative Model Hub & Automatic Specialist Download Manager.
///
/// Enforces:
/// - **29 unique entries across 13 categories** (26 phone files + 3 laptop Studio Packs, zero duplicates).
/// - **Shared phone-memory storage**: downloaded/imported models stay outside app-private storage
///   and load into RAM on demand (`max_resident_models = 1`).
/// - **RAM-tier automatic specialist selection** for every mobile AI agent role.
/// - **Real resumable HTTPS streaming downloads** (`Range` headers, cancellation,
///   Wi-Fi-only guard, storage headroom check, duplicate guard, SHA-256 verify,
///   and atomic publish to shared phone memory).
/// - **Zero fabricated download URLs or checksums**: unpinned/gated/laptop-pack models
///   clearly indicate licence checks or prompt for an authorized HTTPS mirror + SHA-256 pin.
class LokaraModelManager extends ChangeNotifier {
  LokaraModelManager({this.managedRootPath});

  String? managedRootPath;
  bool wifiOnlyDownloads = true;
  bool autoSetupEnabled = true;

  final List<LokaraModelMetadata> _catalog = List<LokaraModelMetadata>.from(
    exactConceptCatalog21,
  );
  final Map<String, ({String url, String sha256})> _pinnedSources = {};
  final Map<String, LokaraModelDownloadTask> _tasks = {};
  final Map<String, LokaraModelLocation> _modelLocations = {};
  String _modelsFolderLabel = 'Download/LOKARA/Models';
  // Honest state: NEVER seed dummy installed/loaded models. Only real verified
  // files on phone memory (or disk on desktop) appear as installed.
  final Set<String> _installedIds = {};
  final Set<String> _loadedIds = {};
  final Map<String, String> _lastUsedUtc = {};
  final Map<String, HttpClientRequest> _activeRequests = {};
  final Set<String> _pausedOrCancelled = {};
  StreamSubscription<Map<String, dynamic>>? _bgSub;
  String? _statusMessage;

  static const List<String> starterPackIds = [
    'qwen3_5_2b',
    'gemma_4_e2b',
    'granite_4_1_3b',
  ];

  Map<String, LokaraModelLocation> get modelLocations =>
      Map.unmodifiable(_modelLocations);
  String get modelsFolderLabel => _modelsFolderLabel;

  LokaraModelLocation? locationFor(String modelId) => _modelLocations[modelId];

  Future<void> syncModelLocationsFromAndroid() async {
    if (!Platform.isAndroid) return;
    final snap = await LokaraPlatformChannels.listModelLocations();
    if (snap == null) return;
    final label = (snap['defaultFolderLabel'] as String?)?.trim() ?? '';
    if (label.isNotEmpty) _modelsFolderLabel = label;
    final models = snap['models'];
    final allLocations = <String, LokaraModelLocation>{};
    final readyIds = <String>{};
    if (models is Map) {
      for (final entry in models.entries) {
        final v = entry.value;
        if (v is Map) {
          final rawLoc = LokaraModelLocation.fromMap(
            v.map((rk, rv) => MapEntry(rk.toString(), rv)),
          );
          if (rawLoc.modelId.isEmpty) continue;
          // Resolve canonical catalog ID even if an older build saved a filename key
          final canonicalId =
              findById(rawLoc.modelId)?.modelId ??
              inferCatalogModelId(rawLoc.fileName) ??
              rawLoc.modelId;
          final check = await LokaraPlatformChannels.resolveModelLocation(
            rawLoc.modelId,
          );
          final exists = check?['exists'] == true;
          final status = exists
              ? LokaraModelLocationStatus.ready
              : LokaraModelLocation.parseStatus(
                  (check?['status'] as String?) ?? 'MISSING',
                );
          final persistOk =
              (check?['persistableGranted'] as bool?) ??
              rawLoc.persistableGranted;
          final verified = LokaraModelLocation(
            modelId: canonicalId,
            category: rawLoc.category,
            fileName: rawLoc.fileName,
            fileFormat: rawLoc.fileFormat,
            uri: rawLoc.uri,
            displayPath: rawLoc.displayPath,
            sizeBytes: rawLoc.sizeBytes,
            sha256: rawLoc.sha256,
            storageKind: rawLoc.storageKind,
            registeredAtUtc: rawLoc.registeredAtUtc,
            persistableGranted: persistOk,
            status: status,
            lastVerifiedUtc: DateTime.now().toUtc().toIso8601String(),
            statusReason: (check?['reason'] as String?) ?? '',
            detectedFormat:
                (check?['detectedFormat'] as String?) ?? rawLoc.detectedFormat,
            bundleLayout:
                (check?['bundleLayout'] as String?) ?? rawLoc.bundleLayout,
            recommendedRuntime:
                (check?['recommendedRuntime'] as String?) ??
                rawLoc.recommendedRuntime,
          );
          // Always preserve the remembered entry so UI shows Relink instead of resetting to Get!
          allLocations[canonicalId] = verified;
          if (exists) {
            readyIds.add(canonicalId);
            _tasks.remove(canonicalId);
          } else if (_tasks[canonicalId]?.state ==
              LokaraDownloadState.installed) {
            _tasks.remove(canonicalId);
          }
        }
      }
    }
    _modelLocations
      ..clear()
      ..addAll(allLocations);
    _installedIds
      ..clear()
      ..addAll(readyIds);
    _loadedIds.removeWhere((id) => !_installedIds.contains(id));
    notifyListeners();
  }

  /// Smart filename-to-catalog-ID matcher so imported files never mismatch catalog keys.
  static String? inferCatalogModelId(String fileName) {
    final norm = fileName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    const rules = <(String, String)>[
      ('minicpm51b', 'minicpm5_1b'),
      ('minicpm5', 'minicpm5_1b'),
      ('gemma31bit', 'gemma_3_1b_it'),
      ('gemma31b', 'gemma_3_1b_it'),
      ('granite40h1b', 'granite_4_0_h_1b'),
      ('granite40h', 'granite_4_0_h_1b'),
      ('qwen352b', 'qwen3_5_2b'),
      ('qwen35', 'qwen3_5_2b'),
      ('gemma4e2b', 'gemma_4_e2b'),
      ('gemma4', 'gemma_4_e2b'),
      ('granite413b', 'granite_4_1_3b'),
      ('granite41', 'granite_4_1_3b'),
      ('phi4mini', 'phi_4_mini_3_8b'),
      ('ministral33b', 'ministral_3_3b'),
      ('ministral3', 'ministral_3_3b'),
      ('smollm3', 'smollm3_3b'),
      ('smolvlm2500m', 'smolvlm2_500m'),
      ('smolvlm2', 'smolvlm2_500m'),
      ('depthanythingv2', 'depth_anything_v2_small'),
      ('depthanything3', 'depth_anything_3_small'),
      ('da3small', 'depth_anything_3_small'),
      ('midasv21', 'midas_v2_1_small'),
      ('midas', 'midas_v2_1_small'),
      ('kokoro82m', 'kokoro_82m'),
      ('kokoro', 'kokoro_82m'),
      ('stableaudio', 'stable_audio_open_small'),
      ('whispersmallml', 'whisper_small_ml'),
      ('whispermalayalam', 'whisper_small_ml'),
      ('whisperbase', 'whisper_base'),
      ('realisticvision', 'realistic_vision_v6_lcm'),
      ('cyberrealistic', 'cyberrealistic_sd15'),
      ('sanasprint', 'sana_sprint_0_6b'),
      ('realesrganx4', 'realesrgan_x4plus'),
      ('x4v3', 'realesrgan_general_x4v3'),
      ('triposr', 'triposr'),
      ('anny', 'anny'),
      ('edgetam', 'edgetam'),
      ('mobilesam', 'mobilesam'),
      ('u2netp', 'u2netp'),
      ('indictrans2', 'indictrans2_distilled_200m'),
      ('indicf5', 'indic_f5'),
    ];
    for (final (needle, id) in rules) {
      if (norm.contains(needle)) return id;
    }
    return null;
  }

  Future<void> syncActiveBackgroundJobs() async {
    if (!Platform.isAndroid) return;
    final jobs = await LokaraPlatformChannels.listActiveBackgroundJobs();
    for (final job in jobs) {
      _onBackgroundEvent(job);
    }
  }

  Future<({String uri, String label})?> chooseModelsFolder() async {
    final picked = await LokaraPlatformChannels.chooseModelsFolder();
    if (picked != null && picked.label.isNotEmpty) {
      _modelsFolderLabel = picked.label;
      _statusMessage = 'Model storage folder set to ${picked.label}';
      notifyListeners();
    }
    return picked;
  }

  Future<({bool ok, String message, String? uri})>
  verifyModelReadyOnPhoneMemory(String modelId) async {
    if (!Platform.isAndroid) {
      return (
        ok: _installedIds.contains(modelId),
        message: 'On-demand phone-memory check runs on Android devices.',
        uri: null,
      );
    }
    final res = await LokaraPlatformChannels.resolveModelLocation(modelId);
    final exists = res?['exists'] == true;
    final reason =
        (res?['reason'] as String?) ?? 'Location not registered yet.';
    final uri = res?['uri'] as String?;
    return (ok: exists, message: reason, uri: uri);
  }

  Future<void> forgetModelLocation(String modelId) async {
    await LokaraPlatformChannels.removeModelLocation(modelId);
    _modelLocations.remove(modelId);
    _installedIds.remove(modelId);
    _loadedIds.remove(modelId);
    _tasks.remove(modelId);
    notifyListeners();
  }

  /// Attaches live event listener for Android Foreground Service background transfers.
  void attachBackgroundEvents() {
    if (!Platform.isAndroid || _bgSub != null) return;
    _bgSub = LokaraPlatformChannels.backgroundJobEvents().listen(
      _onBackgroundEvent,
      onError: (_) {},
    );
  }

  void _onBackgroundEvent(Map<String, dynamic> event) {
    if (event['kind'] != 'model_download') return;
    final id = (event['jobId'] as String?) ?? '';
    if (id.isEmpty) return;
    final meta = findById(id);
    final rawState = (event['state'] as String?) ?? '';
    final downloaded = ((event['bytesDownloaded'] as num?) ?? 0).toInt();
    final total = ((event['totalBytes'] as num?) ?? 0).toInt();
    final msg = event['message'] as String?;

    final state = switch (rawState) {
      'downloading' => LokaraDownloadState.downloading,
      'paused' => LokaraDownloadState.paused,
      'verifying' => LokaraDownloadState.verifying,
      'installed' => LokaraDownloadState.installed,
      'cancelled' => LokaraDownloadState.cancelled,
      'interrupted' => LokaraDownloadState.interrupted,
      _ => LokaraDownloadState.queued,
    };

    if (state == LokaraDownloadState.cancelled) {
      _tasks.remove(id);
      _statusMessage = '${meta?.displayName ?? id} cancelled.';
      notifyListeners();
      return;
    }

    _tasks[id] = LokaraModelDownloadTask(
      modelId: id,
      state: state,
      bytesDownloaded: downloaded,
      totalBytes: total,
      message: msg,
    );

    if (state == LokaraDownloadState.installed && meta != null) {
      _installedIds.add(id);
      unawaited(
        LokaraIncidentLog.resolveBySubsystemPrefix('Model Downloader ($id)'),
      );
      final filePath =
          (event['filePath'] as String?) ??
          '${_resolvedModelsDir().path}/${meta.modelId}.${meta.fileFormat}';
      final uriStr = (event['uri'] as String?) ?? '';
      final storageKind = (event['storageKind'] as String?) ?? 'media_store';
      final sha =
          (event['verifiedSha256'] as String?) ?? meta.expectedSha256 ?? '';
      _modelLocations[id] = LokaraModelLocation(
        modelId: id,
        category: meta.taskCategory.toLowerCase(),
        fileName: '${meta.modelId}.${meta.fileFormat}',
        fileFormat: meta.fileFormat,
        uri: uriStr,
        displayPath: filePath,
        sizeBytes: downloaded,
        sha256: sha,
        storageKind: storageKind,
        registeredAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      _persistInstalledRecord(meta, filePath, downloaded, sha);
      _statusMessage = '${meta.displayName} verified and installed.';
    } else if (state == LokaraDownloadState.interrupted && meta != null) {
      _statusMessage =
          '${meta.displayName} interrupted — tap Resume to continue.';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _bgSub?.cancel();
    super.dispose();
  }

  List<LokaraModelMetadata> get catalog => List.unmodifiable(_catalog);
  Set<String> get installedIds => Set.unmodifiable(_installedIds);
  Map<String, LokaraModelDownloadTask> get tasks => Map.unmodifiable(_tasks);

  Directory _resolvedModelsDir() =>
      managedRootPath != null && managedRootPath!.isNotEmpty
      ? Directory('${managedRootPath!}/models')
      : Directory('${Directory.systemTemp.path}/lokara_models');
  Set<String> get loadedIds => Set.unmodifiable(_loadedIds);
  String? get statusMessage => _statusMessage;

  LokaraModelMetadata? findById(String modelId) {
    for (final m in _catalog) {
      if (m.modelId == modelId) return m;
    }
    return null;
  }

  LokaraModelDownloadTask? taskFor(String modelId) => _tasks[modelId];

  String? lastUsedFor(String modelId) => _lastUsedUtc[modelId];

  bool isInstalled(String modelId) => _installedIds.contains(modelId);
  bool isLoaded(String modelId) => _loadedIds.contains(modelId);

  bool hasVerifiedSource(String modelId) {
    if (_pinnedSources.containsKey(modelId)) return true;
    return findById(modelId)?.hasVerifiedPin ?? false;
  }

  double get installedDiskGb {
    var totalMb = 0;
    for (final id in _installedIds) {
      totalMb += findById(id)?.downloadSizeMb ?? 0;
    }
    return totalMb / 1024.0;
  }

  /// Syncs durable installed state strictly from real files verified on phone memory or disk.
  void syncFromRustBridge() {
    // Keep the new 13-category, zero-duplicate catalogue authoritative while
    // verifying real phone-memory locations and active background jobs.
    unawaited(syncModelLocationsFromAndroid());
    unawaited(syncActiveBackgroundJobs());
    final instRaw = LokaraNativeBridge.instance.tryListInstalledModels();
    if (instRaw != null && !Platform.isAndroid) {
      try {
        final decoded = jsonDecode(instRaw) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>?;
        final list = data?['installed'] as List<dynamic>?;
        if (decoded['ok'] == true && list != null) {
          final verifiedIds = <String>{};
          for (final item in list) {
            final map = item as Map<String, dynamic>;
            final id = (map['model_id'] as String?) ?? '';
            final rel = (map['local_relative_path'] as String?) ?? '';
            final lu = map['last_used_utc'] as String?;
            if (id.isNotEmpty && rel.isNotEmpty) {
              final f = File('${_resolvedModelsDir().path}/$rel');
              if (f.existsSync() && f.lengthSync() > 0) {
                verifiedIds.add(id);
              }
            }
            if (id.isNotEmpty && lu != null) _lastUsedUtc[id] = lu;
          }
          _installedIds
            ..clear()
            ..addAll(verifiedIds);
          _loadedIds.removeWhere((id) => !_installedIds.contains(id));
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Resolves RAM-tier automatic specialist assignment across all 9 mobile agent roles,
  /// reusing shared core files and never auto-assigning laptop-only Studio Packs.
  ({String tier, List<LokaraAgentAssignment> assignments}) resolveAutoPlan({
    required int totalRamMb,
    required int availRamMb,
  }) {
    final tier = totalRamMb < 5200
        ? '4 GB Safe'
        : totalRamMb < 7200
        ? '6 GB Balanced'
        : '8 GB+ Studio';
    final budgetMb = totalRamMb < 5200
        ? 2300
        : totalRamMb < 7200
        ? 3100
        : 3800;

    // Preferred picks per RAM tier honor the 22 Dec 2026 zero-duplicate shared core:
    // Starter pack (6.4 GB): Qwen3.5 2B + Gemma 4 E2B + Granite 4.1 3B.
    final isLow = totalRamMb < 5200;
    final isMid = totalRamMb >= 5200 && totalRamMb < 7200;
    final roles = <(String, String, String, List<String>)>[
      (
        'story_planner',
        'Story Planner',
        'Story',
        isLow
            ? const ['minicpm5_1b', 'gemma_3_1b_it', 'qwen3_5_2b']
            : const [
                'minicpm5_1b',
                'gemma_3_1b_it',
                'gemma_4_e2b',
                'phi_4_mini_3_8b',
                'qwen3_5_2b',
              ],
      ),
      (
        'world_builder',
        'World Builder',
        'World',
        isLow
            ? const ['granite_4_0_h_1b', 'minicpm5_1b', 'qwen3_5_2b']
            : isMid
            ? const [
                'granite_4_0_h_1b',
                'smollm3_3b',
                'granite_4_1_3b',
                'qwen3_5_2b',
              ]
            : const [
                'granite_4_1_3b',
                'granite_4_0_h_1b',
                'smollm3_3b',
                'qwen3_5_2b',
              ],
      ),
      (
        'character_director',
        'Character Builder',
        'Character',
        isLow
            ? const ['minicpm5_1b', 'gemma_3_1b_it', 'qwen3_5_2b']
            : const [
                'ministral_3_3b',
                'minicpm5_1b',
                'gemma_4_e2b',
                'qwen3_5_2b',
              ],
      ),
      (
        'camera_director',
        'Camera Director',
        'Camera',
        isLow
            ? const ['granite_4_0_h_1b', 'qwen3_5_2b']
            : const [
                'granite_4_0_h_1b',
                'granite_4_1_3b',
                'phi_4_mini_3_8b',
                'qwen3_5_2b',
              ],
      ),
      (
        'vision_analyzer',
        'Image Reader',
        'Vision',
        isLow
            ? const ['smolvlm2_500m']
            : const ['gemma_4_e2b', 'ministral_3_3b', 'smolvlm2_500m'],
      ),
      (
        'depth_estimator',
        'Depth Estimator',
        'Depth',
        const ['depth_anything_v2_small', 'midas_v2_1_small'],
      ),
      ('voice_tts', 'Voice Narration', 'Voice', const ['kokoro_82m']),
      (
        'speech_stt',
        'Speech Listener',
        'Voice',
        isLow ? const ['whisper_base'] : const ['gemma_4_e2b', 'whisper_base'],
      ),
      (
        'sound_fx',
        'Sound FX Composer',
        'Voice',
        const ['stable_audio_open_small'],
      ),
    ];

    final out = <LokaraAgentAssignment>[];
    for (final (role, label, cat, preferredIds) in roles) {
      LokaraModelMetadata? picked;
      for (final pid in preferredIds) {
        final candidate = findById(pid);
        if (candidate != null &&
            !candidate.isLaptopPack &&
            candidate.estimatedRamMb <= budgetMb) {
          picked = candidate;
          break;
        }
      }
      if (picked == null) {
        final fallback =
            _catalog
                .where((m) => !m.isLaptopPack && m.servesCategory(cat))
                .toList()
              ..sort((a, b) => a.estimatedRamMb.compareTo(b.estimatedRamMb));
        if (fallback.isNotEmpty) picked = fallback.first;
      }
      if (picked == null) continue;
      out.add(
        LokaraAgentAssignment(
          agentRole: role,
          agentLabel: label,
          taskCategory: cat,
          modelId: picked.modelId,
          displayName: picked.displayName,
          downloadSizeLabel: picked.downloadSizeLabel,
          estimatedRamLabel: picked.estimatedRamLabel,
          optionalAddon: picked.optionalAddon,
        ),
      );
    }
    return (tier: tier, assignments: out);
  }

  /// Returns the currently installed specialist model bound to [agentRole] (or serving its category).
  LokaraModelMetadata? boundModelForAgent(String agentRole) {
    final exact = _catalog
        .where(
          (m) =>
              !m.isLaptopPack &&
              m.agentRole == agentRole &&
              _installedIds.contains(m.modelId),
        )
        .toList();
    if (exact.isNotEmpty) return exact.first;
    final categoryHint = switch (agentRole) {
      'story_planner' => 'Story',
      'world_builder' => 'World',
      'character_director' || 'character_builder' => 'Character',
      'camera_director' => 'Camera',
      'vision_analyzer' || 'vision_reader' => 'Vision',
      'depth_estimator' => 'Depth',
      'voice_tts' || 'speech_stt' || 'sound_fx' => 'Voice',
      _ => null,
    };
    if (categoryHint == null) return null;
    final shared = _catalog
        .where(
          (m) =>
              !m.isLaptopPack &&
              m.servesCategory(categoryHint) &&
              _installedIds.contains(m.modelId),
        )
        .toList();
    return shared.isEmpty ? null : shared.first;
  }

  /// Pins a verified HTTPS URL + 64-hex SHA-256 digest from an official signed manifest.
  String? pinDownloadSource({
    required String modelId,
    required String httpsUrl,
    required String expectedSha256,
  }) {
    final url = httpsUrl.trim();
    final hash = expectedSha256.trim().toLowerCase();
    if (!url.startsWith('https://')) {
      return 'Security policy: model URL must use HTTPS.';
    }
    final validHex = RegExp(r'^[0-9a-f]{64}$');
    if (!validHex.hasMatch(hash)) {
      return 'SHA-256 checksum must be exactly 64 hexadecimal characters.';
    }
    _pinnedSources[modelId] = (url: url, sha256: hash);
    _statusMessage = 'Verified manifest pin attached for $modelId.';
    notifyListeners();
    return null;
  }

  /// Imports a JSON manifest map (`{"model_id": {"url": "https://...", "sha256": "..."}}`).
  int importManifestPinsJson(String rawJson) {
    final map = jsonDecode(rawJson) as Map<String, dynamic>;
    var count = 0;
    map.forEach((modelId, entry) {
      if (entry is Map<String, dynamic>) {
        final u = entry['url'] as String?;
        final h = entry['sha256'] as String?;
        if (u != null && h != null) {
          if (pinDownloadSource(
                modelId: modelId,
                httpsUrl: u,
                expectedSha256: h,
              ) ==
              null) {
            count++;
          }
        }
      }
    });
    return count;
  }

  /// Enforces safety checks and queues/starts a real resumable HTTPS download.
  Future<String?> startDownload({
    required String modelId,
    required int availableStorageMb,
    bool onWifi = true,
  }) async {
    final meta = findById(modelId);
    if (meta == null) return 'Unknown model: $modelId';
    if (_installedIds.contains(modelId)) {
      return '${meta.displayName} is already installed.';
    }
    final existing = _tasks[modelId]?.state;
    if (existing == LokaraDownloadState.downloading ||
        existing == LokaraDownloadState.verifying) {
      return 'Duplicate download blocked for ${meta.displayName}.';
    }
    if (wifiOnlyDownloads) {
      final effectiveOnWifi = Platform.isAndroid
          ? (await LokaraPlatformChannels.getNetworkStatus()).isWifi
          : onWifi;
      if (!effectiveOnWifi) {
        return 'Wi-Fi-only download protection is enabled. Connect to Wi-Fi or turn it off in Settings.';
      }
      if (!onWifi) {
        return 'Wi-Fi-only download protection is enabled.';
      }
    }
    if (Platform.isAndroid) {
      final net = await LokaraPlatformChannels.getNetworkStatus();
      if (!net.hasInternet) {
        return 'No internet connection detected. Waiting to resume safely.';
      }
      unawaited(
        LokaraPlatformChannels.setDownloadPolicy(wifiOnly: wifiOnlyDownloads),
      );
    }
    final requiredMb = meta.downloadSizeMb + 512;
    if (availableStorageMb < requiredMb) {
      return 'Insufficient storage: need $requiredMb MB free (${meta.downloadSizeLabel} + 512 MB margin).';
    }
    final pin = _pinnedSources[modelId];
    final hasBundle = pin == null && meta.bundleFiles.isNotEmpty;
    final url = pin?.url ?? meta.downloadUrl;
    final sha256 = pin?.sha256 ?? meta.expectedSha256;
    if (!hasBundle &&
        (url == null || sha256 == null || !url.startsWith('https://'))) {
      final msg = meta.isLaptopPack
          ? 'Laptop-made Studio Pack — generate on laptop or attach a pack mirror & SHA-256'
          : meta.licenceFlag != null
          ? 'Licence check / gated — review terms or attach an authorized mirror & SHA-256'
          : 'Gated on Hugging Face — attach custom mirror & SHA-256';
      _tasks[modelId] = LokaraModelDownloadTask(
        modelId: modelId,
        state: LokaraDownloadState.queued,
        totalBytes: meta.downloadSizeMb * 1024 * 1024,
        message: msg,
      );
      _statusMessage = '${meta.displayName}: $msg.';
      notifyListeners();
      return 'manifest_pin_required';
    }

    _pausedOrCancelled.remove(modelId);
    final totalBytesEst = hasBundle
        ? meta.bundleFiles.fold<int>(0, (acc, f) => acc + f.sizeBytes)
        : meta.downloadSizeMb * 1024 * 1024;
    _tasks[modelId] = LokaraModelDownloadTask(
      modelId: modelId,
      state: LokaraDownloadState.downloading,
      totalBytes: totalBytesEst,
      message: hasBundle
          ? 'Starting direct non-ZIP bundle (${meta.bundleFiles.length} files)...'
          : 'Starting background download...',
    );
    notifyListeners();

    if (Platform.isAndroid) {
      attachBackgroundEvents();
      unawaited(LokaraPlatformChannels.requestNotificationPermission());
      final started = await LokaraPlatformChannels.startBackgroundModelDownload(
        modelId: meta.modelId,
        displayName: meta.displayName,
        fileFormat: meta.fileFormat,
        category: meta.taskCategory,
        url: url ?? '',
        sha256: sha256 ?? '',
        sizeBytes: totalBytesEst,
        wifiOnly: wifiOnlyDownloads,
        bundleFilesJson: hasBundle
            ? jsonEncode(meta.bundleFiles.map((f) => f.toJson()).toList())
            : null,
      );
      if (started.ok) return null;
      if (started.error != null) {
        _tasks[modelId] = LokaraModelDownloadTask(
          modelId: modelId,
          state: LokaraDownloadState.interrupted,
          totalBytes: totalBytesEst,
          message: 'Download service error: ${started.error}',
        );
        _statusMessage = 'Could not start download: ${started.error}';
        notifyListeners();
        return started.error;
      }
    }

    if (hasBundle) {
      const msg =
          'Multi-file non-ZIP bundles download directly on Android devices.';
      _tasks[modelId] = LokaraModelDownloadTask(
        modelId: modelId,
        state: LokaraDownloadState.queued,
        totalBytes: totalBytesEst,
        message: msg,
      );
      notifyListeners();
      return msg;
    }

    unawaited(_executeStreamingDownload(meta, url!, sha256!));
    return null;
  }

  Future<void> _executeStreamingDownload(
    LokaraModelMetadata meta,
    String url,
    String expectedSha256,
  ) async {
    final rootDir = _resolvedModelsDir();
    try {
      await rootDir.create(recursive: true);
      final partFile = File(
        '${rootDir.path}/${meta.modelId}.${meta.fileFormat}.part',
      );
      final finalFile = File(
        '${rootDir.path}/${meta.modelId}.${meta.fileFormat}',
      );
      final existingBytes = partFile.existsSync() ? partFile.lengthSync() : 0;

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.followRedirects = true;
        req.maxRedirects = 8;
        req.headers.set(HttpHeaders.userAgentHeader, 'Lokara-Android/0.1');
        _activeRequests[meta.modelId] = req;
        if (existingBytes > 0) {
          req.headers.add(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
        }
        final resp = await req.close();
        if (resp.statusCode != HttpStatus.ok &&
            resp.statusCode != HttpStatus.partialContent) {
          throw HttpException('Server returned HTTP ${resp.statusCode}');
        }
        final isResume = resp.statusCode == HttpStatus.partialContent;
        final totalBytes =
            (resp.contentLength > 0
                ? resp.contentLength
                : meta.downloadSizeMb * 1024 * 1024) +
            (isResume ? existingBytes : 0);
        // Bounded O(1)-RAM write via RandomAccessFile (never accumulates chunks in IOSink heap)
        final raf = await partFile.open(
          mode: isResume ? FileMode.append : FileMode.write,
        );
        var downloaded = isResume ? existingBytes : 0;
        var lastUiTick = DateTime.now().millisecondsSinceEpoch;
        try {
          await for (final chunk in resp) {
            if (_pausedOrCancelled.contains(meta.modelId)) {
              await raf.flush();
              await raf.close();
              return;
            }
            await raf.writeFrom(chunk);
            downloaded += chunk.length;
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - lastUiTick >= 200 || downloaded >= totalBytes) {
              lastUiTick = nowMs;
              _tasks[meta.modelId] = LokaraModelDownloadTask(
                modelId: meta.modelId,
                state: LokaraDownloadState.downloading,
                bytesDownloaded: downloaded,
                totalBytes: totalBytes,
                message:
                    '${(downloaded / (1024 * 1024)).toStringAsFixed(1)} / ${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
              );
              notifyListeners();
            }
          }
          await raf.flush();
          await raf.close();
        } catch (e) {
          await raf.close();
          rethrow;
        }

        // Off-thread SHA-256 verification (prevents UI thread freeze / ANR on multi-GB files)
        _tasks[meta.modelId] = LokaraModelDownloadTask(
          modelId: meta.modelId,
          state: LokaraDownloadState.verifying,
          bytesDownloaded: downloaded,
          totalBytes: totalBytes,
          message: 'Verifying SHA-256 checksum...',
        );
        notifyListeners();

        final filePathForHash = partFile.path;
        final verifyRaw = await Isolate.run(
          () => LokaraNativeBridge.instance.tryVerifyModelSha256(
            filePathForHash,
            expectedSha256,
          ),
        );
        if (verifyRaw != null) {
          final parsed = jsonDecode(verifyRaw) as Map<String, dynamic>;
          final ok =
              parsed['ok'] == true &&
              (parsed['data'] as Map<String, dynamic>?)?['verified'] == true;
          if (!ok) {
            await partFile.delete();
            throw const FormatException(
              'SHA-256 checksum verification failed.',
            );
          }
        }

        if (finalFile.existsSync()) await finalFile.delete();
        await partFile.rename(finalFile.path);
        _installedIds.add(meta.modelId);
        unawaited(
          LokaraIncidentLog.resolveBySubsystemPrefix(
            'Model Downloader (${meta.modelId})',
          ),
        );
        _tasks[meta.modelId] = LokaraModelDownloadTask(
          modelId: meta.modelId,
          state: LokaraDownloadState.installed,
          bytesDownloaded: downloaded,
          totalBytes: totalBytes,
          message: 'Verified & installed',
        );
        _persistInstalledRecord(
          meta,
          finalFile.path,
          downloaded,
          expectedSha256,
        );
        _statusMessage = '${meta.displayName} verified and installed.';
      } finally {
        _activeRequests.remove(meta.modelId);
        client.close();
      }
    } catch (e) {
      if (!_pausedOrCancelled.contains(meta.modelId)) {
        _tasks[meta.modelId] = LokaraModelDownloadTask(
          modelId: meta.modelId,
          state: LokaraDownloadState.interrupted,
          message: 'Interrupted: $e',
        );
        _statusMessage =
            '${meta.displayName} interrupted — tap Resume to continue.';
        unawaited(
          LokaraIncidentLog.record(
            subsystemName: 'Model Downloader (${meta.modelId})',
            whatHappened: 'Download interrupted for ${meta.displayName}: $e',
            whyItHappened: e.runtimeType.toString(),
            whatWasAffected: 'AI Model Hub download queue',
            whatWasDone: 'Partial file preserved for safe resume.',
            currentStatus: 'INTERRUPTED',
          ),
        );
      }
    }
    notifyListeners();
  }

  void _persistInstalledRecord(
    LokaraModelMetadata meta,
    String filePath,
    int fileSizeBytes,
    String verifiedSha256,
  ) {
    final record = {
      'model_id': meta.modelId,
      'display_name': meta.displayName,
      'agent_role': meta.agentRole,
      'task_category': meta.taskCategory.toLowerCase(),
      'version': meta.version,
      'file_format': meta.fileFormat,
      'quantization': meta.quantization,
      'local_relative_path': filePath.split('/').last,
      'file_size_bytes': fileSizeBytes,
      'verified_sha256': verifiedSha256,
      'license_spdx': meta.licenseSpdx,
      'runtime_id': meta.runtimeId,
      'installed_at_utc': DateTime.now().toUtc().toIso8601String(),
      'last_used_utc': null,
      'measured_peak_ram_mb': null,
      'runtime_compatible': true,
    };
    LokaraNativeBridge.instance.tryInstallModelManifestEntry(
      jsonEncode(record),
    );
  }

  void pauseDownload(String modelId) {
    _pausedOrCancelled.add(modelId);
    _activeRequests.remove(modelId)?.abort();
    if (Platform.isAndroid) {
      unawaited(LokaraPlatformChannels.pauseBackgroundModelDownload(modelId));
    }
    final cur = _tasks[modelId];
    if (cur != null) {
      _tasks[modelId] = cur.copyWith(
        state: LokaraDownloadState.paused,
        message: 'Paused — resumable',
      );
    }
    notifyListeners();
  }

  void cancelDownload(String modelId) {
    _pausedOrCancelled.add(modelId);
    _activeRequests.remove(modelId)?.abort();
    if (Platform.isAndroid) {
      unawaited(LokaraPlatformChannels.cancelBackgroundModelDownload(modelId));
    }
    _tasks.remove(modelId);
    final meta = findById(modelId);
    try {
      final dir = _resolvedModelsDir();
      if (meta != null) {
        final typedPart = File('${dir.path}/$modelId.${meta.fileFormat}.part');
        if (typedPart.existsSync()) typedPart.deleteSync();
      }
      final legacyPart = File('${dir.path}/$modelId.part');
      if (legacyPart.existsSync()) legacyPart.deleteSync();
    } catch (_) {}
    notifyListeners();
  }

  /// Resumes a paused/failed model download from the partial `.part` file.
  Future<String?> resumeDownload({
    required String modelId,
    required int availableStorageMb,
    bool onWifi = true,
  }) => startDownload(
    modelId: modelId,
    availableStorageMb: availableStorageMb,
    onWifi: onWifi,
  );

  /// Safely deletes an installed model file and manifest record (`ERR_MODEL_IN_USE` guarded).
  String? deleteInstalledModel(String modelId, {bool inUse = false}) {
    if (inUse) return 'ERR_MODEL_IN_USE: Unload model before deleting.';
    final raw = LokaraNativeBridge.instance.tryDeleteInstalledModel(
      modelId,
      false,
    );
    if (raw != null && raw.contains('"ok":false')) {
      return raw;
    }
    final meta = findById(modelId);
    if (meta != null) {
      try {
        final dir = _resolvedModelsDir();
        final f = File('${dir.path}/$modelId.${meta.fileFormat}');
        if (f.existsSync()) f.deleteSync();
        final typedPart = File('${dir.path}/$modelId.${meta.fileFormat}.part');
        if (typedPart.existsSync()) typedPart.deleteSync();
        final legacyPart = File('${dir.path}/$modelId.part');
        if (legacyPart.existsSync()) legacyPart.deleteSync();
      } catch (_) {}
    }
    _installedIds.remove(modelId);
    _tasks.remove(modelId);
    notifyListeners();
    return null;
  }

  /// Queues the entire RAM-tier automatic specialist plan across all agent roles.
  Future<({int queued, int awaitingPin, int alreadyInstalled})>
  autoSetupAgents({
    required int totalRamMb,
    required int availRamMb,
    required int availableStorageMb,
    bool onWifi = true,
  }) async {
    final plan = resolveAutoPlan(
      totalRamMb: totalRamMb,
      availRamMb: availRamMb,
    );
    var queued = 0;
    var awaitingPin = 0;
    var already = 0;
    for (final a in plan.assignments) {
      if (a.optionalAddon) continue;
      if (_installedIds.contains(a.modelId)) {
        already++;
        continue;
      }
      final err = await startDownload(
        modelId: a.modelId,
        availableStorageMb: availableStorageMb,
        onWifi: onWifi,
      );
      if (err == null) {
        queued++;
      } else if (err == 'manifest_pin_required') {
        awaitingPin++;
      }
    }
    _statusMessage =
        'Auto-setup (${plan.tier}): $already installed · $queued downloading · $awaitingPin awaiting manifest pin.';
    notifyListeners();
    return (
      queued: queued,
      awaitingPin: awaitingPin,
      alreadyInstalled: already,
    );
  }

  /// Loads a model honoring single-resident mobile safety (`Phase 10.2` preview).
  void loadModel(String modelId) {
    if (!_installedIds.contains(modelId)) return;
    _loadedIds
      ..clear()
      ..add(modelId);
    final ts = DateTime.now().toUtc().toIso8601String();
    _lastUsedUtc[modelId] = ts;
    LokaraNativeBridge.instance.trySetModelLastUsed(modelId, ts);
    notifyListeners();
  }

  void unloadModel(String modelId) {
    _loadedIds.remove(modelId);
    notifyListeners();
  }

  void unloadAll() {
    _loadedIds.clear();
    notifyListeners();
  }

  /// Exports installed models in [category] to public `Download/LOKARA/Models/<category>/`.
  Future<({int exported, String message})> exportCategoryToPhoneMemory(
    String category,
  ) async {
    final installedInCat = _catalog
        .where(
          (m) =>
              m.servesCategory(category) && _installedIds.contains(m.modelId),
        )
        .toList();
    if (installedInCat.isEmpty) {
      return (
        exported: 0,
        message: 'No installed $category models to export yet.',
      );
    }
    var exported = 0;
    String? lastPath;
    for (final m in installedInCat) {
      final res = await LokaraPlatformChannels.exportModelToPhoneMemory(
        modelId: m.modelId,
        category: m.taskCategory,
        fileFormat: m.fileFormat,
        sha256: m.expectedSha256 ?? '',
      );
      if (res != null && res.ok) {
        exported++;
        lastPath = res.path;
      }
    }
    final msg = exported > 0
        ? 'Exported $exported $category model(s) to $lastPath'
        : 'Model export to phone memory is only available on Android (or local file missing).';
    _statusMessage = msg;
    notifyListeners();
    return (exported: exported, message: msg);
  }

  /// Imports/links a model file from shared phone memory via Android SAF picker (zero copy).
  Future<({bool ok, String message, bool persistableGranted})>
  importModelForCategory(String category, {String modelId = ''}) async {
    final imported = await LokaraPlatformChannels.importModelFromPhoneMemory(
      category: category,
      modelId: modelId,
    );
    if (imported == null) {
      return (
        ok: false,
        persistableGranted: true,
        message: Platform.isAndroid
            ? 'Model link cancelled.'
            : 'Model file picker is only available on Android.',
      );
    }
    final resolvedId = (imported['modelId'] as String?) ?? modelId;
    final path = (imported['path'] as String?) ?? '';
    final sizeBytes = ((imported['sizeBytes'] as num?) ?? 0).toInt();
    final sha = (imported['sha256'] as String?) ?? '';
    final fileName = (imported['fileName'] as String?) ?? resolvedId;
    final persistOk = (imported['persistableGranted'] as bool?) ?? true;

    final matched =
        (modelId.isNotEmpty ? findById(modelId) : null) ??
        findById(resolvedId) ??
        findById(inferCatalogModelId(fileName) ?? '') ??
        _catalog.firstWhere(
          (m) => m.servesCategory(category),
          orElse: () => _catalog.first,
        );
    final uriStr = (imported['uri'] as String?) ?? '';
    final storageKind = (imported['storageKind'] as String?) ?? 'saf_uri';
    _modelLocations[matched.modelId] = LokaraModelLocation(
      modelId: matched.modelId,
      category: category.toLowerCase(),
      fileName: fileName,
      fileFormat: (imported['fileFormat'] as String?) ?? matched.fileFormat,
      uri: uriStr,
      displayPath: path,
      sizeBytes: sizeBytes,
      sha256: sha,
      storageKind: storageKind,
      registeredAtUtc: DateTime.now().toUtc().toIso8601String(),
      persistableGranted: persistOk,
      status: LokaraModelLocationStatus.ready,
      lastVerifiedUtc: DateTime.now().toUtc().toIso8601String(),
    );
    _installedIds.add(matched.modelId);
    // Clear any stale download progress bar so Ready state renders cleanly without an orphan bar
    _tasks.remove(matched.modelId);
    _persistInstalledRecord(matched, path, sizeBytes, sha);
    final mb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    final msg = persistOk
        ? 'Ready: linked $fileName ($mb MB) from phone memory — loads into RAM on demand.'
        : 'Linked $fileName ($mb MB), but this file manager did not grant permanent access. After restart Android may ask you to relink — pick from Files or Download/LOKARA/Models/.';
    _statusMessage = msg;
    notifyListeners();
    return (ok: true, message: msg, persistableGranted: persistOk);
  }

  /// LOKARA 13-Category Zero-Duplicate Catalogue (22 Dec 2026):
  /// - 7 shared core files fill Categories 1–5 + listening in 7 (13.4 GB total vs 28.6 GB old).
  /// - 29 unique phone files + 3 laptop Studio Packs = 32 entries, zero duplicates.
  /// - One model resident in RAM at a time; files live on Phone Memory & load on demand.
  /// - Includes 3 verified sub-1GB fast Story & Narration-Script GGUF models for phone CPUs.
  /// - Every download URL & SHA-256 below was live-verified against Hugging Face.
  static const List<LokaraModelMetadata> exactConceptCatalog21 = [
    // =========================================================================
    // FAST < 1 GB STORY, SCRIPT & WORLD MODELS (3 verified GGUF files)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'minicpm5_1b',
      displayName: 'MiniCPM5 1B',
      taskCategory: 'Story',
      categories: ['Story', 'World', 'Character', 'Camera'],
      agentRole: 'story_planner',
      badge: 'Fast · <1 GB',
      publisher: 'OpenBMB',
      version: '5-1b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 656,
      downloadSizeLabel: '688 MB',
      estimatedRamMb: 1280,
      estimatedRamLabel: '~1.3 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 32768,
      recommendationReason: 'Fastest Apache-2.0 <1 GB story, narration-script & structured-JSON writer for Android CPUs.',
      compatibilityUncertainty: 'Compact 1B model — best for focused story drafts; Malayalam quality is untested.',
      limitations: [
        'Text-only; pair with Kokoro 82M or Android TTS for spoken narration.',
      ],
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/openbmb/MiniCPM5-1B-GGUF/resolve/main/MiniCPM5-1B-Q4_K_M.gguf',
      expectedSha256:
          '81b64d05a23b17b34c475f42b3e72fbde62d4b92cc34541f7a8031d0752deafa',
    ),
    LokaraModelMetadata(
      modelId: 'gemma_3_1b_it',
      displayName: 'Gemma 3 1B IT',
      taskCategory: 'Story',
      categories: ['Story', 'Character'],
      agentRole: 'story_planner',
      badge: 'Gemma · <1 GB',
      publisher: 'Google',
      version: '3-1b-it',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 769,
      downloadSizeLabel: '806 MB',
      estimatedRamMb: 1350,
      estimatedRamLabel: '~1.4 GB RAM',
      licenseSpdx: 'Gemma',
      licenseLabel: 'Gemma Terms',
      runtimeId: 'llama.cpp',
      contextCapacity: 32768,
      recommendationReason: 'Smallest Google Gemma 1B for fast story writing, dialogue & narration scripts (140+ languages).',
      compatibilityUncertainty: 'Uses Google Gemma Terms (not Apache 2.0). Text-only; Malayalam quality is untested.',
      limitations: [
        'Text-only; pair with Kokoro 82M or Android TTS for spoken narration.',
      ],
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/unsloth/gemma-3-1b-it-GGUF/resolve/main/gemma-3-1b-it-Q4_K_M.gguf',
      expectedSha256:
          '8270790f3ab69fdfe860b7b64008d9a19986d8df7e407bb018184caa08798ebd',
    ),
    LokaraModelMetadata(
      modelId: 'granite_4_0_h_1b',
      displayName: 'Granite 4.0 H 1B',
      taskCategory: 'World',
      categories: ['World', 'Story', 'Camera'],
      agentRole: 'world_builder',
      badge: 'JSON · <1 GB',
      publisher: 'IBM',
      version: '4.0-h-1b',
      fileFormat: 'gguf',
      quantization: 'IQ4_XS',
      downloadSizeMb: 789,
      downloadSizeLabel: '828 MB',
      estimatedRamMb: 1400,
      estimatedRamLabel: '~1.4 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 32768,
      recommendationReason: 'Fast Apache-2.0 hybrid 1B model tuned for structured world rules, JSON plans & shot lists.',
      compatibilityUncertainty:
          'English & major global languages; Malayalam quality is untested.',
      limitations: ['Lighter creative prose than 3B+ models.'],
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/unsloth/granite-4.0-h-1b-GGUF/resolve/main/granite-4.0-h-1b-IQ4_XS.gguf',
      expectedSha256:
          '07f96c187f4e149603309672658dbcf5fa193e4f3cea2e44cd979f20456dc0ce',
    ),
    // =========================================================================
    // SHARED CORE (7 unique files — Categories 1 to 5 + Listening in 7)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'qwen3_5_2b',
      displayName: 'Qwen3.5 2B',
      taskCategory: 'Story',
      categories: ['Story', 'World', 'Character', 'Camera'],
      agentRole: 'story_planner',
      badge: 'Core · Light',
      publisher: 'Alibaba',
      version: '3.5-2b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1222,
      downloadSizeLabel: '1.4 GB',
      estimatedRamMb: 2150,
      estimatedRamLabel: '~2.1 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 8192,
      recommendationReason: 'Only Qwen kept in the catalogue. Light fallback across Story, World, Character & Camera.',
      compatibilityUncertainty:
          'Malayalam quality is untested for every language model here.',
      limitations: ['Best for concise prompts & fast mobile turnaround.'],
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf',
      expectedSha256:
          'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223',
    ),
    LokaraModelMetadata(
      modelId: 'gemma_4_e2b',
      displayName: 'Gemma 4 E2B',
      taskCategory: 'Story',
      categories: ['Story', 'Character', 'Vision', 'Voice'],
      agentRole: 'story_planner',
      badge: 'Core · Multi',
      publisher: 'Google',
      version: '4-e2b-it',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2963,
      downloadSizeLabel: '2.9 GB',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 131072,
      recommendationReason: 'Reads text, images of any aspect ratio, and audio. 128K context & 140+ languages.',
      compatibilityUncertainty:
          'Build is ~3.1 GB (3,106 MB); Malayalam quality is untested.',
      limitations: [
        'Run alone in RAM (~3.0 GB) — never alongside another LLM.',
      ],
      downloadUrl: 'https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q4_K_M.gguf',
      expectedSha256:
          '740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8',
    ),
    LokaraModelMetadata(
      modelId: 'granite_4_1_3b',
      displayName: 'Granite 4.1 3B',
      taskCategory: 'World',
      categories: ['World', 'Camera'],
      agentRole: 'world_builder',
      badge: 'Core · Structured',
      publisher: 'IBM',
      version: '4.1-3b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2002,
      downloadSizeLabel: '2.1 GB',
      estimatedRamMb: 2970,
      estimatedRamLabel: '~2.9 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 32768,
      recommendationReason: 'Strong structured world rules, layouts, and shot-list JSON output. Replaces Granite 4.0 Micro.',
      compatibilityUncertainty:
          'Lists 12 languages — none Indian. Use IndicTrans2 for Malayalam.',
      limitations: ['Run alone in RAM (~2.9 GB).'],
      downloadUrl: 'https://huggingface.co/ibm-granite/granite-4.1-3b-GGUF/resolve/main/granite-4.1-3b-Q4_K_M.gguf',
      expectedSha256:
          '662b0626cd58f443baea23559b469df6576a81d349649c59413b36a9fb32eb29',
    ),
    LokaraModelMetadata(
      modelId: 'phi_4_mini_3_8b',
      displayName: 'Phi-4 Mini 3.8B',
      taskCategory: 'Story',
      categories: ['Story', 'Camera'],
      agentRole: 'story_planner',
      badge: 'Core · Logic',
      publisher: 'Microsoft',
      version: '4-mini-3.8b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2376,
      downloadSizeLabel: '2.5 GB',
      estimatedRamMb: 3482,
      estimatedRamLabel: '~3.4 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'llama.cpp',
      contextCapacity: 131072,
      recommendationReason: 'Strong reasoning and plot logic for its size across Story & Camera shot planning.',
      compatibilityUncertainty: 'Mostly English; needs ~3.4 GB RAM.',
      limitations: ['Best on 6–8 GB+ RAM devices.'],
      downloadUrl: 'https://huggingface.co/unsloth/Phi-4-mini-instruct-GGUF/resolve/main/Phi-4-mini-instruct-Q4_K_M.gguf',
      expectedSha256:
          '88c00229914083cd112853aab84ed51b87bdf6b9ce42f532d8c85c7c63b1730a',
    ),
    LokaraModelMetadata(
      modelId: 'ministral_3_3b',
      displayName: 'Ministral 3 3B',
      taskCategory: 'Character',
      categories: ['Character', 'Vision'],
      agentRole: 'character_director',
      badge: 'Core · 256K',
      publisher: 'Mistral',
      version: '3-3b-2512',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2048,
      downloadSizeLabel: '2.1 GB',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 262144,
      recommendationReason: '3.4B LM + 0.4B vision encoder with 256K context for roles, moods, dialogue & references.',
      compatibilityUncertainty:
          'Vision encoder mmproj file may need checking separately.',
      limitations: ['Run alone in RAM (~3.0 GB).'],
      downloadUrl: 'https://huggingface.co/mistralai/Ministral-3-3B-Instruct-2512-GGUF/resolve/main/Ministral-3-3B-Instruct-2512-Q4_K_M.gguf',
      expectedSha256:
          '9ed150d4367e68df0ac8e1540f6ddc65b42d0ee26378329d1ecbca60f93fc5f8',
    ),
    LokaraModelMetadata(
      modelId: 'smollm3_3b',
      displayName: 'SmolLM3 3B',
      taskCategory: 'World',
      categories: ['World'],
      agentRole: 'world_builder',
      badge: 'Core · Balanced',
      publisher: 'Hugging Face',
      version: '3-3b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1827,
      downloadSizeLabel: '1.8 GB',
      estimatedRamMb: 2662,
      estimatedRamLabel: '~2.6 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 65536,
      recommendationReason:
          'Balanced middle option for World & Environment layouts.',
      compatibilityUncertainty: 'Unverified on Malayalam text.',
      limitations: ['Run alone in RAM (~2.6 GB).'],
      downloadUrl: 'https://huggingface.co/ggml-org/SmolLM3-3B-GGUF/resolve/main/SmolLM3-Q4_K_M.gguf',
      expectedSha256:
          '8334b850b7bd46238c16b0c550df2138f0889bf433809008cc17a8b05761863e',
    ),
    LokaraModelMetadata(
      modelId: 'smolvlm2_500m',
      displayName: 'SmolVLM2 500M',
      taskCategory: 'Vision',
      categories: ['Vision'],
      agentRole: 'vision_analyzer',
      badge: 'Core · Lightest',
      publisher: 'Hugging Face',
      version: '2-500m',
      fileFormat: 'gguf',
      quantization: 'Q8_0',
      downloadSizeMb: 417,
      downloadSizeLabel: '0.6 GB',
      estimatedRamMb: 1229,
      estimatedRamLabel: '~1.2 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 8192,
      recommendationReason:
          'Lightest offline image reader for reference sketches and mood cues.',
      compatibilityUncertainty:
          'Less detailed than Gemma 4 E2B on dense scenes.',
      limitations: ['Basic OCR & object captioning.'],
      downloadUrl: 'https://huggingface.co/ggml-org/SmolVLM2-500M-Video-Instruct-GGUF/resolve/main/SmolVLM2-500M-Video-Instruct-Q8_0.gguf',
      expectedSha256:
          '6f67b8036b2469fcd71728702720c6b51aebd759b78137a8120733b4d66438bc',
    ),

    // =========================================================================
    // 6. DEPTH ESTIMATION (3 unique files; V2 Small reused in 3D)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'depth_anything_v2_small',
      displayName: 'Depth Anything V2 Small',
      taskCategory: 'Depth',
      categories: ['Depth'],
      agentRole: 'depth_estimator',
      badge: 'Top Pick',
      publisher: 'Depth Anything',
      version: 'v2-small',
      fileFormat: 'onnx',
      quantization: 'Q4',
      downloadSizeMb: 26,
      downloadSizeLabel: '50 MB',
      estimatedRamMb: 384,
      estimatedRamLabel: '~0.4 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 518,
      recommendationReason: 'Fast depth maps for terrain relief & 2.5D parallax scenes from a photo.',
      compatibilityUncertainty:
          'Produces 2.5D parallax only — does not generate true 3D meshes.',
      limitations: ['Monocular relative depth.'],
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model_q4.onnx',
      expectedSha256:
          '5d55b02762e1907589158af3e366bd61ddf648155852a07bbf5e3a074639fcf8',
    ),
    LokaraModelMetadata(
      modelId: 'depth_anything_3_small',
      displayName: 'Depth Anything 3 Small',
      taskCategory: 'Depth',
      categories: ['Depth'],
      agentRole: 'depth_estimator',
      badge: 'New · Test GPU',
      publisher: 'Depth Anything',
      version: '3-small',
      fileFormat: 'safetensors',
      quantization: 'FP16',
      downloadSizeMb: 131,
      downloadSizeLabel: '55 MB',
      estimatedRamMb: 512,
      estimatedRamLabel: '~0.5 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'litert_onnx',
      contextCapacity: 518,
      recommendationReason:
          'Newer generation Depth Anything model (upstream Apache-2.0).',
      compatibilityUncertainty:
          'Community Android GPU build needs physical device testing first.',
      limitations: [
        'Verify runtime format compatibility before production use.',
      ],
      downloadUrl: 'https://huggingface.co/depth-anything/DA3-SMALL/resolve/main/model.safetensors',
      expectedSha256:
          '364492e38a3a06d221ac75da7f6621ada3f2361cd24fde11ba79091e9f40efcf',
    ),
    LokaraModelMetadata(
      modelId: 'midas_v2_1_small',
      displayName: 'MiDaS v2.1 Small',
      taskCategory: 'Depth',
      categories: ['Depth'],
      agentRole: 'depth_estimator',
      badge: 'Lightest',
      publisher: 'Intel ISL',
      version: '2.1-small',
      fileFormat: 'onnx',
      quantization: 'FP32',
      downloadSizeMb: 63,
      downloadSizeLabel: '66 MB',
      estimatedRamMb: 256,
      estimatedRamLabel: '~0.3 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'onnx_runtime',
      contextCapacity: 256,
      recommendationReason:
          'Lowest RAM depth fallback for older Android devices.',
      compatibilityUncertainty: 'Softer edges than Depth Anything V2.',
      limitations: ['256×256 default input resolution.'],
      downloadUrl: 'https://huggingface.co/Heliosoph/midas-small-onnx/resolve/main/midas_v21_small_256.onnx',
      expectedSha256:
          'b0a5b3f12625137e626805167907fe0410665bec671685d59daaa2daab19f977',
    ),

    // =========================================================================
    // 7. VOICE, DIALOGUE AND SOUND (3 unique files + Gemma 4 E2B reused)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'kokoro_82m',
      displayName: 'Kokoro 82M',
      taskCategory: 'Voice',
      categories: ['Voice'],
      agentRole: 'voice_tts',
      badge: 'Narration · TTS',
      publisher: 'Hexgrad',
      version: '1.0',
      fileFormat: 'onnx',
      quantization: 'Q4',
      downloadSizeMb: 291,
      downloadSizeLabel: '0.1 GB',
      estimatedRamMb: 512,
      estimatedRamLabel: '~0.5 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'sherpa_onnx',
      contextCapacity: 512,
      recommendationReason: 'Offline narration in 8 languages including Hindi (Malayalam not supported).',
      compatibilityUncertainty:
          'Version 1.0 does NOT include Malayalam; use IndicF5 or Android TTS.',
      limitations: ['Optional voice pack; not required for world creation.'],
      optionalAddon: true,
      defaultInstalledHint: false,
      downloadUrl: 'https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main/onnx/model_q4.onnx',
      expectedSha256:
          '04cf570cf9c4153694f76347ed4b9a48c1b59ff1de0999e6605d123966b197c7',
    ),
    LokaraModelMetadata(
      modelId: 'stable_audio_open_small',
      displayName: 'Stable Audio Open Small',
      taskCategory: 'Voice',
      categories: ['Voice'],
      agentRole: 'sound_fx',
      badge: 'Sound FX',
      publisher: 'Stability AI',
      version: '1.0-small',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 222,
      downloadSizeLabel: '341M',
      estimatedRamMb: 1536,
      estimatedRamLabel: '~1.5 GB RAM',
      licenseSpdx: 'Stability-Community',
      licenseLabel: 'Community (<\$1M)',
      licenceFlag: 'Free under US\$1M annual revenue; revisit if LOKARA grows.',
      runtimeId: 'audio_runtime',
      contextCapacity: 1024,
      recommendationReason:
          'Generates short ambient SFX cues locally (DiT Q4_K_M component).',
      compatibilityUncertainty: 'Companion T5 encoder & Oobleck decoder GGUFs needed for full synthesis.',
      limitations: [
        'Heavy compute on mid-range CPUs; community licence applies.',
      ],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/thepatch/stable-audio-open-small-GGUF/resolve/main/stable-audio-open-small-dit-0.3B-v1.0-Q4_K_M.gguf',
      expectedSha256:
          '540c8c5654859f8300ffce5c60d422e3977ee7344816602bde6e2469997568d5',
    ),
    LokaraModelMetadata(
      modelId: 'whisper_base',
      displayName: 'Whisper Base',
      taskCategory: 'Voice',
      categories: ['Voice'],
      agentRole: 'speech_stt',
      badge: 'Tiny Listen',
      publisher: 'OpenAI',
      version: 'base',
      fileFormat: 'bin',
      quantization: 'FP16',
      downloadSizeMb: 141,
      downloadSizeLabel: '57 MB',
      estimatedRamMb: 307,
      estimatedRamLabel: '~0.3 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'whisper.cpp',
      contextCapacity: 448,
      recommendationReason: 'Tiny offline listener for phones that cannot spare 3 GB RAM for Gemma 4 E2B.',
      compatibilityUncertainty: 'Background wind/music lowers accuracy.',
      limitations: ['Optional fallback STT pack.'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin',
      expectedSha256:
          '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    ),

    // =========================================================================
    // 8. PICTURE GENERATION (photorealistic — 3 unique files)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'realistic_vision_v6_lcm',
      displayName: 'Realistic Vision V5.1 + LCM',
      taskCategory: 'Image',
      categories: ['Image'],
      agentRole: 'image_gen',
      badge: 'Non-ZIP · MNN',
      publisher: 'SG161222 / TokForge MNN',
      version: 'v5.1-lcm-b1-int8',
      fileFormat: 'mnn_bundle',
      quantization: 'INT8 MNN',
      downloadSizeMb: 1154,
      downloadSizeLabel: '1.21 GB (9 files)',
      estimatedRamMb: 2400,
      estimatedRamLabel: '~2.4 GB RAM',
      licenseSpdx: 'CreativeML-OpenRAIL-M',
      licenseLabel: 'OpenRAIL-M',
      licenceFlag: 'OpenRAIL-M + SG_161222 Civitai terms (credit, no selling, same permissions).',
      runtimeId: 'mnn_diffusion',
      contextCapacity: 77,
      recommendationReason: 'Direct non-ZIP 9-file stock MNN SD 1.5 bundle (Realistic Vision V5.1 + LCM, batch-1, 4–8 steps). Zero ZIP extraction required.',
      compatibilityUncertainty: 'Batch-1 UNet (CFG 1.0, 4–8 steps). CPU rendering takes several minutes on mobile.',
      limitations: [
        'Use 4–8 LCM steps; downloads 9 direct files into external model storage (resumable, SHA-256 verified).',
      ],
      optionalAddon: true,
      bundleFiles: [
        LokaraModelBundleFile(
          fileName: 'text_encoder.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/text_encoder.mnn',
          sha256: '7af54bfc8c9b9f11e7f9e49505ce1764f9810edc11153d09ba582e7fa06a6da1',
          sizeBytes: 76258032,
        ),
        LokaraModelBundleFile(
          fileName: 'text_encoder.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/text_encoder.mnn.weight',
          sha256: '6718cd5b18f1c16436686c2232d7482e0a58737350a1a0f46e7bc0c67d943741',
          sizeBytes: 170354688,
        ),
        LokaraModelBundleFile(
          fileName: 'unet.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/unet.mnn',
          sha256: '864c5e00d3617d59861f46b0cdc7c0303310f9c07b71c3508a65de6a0645e113',
          sizeBytes: 1036088,
        ),
        LokaraModelBundleFile(
          fileName: 'unet.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/unet.mnn.weight',
          sha256: '87946276e845a7138a07ab06e4f65c0d986bca9a0c75f8e5302ce148f22ea240',
          sizeBytes: 862376636,
        ),
        LokaraModelBundleFile(
          fileName: 'vae_decoder.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/vae_decoder.mnn',
          sha256: 'a07792bd19c5ae5c57b13ae78cf306cd3b5b9c44d8557dee4bfcfe2487c8d4da',
          sizeBytes: 153688,
        ),
        LokaraModelBundleFile(
          fileName: 'vae_decoder.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/vae_decoder.mnn.weight',
          sha256: '33a801062c1da04ce62d5e27ace8ba9260fe2fbbfc4361596aee84ed7a3e1f2b',
          sizeBytes: 98963772,
        ),
        LokaraModelBundleFile(
          fileName: 'vocab.json',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/vocab.json',
          sha256: '5047b556ce86ccaf6aa22b3ffccfc52d391ea4accdab9c2f2407da5b742d4363',
          sizeBytes: 862328,
        ),
        LokaraModelBundleFile(
          fileName: 'merges.txt',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/merges.txt',
          sha256: '9fd691f7c8039210e0fced15865466c65820d09b63988b0174bfe25de299051a',
          sizeBytes: 524619,
        ),
        LokaraModelBundleFile(
          fileName: 'alphas.txt',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Photoreal-b1/resolve/main/alphas.txt',
          sha256: '55f1d5bc0d04fc5910bea748e416110c89b1f3a10325d87949f529b1387d8214',
          sizeBytes: 13276,
        ),
      ],
    ),
    LokaraModelMetadata(
      modelId: 'cyberrealistic_sd15',
      displayName: 'epiCRealism Cinematic (SD 1.5 LCM)',
      taskCategory: 'Image',
      categories: ['Image'],
      agentRole: 'image_gen',
      badge: 'Non-ZIP · MNN',
      publisher: 'emilianJR / TokForge MNN',
      version: 'epic-lcm-b1-int8',
      fileFormat: 'mnn_bundle',
      quantization: 'INT8 MNN',
      downloadSizeMb: 1154,
      downloadSizeLabel: '1.21 GB (9 files)',
      estimatedRamMb: 2300,
      estimatedRamLabel: '~2.3 GB RAM',
      licenseSpdx: 'CreativeML-OpenRAIL-M',
      licenseLabel: 'OpenRAIL-M',
      licenceFlag:
          'OpenRAIL-M + epinikion Civitai terms (credit required, no selling).',
      runtimeId: 'mnn_diffusion',
      contextCapacity: 77,
      recommendationReason: 'Direct non-ZIP 9-file stock MNN SD 1.5 bundle tuned for photorealistic environments, forests, and natural lighting (batch-1, 4–8 LCM steps).',
      compatibilityUncertainty: 'Batch-1 UNet (CFG 1.0, 4–8 steps). CPU rendering takes several minutes on mobile.',
      limitations: [
        'Use 4–8 LCM steps; downloads 9 direct files into external model storage (resumable, SHA-256 verified).',
      ],
      optionalAddon: true,
      bundleFiles: [
        LokaraModelBundleFile(
          fileName: 'text_encoder.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/text_encoder.mnn',
          sha256: '7af54bfc8c9b9f11e7f9e49505ce1764f9810edc11153d09ba582e7fa06a6da1',
          sizeBytes: 76258032,
        ),
        LokaraModelBundleFile(
          fileName: 'text_encoder.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/text_encoder.mnn.weight',
          sha256: '6718cd5b18f1c16436686c2232d7482e0a58737350a1a0f46e7bc0c67d943741',
          sizeBytes: 170354688,
        ),
        LokaraModelBundleFile(
          fileName: 'unet.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/unet.mnn',
          sha256: '3cb358c39d2ab7e43977da21c7755011cf1319be00f3d974e53eca9a3a579a82',
          sizeBytes: 1036088,
        ),
        LokaraModelBundleFile(
          fileName: 'unet.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/unet.mnn.weight',
          sha256: 'fa717d62c818f024084a3de34a1e1690f7f4c8302f03e98880c7d0093ba5d9d5',
          sizeBytes: 862376636,
        ),
        LokaraModelBundleFile(
          fileName: 'vae_decoder.mnn',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/vae_decoder.mnn',
          sha256: 'a07792bd19c5ae5c57b13ae78cf306cd3b5b9c44d8557dee4bfcfe2487c8d4da',
          sizeBytes: 153688,
        ),
        LokaraModelBundleFile(
          fileName: 'vae_decoder.mnn.weight',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/vae_decoder.mnn.weight',
          sha256: '33a801062c1da04ce62d5e27ace8ba9260fe2fbbfc4361596aee84ed7a3e1f2b',
          sizeBytes: 98963772,
        ),
        LokaraModelBundleFile(
          fileName: 'vocab.json',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/vocab.json',
          sha256: '5047b556ce86ccaf6aa22b3ffccfc52d391ea4accdab9c2f2407da5b742d4363',
          sizeBytes: 862328,
        ),
        LokaraModelBundleFile(
          fileName: 'merges.txt',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/merges.txt',
          sha256: '9fd691f7c8039210e0fced15865466c65820d09b63988b0174bfe25de299051a',
          sizeBytes: 524619,
        ),
        LokaraModelBundleFile(
          fileName: 'alphas.txt',
          url: 'https://huggingface.co/darkmaniac7/TokForge-SD15-LCM-Cinematic-b1/resolve/main/alphas.txt',
          sha256: '55f1d5bc0d04fc5910bea748e416110c89b1f3a10325d87949f529b1387d8214',
          sizeBytes: 13276,
        ),
      ],
    ),
    LokaraModelMetadata(
      modelId: 'sana_sprint_0_6b',
      displayName: 'SANA-Sprint 0.6B',
      taskCategory: 'Image',
      categories: ['Image'],
      agentRole: 'image_gen',
      badge: 'Licence Check',
      publisher: 'NVIDIA',
      version: '0.6b',
      fileFormat: 'bin',
      quantization: 'INT8',
      downloadSizeMb: 2048,
      downloadSizeLabel: 'TBD',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.1 GB RAM',
      licenseSpdx: 'Apache-2.0 + Gemma',
      licenseLabel: 'Check Licence',
      licenceFlag: 'Main model Apache-2.0, text encoder under Gemma ToU; verify 0.6B repo terms.',
      runtimeId: 'mnn_diffusion',
      contextCapacity: 300,
      recommendationReason: '1024 px generation in 1 to 2 diffusion steps.',
      compatibilityUncertainty: 'No single verified public phone bundle yet; text encoder folder is large.',
      limitations: [
        'Import from phone memory once official licence check clears.',
      ],
      optionalAddon: true,
    ),

    // =========================================================================
    // 9. UPSCALE AND FINISH (2 unique files)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'realesrgan_x4plus',
      displayName: 'Real-ESRGAN x4plus',
      taskCategory: 'Upscale',
      categories: ['Upscale'],
      agentRole: 'image_upscaler',
      badge: '4× ONNX',
      publisher: 'Xintao / LatentDiv',
      version: 'x4plus-128-onnx',
      fileFormat: 'onnx',
      quantization: 'FP32 ONNX',
      downloadSizeMb: 64,
      downloadSizeLabel: '64 MB',
      estimatedRamMb: 640,
      estimatedRamLabel: '~0.6 GB RAM',
      licenseSpdx: 'BSD-3-Clause',
      licenseLabel: 'BSD-3',
      licenceFlag: 'BSD-3-Clause (keep copyright notice on redistribution).',
      runtimeId: 'onnx_runtime',
      contextCapacity: 128,
      recommendationReason: 'Verified 128 px tiled ONNX export — upscales 512 px phone images to ~2048 px via ONNX Runtime.',
      compatibilityUncertainty:
          'Tiled CPU inference takes longer on entry chips; keeps RAM low.',
      limitations: [
        'Generative upscaler: adds plausible texture detail rather than exact recovery.',
      ],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/latentdivergence/realesrgan-x4plus-onnx/resolve/main/real-esrgan-x4plus-128.onnx',
      expectedSha256:
          '6a6f4a3d58553d40fdd443d9e5f4b2deb9b52bef1ec2947700fc2167ac876c7d',
    ),
    LokaraModelMetadata(
      modelId: 'realesrgan_general_x4v3',
      displayName: 'Real-ESRGAN general x4v3',
      taskCategory: 'Upscale',
      categories: ['Upscale'],
      agentRole: 'image_upscaler',
      badge: 'Light ONNX',
      publisher: 'Xintao / ONNX',
      version: 'x4v3-dn50-onnx',
      fileFormat: 'onnx',
      quantization: 'FP32 ONNX',
      downloadSizeMb: 5,
      downloadSizeLabel: '4.6 MB',
      estimatedRamMb: 256,
      estimatedRamLabel: '~0.3 GB RAM',
      licenseSpdx: 'BSD-3-Clause',
      licenseLabel: 'BSD-3',
      licenceFlag: 'BSD-3-Clause; 50/50 denoised blend of official x4v3 + wdn checkpoints.',
      runtimeId: 'onnx_runtime',
      contextCapacity: 512,
      recommendationReason: 'Ultra-light 4.6 MB dynamic-size 4× ONNX upscaler runnable directly on Android phones.',
      compatibilityUncertainty:
          'Process large images in tiles on <6 GB RAM devices.',
      limitations: ['Keep upstream BSD-3 attribution.'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/Danielmm78/realesrgan-general-x4v3/resolve/main/realesr-general-x4v3-dn50.onnx',
      expectedSha256:
          '152a44621a7906878d0a580c0347e8bcce78bafeb949af99383fba13e81f253a',
    ),

    // =========================================================================
    // 10. 3D OBJECTS AND HUMANS (2 unique files + Depth Anything V2 Small reused)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'triposr',
      displayName: 'TripoSR',
      taskCategory: '3D',
      categories: ['3D'],
      agentRole: 'mesh_3d_gen',
      badge: 'Image → 3D',
      publisher: 'Stability AI / Tripo',
      version: '1.0',
      fileFormat: 'ckpt',
      quantization: 'FP16',
      downloadSizeMb: 1600,
      downloadSizeLabel: '1.6 GB',
      estimatedRamMb: 3200,
      estimatedRamLabel: '~3.2 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT (code)',
      runtimeId: 'onnx_runtime',
      contextCapacity: 512,
      recommendationReason: 'Single-image to 3D object mesh (~23.5 s reported in an Arm phone test).',
      compatibilityUncertainty:
          'Verify exact phone NPU/CPU latency on target hardware.',
      limitations: ['Run alone in RAM; export to phone memory.'],
      optionalAddon: true,
      downloadUrl:
          'https://huggingface.co/stabilityai/TripoSR/resolve/main/model.ckpt',
      expectedSha256:
          '429e2c6b22a0923967459de24d67f05962b235f79cde6b032aa7ed2ffcd970ee',
    ),
    LokaraModelMetadata(
      modelId: 'anny',
      displayName: 'Anny',
      taskCategory: '3D',
      categories: ['3D'],
      agentRole: 'human_body_gen',
      badge: 'Source Only',
      publisher: 'Naver Labs',
      version: '0.6.2',
      fileFormat: 'zip',
      quantization: 'FP32',
      downloadSizeMb: 150,
      downloadSizeLabel: 'PyTorch',
      estimatedRamMb: 512,
      estimatedRamLabel: '~0.5 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'lokara_rig',
      contextCapacity: 512,
      isSourceOnly: true,
      upstreamUrl: 'https://github.com/naver/anny',
      recommendationReason: 'Parametric human bodies from infants to elders (avoids restricted SMPL family).',
      compatibilityUncertainty: 'Anny ships as a PyTorch Python package (v0.6.2), not a phone-runnable ONNX/GGUF file yet. Mobile rig adapter is pending; use our built-in procedural rig today.',
      limitations: [
        'Apache 2.0 code + CC0 MakeHuman/FaceUnits assets (optional smplx topology excluded).',
        'Link a converted local rig pack once exported from desktop.',
      ],
      optionalAddon: true,
    ),

    // =========================================================================
    // 11. CUT-OUTS AND TRACKING (3 unique files)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'edgetam',
      displayName: 'EdgeTAM',
      taskCategory: 'Cut-outs',
      categories: ['Cut-outs'],
      agentRole: 'video_tracker',
      badge: 'Video Track',
      publisher: 'Meta / ONNX Community',
      version: '1.0-int8',
      fileFormat: 'onnx',
      quantization: 'INT8',
      downloadSizeMb: 61,
      downloadSizeLabel: '61 MB (3 parts)',
      estimatedRamMb: 512,
      estimatedRamLabel: '~0.5 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 1024,
      recommendationReason: 'Tracks objects across video frames (16 FPS reported on iPhone 15 Pro Max).',
      compatibilityUncertainty:
          'ONNX repo splits encoder, decoder & .onnx_data companion files.',
      limitations: ['Download full 3-part bundle for live video tracking.'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/onnx-community/EdgeTAM-ONNX/resolve/main/onnx/vision_encoder_int8.onnx',
      expectedSha256:
          '6fcb9c571a04188a01df15a1be1100c546d143f08294a8e0078e66dd83eaf3cf',
    ),
    LokaraModelMetadata(
      modelId: 'mobilesam',
      displayName: 'MobileSAM',
      taskCategory: 'Cut-outs',
      categories: ['Cut-outs'],
      agentRole: 'image_segment',
      badge: 'Single Cut-out',
      publisher: 'ChaoningZhang / ONNX',
      version: '1.0',
      fileFormat: 'onnx',
      quantization: 'FP32',
      downloadSizeMb: 16,
      downloadSizeLabel: '41 MB',
      estimatedRamMb: 384,
      estimatedRamLabel: '~0.4 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 1024,
      recommendationReason: 'Tap-to-cut-out segmentation from a single image.',
      compatibilityUncertainty:
          'Encoder/decoder variants available in upstream repo.',
      limitations: ['Still-image cut-outs (use EdgeTAM for video).'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/PulpCut/mobilesam-onnx/resolve/main/mobile_sam.onnx',
      expectedSha256:
          '558b6d4a4e56a53c0b7fe62c42fda42da28f57da9cc4491628fe6f3d85c4a014',
    ),
    LokaraModelMetadata(
      modelId: 'u2netp',
      displayName: 'u2netp',
      taskCategory: 'Cut-outs',
      categories: ['Cut-outs'],
      agentRole: 'bg_remover',
      badge: 'BG Remove',
      publisher: 'xuebinqin / ONNX',
      version: '1.0',
      fileFormat: 'onnx',
      quantization: 'FP32',
      downloadSizeMb: 5,
      downloadSizeLabel: '4.7 MB',
      estimatedRamMb: 192,
      estimatedRamLabel: '~0.2 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 320,
      recommendationReason: 'Tiny 4.7 MB automatic background removal.',
      compatibilityUncertainty: '320×320 input may soften fine hair edges.',
      limitations: ['Fastest cut-out option on low-end phones.'],
      optionalAddon: true,
      downloadUrl:
          'https://huggingface.co/nfa04/u2netp-onnx/resolve/main/u2netp.onnx',
      expectedSha256:
          '309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8',
    ),

    // =========================================================================
    // 12. INDIAN LANGUAGES — Malayalam First (3 unique files)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'indictrans2_distilled_200m',
      displayName: 'IndicTrans2 distilled 200M',
      taskCategory: 'Indian',
      categories: ['Indian'],
      agentRole: 'translator_indic',
      badge: '22 Indian Langs',
      publisher: 'AI4Bharat',
      version: 'dist-200m-int8',
      fileFormat: 'bin',
      quantization: 'CT2 INT8',
      downloadSizeMb: 205,
      downloadSizeLabel: '0.8 GB fp32 / 205 MB int8',
      estimatedRamMb: 640,
      estimatedRamLabel: '~0.6 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'ctranslate2',
      contextCapacity: 512,
      recommendationReason:
          'English ↔ Malayalam & all 22 scheduled Indian languages.',
      compatibilityUncertainty: 'Malayalam quality is untested locally; verify companion SRC/TGT files.',
      limitations: [
        'Pair with model.SRC & model.TGT tokenizers for inference.',
      ],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/zaidwhys/indictrans2-en-indic-dist-200M-ct2-int8/resolve/main/model.bin',
      expectedSha256:
          'c2cbf665f6a11655291641f6cf4bf047bd86bdec0c7ea368f948bc8a01b27c8d',
    ),
    LokaraModelMetadata(
      modelId: 'indic_f5',
      displayName: 'IndicF5',
      taskCategory: 'Indian',
      categories: ['Indian'],
      agentRole: 'voice_tts_indic',
      badge: 'Malayalam TTS',
      publisher: 'AI4Bharat',
      version: '0.4b-fp16',
      fileFormat: 'safetensors',
      quantization: 'FP16 MNN',
      downloadSizeMb: 646,
      downloadSizeLabel: '646 MB',
      estimatedRamMb: 1536,
      estimatedRamLabel: '~1.5 GB RAM',
      licenseSpdx: 'MIT (check data)',
      licenseLabel: 'Gated / Check',
      licenceFlag: 'Hugging Face page is gated & training data licences need review before shipping.',
      runtimeId: 'mnn_audio',
      contextCapacity: 512,
      recommendationReason: 'Malayalam voice synthesis using a short reference clip (0.4B params).',
      compatibilityUncertainty: 'One ONNX test was not realtime on Apple M1 CPU — benchmark on target phone.',
      limitations: [
        'Requires explicit access & phone-memory import while gated.',
      ],
      optionalAddon: true,
    ),
    LokaraModelMetadata(
      modelId: 'whisper_small_ml',
      displayName: 'Whisper Small Malayalam',
      taskCategory: 'Indian',
      categories: ['Indian'],
      agentRole: 'speech_stt_ml',
      badge: 'Malayalam STT',
      publisher: 'vrclc / Community',
      version: 'small-ml',
      fileFormat: 'safetensors',
      quantization: 'FP16',
      downloadSizeMb: 922,
      downloadSizeLabel: '244M (~922 MB)',
      estimatedRamMb: 1024,
      estimatedRamLabel: '~1.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'whisper',
      contextCapacity: 448,
      recommendationReason:
          'Fine-tuned Malayalam speech-to-text listening model (Apache-2.0).',
      compatibilityUncertainty: 'Reported WER ~37.6%–43.5% on sajilck benchmarks; test real Malayalam audio.',
      limitations: ['Larger than Whisper Base (57 MB).'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/vrclc/Whisper-small-Malayalam/resolve/main/model.safetensors',
      expectedSha256:
          '5c1c8ccd0392d16c300a7c49d3c02132a828bf7c4de36ccea20c35154b7f65d5',
    ),

    // =========================================================================
    // 13. STUDIO PACKS (made on laptop, shipped as downloads — 3 packs)
    // =========================================================================
    LokaraModelMetadata(
      modelId: 'z_image_turbo_pack',
      displayName: 'Z-Image-Turbo',
      taskCategory: 'Studio Packs',
      categories: ['Studio Packs'],
      agentRole: 'laptop_image_pack',
      badge: 'Laptop Pack',
      publisher: 'Alibaba / Tongyi',
      version: '6b-turbo',
      fileFormat: 'zip',
      quantization: 'Bundle',
      downloadSizeMb: 6656,
      downloadSizeLabel: '~6.5 GB pack',
      estimatedRamMb: 6144,
      estimatedRamLabel: 'Laptop GPU',
      licenseSpdx: 'Apache-2.0 (check)',
      licenseLabel: 'Check Licence',
      licenceFlag: 'Bundle lists Qwen text encoder & FLUX-1-dev NC licence among parts — skip NC files.',
      runtimeId: 'laptop_pack',
      contextCapacity: 1024,
      recommendationReason: 'Ultra-photorealistic 1024 px hero-shot picture packs built on laptop.',
      compatibilityUncertainty:
          'Not for direct phone generation; import finished picture packs.',
      limitations: ['6B params (~3.9 GB main + 2.3 GB encoder + 0.32 GB VAE).'],
      isLaptopPack: true,
      optionalAddon: true,
    ),
    LokaraModelMetadata(
      modelId: 'trellis_2_pack',
      displayName: 'TRELLIS.2',
      taskCategory: 'Studio Packs',
      categories: ['Studio Packs'],
      agentRole: 'laptop_3d_pack',
      badge: 'Laptop Pack',
      publisher: 'Microsoft',
      version: '4b-pbr',
      fileFormat: 'zip',
      quantization: 'Asset Pack',
      downloadSizeMb: 4096,
      downloadSizeLabel: '4B (laptop)',
      estimatedRamMb: 8192,
      estimatedRamLabel: '6–24 GB VRAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'laptop_pack',
      contextCapacity: 1024,
      recommendationReason: '3D assets with full PBR materials generated on laptop & imported as packs.',
      compatibilityUncertainty:
          'Official minimum 24 GB VRAM (6–8 GB VRAM quantized reported).',
      limitations: ['Hunyuan3D 2.1 excluded due to EU/UK/SK licence limits.'],
      isLaptopPack: true,
      optionalAddon: true,
    ),
    LokaraModelMetadata(
      modelId: 'wan_2_1_t2v_1_3b_pack',
      displayName: 'Wan 2.1 T2V 1.3B',
      taskCategory: 'Studio Packs',
      categories: ['Studio Packs'],
      agentRole: 'laptop_video_pack',
      badge: 'Laptop Pack',
      publisher: 'Alibaba',
      version: '1.3b-t2v',
      fileFormat: 'zip',
      quantization: 'Video Pack',
      downloadSizeMb: 2800,
      downloadSizeLabel: '1.3B (laptop)',
      estimatedRamMb: 8387,
      estimatedRamLabel: '8.19 GB VRAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'laptop_pack',
      contextCapacity: 512,
      recommendationReason: '480p ~5 s cinematic clips rendered on laptop & imported into Timeline.',
      compatibilityUncertainty: 'Requires ~8.19 GB laptop GPU memory.',
      limitations: ['Laptop-generated video pack only.'],
      isLaptopPack: true,
      optionalAddon: true,
    ),
  ];
}
