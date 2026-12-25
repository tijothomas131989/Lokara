import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'lokara_ai_runtime_client.dart';
import 'lokara_pipeline_models.dart';
import 'lokara_world_bundle_store.dart';
import 'lokara_world_gen_models.dart';

/// Lifecycle status of a persistent background creation / draft recovery session.
enum LokaraWorkStatus { running, readyToReview, draft, error, completed }

/// Authoritative snapshot of any in-progress or resumable creation flow
/// (New Project, New Story, New Scene, Generate World, Create Character, Create Environment).
///
/// Survives page navigation, tab switches, backgrounding, AND app restarts.
class LokaraWorkSession {
  const LokaraWorkSession({
    required this.sessionId,
    required this.kind,
    required this.projectId,
    required this.projectTitle,
    required this.title,
    required this.stage,
    required this.status,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.statusMessage = '',
    this.progress = 0.0,
    this.activeTaskId,
    this.activeModelId,
    this.tokensGenerated = 0,
    this.elapsedMs = 0,
    this.tokPerSec = 0.0,
    this.rssMb = 0,
    this.streamedText = '',
    this.error,
    this.payload = const <String, dynamic>{},
  });

  final String sessionId;
  final LokaraPipelineKind kind;
  final String projectId;
  final String projectTitle;
  final String title;
  final String stage;
  final LokaraWorkStatus status;
  final String statusMessage;
  final double progress;
  final String? activeTaskId;
  final String? activeModelId;
  final int tokensGenerated;
  final int elapsedMs;
  final double tokPerSec;
  final int rssMb;
  final String streamedText;
  final String? error;
  final Map<String, dynamic> payload;
  final String createdAtUtc;
  final String updatedAtUtc;

  bool get isResumable => status != LokaraWorkStatus.completed;

