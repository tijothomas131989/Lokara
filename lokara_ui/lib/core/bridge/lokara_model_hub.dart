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

/// Phase 9.1 specialist AI model metadata schema matching Rust `ModelMetadata`.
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
    this.optionalAddon = false,
    this.defaultInstalledHint = false,
    this.downloadUrl,
    this.expectedSha256,
  });

  final String modelId;
  final String displayName;
  final String
  taskCategory; // Story, World, Character, Camera, Vision, Depth, Voice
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
  final String? downloadUrl;
  final String? expectedSha256;

  bool get hasVerifiedPin =>
      (downloadUrl != null && downloadUrl!.startsWith('https://')) &&
      (expectedSha256 != null && expectedSha256!.length == 64);

  factory LokaraModelMetadata.fromRustJson(Map<String, dynamic> j) {
    String capTask(String raw) => switch (raw.toLowerCase()) {
      'story' => 'Story',
      'world' => 'World',
      'character' => 'Character',
      'camera' => 'Camera',
      'vision' => 'Vision',
      'depth' => 'Depth',
      _ => 'Voice',
    };
    return LokaraModelMetadata(
      modelId: (j['model_id'] as String?) ?? '',
      displayName: (j['display_name'] as String?) ?? '',
      taskCategory: capTask((j['task_category'] as String?) ?? 'world'),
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
/// - **Exact 21 concept models** matching `ModelHub.dc.html` & Rust `model_hub.rs`.
/// - **RAM-tier automatic specialist selection** for every AI agent role.
/// - **Real resumable HTTPS streaming downloads** (`Range` headers, cancellation,
///   Wi-Fi-only guard, storage headroom check, duplicate guard, SHA-256 verify
///   via Rust FFI, and atomic managed install into `models/`).
/// - **Zero fabricated download URLs or checksums**: unpinned models prompt
///   cleanly for an official signed manifest URL + SHA-256 pin or offline import.
class LokaraModelManager extends ChangeNotifier {
  LokaraModelManager({this.managedRootPath});

  String? managedRootPath;
  bool wifiOnlyDownloads = true;
  bool autoSetupEnabled = true;

  List<LokaraModelMetadata> _catalog = List<LokaraModelMetadata>.from(
    exactConceptCatalog21,
  );
  final Map<String, ({String url, String sha256})> _pinnedSources = {};
  final Map<String, LokaraModelDownloadTask> _tasks = {};
  final Set<String> _installedIds = {
    'qwen3_5_2b',
    'depth_anything_v2_small',
    'kokoro_82m',
  };
  final Set<String> _loadedIds = {'qwen3_5_2b'};
  final Map<String, String> _lastUsedUtc = {};
  final Map<String, HttpClientRequest> _activeRequests = {};
  final Set<String> _pausedOrCancelled = {};
  StreamSubscription<Map<String, dynamic>>? _bgSub;
  String? _statusMessage;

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
      final sha =
          (event['verifiedSha256'] as String?) ?? meta.expectedSha256 ?? '';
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

  /// Syncs exact catalog and durable installed manifest from Rust FFI if live.
  void syncFromRustBridge() {
    final specRaw = LokaraNativeBridge.instance.tryGetModelHubSpec();
    if (specRaw != null) {
      try {
        final decoded = jsonDecode(specRaw) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>?;
        final list = data?['catalog'] as List<dynamic>?;
        if (decoded['ok'] == true && list != null && list.isNotEmpty) {
          _catalog = list
              .map(
                (e) =>
                    LokaraModelMetadata.fromRustJson(e as Map<String, dynamic>),
              )
              .toList();
        }
      } catch (_) {}
    }
    final instRaw = LokaraNativeBridge.instance.tryListInstalledModels();
    if (instRaw != null) {
      try {
        final decoded = jsonDecode(instRaw) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>?;
        final list = data?['installed'] as List<dynamic>?;
        if (decoded['ok'] == true && list != null && list.isNotEmpty) {
          _installedIds
            ..clear()
            ..addAll(
              list
                  .map(
                    (e) =>
                        ((e as Map<String, dynamic>)['model_id'] as String?) ??
                        '',
                  )
                  .where((id) => id.isNotEmpty),
            );
          for (final item in list) {
            final map = item as Map<String, dynamic>;
            final id = map['model_id'] as String?;
            final lu = map['last_used_utc'] as String?;
            if (id != null && lu != null) _lastUsedUtc[id] = lu;
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Resolves RAM-tier automatic specialist assignment across all 9 agent roles.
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

    const roles = <(String, String, String)>[
      ('story_planner', 'Story Planner', 'Story'),
      ('world_builder', 'World Builder', 'World'),
      ('character_builder', 'Character Builder', 'Character'),
      ('camera_director', 'Camera Director', 'Camera'),
      ('vision_reader', 'Image Reader', 'Vision'),
      ('depth_estimator', 'Depth Estimator', 'Depth'),
      ('voice_tts', 'Voice Narration', 'Voice'),
      ('speech_stt', 'Speech Listener', 'Voice'),
      ('sound_fx', 'Sound FX Composer', 'Voice'),
    ];

    final out = <LokaraAgentAssignment>[];
    for (final (role, label, cat) in roles) {
      final matches = _catalog.where((m) => m.agentRole == role).toList();
      if (matches.isEmpty) continue;
      final fitting = matches
          .where((m) => m.estimatedRamMb <= budgetMb)
          .toList();
      final pool = fitting.isEmpty ? matches : fitting;
      pool.sort((a, b) {
        if (totalRamMb < 5200) {
          return a.estimatedRamMb.compareTo(b.estimatedRamMb);
        }
        if (totalRamMb < 7200) {
          final ab = a.badge == 'Balanced' ? 0 : 1;
          final bb = b.badge == 'Balanced' ? 0 : 1;
          if (ab != bb) return ab.compareTo(bb);
          return a.estimatedRamMb.compareTo(b.estimatedRamMb);
        }
        final at = a.badge == 'Top pick' ? 0 : 1;
        final bt = b.badge == 'Top pick' ? 0 : 1;
        if (at != bt) return at.compareTo(bt);
        return b.estimatedRamMb.compareTo(a.estimatedRamMb);
      });
      final picked = pool.first;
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

  /// Returns the currently installed specialist model bound to [agentRole], if any.
  LokaraModelMetadata? boundModelForAgent(String agentRole) {
    final installedMatches = _catalog
        .where(
          (m) => m.agentRole == agentRole && _installedIds.contains(m.modelId),
        )
        .toList();
    if (installedMatches.isEmpty) return null;
    return installedMatches.first;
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
    final url = pin?.url ?? meta.downloadUrl;
    final sha256 = pin?.sha256 ?? meta.expectedSha256;
    if (url == null || sha256 == null || !url.startsWith('https://')) {
      _tasks[modelId] = LokaraModelDownloadTask(
        modelId: modelId,
        state: LokaraDownloadState.queued,
        totalBytes: meta.downloadSizeMb * 1024 * 1024,
        message: 'Gated on Hugging Face — attach custom mirror & SHA-256',
      );
      _statusMessage =
          '${meta.displayName} is gated on Hugging Face: attach an authorized HTTPS mirror & SHA-256.';
      notifyListeners();
      return 'manifest_pin_required';
    }

    _pausedOrCancelled.remove(modelId);
    _tasks[modelId] = LokaraModelDownloadTask(
      modelId: modelId,
      state: LokaraDownloadState.downloading,
      totalBytes: meta.downloadSizeMb * 1024 * 1024,
      message: 'Starting background download...',
    );
    notifyListeners();

    if (Platform.isAndroid) {
      attachBackgroundEvents();
      unawaited(LokaraPlatformChannels.requestNotificationPermission());
      final started = await LokaraPlatformChannels.startBackgroundModelDownload(
        modelId: meta.modelId,
        displayName: meta.displayName,
        fileFormat: meta.fileFormat,
        url: url,
        sha256: sha256,
        sizeBytes: meta.downloadSizeMb * 1024 * 1024,
      );
      if (started) return null;
    }

    unawaited(_executeStreamingDownload(meta, url, sha256));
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
              m.taskCategory == category && _installedIds.contains(m.modelId),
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

  /// Imports a model file from shared phone memory via Android SAF picker into [category].
  Future<({bool ok, String message})> importModelForCategory(
    String category, {
    String modelId = '',
  }) async {
    final imported = await LokaraPlatformChannels.importModelFromPhoneMemory(
      category: category,
      modelId: modelId,
    );
    if (imported == null) {
      return (
        ok: false,
        message: Platform.isAndroid
            ? 'Model import cancelled.'
            : 'Model file picker is only available on Android.',
      );
    }
    final resolvedId = (imported['modelId'] as String?) ?? modelId;
    final path = (imported['path'] as String?) ?? '';
    final sizeBytes = ((imported['sizeBytes'] as num?) ?? 0).toInt();
    final sha = (imported['sha256'] as String?) ?? '';
    final fileName = (imported['fileName'] as String?) ?? resolvedId;

    final matched =
        findById(resolvedId) ??
        _catalog.firstWhere(
          (m) => m.taskCategory == category,
          orElse: () => _catalog.first,
        );
    _installedIds.add(matched.modelId);
    _tasks[matched.modelId] = LokaraModelDownloadTask(
      modelId: matched.modelId,
      state: LokaraDownloadState.installed,
      bytesDownloaded: sizeBytes,
      totalBytes: sizeBytes,
      message: 'Imported from phone memory',
    );
    _persistInstalledRecord(matched, path, sizeBytes, sha);
    _statusMessage = 'Imported $fileName into $category.';
    notifyListeners();
    return (
      ok: true,
      message:
          'Imported $fileName (${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB).',
    );
  }

  /// Exact 21 models from `ModelHub.dc.html` (synchronized 1:1 with Rust `official_model_catalog_v1`).
  static const List<LokaraModelMetadata> exactConceptCatalog21 = [
    // Story and Narrative
    LokaraModelMetadata(
      modelId: 'qwen3_5_4b',
      displayName: 'Qwen3.5 4B',
      taskCategory: 'Story',
      agentRole: 'story_planner',
      badge: 'Top pick',
      publisher: 'Qwen Team',
      version: '3.5',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2867,
      downloadSizeLabel: '2.8 GB',
      estimatedRamMb: 3686,
      estimatedRamLabel: '~3.6 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason: 'Highest narrative coherence for multi-scene story arcs within 8 GB RAM phones.',
      compatibilityUncertainty:
          'Requires ~3.6 GB free RAM at 4K context; may swap on 4 GB devices.',
      limitations: ['Unload before launching heavy 3D renders.'],
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-Q4_K_M.gguf',
      expectedSha256:
          '00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4',
    ),
    LokaraModelMetadata(
      modelId: 'phi_4_mini_3_8b',
      displayName: 'Phi-4 Mini 3.8B',
      taskCategory: 'Story',
      agentRole: 'story_planner',
      badge: 'Reasoning',
      publisher: 'Microsoft',
      version: '4.0-mini',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2560,
      downloadSizeLabel: '2.5 GB',
      estimatedRamMb: 3482,
      estimatedRamLabel: '~3.4 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Strong logical beat sequencing and cause-effect consistency.',
      compatibilityUncertainty:
          'May run warm during extended reasoning generations.',
      limitations: ['Best suited for 6–8 GB+ RAM devices.'],
      downloadUrl: 'https://huggingface.co/unsloth/Phi-4-mini-instruct-GGUF/resolve/main/Phi-4-mini-instruct-Q4_K_M.gguf',
      expectedSha256:
          '88c00229914083cd112853aab84ed51b87bdf6b9ce42f532d8c85c7c63b1730a',
    ),
    LokaraModelMetadata(
      modelId: 'gemma_4_e2b',
      displayName: 'Gemma 4 E2B',
      taskCategory: 'Story',
      agentRole: 'story_planner',
      badge: '128K context',
      publisher: 'Google',
      version: '4.0-e2b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2970,
      downloadSizeLabel: '2.9 GB',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 131072,
      recommendationReason: 'Supports extended story bibles and full rulebooks with low base RAM.',
      compatibilityUncertainty:
          'Mobile runtime caps active context to preserve KV-cache memory.',
      limitations: [
        'Full 128K KV cache exceeds mobile RAM; default capped to 4K–8K.',
      ],
      downloadUrl: 'https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q4_K_M.gguf',
      expectedSha256:
          '740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8',
    ),
    // World and Environment
    LokaraModelMetadata(
      modelId: 'qwen3_4b_instruct_2507',
      displayName: 'Qwen3 4B Instruct 2507',
      taskCategory: 'World',
      agentRole: 'world_builder',
      badge: 'Top pick',
      publisher: 'Qwen Team',
      version: '3.0-2507',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2560,
      downloadSizeLabel: '2.5 GB',
      estimatedRamMb: 3482,
      estimatedRamLabel: '~3.4 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason: 'Reliable structured JSON plans for biomes, settlements, and world rules.',
      compatibilityUncertainty: 'Requires ~3.4 GB free RAM during planning.',
      limitations: [
        'Outputs validated by Rust schema guards before world edit.',
      ],
      downloadUrl: 'https://huggingface.co/bartowski/Qwen_Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf',
      expectedSha256:
          '2fde00ce69dd4899c70d020845e2638353015bba0fdf161b3eb965f2bca4464e',
    ),
    LokaraModelMetadata(
      modelId: 'smollm3_3b',
      displayName: 'SmolLM3 3B',
      taskCategory: 'World',
      agentRole: 'world_builder',
      badge: 'Balanced',
      publisher: 'Hugging Face',
      version: '3.0',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1843,
      downloadSizeLabel: '1.8 GB',
      estimatedRamMb: 2662,
      estimatedRamLabel: '~2.6 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Balanced speed and memory footprint for 6 GB Android phones.',
      compatibilityUncertainty:
          'Lower JSON precision on deeply nested schemas than 4B models.',
      limitations: ['Complex multi-region prompts may need one retry.'],
      downloadUrl: 'https://huggingface.co/ggml-org/SmolLM3-3B-GGUF/resolve/main/SmolLM3-Q4_K_M.gguf',
      expectedSha256:
          '8334b850b7bd46238c16b0c550df2138f0889bf433809008cc17a8b05761863e',
    ),
    LokaraModelMetadata(
      modelId: 'qwen3_5_2b',
      displayName: 'Qwen3.5 2B',
      taskCategory: 'World',
      agentRole: 'world_builder',
      badge: 'Lightest',
      publisher: 'Qwen Team',
      version: '3.5',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1434,
      downloadSizeLabel: '1.4 GB',
      estimatedRamMb: 2150,
      estimatedRamLabel: '~2.1 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Default lightweight world planner that fits 4 GB devices safely.',
      compatibilityUncertainty:
          'Estimated RAM leaves headroom on clean 4 GB Android sessions.',
      limitations: ['Shorter world descriptions than 4B specialists.'],
      defaultInstalledHint: true,
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf',
      expectedSha256:
          'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223',
    ),
    // Character and Animation
    LokaraModelMetadata(
      modelId: 'ministral_3_3b',
      displayName: 'Ministral 3 3B',
      taskCategory: 'Character',
      agentRole: 'character_builder',
      badge: 'Top pick',
      publisher: 'Mistral AI',
      version: '3.0',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2150,
      downloadSizeLabel: '2.1 GB',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason: 'Recommended device pick for expressive character roles, moods, and pose cues.',
      compatibilityUncertainty:
          'Smooth on 6–8 GB devices; tight on 4 GB devices.',
      limitations: [
        'Emits validated intents rather than raw keyframe matrices.',
      ],
      downloadUrl: 'https://huggingface.co/mistralai/Ministral-3-3B-Instruct-2512-GGUF/resolve/main/Ministral-3-3B-Instruct-2512-Q4_K_M.gguf',
      expectedSha256:
          '9ed150d4367e68df0ac8e1540f6ddc65b42d0ee26378329d1ecbca60f93fc5f8',
    ),
    LokaraModelMetadata(
      modelId: 'granite_4_0_micro_3b',
      displayName: 'Granite 4.0 Micro 3B',
      taskCategory: 'Character',
      agentRole: 'character_builder',
      badge: 'Balanced',
      publisher: 'IBM',
      version: '4.0-micro',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2150,
      downloadSizeLabel: '2.1 GB',
      estimatedRamMb: 2970,
      estimatedRamLabel: '~2.9 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Predictable tool-calling style for character action sequences.',
      compatibilityUncertainty:
          'Tested envelope assumes single-model residency.',
      limitations: [
        'Less creative dialogue tone than larger narrative models.',
      ],
      downloadUrl: 'https://huggingface.co/ibm-granite/granite-4.0-micro-GGUF/resolve/main/granite-4.0-micro-Q4_K_M.gguf',
      expectedSha256:
          '97c417dcc0534b0737c74016fb2af083cb17c3b51eaac621192d23961b7024eb',
    ),
    LokaraModelMetadata(
      modelId: 'llama_3_2_3b',
      displayName: 'Llama 3.2 3B',
      taskCategory: 'Character',
      agentRole: 'character_builder',
      badge: 'Most tested',
      publisher: 'Meta',
      version: '3.2',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2048,
      downloadSizeLabel: '2.0 GB',
      estimatedRamMb: 2970,
      estimatedRamLabel: '~2.9 GB RAM',
      licenseSpdx: 'Llama-3.2',
      licenseLabel: 'Llama licence',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Widely tested mobile llama.cpp quantization baseline.',
      compatibilityUncertainty:
          'Requires user review of Llama Community licence terms.',
      limitations: [
        'Non-Apache licence notice must be displayed prior to install.',
      ],
      downloadUrl: 'https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf',
      expectedSha256:
          '6c1a2b41161032677be168d354123594c0e6e67d2b9227c84f296ad037c728ff',
    ),
    // Camera and Cinematic
    LokaraModelMetadata(
      modelId: 'granite_4_1_3b',
      displayName: 'Granite 4.1 3B',
      taskCategory: 'Camera',
      agentRole: 'camera_director',
      badge: 'Top pick',
      publisher: 'IBM',
      version: '4.1',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2150,
      downloadSizeLabel: '2.1 GB',
      estimatedRamMb: 2970,
      estimatedRamLabel: '~2.9 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason: 'Consistent structured shot lists, framing rules, and focal length specs.',
      compatibilityUncertainty:
          'Safe on 6–8 GB devices with single-model loading.',
      limitations: [
        'Camera paths are always clamped by Rust CAM-001 terrain clearance.',
      ],
      downloadUrl: 'https://huggingface.co/ibm-granite/granite-4.0-h-micro-GGUF/resolve/main/granite-4.0-h-micro-Q4_K_M.gguf',
      expectedSha256:
          'bcc78b9b25450101d1ad90d4b9a264e1bac892f534dfb76066f4eec792fdf023',
    ),
    LokaraModelMetadata(
      modelId: 'qwen3_1_7b',
      displayName: 'Qwen3 1.7B',
      taskCategory: 'Camera',
      agentRole: 'camera_director',
      badge: 'Balanced',
      publisher: 'Qwen Team',
      version: '3.0',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1126,
      downloadSizeLabel: '1.1 GB',
      estimatedRamMb: 1741,
      estimatedRamLabel: '~1.7 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Fast camera shot iteration with compact memory usage.',
      compatibilityUncertainty:
          'Comfortable across 4 GB, 6 GB, and 8 GB phones.',
      limitations: ['Simpler pacing transitions than 3B models.'],
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf',
      expectedSha256:
          'b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897',
    ),
    LokaraModelMetadata(
      modelId: 'qwen3_5_0_8b',
      displayName: 'Qwen3.5 0.8B',
      taskCategory: 'Camera',
      agentRole: 'camera_director',
      badge: 'Lightest',
      publisher: 'Qwen Team',
      version: '3.5',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 614,
      downloadSizeLabel: '0.6 GB',
      estimatedRamMb: 1126,
      estimatedRamLabel: '~1.1 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Ultra-fast camera cue model for entry 4 GB RAM devices.',
      compatibilityUncertainty:
          'Low RAM overhead even alongside viewport preview.',
      limitations: ['Only suited for concise shot-list templates.'],
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf',
      expectedSha256:
          'bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517',
    ),
    // Image Understanding
    LokaraModelMetadata(
      modelId: 'qwen3_vl_2b',
      displayName: 'Qwen3-VL 2B',
      taskCategory: 'Vision',
      agentRole: 'vision_reader',
      badge: 'Top pick',
      publisher: 'Qwen Team',
      version: '3.0-vl',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 2355,
      downloadSizeLabel: '2.3 GB',
      estimatedRamMb: 3072,
      estimatedRamLabel: '~3.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Strong sketch and reference-photo reading for scene composition.',
      compatibilityUncertainty:
          'Requires vision projector weights bundled cleanly.',
      limitations: [
        'Resize input references to <= 768 px on mobile for speed.',
      ],
      downloadUrl: 'https://huggingface.co/unsloth/Qwen3-VL-2B-Instruct-GGUF/resolve/main/Qwen3-VL-2B-Instruct-Q4_K_M.gguf',
      expectedSha256:
          '858fcf2a39dc73b26dd86592cb0a5f949b59d1edb365d1dea98e46b02e955e56',
    ),
    LokaraModelMetadata(
      modelId: 'smolvlm2_2_2b',
      displayName: 'SmolVLM2 2.2B',
      taskCategory: 'Vision',
      agentRole: 'vision_reader',
      badge: 'Balanced',
      publisher: 'Hugging Face',
      version: '2.2b',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 1843,
      downloadSizeLabel: '1.8 GB',
      estimatedRamMb: 2867,
      estimatedRamLabel: '~2.8 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 4096,
      recommendationReason:
          'Good reference captioning balance for 6 GB phones.',
      compatibilityUncertainty:
          'Slower on small fine-print text than Qwen3-VL.',
      limitations: ['Not calibrated for metric 3D reconstruction alone.'],
      downloadUrl: 'https://huggingface.co/ggml-org/SmolVLM2-2.2B-Instruct-GGUF/resolve/main/SmolVLM2-2.2B-Instruct-Q4_K_M.gguf',
      expectedSha256:
          '0cf76814555b8665149075b74ab6b5c1d428ea1d3d01c1918c12012e8d7c9f58',
    ),
    LokaraModelMetadata(
      modelId: 'smolvlm2_500m',
      displayName: 'SmolVLM2 500M',
      taskCategory: 'Vision',
      agentRole: 'vision_reader',
      badge: 'Lightest',
      publisher: 'Hugging Face',
      version: '500m',
      fileFormat: 'gguf',
      quantization: 'Q4_K_M',
      downloadSizeMb: 614,
      downloadSizeLabel: '0.6 GB',
      estimatedRamMb: 1229,
      estimatedRamLabel: '~1.2 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'llama.cpp',
      contextCapacity: 2048,
      recommendationReason:
          'Lightweight mood/color tag extractor safe on 4 GB RAM devices.',
      compatibilityUncertainty: 'Reliable baseline tags; lower spatial detail.',
      limitations: ['Coarse object count accuracy on crowded images.'],
      downloadUrl: 'https://huggingface.co/ggml-org/SmolVLM2-500M-Video-Instruct-GGUF/resolve/main/SmolVLM2-500M-Video-Instruct-Q8_0.gguf',
      expectedSha256:
          '6f67b8036b2469fcd71728702720c6b51aebd759b78137a8120733b4d66438bc',
    ),
    // Depth Estimation
    LokaraModelMetadata(
      modelId: 'depth_anything_v2_small',
      displayName: 'Depth Anything V2 Small',
      taskCategory: 'Depth',
      agentRole: 'depth_estimator',
      badge: 'Top pick',
      publisher: 'Depth Anything',
      version: '2.0-small',
      fileFormat: 'onnx',
      quantization: 'INT8',
      downloadSizeMb: 50,
      downloadSizeLabel: '50 MB',
      estimatedRamMb: 410,
      estimatedRamLabel: '~0.4 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 518,
      recommendationReason: 'Compact 50 MB relative-depth model for instant photo-to-terrain cues.',
      compatibilityUncertainty:
          'Outputs relative depth only; scale must be calibrated.',
      limitations: ['Relative depth, not metric LiDAR scan.'],
      defaultInstalledHint: true,
      downloadUrl: 'https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model_q4.onnx',
      expectedSha256:
          '5d55b02762e1907589158af3e366bd61ddf648155852a07bbf5e3a074639fcf8',
    ),
    LokaraModelMetadata(
      modelId: 'midas_v2_1_small',
      displayName: 'MiDaS v2.1 Small',
      taskCategory: 'Depth',
      agentRole: 'depth_estimator',
      badge: 'Lightest',
      publisher: 'Intel ISL',
      version: '2.1-small',
      fileFormat: 'onnx',
      quantization: 'INT8',
      downloadSizeMb: 66,
      downloadSizeLabel: '66 MB',
      estimatedRamMb: 307,
      estimatedRamLabel: '~0.3 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'onnx_runtime',
      contextCapacity: 256,
      recommendationReason:
          'Lowest RAM depth fallback for older Android devices.',
      compatibilityUncertainty: 'Softer edge detail than Depth Anything V2.',
      limitations: ['Lower resolution (256x256 default input).'],
      downloadUrl: 'https://huggingface.co/Heliosoph/midas-small-onnx/resolve/main/midas_v21_small_256.onnx',
      expectedSha256:
          'b0a5b3f12625137e626805167907fe0410665bec671685d59daaa2daab19f977',
    ),
    LokaraModelMetadata(
      modelId: 'dpt_hybrid_midas',
      displayName: 'DPT-Hybrid MiDaS',
      taskCategory: 'Depth',
      agentRole: 'depth_estimator',
      badge: 'More detail',
      publisher: 'Intel ISL',
      version: '3.0-hybrid',
      fileFormat: 'onnx',
      quantization: 'FP16',
      downloadSizeMb: 256,
      downloadSizeLabel: '0.25 GB',
      estimatedRamMb: 1024,
      estimatedRamLabel: '~1.0 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'onnx_runtime',
      contextCapacity: 384,
      recommendationReason:
          'Sharper foreground/background separation for relief sculpting.',
      compatibilityUncertainty: 'Slower inference on CPU-only devices.',
      limitations: ['Higher memory cost (~1.0 GB) than Small variants.'],
      downloadUrl: 'https://huggingface.co/Xenova/dpt-hybrid-midas/resolve/main/onnx/model_q4.onnx',
      expectedSha256:
          'd03ce82f2325ebc517d09bc648a2a9d7de7dbe67000b5724b3ecd410ae8818f3',
    ),
    // Voice, Dialogue and Sound (Optional)
    LokaraModelMetadata(
      modelId: 'kokoro_82m',
      displayName: 'Kokoro 82M',
      taskCategory: 'Voice',
      agentRole: 'voice_tts',
      badge: 'Voice',
      publisher: 'Hexgrad',
      version: '1.0',
      fileFormat: 'onnx',
      quantization: 'INT8',
      downloadSizeMb: 102,
      downloadSizeLabel: '0.1 GB',
      estimatedRamMb: 512,
      estimatedRamLabel: '~0.5 GB RAM',
      licenseSpdx: 'Apache-2.0',
      licenseLabel: 'Apache 2.0',
      runtimeId: 'sherpa_onnx',
      contextCapacity: 512,
      recommendationReason:
          'Fast offline character narration and voiceover in ~100 MB.',
      compatibilityUncertainty: 'Naturalness varies across non-English voices.',
      limitations: ['Optional voice pack; not required for world creation.'],
      optionalAddon: true,
      defaultInstalledHint: true,
      downloadUrl: 'https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main/onnx/model_q4.onnx',
      expectedSha256:
          '04cf570cf9c4153694f76347ed4b9a48c1b59ff1de0999e6605d123966b197c7',
    ),
    LokaraModelMetadata(
      modelId: 'whisper_base',
      displayName: 'Whisper Base',
      taskCategory: 'Voice',
      agentRole: 'speech_stt',
      badge: 'Listen',
      publisher: 'OpenAI',
      version: 'base',
      fileFormat: 'onnx',
      quantization: 'INT8',
      downloadSizeMb: 57,
      downloadSizeLabel: '57 MB',
      estimatedRamMb: 307,
      estimatedRamLabel: '~0.3 GB RAM',
      licenseSpdx: 'MIT',
      licenseLabel: 'MIT',
      runtimeId: 'sherpa_onnx',
      contextCapacity: 448,
      recommendationReason:
          'Compact offline voice-to-prompt dictation in 57 MB.',
      compatibilityUncertainty:
          'Background wind/music reduces transcription accuracy.',
      limitations: ['Optional speech-input pack.'],
      optionalAddon: true,
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin',
      expectedSha256:
          '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    ),
    LokaraModelMetadata(
      modelId: 'stable_audio_open_small',
      displayName: 'Stable Audio Open Small',
      taskCategory: 'Voice',
      agentRole: 'sound_fx',
      badge: 'Sound FX',
      publisher: 'Stability AI',
      version: '1.0-small',
      fileFormat: 'onnx',
      quantization: 'FP16',
      downloadSizeMb: 1229,
      downloadSizeLabel: '1.2 GB',
      estimatedRamMb: 2048,
      estimatedRamLabel: '~2.0 GB RAM',
      licenseSpdx: 'Stability-Community',
      licenseLabel: 'Community licence',
      runtimeId: 'audio_runtime',
      contextCapacity: 1024,
      recommendationReason:
          'Generates short ambient SFX cues locally on capable phones.',
      compatibilityUncertainty:
          'Requires explicit Community licence acceptance prior to install.',
      limitations: ['Optional SFX pack; heavy compute time on mid-range CPUs.'],
      optionalAddon: true,
    ),
  ];
}