  LokaraWorkSession copyWith({
    String? title,
    String? stage,
    LokaraWorkStatus? status,
    String? statusMessage,
    double? progress,
    String? activeTaskId,
    bool clearActiveTaskId = false,
    String? activeModelId,
    int? tokensGenerated,
    int? elapsedMs,
    double? tokPerSec,
    int? rssMb,
    String? streamedText,
    String? error,
    bool clearError = false,
    Map<String, dynamic>? payload,
    String? updatedAtUtc,
  }) => LokaraWorkSession(
    sessionId: sessionId,
    kind: kind,
    projectId: projectId,
    projectTitle: projectTitle,
    title: title ?? this.title,
    stage: stage ?? this.stage,
    status: status ?? this.status,
    statusMessage: statusMessage ?? this.statusMessage,
    progress: (progress ?? this.progress).clamp(0.0, 1.0),
    activeTaskId: clearActiveTaskId
        ? null
        : (activeTaskId ?? this.activeTaskId),
    activeModelId: activeModelId ?? this.activeModelId,
    tokensGenerated: tokensGenerated ?? this.tokensGenerated,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    tokPerSec: tokPerSec ?? this.tokPerSec,
    rssMb: rssMb ?? this.rssMb,
    streamedText: streamedText ?? this.streamedText,
    error: clearError ? null : (error ?? this.error),
    payload: payload ?? this.payload,
    createdAtUtc: createdAtUtc,
    updatedAtUtc: updatedAtUtc ?? DateTime.now().toUtc().toIso8601String(),
  );

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'kind': kind.routeKey,
    'projectId': projectId,
    'projectTitle': projectTitle,
    'title': title,
    'stage': stage,
    'status': status.name,
    'statusMessage': statusMessage,
    'progress': progress,
    'activeTaskId': activeTaskId,
    'activeModelId': activeModelId,
    'tokensGenerated': tokensGenerated,
    'elapsedMs': elapsedMs,
    'tokPerSec': tokPerSec,
    'rssMb': rssMb,
    'streamedText': streamedText,
    'error': error,
    'payload': payload,
    'createdAtUtc': createdAtUtc,
    'updatedAtUtc': updatedAtUtc,
  };

  factory LokaraWorkSession.fromJson(Map<String, dynamic> j) {
    final kindKey =
        (j['kind'] as String?) ?? LokaraPipelineKind.generateWorld.routeKey;
    final kind = LokaraPipelineKind.values.firstWhere(
      (k) => k.routeKey == kindKey,
      orElse: () => LokaraPipelineKind.generateWorld,
    );
    final statusKey = (j['status'] as String?) ?? LokaraWorkStatus.draft.name;
    final status = LokaraWorkStatus.values.firstWhere(
      (s) => s.name == statusKey,
      orElse: () => LokaraWorkStatus.draft,
    );
    return LokaraWorkSession(
      sessionId: (j['sessionId'] as String?) ?? 'session_unknown',
      kind: kind,
      projectId: (j['projectId'] as String?) ?? 'mountain_valley_01',
      projectTitle: (j['projectTitle'] as String?) ?? 'Project',
      title: (j['title'] as String?) ?? kind.title,
      stage: (j['stage'] as String?) ?? '0',
      status: status,
      statusMessage: (j['statusMessage'] as String?) ?? '',
      progress: ((j['progress'] as num?) ?? 0.0).toDouble().clamp(0.0, 1.0),
      activeTaskId: j['activeTaskId'] as String?,
      activeModelId: j['activeModelId'] as String?,
      tokensGenerated: ((j['tokensGenerated'] as num?) ?? 0).toInt(),
      elapsedMs: ((j['elapsedMs'] as num?) ?? 0).toInt(),
      tokPerSec: ((j['tokPerSec'] as num?) ?? 0.0).toDouble(),
      rssMb: ((j['rssMb'] as num?) ?? 0).toInt(),
      streamedText: (j['streamedText'] as String?) ?? '',
      error: j['error'] as String?,
      payload: j['payload'] is Map
          ? Map<String, dynamic>.from(j['payload'] as Map)
          : const <String, dynamic>{},
      createdAtUtc:
          (j['createdAtUtc'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      updatedAtUtc:
          (j['updatedAtUtc'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
    );
  }
}

/// Global persistent recovery & background AI task coordinator owned by [LokaraStudioController].
///
/// Key guarantees:
/// - **Zero cancellation on navigation:** Leaving any creation page ONLY detaches UI widgets.
/// - **Single source of truth:** All live `llama.cpp` / ONNX events stream here first, so even if
///   a screen is closed when generation finishes, the plan/text is parsed, saved to disk, and
///   surfaced as **Ready to Review** on Home, Projects, and Studio Hub.
/// - **Crash/restart recovery:** Persists atomically to `<runtimeDataDir>/recovery/work_sessions.json`
///   and reconciles with Android `LokaraInferenceService`'s disk checkpoint on startup/resume.
class LokaraWorkSessionManager extends ChangeNotifier {
  final Map<String, LokaraWorkSession> _sessions =
      <String, LokaraWorkSession>{};
  String _dataRoot = '';
  StreamSubscription<LokaraAiRuntimeEvent>? _runtimeSub;
  Timer? _persistDebounce;
  bool _dirty = false;

  String get dataRoot => _dataRoot;

  /// All unfinished/resumable sessions sorted with `running` & `readyToReview` first, then newest.
  List<LokaraWorkSession> get activeSessions {
    final list = _sessions.values.where((s) => s.isResumable).toList();
    list.sort((a, b) {
      int rank(LokaraWorkStatus s) => switch (s) {
        LokaraWorkStatus.running => 0,
        LokaraWorkStatus.readyToReview => 1,
        LokaraWorkStatus.error => 2,
        LokaraWorkStatus.draft => 3,
        LokaraWorkStatus.completed => 4,
      };
      final r = rank(a.status).compareTo(rank(b.status));
      if (r != 0) return r;
      return b.updatedAtUtc.compareTo(a.updatedAtUtc);
    });
    return list;
  }

  List<LokaraWorkSession> sessionsForProject(String projectId) =>
      activeSessions.where((s) => s.projectId == projectId).toList();

  LokaraWorkSession? sessionById(String sessionId) => _sessions[sessionId];

  LokaraWorkSession? latestForKind(
    LokaraPipelineKind kind, {
    String? projectId,
  }) {
    for (final s in activeSessions) {
      if (s.kind == kind && (projectId == null || s.projectId == projectId)) {
        return s;
      }
    }
    return null;
  }

  LokaraWorkSession? sessionForTask(String taskId) {
    if (taskId.isEmpty) return null;
    for (final s in _sessions.values) {
      if (s.activeTaskId == taskId) return s;
    }
    return null;
  }

  File? get _storeFile =>
      _dataRoot.isEmpty ? null : File('$_dataRoot/recovery/work_sessions.json');

  Future<void> configure(String dataRoot) async {
    if (dataRoot.isEmpty) return;
    _dataRoot = dataRoot;
    await _loadFromDisk();
    _attachRuntimeStream();
    await reconcileWithNativeRuntime();
  }

  void _attachRuntimeStream() {
    if (_runtimeSub != null) return;
    _runtimeSub = LokaraAiRuntimeClient.events().listen(_handleRuntimeEvent);
  }

  Future<void> _loadFromDisk() async {
    final file = _storeFile;
    if (file == null || !await file.exists()) return;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['sessions'] is List) {
        _sessions.clear();
        for (final entry in (decoded['sessions'] as List<dynamic>)) {
          if (entry is Map) {
            final s = LokaraWorkSession.fromJson(
              Map<String, dynamic>.from(entry),
            );
            if (s.isResumable) {
              _sessions[s.sessionId] = s;
            }
          }
        }
        notifyListeners();
      }
    } catch (_) {
      // Corrupt recovery file should never block app startup.
    }
  }

  void _schedulePersist({bool immediate = false}) {
    _dirty = true;
    if (immediate) {
      _persistDebounce?.cancel();
      _persistDebounce = null;
      unawaited(_flushToDisk());
      return;
    }
    _persistDebounce ??= Timer(const Duration(milliseconds: 600), () {
      _persistDebounce = null;
      unawaited(_flushToDisk());
    });
  }

  int _flushSeq = 0;
  bool _flushing = false;

  Future<void>? _activeFlush;

  /// Deterministically flushes pending recovery writes to disk.
  Future<void> flushNow() async {
    _persistDebounce?.cancel();
    _persistDebounce = null;
    if (_activeFlush != null) {
      await _activeFlush;
    }
    if (_dirty) {
      await _flushToDisk();
    }
  }

  Future<void> _flushToDisk() async {
    final file = _storeFile;
    if (file == null || !_dirty || _flushing) return;
    _flushing = true;
    final done = Completer<void>();
    _activeFlush = done.future;
    try {
      while (_dirty) {
        _dirty = false;
        await file.parent.create(recursive: true);
        final seq = _flushSeq++;
        final tmp = File(
          '${file.path}.${DateTime.now().microsecondsSinceEpoch}.$seq.tmp',
        );
        final payload = jsonEncode({
          'schema_version': 'lokara.work_sessions.v1',
          'updated_at_utc': DateTime.now().toUtc().toIso8601String(),
          'sessions': _sessions.values
              .where((s) => s.isResumable)
              .map((s) => s.toJson())
              .toList(),
        });
        await tmp.writeAsString(payload, flush: true);
        await tmp.rename(file.path);
      }
    } catch (_) {
      // Best-effort local recovery write.
    } finally {
      _flushing = false;
      _activeFlush = null;
      done.complete();
    }
  }

  void upsertSession(LokaraWorkSession session, {bool immediate = false}) {
    _sessions[session.sessionId] = session;
    notifyListeners();
    _schedulePersist(immediate: immediate);
  }

  void updateSession(
    String sessionId,
    LokaraWorkSession Function(LokaraWorkSession current) updater, {
    bool immediate = false,
  }) {
    final existing = _sessions[sessionId];
    if (existing == null) return;
    _sessions[sessionId] = updater(existing);
    notifyListeners();
    _schedulePersist(immediate: immediate);
  }

  void markCompleted(String sessionId) {
    _sessions.remove(sessionId);
    notifyListeners();
    _schedulePersist(immediate: true);
  }

  Future<void> cancelRunningTask(String sessionId) async {
    final s = _sessions[sessionId];
    if (s == null) return;
    if (s.status == LokaraWorkStatus.running && s.activeTaskId != null) {
      await LokaraAiRuntimeClient.cancelActive();
    }
    _sessions[sessionId] = s.copyWith(
      status: LokaraWorkStatus.draft,
      clearActiveTaskId: true,
      statusMessage: s.streamedText.isNotEmpty
          ? 'Paused — partial output kept (${s.tokensGenerated} tokens)'
          : 'Cancelled by user — draft saved',
      clearError: true,
    );
    notifyListeners();
    _schedulePersist(immediate: true);
  }

  void discardSession(String sessionId) {
    final s = _sessions[sessionId];
    if (s != null &&
        s.status == LokaraWorkStatus.running &&
        s.activeTaskId != null) {
      unawaited(LokaraAiRuntimeClient.cancelActive());
    }
    _sessions.remove(sessionId);
    notifyListeners();
    _schedulePersist(immediate: true);
  }

  void _handleRuntimeEvent(LokaraAiRuntimeEvent ev) {
    final session = sessionForTask(ev.taskId);
    if (session == null) return;

    if (ev.type == 'phase') {
      final isPrefill = ev.phase == 'prefilling';
      final isLoad = ev.phase == 'loading';
      final p = isLoad
          ? 0.08
          : isPrefill
          ? 0.16
          : (session.progress < 0.2 ? 0.2 : session.progress);
      _sessions[session.sessionId] = session.copyWith(
        status: LokaraWorkStatus.running,
        statusMessage: ev.message ?? ev.phase ?? 'Running...',
        progress: p,
        rssMb: ev.rssMb > 0 ? ev.rssMb : session.rssMb,
        clearError: true,
      );
      notifyListeners();
      _schedulePersist(immediate: true);
      return;
    }

    if (ev.type == 'token') {
      final nextText = session.streamedText + (ev.text ?? '');
      final nextTokens = ev.tokensGenerated > 0
          ? ev.tokensGenerated
          : ev.tokenIndex + 1;
      final maxTok = ((session.payload['maxTokens'] as num?) ?? 1280).toInt();
      final p = (0.2 + (nextTokens / (maxTok > 0 ? maxTok : 1280)) * 0.72)
          .clamp(0.2, 0.94);
      final tps = ev.tokPerSec > 0 ? ev.tokPerSec : session.tokPerSec;
      _sessions[session.sessionId] = session.copyWith(
        status: LokaraWorkStatus.running,
        streamedText: nextText,
        tokensGenerated: nextTokens,
        elapsedMs: ev.elapsedMs > 0 ? ev.elapsedMs : session.elapsedMs,
        tokPerSec: tps,
        rssMb: ev.rssMb > 0 ? ev.rssMb : session.rssMb,
        progress: p,
        statusMessage: tps > 0
            ? 'Generating · $nextTokens tok · ${tps.toStringAsFixed(1)} tok/s'
            : 'Generating · $nextTokens tokens',
      );
      // Throttle UI notifications slightly during high-speed streaming.
      if (ev.tokenIndex % 4 == 0) {
        notifyListeners();
      }
      _schedulePersist();
      return;
    }

    if (ev.type == 'completed') {
      final nativeOut = ev.outputText?.trim() ?? '';
      final out = nativeOut.isNotEmpty
          ? nativeOut
          : session.streamedText.trim();
      final nextTokens = ev.tokensGenerated > 0
          ? ev.tokensGenerated
          : session.tokensGenerated;
      final nextElapsed = ev.elapsedMs > 0 ? ev.elapsedMs : session.elapsedMs;
      final nextTps = ev.tokPerSec > 0 ? ev.tokPerSec : session.tokPerSec;
      unawaited(
        _finalizeCompletedTask(
          session: session,
          outputText: out,
          tokensGenerated: nextTokens,
          elapsedMs: nextElapsed,
          tokPerSec: nextTps,
          peakRssMb: ev.peakRssMb > 0 ? ev.peakRssMb : session.rssMb,
        ),
      );
      return;
    }

    if (ev.type == 'cancelled') {
      final partial = (ev.outputText ?? session.streamedText).trim();
      _sessions[session.sessionId] = session.copyWith(
        status: LokaraWorkStatus.draft,
        clearActiveTaskId: true,
        streamedText: partial,
        tokensGenerated: ev.tokensGenerated > 0
            ? ev.tokensGenerated
            : session.tokensGenerated,
        elapsedMs: ev.elapsedMs > 0 ? ev.elapsedMs : session.elapsedMs,
        statusMessage: 'Paused — draft & partial text saved',
      );
      notifyListeners();
      _schedulePersist(immediate: true);
      return;
    }

    if (ev.type == 'error') {
      final msg = ev.message ?? 'AI task stopped unexpectedly.';
      _sessions[session.sessionId] = session.copyWith(
        status: LokaraWorkStatus.error,
        clearActiveTaskId: true,
        error: msg,
        statusMessage: msg,
      );
      notifyListeners();
      _schedulePersist(immediate: true);
    }
  }

  /// Parses & saves completed background output **even when the originating screen is closed**.
  Future<void> _finalizeCompletedTask({
    required LokaraWorkSession session,
    required String outputText,
    required int tokensGenerated,
    required int elapsedMs,
    required double tokPerSec,
    required int peakRssMb,
  }) async {
    final nextPayload = Map<String, dynamic>.from(session.payload);
    var nextStage = session.stage;
    var nextMsg =
        'Ready to review ($tokensGenerated tokens${tokPerSec > 0 ? ' · ${tokPerSec.toStringAsFixed(1)} tok/s' : ''})';
    var nextStatus = LokaraWorkStatus.readyToReview;
    String? nextError;

    if (session.kind == LokaraPipelineKind.generateWorld &&
        session.stage == 'generatingStory') {
      try {
        final reqJson = nextPayload['requestJson'];
        final req = reqJson is Map
            ? LokaraWorldGenRequest.fromJson(Map<String, dynamic>.from(reqJson))
            : null;
        if (req != null) {
          final modelId = session.activeModelId ?? 'minicpm5_1b';
          final parsed = LokaraWorldGenPlan.parseFromLlmOutput(
            rawText: outputText,
            request: req,
            storyModelId: modelId,
            tokensGenerated: tokensGenerated,
            storyElapsedMs: elapsedMs,
          );
          if (_dataRoot.isNotEmpty) {
            await LokaraWorldBundleStore.savePlan(
              _dataRoot,
              session.projectId,
              parsed,
            );
          }
          nextPayload['planJson'] = parsed.toJson();
          nextPayload['worldId'] = parsed.worldId;
          nextStage = 'reviewPlan';
          nextMsg = 'World story & plan ready — tap to review & approve';
        }
      } on FormatException catch (e) {
        nextStatus = LokaraWorkStatus.error;
        nextError = 'Generated output was incomplete or not valid JSON: $e';
        nextMsg = nextError;
      } catch (e) {
        nextStatus = LokaraWorkStatus.error;
        nextError = 'Failed to save generated world plan: $e';
        nextMsg = nextError;
      }
    } else if (session.kind == LokaraPipelineKind.generateWorld &&
        session.stage == 'building') {
      // Do NOT mark the whole 7-layer world build 100% finished when an individual
      // layer task (world_spec / upscale / depth) completes — keep building active!
      nextStatus = LokaraWorkStatus.running;
      nextMsg = 'Layer checkpoint saved — continuing world build...';
    }

    _sessions[session.sessionId] = session.copyWith(
      stage: nextStage,
      status: nextStatus,
      statusMessage: nextMsg,
      progress: nextStatus == LokaraWorkStatus.readyToReview
          ? 1.0
          : session.progress,
      clearActiveTaskId: true,
      streamedText: outputText,
      tokensGenerated: tokensGenerated,
      elapsedMs: elapsedMs,
      tokPerSec: tokPerSec,
      rssMb: peakRssMb,
      error: nextError,
      clearError: nextError == null,
      payload: nextPayload,
    );
    notifyListeners();
    _schedulePersist(immediate: true);
  }

  /// Queries Android `LokaraInferenceService`'s disk checkpoint on app boot / resume
  /// so no running or completed background generation is ever lost.
  Future<void> reconcileWithNativeRuntime() async {
    for (final s in _sessions.values.toList()) {
      final tid = s.activeTaskId;
      if (s.status != LokaraWorkStatus.running || tid == null || tid.isEmpty) {
        continue;
      }
      final native = await LokaraAiRuntimeClient.getTaskState(tid);
      if (native == null) continue;
      final status = (native['status'] as String?) ?? '';
      final out = (native['outputText'] as String?) ?? s.streamedText;
      final tokens = ((native['tokensGenerated'] as num?) ?? s.tokensGenerated)
          .toInt();
      final elapsed = ((native['elapsedMs'] as num?) ?? s.elapsedMs).toInt();
      final tps = ((native['tokPerSec'] as num?) ?? s.tokPerSec).toDouble();
      final rss = ((native['peakRssMb'] as num?) ?? s.rssMb).toInt();
      final msg = (native['message'] as String?) ?? s.statusMessage;

      if (status == 'completed') {
        await _finalizeCompletedTask(
          session: s,
          outputText: out,
          tokensGenerated: tokens,
          elapsedMs: elapsed,
          tokPerSec: tps,
          peakRssMb: rss,
        );
      } else if (status == 'error') {
        final err = (native['errorMessage'] as String?) ?? msg;
        _sessions[s.sessionId] = s.copyWith(
          status: LokaraWorkStatus.error,
          clearActiveTaskId: true,
          streamedText: out,
          tokensGenerated: tokens,
          elapsedMs: elapsed,
          error: err,
          statusMessage: err,
        );
        notifyListeners();
        _schedulePersist(immediate: true);
      } else if (status == 'cancelled') {
        _sessions[s.sessionId] = s.copyWith(
          status: LokaraWorkStatus.draft,
          clearActiveTaskId: true,
          streamedText: out,
          tokensGenerated: tokens,
          elapsedMs: elapsed,
          statusMessage: 'Paused — draft & partial output saved',
        );
        notifyListeners();
        _schedulePersist(immediate: true);
      } else if (status == 'running') {
        // Also check if the foreground service actually died (probe.busy == false).
        final probe = await LokaraAiRuntimeClient.probe();
        if (probe != null && !probe.busy) {
          _sessions[s.sessionId] = s.copyWith(
            status: LokaraWorkStatus.draft,
            clearActiveTaskId: true,
            streamedText: out,
            tokensGenerated: tokens,
            elapsedMs: elapsed,
            tokPerSec: tps,
            rssMb: rss,
            statusMessage:
                'Background run interrupted — tap Resume to continue ($tokens tokens saved)',
          );
        } else {
          _sessions[s.sessionId] = s.copyWith(
            streamedText: out,
            tokensGenerated: tokens,
            elapsedMs: elapsed,
            tokPerSec: tps,
            rssMb: rss,
            statusMessage: msg,
          );
        }
        notifyListeners();
        _schedulePersist(immediate: true);
      }
    }
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _runtimeSub?.cancel();
    super.dispose();
  }
}
