import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_model_hub.dart';
import '../../core/bridge/lokara_native_bridge.dart';
import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_ai_runtime_client.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_project_progress_report.dart';
import '../../core/pipelines/lokara_world_bundle_store.dart';
import '../../core/pipelines/lokara_world_gen_models.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';
import 'widgets/lokara_filament_world_preview_card.dart';

enum _WorldGenStage {
  concept,
  generatingStory,
  reviewPlan,
  building,
  finalReview,
}

/// Real end-to-end **Generate World** pipeline backed by Android `llama.cpp v1.2.0`
/// (zero-copy SAF GGUF loading + fast CPU sampling), ONNX Runtime `1.32.0`,
/// atomic checkpoints under `projects/<id>/worlds/<worldId>/`, persistent
/// background recovery via [LokaraWorkSessionManager], and the PBR viewport.
///
/// Flow:
/// 1. Concept Entry: World Name, Concept description, **6 Theme Cards** (`Photorealistic` default), `Start`.
/// 2. Convert input + **32-model original roster** into compact JSON prompt.
/// 3. Check Story LLM `READY` on phone memory (else prompt Download / Import / Use Another Model).
/// 4. Stream real story + world bible + element-to-model allocation schema from `llama.cpp`
///    (runs persistently in background — leaving the page never cancels or loses output!).
/// 5. **User Read & Approve Gate** (swap/download/skip any model, inspect raw JSON, regenerate).
/// 6. **Sequential Layer-by-Layer Builder** (`max 1 resident model`, atomic checkpoint after each layer).
/// 7. **Final User Review Gate** (provenance audit + open assembled PBR world in World Editor).
class WorldGeneratorPipelineScreen extends StatefulWidget {
  const WorldGeneratorPipelineScreen({
    super.key,
    required this.controller,
    this.resumeSession,
    this.onBack,
    this.onOpenModelHub,
    this.onOpenWorldEditor,
  });

  final LokaraStudioController controller;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenWorldEditor;

  @override
  State<WorldGeneratorPipelineScreen> createState() =>
      _WorldGeneratorPipelineScreenState();
}

class _WorldGeneratorPipelineScreenState
    extends State<WorldGeneratorPipelineScreen> {
  final _nameCtrl = TextEditingController();
  final _conceptCtrl = TextEditingController();

  _WorldGenStage _stage = _WorldGenStage.concept;
  LokaraWorldTheme _theme = LokaraWorldTheme.photorealistic;
  String? _selectedStoryModelId;

  LokaraWorldGenRequest? _request;
  LokaraWorldGenPlan? _plan;
  String _activePhaseText = '';
  final StringBuffer _streamedText = StringBuffer();
  String? _runtimeError;
  int _liveRssMb = 0;
  int _liveAvailRamMb = 0;
  int _liveTokens = 0;
  int _liveElapsedMs = 0;
  double _liveTokPerSec = 0.0;
  bool _runningTask = false;
  bool _cancelRequested = false;

  int _buildActiveStepIdx = -1;
  double _buildActiveStepFraction = 0.0;
  int _buildElapsedMs = 0;
  DateTime? _buildStartedAt;
  Timer? _buildElapsedTimer;
  String? _buildTransitionLabel;
  String? _lastUnloadedModelId;
  String? _builtGlbPath;
  String? _builtVistaPath;
  String? _builtUpscaledPath;
  String? _builtDepthPath;
  final GlobalKey<LokaraFilamentWorldPreviewCardState> _previewKey =
      GlobalKey<LokaraFilamentWorldPreviewCardState>();

  StreamSubscription<LokaraAiRuntimeEvent>? _runtimeSub;
  Completer<LokaraAiRuntimeEvent>? _activeTaskCompleter;
  String _activeTaskId = '';
  late String _sessionId;
  bool _restoring = false;

  static const _preferredStoryModels = [
    'phi_4_mini_3_8b',
    'granite_4_1_3b',
    'ministral_3_3b',
    'smollm3_3b',
    'gemma_4_e2b',
    'qwen3_5_2b',
    'granite_4_0_h_1b',
    'gemma_3_1b_it',
    'minicpm5_1b',
  ];

  LokaraModelManager get _models => widget.controller.modelManager;
  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;
  List<LokaraWorldGenPlan> _savedDrafts = const [];

  @override
  void initState() {
    super.initState();
    final existing =
        widget.resumeSession ??
        _sessions.latestForKind(
          LokaraPipelineKind.generateWorld,
          projectId: widget.controller.activeProject.projectId,
        );
    _sessionId =
        existing?.sessionId ?? 'world_${DateTime.now().millisecondsSinceEpoch}';
    _runtimeSub = LokaraAiRuntimeClient.events().listen(_onRuntimeEvent);
    _sessions.addListener(_onSessionsChanged);
    _nameCtrl.addListener(_onDraftInputChanged);
    _conceptCtrl.addListener(_onDraftInputChanged);
    _pickDefaultReadyStoryModel();
    if (existing != null) {
      _restoreFromSession(existing);
    }
    _loadSavedDrafts();
  }

  void _onDraftInputChanged() {
    if (_restoring || _stage != _WorldGenStage.concept) return;
    final name = _nameCtrl.text.trim();
    final concept = _conceptCtrl.text.trim();
    if (name.isEmpty && concept.isEmpty) return;
    _saveDraftSession(status: LokaraWorkStatus.draft, message: 'Draft saved');
  }

  void _restoreFromSession(LokaraWorkSession s) {
    _restoring = true;
    final p = s.payload;
    _nameCtrl.text = (p['worldName'] as String?) ?? '';
    _conceptCtrl.text = (p['concept'] as String?) ?? '';
    _theme = LokaraWorldTheme.fromId(p['theme'] as String?);
    if (p['storyModelId'] is String &&
        (p['storyModelId'] as String).isNotEmpty) {
      _selectedStoryModelId = p['storyModelId'] as String;
    }
    if (p['requestJson'] is Map) {
      _request = LokaraWorldGenRequest.fromJson(
        Map<String, dynamic>.from(p['requestJson'] as Map),
      );
    }
    _streamedText
      ..clear()
      ..write(s.streamedText);
    _activeTaskId = s.activeTaskId ?? '';
    _activePhaseText = s.statusMessage;
    _liveTokens = s.tokensGenerated;
    _liveElapsedMs = s.elapsedMs;
    _liveTokPerSec = s.tokPerSec;
    _liveRssMb = s.rssMb;
    _runtimeError = s.error;
    _runningTask = s.status == LokaraWorkStatus.running;
    _stage = switch (s.stage) {
      'generatingStory' => _WorldGenStage.generatingStory,
      'reviewPlan' => _WorldGenStage.reviewPlan,
      'building' => _WorldGenStage.building,
      'finalReview' => _WorldGenStage.finalReview,
      _ => _WorldGenStage.concept,
    };
    _restoring = false;

    final worldId = (p['worldId'] as String?) ?? _request?.worldId;
    if (worldId != null && worldId.isNotEmpty) {
      unawaited(_loadPlanIntoState(worldId, s.projectId));
    }
  }

  Future<void> _loadPlanIntoState(String worldId, String projectId) async {
    final loaded = await LokaraWorldBundleStore.loadPlan(
      widget.controller.runtimeDataDir,
      projectId,
      worldId,
    );
    if (!mounted || loaded == null) return;
    final dir = LokaraWorldBundleStore.bundleDir(
      widget.controller.runtimeDataDir,
      projectId,
      worldId,
    ).path;
    final glb = File('$dir/scene/world.glb');
    final vista = File('$dir/plates/key_vista.png');
    final upscaled = File('$dir/plates/key_vista_4x.png');
    final depth = File('$dir/maps/depth_relief.png');
    setState(() {
      _plan = loaded;
      if (glb.existsSync()) _builtGlbPath = glb.path;
      if (vista.existsSync()) _builtVistaPath = vista.path;
      if (upscaled.existsSync()) _builtUpscaledPath = upscaled.path;
      if (depth.existsSync()) _builtDepthPath = depth.path;
      if (_stage == _WorldGenStage.generatingStory && !_runningTask) {
        _stage = loaded.approved
            ? _WorldGenStage.building
            : _WorldGenStage.reviewPlan;
      }
    });
  }

  void _onSessionsChanged() {
    if (!mounted) return;
    final s = _sessions.sessionById(_sessionId);
    if (s == null) return;
    // Sync background completions / progress even if we navigated away & came back!
    if (_stage == _WorldGenStage.generatingStory) {
      if (s.status == LokaraWorkStatus.readyToReview &&
          s.stage == 'reviewPlan') {
        final worldId = s.payload['worldId'] as String?;
        setState(() {
          _runningTask = false;
          _activePhaseText = s.statusMessage;
          _liveTokens = s.tokensGenerated;
          _liveElapsedMs = s.elapsedMs;
          _liveTokPerSec = s.tokPerSec;
          _liveRssMb = s.rssMb;
          _runtimeError = null;
          _stage = _WorldGenStage.reviewPlan;
        });
        if (worldId != null && worldId.isNotEmpty) {
          unawaited(_loadPlanIntoState(worldId, s.projectId));
        }
      } else if (s.status == LokaraWorkStatus.error) {
        setState(() {
          _runningTask = false;
          _runtimeError = s.error ?? s.statusMessage;
        });
      } else if (s.status == LokaraWorkStatus.draft && _runningTask) {
        setState(() {
          _runningTask = false;
          _activePhaseText = s.statusMessage;
        });
      } else if (s.status == LokaraWorkStatus.running &&
          _activeTaskCompleter == null) {
        setState(() {
          _activePhaseText = s.statusMessage;
          _liveTokens = s.tokensGenerated;
          _liveElapsedMs = s.elapsedMs;
          _liveTokPerSec = s.tokPerSec;
          _liveRssMb = s.rssMb;
          if (s.streamedText.length > _streamedText.length) {
            _streamedText
              ..clear()
              ..write(s.streamedText);
          }
        });
      }
    }
  }

  void _saveDraftSession({
    required LokaraWorkStatus status,
    required String message,
    String? taskId,
    bool clearTaskId = false,
    String? modelId,
    double progress = 0.0,
    bool immediate = false,
  }) {
    final activeProj = widget.controller.activeProject;
    final title = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : 'Untitled World';
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    final payload = <String, dynamic>{
      ...(existing?.payload ?? const <String, dynamic>{}),
      'worldName': _nameCtrl.text.trim(),
      'concept': _conceptCtrl.text.trim(),
      'theme': _theme.id,
      'storyModelId': modelId ?? _selectedStoryModelId,
      if (_request != null) 'requestJson': _request!.toJson(),
      if (_plan != null) 'worldId': _plan!.worldId,
      if (_request != null) 'worldId': _request!.worldId,
      'maxTokens': 1280,
    };
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.generateWorld,
        projectId: activeProj.projectId,
        projectTitle: activeProj.title,
        title: title,
        stage: _stage.name,
        status: status,
        statusMessage: message,
        progress: progress,
        activeTaskId: clearTaskId ? null : (taskId ?? existing?.activeTaskId),
        activeModelId:
            modelId ?? existing?.activeModelId ?? _selectedStoryModelId,
        tokensGenerated: _liveTokens,
        elapsedMs: _liveElapsedMs,
        tokPerSec: _liveTokPerSec,
        rssMb: _liveRssMb,
        streamedText: _streamedText.toString(),
        error: _runtimeError,
        payload: payload,
        createdAtUtc: existing?.createdAtUtc ?? now,
        updatedAtUtc: now,
      ),
      immediate: immediate,
    );
  }

  Future<void> _loadSavedDrafts() async {
    final drafts = await LokaraWorldBundleStore.listBundles(
      widget.controller.runtimeDataDir,
      widget.controller.activeProject.projectId,
    );
    if (!mounted) return;
    setState(() => _savedDrafts = drafts);
  }

  @override
  void dispose() {
    // IMPORTANT: Never cancel active background inference on navigation!
    // LokaraWorkSessionManager keeps listening and persists the finished plan.
    _buildElapsedTimer?.cancel();
    _sessions.removeListener(_onSessionsChanged);
    _runtimeSub?.cancel();
    _nameCtrl.dispose();
    _conceptCtrl.dispose();
    super.dispose();
  }

  void _pickDefaultReadyStoryModel() {
    for (final id in _preferredStoryModels) {
      if (_models.isInstalled(id)) {
        _selectedStoryModelId = id;
        return;
      }
    }
    _selectedStoryModelId = _preferredStoryModels.first;
  }

  void _onRuntimeEvent(LokaraAiRuntimeEvent ev) {
    if (!mounted || ev.taskId != _activeTaskId) return;
    if (ev.type == 'phase') {
      setState(() {
        _activePhaseText = ev.message ?? ev.phase ?? '';
        if (ev.availRamMb > 0) _liveAvailRamMb = ev.availRamMb;
        if (ev.rssMb > 0) _liveRssMb = ev.rssMb;
        if (_stage == _WorldGenStage.building) {
          if (ev.phase == 'loading') {
            _buildActiveStepFraction = 0.08;
          } else if (ev.phase == 'prefilling') {
            _buildActiveStepFraction = 0.16;
          } else if (_buildActiveStepFraction < 0.20) {
            _buildActiveStepFraction = 0.20;
          }
        }
      });
    } else if (ev.type == 'token') {
      if (ev.text != null) {
        _streamedText.write(ev.text);
      }
      if (ev.tokensGenerated > 0) _liveTokens = ev.tokensGenerated;
      if (ev.elapsedMs > 0) _liveElapsedMs = ev.elapsedMs;
      if (ev.tokPerSec > 0) _liveTokPerSec = ev.tokPerSec;
      if (ev.rssMb > 0) _liveRssMb = ev.rssMb;
      if (_stage == _WorldGenStage.building && ev.tokensGenerated > 0) {
        _buildActiveStepFraction = (0.18 + (ev.tokensGenerated / 640.0) * 0.76)
            .clamp(0.18, 0.94);
      }
      if (ev.tokenIndex % 4 == 0) {
        setState(() {});
      }
    } else if (ev.type == 'completed' ||
        ev.type == 'cancelled' ||
        ev.type == 'error') {
      if (ev.peakRssMb > 0) _liveRssMb = ev.peakRssMb;
      if (ev.tokPerSec > 0) _liveTokPerSec = ev.tokPerSec;
      if (ev.elapsedMs > 0) _liveElapsedMs = ev.elapsedMs;
      if (ev.tokensGenerated > 0) _liveTokens = ev.tokensGenerated;
      if (_activeTaskCompleter != null && !_activeTaskCompleter!.isCompleted) {
        _activeTaskCompleter!.complete(ev);
      }
    } else if (ev.type == 'unloaded') {
      if (ev.modelId.isNotEmpty) {
        _lastUnloadedModelId = ev.modelId;
      }
      if (ev.ramAfterMb > 0) {
        setState(() => _liveAvailRamMb = ev.ramAfterMb);
      }
    }
  }

  List<LokaraModelMetadata> _readyGgufModels() => _models.catalog
      .where(
        (m) => m.runtimeId == 'llama.cpp' && _models.isInstalled(m.modelId),
      )
      .toList();

  Future<String?> _showMissingModelSheet({
    required String targetModelId,
    required String roleLabel,
    bool allowSkip = false,
  }) async {
    final meta = _models.findById(targetModelId);
    final loc = _models.locationFor(targetModelId);
    final readyAlternatives = _models.catalog
        .where(
          (m) =>
              m.modelId != targetModelId &&
              !m.isLaptopPack &&
              !m.isSourceOnly &&
              _models.isInstalled(m.modelId),
        )
        .toList();

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final c = LokaraColors.of(ctx);
        final statusText = loc?.needsRelink == true
            ? (loc!.status == LokaraModelLocationStatus.permissionLost
                  ? 'Android revoked access to this file on phone memory. Relink or pick another model.'
                  : 'File moved or deleted from phone memory. Relink or download again.')
            : 'This model is not available on phone memory yet.';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Model Needed — $roleLabel',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${meta?.displayName ?? targetModelId} (${meta?.downloadSizeLabel ?? 'unknown size'})\n$statusText',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  if (meta != null && meta.hasVerifiedPin)
                    LokaraBevelButton(
                      label: 'Download ${meta.displayName}',
                      icon: Icons.download_rounded,
                      minHeight: 46,
                      onPressed: () {
                        _models.startDownload(
                          modelId: meta.modelId,
                          availableStorageMb:
                              widget.controller.deviceAvailStorageMb,
                        );
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Downloading ${meta.displayName} to Download/LOKARA/Models/. Check Model Hub for progress.',
                            ),
                          ),
                        );
                      },
                    ),
                  if (meta != null && !meta.hasVerifiedPin)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.hub_outlined, size: 17),
                      label: const Text('Open Model Hub (No direct pin)'),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        widget.onOpenModelHub?.call();
                      },
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.folder_open_outlined, size: 17),
                    label: const Text('Import / Relink From Phone Memory'),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await _models.importModelForCategory(
                        meta?.taskCategory ?? 'Story',
                        modelId: targetModelId,
                      );
                      if (mounted) setState(() {});
                    },
                  ),
                  if (readyAlternatives.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Or use another READY model on this device:',
                      style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final alt in readyAlternatives)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          tileColor: c.cardMiddle,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: c.cardBorder.withValues(alpha: 0.5),
                            ),
                          ),
                          leading: Icon(
                            Icons.check_circle_rounded,
                            color: c.success,
                            size: 18,
                          ),
                          title: Text(
                            alt.displayName,
                            style: TextStyle(
                              color: c.heading,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '${alt.taskCategory} · ${alt.estimatedRamLabel}',
                            style: TextStyle(color: c.textMuted, fontSize: 11),
                          ),
                          trailing: Text(
                            'Use',
                            style: TextStyle(
                              color: LokaraConceptPalette.goldMid(ctx),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onTap: () => Navigator.of(ctx).pop(alt.modelId),
                        ),
                      ),
                  ],
                  if (allowSkip) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop('__SKIP__'),
                      child: const Text('Skip This Layer'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _startPipeline() async {
    final name = _nameCtrl.text.trim();
    final concept = _conceptCtrl.text.trim();
    if (name.isEmpty || concept.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Enter both a world name and a concept description.'),
        ),
      );
      return;
    }

    // 1. Verify Story LLM is actually READY on phone memory before starting!
    var storyModelId = _selectedStoryModelId ?? _preferredStoryModels.first;
    if (!_models.isInstalled(storyModelId)) {
      final ready = _readyGgufModels();
      if (ready.isNotEmpty) {
        storyModelId = ready.first.modelId;
        setState(() => _selectedStoryModelId = storyModelId);
      } else {
        final chosen = await _showMissingModelSheet(
          targetModelId: storyModelId,
          roleLabel: 'Story & World Architect',
        );
        if (!mounted || chosen == null || chosen == '__SKIP__') return;
        storyModelId = chosen;
        setState(() => _selectedStoryModelId = storyModelId);
      }
    }

    // 2. Build real JSON prompt embedding ALL 29 original LOKARA models & live status.
    final worldId =
        '${LokaraPipelineWorkspaceStore.safeId(name)}_${DateTime.now().millisecondsSinceEpoch % 100000}';
    final request = LokaraWorldGenRequest(
      worldId: worldId,
      worldName: name,
      concept: concept,
      theme: _theme,
      languageCode: widget.controller.appSettings.activeLanguageCode,
      totalRamMb: widget.controller.deviceTotalRamMb,
      availRamMb: widget.controller.deviceAvailRamMb,
      qualityTier: widget.controller.appSettings.defaultQuality,
      roster: LokaraWorldGenRequest.buildRoster(_models),
      createdAtUtc: DateTime.now().toUtc().toIso8601String(),
    );
    await LokaraWorldBundleStore.saveRequest(
      widget.controller.runtimeDataDir,
      widget.controller.activeProject.projectId,
      request,
    );

    if (!mounted) return;
    setState(() {
      _request = request;
      _plan = null;
      _runtimeError = null;
      _streamedText.clear();
      _liveTokens = 0;
      _liveElapsedMs = 0;
      _liveTokPerSec = 0.0;
      _activePhaseText = 'Probing native llama.cpp runtime...';
      _runningTask = true;
      _cancelRequested = false;
      _stage = _WorldGenStage.generatingStory;
    });
    _saveDraftSession(
      status: LokaraWorkStatus.running,
      message: 'Probing native llama.cpp runtime...',
      modelId: storyModelId,
      progress: 0.05,
      immediate: true,
    );

    // 3. Probe real native Android llama.cpp runtime (ZERO fake fallback output!).
    final probe = await LokaraAiRuntimeClient.probe();
    if (!mounted) return;
    if (probe == null || !probe.llamaAvailable) {
      final errMsg = probe == null
          ? 'Native AI runtime is unavailable on this host. Run this APK on an arm64-v8a Android device to execute llama.cpp.'
          : 'Native liblokara_llama.so failed to load: ${probe.llamaError ?? 'unknown error'}.';
      setState(() {
        _runningTask = false;
        _runtimeError = errMsg;
      });
      _saveDraftSession(
        status: LokaraWorkStatus.error,
        message: errMsg,
        modelId: storyModelId,
        clearTaskId: true,
        immediate: true,
      );
      return;
    }

    // 4. Launch real foreground llama.cpp inference in fast CPU mode!
    // Uses grammar='' so Qwen3.5 (248,320 vocab) never stalls checking GBNF regex
    // against a quarter-million tokens per step; LokaraWorldGenPlan.parseFromLlmOutput
    // safely extracts JSON from raw or markdown-fenced output.
    final taskId = 'story_${DateTime.now().millisecondsSinceEpoch}';
    final completer = Completer<LokaraAiRuntimeEvent>();
    setState(() {
      _activeTaskId = taskId;
      _activeTaskCompleter = completer;
      _liveAvailRamMb = probe.availRamMb;
      _liveRssMb = probe.processRssMb;
    });
    _saveDraftSession(
      status: LokaraWorkStatus.running,
      message: 'Loading $storyModelId into RAM...',
      taskId: taskId,
      modelId: storyModelId,
      progress: 0.08,
      immediate: true,
    );

    try {
      final compactPrompt = request.toLlmPromptJson();
      await LokaraAiRuntimeClient.runLlm(
        taskId: taskId,
        modelId: storyModelId,
        systemPrompt: LokaraWorldGenGrammar.storyArchitectSystemPrompt,
        userPrompt: compactPrompt,
        grammar: '',
        maxTokens: 1600,
        contextTokens: 3072,
        temperature: 0.35,
      );
      final done = await completer.future;
      if (!mounted) return;
      _activeTaskCompleter = null;

      if (done.type == 'cancelled') {
        setState(() {
          _runningTask = false;
          _runtimeError =
              'Generation paused. Your draft is saved to resume anytime.';
        });
        return;
      }
      if (done.type == 'error') {
        setState(() {
          _runningTask = false;
          _runtimeError = done.message ?? 'Model inference failed.';
        });
        return;
      }

      // Single authoritative writer: LokaraWorkSessionManager receives the exact
      // same `completed` event globally, parses the JSON, saves `00_story_plan.json`
      // atomically once, and notifies `_onSessionsChanged()` to advance to `reviewPlan`.
      // Fall back to parsing directly here only if the manager isn't configured yet.
      if (_sessions.dataRoot.isEmpty) {
        final rawOut = (done.outputText ?? _streamedText.toString()).trim();
        final parsedPlan = LokaraWorldGenPlan.parseFromLlmOutput(
          rawText: rawOut,
          request: request,
          storyModelId: storyModelId,
          tokensGenerated: done.tokensGenerated,
          storyElapsedMs: done.elapsedMs,
        );
        if (!mounted) return;
        setState(() {
          _plan = parsedPlan;
          _runningTask = false;
          _stage = _WorldGenStage.reviewPlan;
        });
      }
    } catch (e) {
      if (!mounted) return;
      _activeTaskCompleter = null;
      setState(() {
        _runningTask = false;
        _runtimeError = e.toString();
      });
      _saveDraftSession(
        status: LokaraWorkStatus.error,
        message: e.toString(),
        clearTaskId: true,
        modelId: storyModelId,
        immediate: true,
      );
    }
  }

  String _transitionText(String nextEngineLabel) {
    final prev = _lastUnloadedModelId;
    if (prev != null && prev.isNotEmpty) {
      return 'Unloaded $prev → $nextEngineLabel';
    }
    return 'Active → $nextEngineLabel';
  }

  void _startBuildClock() {
    _buildElapsedTimer?.cancel();
    _buildStartedAt = DateTime.now();
    _buildElapsedMs = 0;
    _buildElapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_runningTask || _buildStartedAt == null) return;
      setState(() {
        _buildElapsedMs = DateTime.now()
            .difference(_buildStartedAt!)
            .inMilliseconds;
      });
    });
  }

  void _stopBuildClock() {
    _buildElapsedTimer?.cancel();
    _buildElapsedTimer = null;
  }

  Future<void> _approveAndBuildWorld() async {
    if (_runningTask) return;
    final current = _plan;
    if (current == null) return;
    final approved = current.copyWith(approved: true);
    await LokaraWorldBundleStore.savePlan(
      widget.controller.runtimeDataDir,
      widget.controller.activeProject.projectId,
      approved,
    );
    if (!mounted) return;
    setState(() {
      _plan = approved;
      _stage = _WorldGenStage.building;
      _runningTask = true;
      _cancelRequested = false;
      _runtimeError = null;
      _buildActiveStepIdx = -1;
      _buildActiveStepFraction = 0.0;
      _liveTokPerSec = 0.0;
    });
    _startBuildClock();

    final pid = widget.controller.activeProject.projectId;
    final dataRoot = widget.controller.runtimeDataDir;
    final bundlePath = LokaraWorldBundleStore.bundleDir(
      dataRoot,
      pid,
      approved.worldId,
    ).path;
    var steps = List<LokaraWorldExecutionStep>.from(approved.executionSteps);

    final vistaFile = File('$bundlePath/plates/key_vista.png');
    String? lastVistaImagePath =
        _builtVistaPath ??
        (dataRoot.isNotEmpty && vistaFile.existsSync() ? vistaFile.path : null);
    final glbFile = File('$bundlePath/scene/world.glb');
    String? activeGlbPath =
        _builtGlbPath ??
        (dataRoot.isNotEmpty && glbFile.existsSync() ? glbFile.path : null);

    final rawLighting = approved.worldSpecs['lighting'];
    final Map<String, dynamic> lighting = rawLighting is Map
        ? Map<String, dynamic>.from(rawLighting)
        : const <String, dynamic>{};
    final envMood =
        lighting['time_of_day']?.toString() ??
        approved.theme.defaultLightingMood;
    final sunEl = lighting['sun_elevation_deg'] is num
        ? (lighting['sun_elevation_deg'] as num).toDouble()
        : 28.0;
    final fogDens = lighting['fog_density'] is num
        ? (lighting['fog_density'] as num).toDouble()
        : approved.theme.defaultFogDensity;

    Future<void> persistProgress(int activeIdx, String msg) async {
      await LokaraWorldBundleStore.savePlan(dataRoot, pid, _plan!);
      final overall = LokaraWorldBuildEtaEstimator.overallProgress(
        steps: steps,
        activeStepIndex: activeIdx,
        activeStepFraction: _buildActiveStepFraction,
      );
      _saveDraftSession(
        status: LokaraWorkStatus.running,
        message: msg,
        progress: overall,
        modelId: activeIdx >= 0 && activeIdx < steps.length
            ? steps[activeIdx].assignedModelId
            : null,
        immediate: true,
      );
    }

    await LokaraAiRuntimeClient.beginPipelineSession(
      label: 'Building ${approved.worldName}',
    );
    try {
      for (var i = 0; i < steps.length; i++) {
        if (!mounted || _cancelRequested) break;
        final step = steps[i];
        if (step.status == LokaraWorldStepStatus.checkpointed ||
            step.status == LokaraWorldStepStatus.skipped) {
          continue;
        }

        setState(() {
          _buildActiveStepIdx = i;
          _buildActiveStepFraction = 0.05;
          _liveTokPerSec = 0.0;
        });

        // Layer: Rust lokara_core procedural binary glTF 2.0 (.glb) world builder.
        if (step.assignedModelId == 'rust_world_builder') {
          final stepWatch = Stopwatch()..start();
          final outGlb = '$bundlePath/scene/world.glb';
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.running,
            usedModelId: 'rust_world_builder',
          );
          setState(() {
            _buildTransitionLabel = _transitionText('lokara_core (.glb)');
            _activePhaseText = 'Building smooth-normal Rust 3D world.glb...';
            _buildActiveStepFraction = 0.35;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await Future<void>.delayed(const Duration(milliseconds: 20));
          final mergedSpecs = Map<String, dynamic>.from(approved.worldSpecs);
          for (final layerName in const [
            'world_spec',
            'micro_detail_director',
          ]) {
            final layerFile = File('$bundlePath/layers/$layerName.json');
            if (!layerFile.existsSync()) continue;
            try {
              final decodedLayer = jsonDecode(await layerFile.readAsString());
              if (decodedLayer is Map) {
                final rawOut = decodedLayer['output_text']?.toString() ?? '';
                final parsedLayer = rawOut.trim().isNotEmpty
                    ? LokaraWorldGenPlan.decodeJsonObjectSafe(rawOut)
                    : null;
                if (parsedLayer != null && parsedLayer.isNotEmpty) {
                  mergedSpecs[layerName] = parsedLayer;
                }
              }
            } catch (_) {
              // Keep base approved world_specs if a specialist layer emitted partial text.
            }
          }
          final reqPayload = jsonEncode({
            'world_name': approved.worldName,
            'concept': _conceptCtrl.text.trim().isNotEmpty
                ? _conceptCtrl.text.trim()
                : approved.logline,
            'theme': approved.theme.id,
            'disallow_low_poly': approved.theme.disallowLowPoly,
            'quality_profile':
                widget.controller.activeProject.qualityTier.wireName,
            'seed': LokaraWorldGenPlan.stableSeedFromId(approved.worldId),
            'world_specs': mergedSpecs,
          });
          final rawRes = LokaraNativeBridge.instance.tryExportWorldGlb(
            reqPayload,
            outGlb,
          );
          stepWatch.stop();
          if (rawRes != null) {
            try {
              final parsed = jsonDecode(rawRes);
              final ok = parsed is Map && parsed['ok'] == true;
              if (ok && File(outGlb).existsSync()) {
                final data = parsed['data'] is Map
                    ? Map<String, dynamic>.from(parsed['data'] as Map)
                    : const <String, dynamic>{};
                final tris = data['triangle_count'] ?? 0;
                final trees = data['tree_count'] ?? 0;
                final rocks = data['boulder_count'] ?? 0;
                final bytesKb = ((data['bytes_written'] as num?) ?? 0) ~/ 1024;
                activeGlbPath = outGlb;
                _builtGlbPath = outGlb;
                // Fresh GLB invalidates any prior run's cached vista/upscale/depth PNGs.
                lastVistaImagePath = null;
                _builtVistaPath = null;
                _builtUpscaledPath = null;
                _builtDepthPath = null;
                steps[i] = step.copyWith(
                  status: LokaraWorldStepStatus.checkpointed,
                  usedModelId: 'rust_world_builder',
                  outputPath: outGlb,
                  elapsedMs: stepWatch.elapsedMilliseconds,
                  outputSummary:
                      'Exported world.glb ($bytesKb KB · $tris tris · $trees trees · $rocks rocks).',
                );
              } else {
                final err = parsed is Map
                    ? (parsed['error']?.toString() ?? 'Rust GLB export failed')
                    : 'Unexpected Rust GLB response';
                steps[i] = step.copyWith(
                  status: LokaraWorldStepStatus.failed,
                  error: err,
                  elapsedMs: stepWatch.elapsedMilliseconds,
                );
              }
            } catch (e) {
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.failed,
                error: e.toString(),
                elapsedMs: stepWatch.elapsedMilliseconds,
              );
            }
          } else {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.skipped,
              elapsedMs: stepWatch.elapsedMilliseconds,
              outputSummary: 'Skipped on non-native host (run APK on Android arm64 to export world.glb).',
            );
          }
          _lastUnloadedModelId = 'lokara_core';
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        // Layer: Real Filament key-vista snapshot PNG capture for ONNX 4x & Depth.
        if (step.assignedModelId == 'filament_vista_capture') {
          final stepWatch = Stopwatch()..start();
          final outVista = '$bundlePath/plates/key_vista.png';
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.running,
            usedModelId: 'filament_vista_capture',
          );
          setState(() {
            _buildTransitionLabel = _transitionText('Filament 1.82.0 Snapshot');
            _activePhaseText = 'Rendering live Filament camera vista to plates/key_vista.png...';
            _buildActiveStepFraction = 0.40;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          bool captured = false;
          String? captureErr;
          if (activeGlbPath != null && File(activeGlbPath).existsSync()) {
            final offRes = await LokaraPlatformChannels.captureGlbVista(
              glbPath: activeGlbPath,
              outputPath: outVista,
              environmentMood: envMood,
              sunElevationDeg: sunEl,
              fogDensity: fogDens,
              toneMapping: _plan!.theme.defaultToneMapping,
            );
            if (offRes != null) {
              captured = offRes['ok'] == true && File(outVista).existsSync();
              captureErr = offRes['error']?.toString();
            }
          }
          if (!captured) {
            final previewState = _previewKey.currentState;
            if (previewState != null) {
              captured = await previewState.captureSnapshot(outVista);
            } else {
              captured = await LokaraPlatformChannels.captureViewportSnapshot(
                outVista,
              );
            }
          }
          stepWatch.stop();
          if (captured && File(outVista).existsSync()) {
            lastVistaImagePath = outVista;
            _builtVistaPath = outVista;
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.checkpointed,
              usedModelId: 'filament_vista_capture',
              outputPath: outVista,
              elapsedMs: stepWatch.elapsedMilliseconds,
              outputSummary:
                  'Captured establishing PBR frame to plates/key_vista.png.',
            );
          } else {
            final probe = await LokaraPlatformChannels.probeFilamentStatus();
            final reason = (captureErr != null && captureErr.isNotEmpty)
                ? captureErr
                : probe?['initError']?.toString();
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.skipped,
              elapsedMs: stepWatch.elapsedMilliseconds,
              outputSummary: (reason != null && reason.isNotEmpty)
                  ? 'Viewport capture skipped: $reason'
                  : 'Viewport capture skipped (no active Android GPU surface).',
            );
          }
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        // Layer: Rust character path/IK validation + honest narration cue (voice audio synthesis runs separately when TTS adapter is linked).
        if (step.assignedModelId == 'system_tts_rig' ||
            (step.layerId == 'animation_narration' &&
                step.assignedModelId == 'kokoro_82m')) {
          final stepWatch = Stopwatch()..start();
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.running,
            usedModelId: 'system_tts_rig',
          );
          setState(() {
            _buildTransitionLabel = _transitionText('Rust IK + Narration Cue');
            _activePhaseText =
                'Validating motion path & saving narration cue...';
            _buildActiveStepFraction = 0.5;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          final pathRaw = LokaraNativeBridge.instance.tryRunCharacterPathDemo(
            LokaraWorldGenPlan.stableSeedFromId(approved.worldId),
          );
          final outPayload = <String, dynamic>{
            'layer_id': step.layerId,
            'voice_engine': 'script_cue_only',
            'audio_synthesized': false,
            'narration_text': approved.logline.isNotEmpty
                ? approved.logline
                : approved.storyTitle,
            'character_path_ok': pathRaw != null,
            'updated_at_utc': DateTime.now().toUtc().toIso8601String(),
          };
          await LokaraWorldBundleStore.saveLayerOutput(
            dataRoot,
            pid,
            approved.worldId,
            step.layerId,
            outPayload,
          );
          stepWatch.stop();
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.checkpointed,
            usedModelId: 'system_tts_rig',
            outputPath:
                'worlds/${approved.worldId}/layers/${step.layerId}.json',
            elapsedMs: stepWatch.elapsedMilliseconds,
            outputSummary:
                'Motion path validated (${pathRaw != null ? 'Rust IK' : 'queued'}) · narration cue saved (TTS audio adapter pending).',
          );
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        // Layer: Final Google Filament 1.82.0 PBR World Assembly & Live Handoff.
        if (step.assignedModelId == 'pbr_world_assembler') {
          final stepWatch = Stopwatch()..start();
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.running,
            usedModelId: 'pbr_world_assembler',
          );
          setState(() {
            _buildTransitionLabel = _transitionText('Filament 1.82.0 PBR');
            _activePhaseText =
                'Assembling ${_theme.title} Google Filament PBR world...';
            _buildActiveStepFraction = 0.55;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          final updatedPlan = _plan!.copyWith(executionSteps: List.from(steps));
          await LokaraWorldBundleStore.savePbrBundle(
            dataRoot,
            pid,
            updatedPlan,
          );
          if (activeGlbPath != null && File(activeGlbPath).existsSync()) {
            await LokaraPlatformChannels.loadGlbAsset(activeGlbPath);
          }
          await LokaraPlatformChannels.applyWorldPbrBundle(
            themeId: updatedPlan.theme.id,
            environmentMood: envMood,
            sunElevationDeg: sunEl,
            fogDensity: fogDens,
            toneMapping: updatedPlan.theme.defaultToneMapping,
            shadowsEnabled: true,
          );
          stepWatch.stop();
          steps[i] = steps[i].copyWith(
            status: LokaraWorldStepStatus.checkpointed,
            usedModelId: 'pbr_world_assembler',
            elapsedMs: stepWatch.elapsedMilliseconds,
            outputSummary:
                'Assembled ${updatedPlan.theme.renderingProfile} PBR scene${activeGlbPath != null ? ' with world.glb' : ''}, ACES lighting, PCF shadows & height fog.',
            outputPath:
                'worlds/${updatedPlan.worldId}/scene/world_pbr_bundle.json',
          );
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        // Ensure the assigned AI model is runnable & READY on device.
        var targetId = step.assignedModelId;
        final roleContract = LokaraSpecialistRoleContract.forLayer(
          step.layerId,
        );
        if (roleContract != null && roleContract.llmOnly) {
          final currentMeta = _models.findById(targetId);
          if (currentMeta == null || currentMeta.runtimeId != 'llama.cpp') {
            final rosterSnap = LokaraWorldGenRequest.buildRoster(_models);
            final healedId =
                LokaraCategoryModelResolver.readyModelForCategory(
                  rosterSnap,
                  'World',
                ) ??
                LokaraCategoryModelResolver.readyModelForCategory(
                  rosterSnap,
                  'Story',
                );
            if (healedId != null) {
              targetId = healedId;
              steps[i] = step.copyWith(assignedModelId: healedId);
            }
          }
        }
        final targetMeta = _models.findById(targetId);
        final targetLoc = _models.locationFor(targetId);
        final isGguf = targetMeta?.runtimeId == 'llama.cpp';
        final isMnnDiffusion = targetMeta?.runtimeId == 'mnn_diffusion';
        final isOnnxDepth =
            !(roleContract?.llmOnly ?? false) &&
            (targetId == 'depth_anything_v2_small' ||
                targetId == 'midas_v2_1_small');
        final isOnnxUpscale =
            !(roleContract?.llmOnly ?? false) &&
            (targetId == 'realesrgan_x4plus' ||
                targetId == 'realesrgan_general_x4v3');

        if (targetLoc != null && targetLoc.isInvalidFormat) {
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.failed,
            usedModelId: targetId,
            error: targetLoc.statusReason.isNotEmpty
                ? targetLoc.statusReason
                : '${targetMeta?.displayName ?? targetId} failed format validation (${targetLoc.status.name}). Replace it in Model Hub.',
          );
          setState(
            () => _plan = _plan!.copyWith(executionSteps: List.from(steps)),
          );
          await persistProgress(
            i,
            'Blocked: $targetId (${targetLoc.status.name})',
          );
          continue;
        }

        if ((!isGguf && !isMnnDiffusion && !isOnnxDepth && !isOnnxUpscale) ||
            !_models.isInstalled(targetId)) {
          steps[i] = step.copyWith(status: LokaraWorldStepStatus.waitingModel);
          setState(
            () => _plan = _plan!.copyWith(executionSteps: List.from(steps)),
          );
          final choice = await _showMissingModelSheet(
            targetModelId: targetId,
            roleLabel: step.title,
            allowSkip: true,
          );
          if (!mounted) return;
          if (choice == null || choice == '__SKIP__') {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.skipped,
              outputSummary:
                  (!isGguf && !isMnnDiffusion && !isOnnxDepth && !isOnnxUpscale)
                  ? 'Skipped (native adapter pending for ${targetMeta?.displayName ?? targetId}).'
                  : 'Skipped by user (category model unavailable).',
            );
            setState(
              () => _plan = _plan!.copyWith(executionSteps: List.from(steps)),
            );
            await persistProgress(i, 'Skipped ${step.title}');
            continue;
          }
          targetId = choice;
        }

        final activeMeta = _models.findById(targetId);
        if (isMnnDiffusion) {
          final outPng = '$bundlePath/plates/sd15_plate.png';
          final taskId = 'mnn_${i}_${DateTime.now().millisecondsSinceEpoch}';
          final comp = Completer<LokaraAiRuntimeEvent>();
          final biomeCue = approved.worldSpecs['biome']?.toString() ?? '';
          final geoCue = approved.worldSpecs['terrain']?.toString() ?? '';
          final summary = approved.logline.trim().isNotEmpty
              ? approved.logline.trim()
              : approved.worldName.trim();
          final promptParts = <String>[
            'ultra photorealistic wide 35mm DSLR photograph of ${approved.worldName}',
            summary,
            if (biomeCue.isNotEmpty) biomeCue,
            if (geoCue.isNotEmpty) geoCue,
            if (approved.atmosphereNotes.isNotEmpty) approved.atmosphereNotes,
            'natural global illumination, wet rock strata, dense organic foliage, ACES filmic lighting, zero cartoon, zero low poly',
          ];
          final prompt = promptParts.join(', ');
          setState(() {
            _activeTaskId = taskId;
            _activeTaskCompleter = comp;
            _buildTransitionLabel = _transitionText(
              activeMeta?.displayName ?? targetId,
            );
            _activePhaseText =
                'Loading ${activeMeta?.displayName ?? targetId} (MNN 3.2.0 SD 1.5, sequential RAM)...';
            _buildActiveStepFraction = 0.15;
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.loading,
              usedModelId: targetId,
            );
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          try {
            await LokaraAiRuntimeClient.runMnnDiffusion(
              taskId: taskId,
              modelId: targetId,
              prompt: prompt,
              outputPath: outPng,
              steps: 12,
            );
            final ev = await comp.future.timeout(
              const Duration(minutes: 45),
              onTimeout: () => LokaraAiRuntimeEvent(
                type: 'error',
                taskId: taskId,
                modelId: targetId,
                message: 'SD 1.5 diffusion timed out after 45 minutes.',
              ),
            );
            if (!mounted) return;
            if (ev.type == 'completed' && File(outPng).existsSync()) {
              _builtVistaPath = outPng;
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.checkpointed,
                usedModelId: targetId,
                outputPath: ev.outputPath ?? outPng,
                elapsedMs: ev.elapsedMs,
                outputSummary: 'Photoreal SD 1.5 plate generated via MNN 3.2.0 & unloaded from RAM.',
              );
            } else {
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.failed,
                usedModelId: targetId,
                error: ev.message ?? 'MNN SD 1.5 diffusion failed.',
              );
            }
          } catch (e) {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.failed,
              usedModelId: targetId,
              error: e.toString(),
            );
          }
          _lastUnloadedModelId = targetId;
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }
        if (isOnnxUpscale &&
            (targetId == 'realesrgan_x4plus' ||
                targetId == 'realesrgan_general_x4v3')) {
          if (lastVistaImagePath == null) {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.skipped,
              outputSummary:
                  'Skipped: key vista PNG plate unavailable for 4× upscaling.',
            );
            setState(
              () => _plan = _plan!.copyWith(executionSteps: List.from(steps)),
            );
            await persistProgress(i, 'Skipped 4× upscale (no vista PNG)');
            continue;
          }
          final outPng = '$bundlePath/plates/key_vista_4x.png';
          final taskId =
              'upscale_${i}_${DateTime.now().millisecondsSinceEpoch}';
          final comp = Completer<LokaraAiRuntimeEvent>();
          setState(() {
            _activeTaskId = taskId;
            _activeTaskCompleter = comp;
            _buildTransitionLabel = _transitionText(
              activeMeta?.displayName ?? targetId,
            );
            _activePhaseText =
                'Upscaling vista 4× with ${activeMeta?.displayName ?? targetId} (ONNX)...';
            _buildActiveStepFraction = 0.25;
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.loading,
              usedModelId: targetId,
            );
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          try {
            await LokaraAiRuntimeClient.runOnnxUpscale(
              taskId: taskId,
              modelId: targetId,
              inputImagePath: lastVistaImagePath,
              outputPath: outPng,
            );
            final ev = await comp.future;
            if (!mounted) return;
            if (ev.type == 'completed') {
              _builtUpscaledPath = ev.outputPath ?? outPng;
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.checkpointed,
                usedModelId: targetId,
                outputPath: ev.outputPath ?? outPng,
                elapsedMs: ev.elapsedMs,
                outputSummary:
                    '4× ONNX super-resolution plate saved & session unloaded.',
              );
            } else {
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.failed,
                error: ev.message ?? 'Upscale inference failed.',
              );
            }
          } catch (e) {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.failed,
              error: e.toString(),
            );
          }
          _lastUnloadedModelId = targetId;
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        if (isOnnxDepth &&
            (targetId == 'depth_anything_v2_small' ||
                targetId == 'midas_v2_1_small')) {
          if (lastVistaImagePath == null) {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.skipped,
              outputSummary: 'Skipped: key vista PNG plate unavailable for depth relief extraction.',
            );
            setState(
              () => _plan = _plan!.copyWith(executionSteps: List.from(steps)),
            );
            await persistProgress(i, 'Skipped depth map (no vista PNG)');
            continue;
          }
          final outPng = '$bundlePath/maps/depth_relief.png';
          final taskId = 'depth_${i}_${DateTime.now().millisecondsSinceEpoch}';
          final comp = Completer<LokaraAiRuntimeEvent>();
          setState(() {
            _activeTaskId = taskId;
            _activeTaskCompleter = comp;
            _buildTransitionLabel = _transitionText(
              activeMeta?.displayName ?? targetId,
            );
            _activePhaseText =
                'Extracting depth map with ${activeMeta?.displayName ?? targetId}...';
            _buildActiveStepFraction = 0.28;
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.loading,
              usedModelId: targetId,
            );
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          try {
            await LokaraAiRuntimeClient.runOnnxDepth(
              taskId: taskId,
              modelId: targetId,
              inputImagePath: lastVistaImagePath,
              outputPath: outPng,
            );
            final ev = await comp.future;
            if (!mounted) return;
            if (ev.type == 'completed') {
              _builtDepthPath = ev.outputPath ?? outPng;
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.checkpointed,
                usedModelId: targetId,
                outputPath: ev.outputPath ?? outPng,
                elapsedMs: ev.elapsedMs,
                outputSummary:
                    'ONNX depth relief map saved & session unloaded.',
              );
            } else {
              steps[i] = step.copyWith(
                status: LokaraWorldStepStatus.failed,
                error: ev.message ?? 'Depth inference failed.',
              );
            }
          } catch (e) {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.failed,
              error: e.toString(),
            );
          }
          _lastUnloadedModelId = targetId;
          setState(() {
            _buildActiveStepFraction = 1.0;
            _plan = _plan!.copyWith(executionSteps: List.from(steps));
          });
          await persistProgress(i, _activePhaseText);
          continue;
        }

        // Real sequential llama.cpp GGUF layer execution (builds on approved story + unloads!).
        final taskId = 'layer_${i}_${DateTime.now().millisecondsSinceEpoch}';
        final comp = Completer<LokaraAiRuntimeEvent>();
        _streamedText.clear();
        setState(() {
          _activeTaskId = taskId;
          _activeTaskCompleter = comp;
          _buildTransitionLabel = _transitionText(
            activeMeta?.displayName ?? targetId,
          );
          _activePhaseText =
              'Loading ${activeMeta?.displayName ?? targetId} for "${step.title}"...';
          _buildActiveStepFraction = 0.06;
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.loading,
            usedModelId: targetId,
          );
          _plan = _plan!.copyWith(executionSteps: List.from(steps));
        });

        final compactSpecs = approved.worldSpecs.isNotEmpty
            ? jsonEncode(approved.worldSpecs)
            : '{}';
        final roleSummary = step.effectiveRolePurpose;
        final layerUserPrompt =
            'World: ${approved.worldName} (${approved.theme.title}, profile=${approved.theme.renderingProfile}, disallow_low_poly=${approved.theme.disallowLowPoly})\n'
            'Layer: ${step.title} (${step.layerId})\n'
            'Role & Purpose: ${roleSummary.isNotEmpty ? roleSummary : "Specialist environment director"}\n'
            'Approved Story Summary: ${approved.logline}\n'
            'Atmosphere & Light: ${approved.atmosphereNotes}\n'
            'Existing Approved Specs: $compactSpecs\n'
            'Hyper-Detail Directive: ${step.promptPayload}\n'
            'Expand this layer aggressively with real numeric scales, densities, surface weathering, PBR roughness/metallic values, flora/geology details, and palette hex cues. Return ONLY compact valid JSON.';

        try {
          await LokaraAiRuntimeClient.runLlm(
            taskId: taskId,
            modelId: targetId,
            systemPrompt: LokaraWorldGenGrammar.specialistLayerSystemPrompt,
            userPrompt: layerUserPrompt,
            grammar: '',
            maxTokens: 1024,
            contextTokens: 3072,
            temperature: 0.3,
          );
          final done = await comp.future;
          if (!mounted) return;
          if (done.type == 'completed') {
            final text = (done.outputText?.trim().isNotEmpty == true)
                ? done.outputText!.trim()
                : _streamedText.toString();
            await LokaraWorldBundleStore.saveLayerOutput(
              dataRoot,
              pid,
              approved.worldId,
              step.layerId,
              {
                'layer_id': step.layerId,
                'model_id': targetId,
                'elapsed_ms': done.elapsedMs,
                'peak_rss_mb': done.peakRssMb,
                'output_text': text,
              },
            );
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.checkpointed,
              usedModelId: targetId,
              elapsedMs: done.elapsedMs,
              peakRssMb: done.peakRssMb,
              outputSummary:
                  '${done.tokensGenerated} tokens · checkpointed & unloaded (${done.peakRssMb} MB peak RSS).',
              outputPath:
                  'worlds/${approved.worldId}/layers/${step.layerId}.json',
            );
          } else if (done.type == 'cancelled') {
            _cancelRequested = true;
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.pending,
              outputSummary: 'Paused by user.',
            );
          } else {
            steps[i] = step.copyWith(
              status: LokaraWorldStepStatus.failed,
              error: done.message ?? 'Layer generation failed.',
            );
          }
        } catch (e) {
          steps[i] = step.copyWith(
            status: LokaraWorldStepStatus.failed,
            error: e.toString(),
          );
        }
        _lastUnloadedModelId = targetId;
        setState(() {
          _buildActiveStepFraction = 1.0;
          _plan = _plan!.copyWith(executionSteps: List.from(steps));
        });
        await persistProgress(i, _activePhaseText);
      }
    } finally {
      await LokaraAiRuntimeClient.endPipelineSession();
    }

    _stopBuildClock();
    if (!mounted) return;
    setState(() {
      _runningTask = false;
      _buildActiveStepIdx = -1;
      _buildActiveStepFraction = _cancelRequested ? 0.0 : 1.0;
      if (!_cancelRequested) {
        _stage = _WorldGenStage.finalReview;
      }
    });
    final hasRealGlb =
        activeGlbPath != null && File(activeGlbPath).existsSync();
    final failedLayers = steps
        .where((s) => s.status == LokaraWorldStepStatus.failed)
        .length;
    _saveDraftSession(
      status: _cancelRequested
          ? LokaraWorkStatus.draft
          : LokaraWorkStatus.readyToReview,
      message: _cancelRequested
          ? 'Build paused — completed layers saved.'
          : (!hasRealGlb
                ? 'Needs 3D build — world.glb not generated yet'
                : (failedLayers > 0
                      ? 'Partial build — $failedLayers layer${failedLayers == 1 ? '' : 's'} failed'
                      : '3D PBR World (.glb) ready for review')),
      progress: _cancelRequested
          ? LokaraWorldBuildEtaEstimator.overallProgress(steps: steps)
          : (hasRealGlb ? 1.0 : 0.85),
      clearTaskId: true,
      immediate: true,
    );
  }

  void _showRawJsonSheet(String title, String jsonText) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final c = LokaraColors.of(ctx);
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.72,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.inputBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: c.cardBorder.withValues(alpha: 0.4),
                        ),
                      ),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          jsonText,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact =
        LokaraAdaptiveMetrics.fromContext(context).sizeClass ==
        LokaraWindowSizeClass.compact;

    return ListenableBuilder(
      listenable: _models,
      builder: (context, _) => LokaraAmbientGlowBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
              children: [
                LokaraConceptSubpageHeader(
                  title:
                      (_stage != _WorldGenStage.concept &&
                          ((_plan?.worldName.trim().isNotEmpty ?? false) ||
                              _nameCtrl.text.trim().isNotEmpty))
                      ? ((_plan?.worldName.trim().isNotEmpty ?? false)
                            ? _plan!.worldName.trim()
                            : _nameCtrl.text.trim())
                      : 'Generate World',
                  subtitle: switch (_stage) {
                    _WorldGenStage.concept =>
                      'Describe your world & pick a visual style',
                    _WorldGenStage.generatingStory =>
                      'Generate World · llama.cpp story & schema',
                    _WorldGenStage.reviewPlan =>
                      'Generate World · read & approve plan',
                    _WorldGenStage.building =>
                      'Generate World · building layer by layer',
                    _WorldGenStage.finalReview =>
                      'Generate World · final review & PBR handoff',
                  },
                  icon: Icons.public_rounded,
                  onBack: (_stage == _WorldGenStage.concept || _runningTask)
                      ? widget.onBack
                      : () {
                          setState(() {
                            _stage = _stage == _WorldGenStage.reviewPlan
                                ? _WorldGenStage.concept
                                : _WorldGenStage.reviewPlan;
                          });
                        },
                  onRightAction: widget.onOpenModelHub,
                  rightActionIcon: Icons.hub_outlined,
                  rightActionTooltip: 'Model Hub',
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                  child: switch (_stage) {
                    _WorldGenStage.concept => _buildConceptStage(context),
                    _WorldGenStage.generatingStory =>
                      _buildGeneratingStoryStage(context),
                    _WorldGenStage.reviewPlan => _buildReviewPlanStage(context),
                    _WorldGenStage.building => _buildSequentialBuildStage(
                      context,
                    ),
                    _WorldGenStage.finalReview => _buildFinalReviewStage(
                      context,
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConceptStage(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    final storyId = _selectedStoryModelId ?? _preferredStoryModels.first;
    final storyMeta = _models.findById(storyId);
    final storyReady = _models.isInstalled(storyId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LokaraBevelCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameCtrl,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'World Name',
                  hintText: 'e.g. Mistfall Valley',
                  filled: true,
                  fillColor: c.inputBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: c.inputBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: c.inputBorder.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _conceptCtrl,
                minLines: 4,
                maxLines: 7,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Describe the Concept',
                  alignLabelWithHint: true,
                  hintText: 'Terrain, rivers, forests, buildings, weather, time of day, and tiny details you want in the world...',
                  filled: true,
                  fillColor: c.inputBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: c.inputBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: c.inputBorder.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const LokaraSectionTitleBar(title: 'Choose Theme'),
        const SizedBox(height: 8),
        for (var row = 0; row < 3; row++) ...[
          if (row > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var col = 0; col < 2; col++) ...[
                if (col > 0) const SizedBox(width: 8),
                Expanded(
                  child: _ThemeChoiceCard(
                    theme: LokaraWorldTheme.values[row * 2 + col],
                    selected: _theme == LokaraWorldTheme.values[row * 2 + col],
                    onTap: () => setState(
                      () => _theme = LokaraWorldTheme.values[row * 2 + col],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            final chosen = await _showMissingModelSheet(
              targetModelId: storyId,
              roleLabel: 'Story & World Architect',
            );
            if (chosen != null && chosen != '__SKIP__' && mounted) {
              setState(() => _selectedStoryModelId = chosen);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: (storyReady ? c.success : c.warning).withValues(
                alpha: 0.12,
              ),
              border: Border.all(
                color: (storyReady ? c.success : c.warning).withValues(
                  alpha: 0.45,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  storyReady
                      ? Icons.check_circle_rounded
                      : Icons.download_for_offline_outlined,
                  size: 18,
                  color: storyReady ? c.success : c.warning,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        storyReady
                            ? 'Story LLM Ready: ${storyMeta?.displayName ?? storyId}'
                            : 'Story LLM Needed: ${storyMeta?.displayName ?? storyId}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: c.heading,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Text(
                        storyReady
                            ? 'Loads on demand via llama.cpp · unloads cleanly after schema'
                            : 'Tap to download, import from phone memory, or switch model',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary, fontSize: 10.6),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: gold),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        LokaraBevelButton(
          label: 'Start',
          icon: Icons.play_arrow_rounded,
          minHeight: 52,
          borderRadius: 18,
          onPressed: _startPipeline,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _importPhotorealGlbPack,
          icon: const Icon(Icons.view_in_ar_rounded, size: 17),
          label: const Text('Import Photoreal .glb Pack (Blender / TRELLIS.2)'),
        ),
        if (_savedDrafts.isNotEmpty) ...[
          const SizedBox(height: 16),
          const LokaraSectionTitleBar(title: 'Saved World Drafts'),
          const SizedBox(height: 6),
          for (final draft in _savedDrafts.take(4)) ...[
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                setState(() {
                  _plan = draft;
                  _theme = draft.theme;
                  _nameCtrl.text = draft.worldName;
                  _stage = draft.approved
                      ? _WorldGenStage.finalReview
                      : _WorldGenStage.reviewPlan;
                });
              },
              child: LokaraBevelCard(
                borderRadius: 16,
                lipHeight: 2,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(draft.theme.icon, size: 18, color: gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.worldName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            '${draft.theme.title} · ${draft.executionSteps.length} layers · ${draft.approved ? "Built" : "Awaiting approval"}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textMuted, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.textMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ],
    );
  }

  Widget _buildGeneratingStoryStage(BuildContext context) {
    final c = LokaraColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LokaraBevelCard(
          highlight: true,
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_runningTask)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: LokaraConceptPalette.goldMid(context),
                      ),
                    )
                  else
                    Icon(
                      _runtimeError != null
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_rounded,
                      color: _runtimeError != null ? c.error : c.success,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _runtimeError != null
                          ? 'Unable to Run Story Model'
                          : _activePhaseText,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _metaChip(context, 'Theme: ${_theme.title}'),
                  if (_liveTokens > 0)
                    _metaChip(context, 'Tokens: $_liveTokens'),
                  if (_liveTokPerSec > 0)
                    _metaChip(
                      context,
                      'Speed: ${_liveTokPerSec.toStringAsFixed(1)} tok/s',
                    ),
                  if (_liveElapsedMs > 0)
                    _metaChip(
                      context,
                      'Elapsed: ${(_liveElapsedMs / 1000).round()}s',
                    ),
                  if (_liveAvailRamMb > 0)
                    _metaChip(context, 'Free RAM: $_liveAvailRamMb MB'),
                  if (_liveRssMb > 0) _metaChip(context, 'RSS: $_liveRssMb MB'),
                ],
              ),
              if (_runningTask) ...[
                const SizedBox(height: 8),
                Text(
                  'Runs in background — you can go back anytime & continue from Home, Projects, or Studio.',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.textSecondary),
                ),
              ],
              if (_runtimeError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _runtimeError!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.error),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        LokaraBevelCard(
          borderRadius: 18,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Live Model Stream',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(
                  minHeight: 160,
                  maxHeight: 320,
                ),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.inputBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  reverse: true,
                  child: SelectableText(
                    _streamedText.isEmpty
                        ? 'Waiting for first token from llama.cpp...'
                        : _streamedText.toString(),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (_request != null)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showRawJsonSheet(
                    'JSON Prompt Sent to Model',
                    _request!.toPrettyJson(),
                  ),
                  icon: const Icon(Icons.data_object_rounded, size: 16),
                  label: const Text(
                    'Request JSON',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: LokaraBevelButton(
                label: _runningTask ? 'Cancel' : 'Back to Concept',
                minHeight: 46,
                onPressed: () {
                  if (_runningTask) {
                    _cancelRequested = true;
                    LokaraAiRuntimeClient.cancelActive();
                  } else {
                    setState(() => _stage = _WorldGenStage.concept);
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOfflineRosterSummaryCard(BuildContext context) {
    final c = LokaraColors.of(context);
    final choices = LokaraCategoryModelResolver.resolve(_models)
        .where(
          (ch) =>
              ch.isReady ||
              (ch.isMobileRunnable &&
                  LokaraCategoryModelResolver.coreWorldCategoryKeys.contains(
                    ch.key,
                  )),
        )
        .toList();
    if (choices.isEmpty) return const SizedBox.shrink();

    return LokaraBevelCard(
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Offline Models Selected (1 per Category)',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ch in choices)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: ch.isReady || ch.recommendedDownloadId == null
                      ? null
                      : () async {
                          await _showMissingModelSheet(
                            targetModelId: ch.recommendedDownloadId!,
                            roleLabel: ch.category,
                            allowSkip: true,
                          );
                          if (mounted) setState(() {});
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (ch.isReady ? c.success : c.warning).withValues(
                        alpha: 0.14,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (ch.isReady ? c.success : c.warning).withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ch.isReady
                              ? Icons.check_circle_rounded
                              : Icons.download_rounded,
                          size: 12,
                          color: ch.isReady ? c.success : c.warning,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          ch.isReady
                              ? '${ch.category}: ${ch.selectedModelName ?? ch.selectedModelId}'
                              : '${ch.category}: Download ${ch.recommendedDownloadName ?? ''}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.heading,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (choices.any(
            (ch) =>
                ch.key == 'image' && ch.isReady && ch.selectedModelId != null,
          )) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final imgChoice = choices.firstWhere((ch) => ch.key == 'image');
                final report = await LokaraAiRuntimeClient.inspectMnnBundle(
                  imgChoice.selectedModelId!,
                );
                if (!mounted) return;
                final msg = report == null
                    ? 'MNN archive inspection runs on Android arm64 builds.'
                    : (report['ok'] == true
                          ? '${imgChoice.selectedModelName}: '
                                'text_encoder=${report['hasTextEncoder'] == true ? '✓' : '✗'}, '
                                'unet=${report['hasUnet'] == true ? '✓' : '✗'}, '
                                'vae=${report['hasVaeDecoder'] == true ? '✓' : '✗'} · '
                                '${report['mnnRuntimeLoaded'] == true ? 'MNN Ready' : 'libMNN.so pending (using Filament 3D vista plate)'}'
                          : 'Archive check: ${report['reason'] ?? report['status'] ?? 'unreadable'}');
                messenger.showSnackBar(SnackBar(content: Text(msg)));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 13, color: c.info),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'MNN 3.2.0 SD 1.5 diffusion bundled · tap to verify downloaded archive',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.info, fontSize: 9.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverallProgressCard(
    BuildContext context,
    LokaraWorldGenPlan plan,
  ) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    final progress = LokaraWorldBuildEtaEstimator.overallProgress(
      steps: plan.executionSteps,
      activeStepIndex: _buildActiveStepIdx,
      activeStepFraction: _buildActiveStepFraction,
    );
    final pct = (progress * 100).round().clamp(0, 100);
    final etaSec = LokaraWorldBuildEtaEstimator.estimateRemainingSeconds(
      steps: plan.executionSteps,
      elapsedMs: _buildElapsedMs,
      activeStepIndex: _buildActiveStepIdx,
      activeStepFraction: _buildActiveStepFraction,
      liveTokPerSec: _liveTokPerSec,
    );
    final layerNum = _buildActiveStepIdx >= 0
        ? _buildActiveStepIdx + 1
        : plan.executionSteps
              .where(
                (s) =>
                    s.status == LokaraWorldStepStatus.checkpointed ||
                    s.status == LokaraWorldStepStatus.skipped,
              )
              .length;
    final elapsedText = LokaraWorldBuildEtaEstimator.formatDuration(
      _buildElapsedMs ~/ 1000,
    );
    final etaText = etaSec == null
        ? 'Estimating...'
        : '~${LokaraWorldBuildEtaEstimator.formatDuration(etaSec)} left';

    return LokaraBevelCard(
      highlight: true,
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (_runningTask)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: gold,
                  ),
                )
              else
                Icon(Icons.pause_circle_outline_rounded, color: c.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Layer $layerNum of ${plan.executionSteps.length} · ${_activePhaseText.isNotEmpty ? _activePhaseText : 'Sequential build ready'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$pct%',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: gold, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: c.inputBackground,
              valueColor: AlwaysStoppedAnimation<Color>(gold),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _metaChip(context, 'Elapsed: $elapsedText'),
              _metaChip(context, 'ETA: $etaText'),
              if (_liveTokPerSec > 0)
                _metaChip(
                  context,
                  '${_liveTokPerSec.toStringAsFixed(1)} tok/s',
                ),
              if (_liveRssMb > 0) _metaChip(context, 'RSS: $_liveRssMb MB'),
              if (_liveAvailRamMb > 0)
                _metaChip(context, 'Free: $_liveAvailRamMb MB'),
            ],
          ),
          if (_buildTransitionLabel != null) ...[
            const SizedBox(height: 6),
            Text(
              _buildTransitionLabel!,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: c.info,
                fontSize: 10.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_runningTask) ...[
            const SizedBox(height: 4),
            Text(
              '1 active model at a time — safe to leave and resume from Home, Projects, or Studio.',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.textMuted, fontSize: 10),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => unawaited(
                LokaraProjectProgressReport.copyToClipboard(
                  context,
                  controller: widget.controller,
                  projectId: widget.controller.activeProject.projectId,
                  activePlan: plan,
                  activeStageLabel: _stage.name,
                  activePhaseText: _activePhaseText,
                  activeElapsedMs: _buildElapsedMs,
                  activeTokPerSec: _liveTokPerSec,
                  activeRssMb: _liveRssMb,
                  activeFreeRamMb: _liveAvailRamMb,
                  activeGlbPath: _builtGlbPath,
                  activeError: _runtimeError,
                ),
              ),
              icon: const Icon(Icons.copy_all_rounded, size: 15),
              label: const Text('Copy Detailed Report'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlatesStrip(BuildContext context) {
    final c = LokaraColors.of(context);
    final items = <(String, String?)>[
      ('Key Vista', _builtVistaPath),
      ('4× Upscaled', _builtUpscaledPath),
      ('Depth Map', _builtDepthPath),
    ].where((e) => e.$2 != null && File(e.$2!).existsSync()).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final label = items[i].$1;
          final path = items[i].$2!;
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                Image.file(
                  File(path),
                  width: 128,
                  height: 88,
                  fit: BoxFit.cover,
                ),
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.elevatedSurfaceMiddle.withValues(alpha: 0.84),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: c.heading,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildReviewPlanStage(BuildContext context) {
    final c = LokaraColors.of(context);
    final plan = _plan;
    if (plan == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LokaraBevelCard(
          highlight: true,
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                plan.storyTitle,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _metaChip(context, plan.theme.title),
                  _metaChip(context, 'Model: ${plan.storyModelId}'),
                  if (plan.tokensGenerated > 0)
                    _metaChip(context, '${plan.tokensGenerated} tokens'),
                ],
              ),
              if (plan.logline.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  plan.logline,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                plan.fullNarrative,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: 8),
              Text(
                'Atmosphere: ${plan.atmosphereNotes}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.info, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildOfflineRosterSummaryCard(context),
        if (plan.minuteElements.isNotEmpty) ...[
          const SizedBox(height: 12),
          const LokaraSectionTitleBar(title: 'Minute World Elements'),
          const SizedBox(height: 6),
          LokaraBevelCard(
            borderRadius: 18,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final el in plan.minuteElements.take(18))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      '• $el',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textPrimary),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        const LokaraSectionTitleBar(title: 'Model Execution Plan'),
        const SizedBox(height: 6),
        for (var i = 0; i < plan.executionSteps.length; i++) ...[
          _buildStepCard(context, plan.executionSteps[i], i, editable: true),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    _showRawJsonSheet('Approved Schema JSON', plan.rawJson),
                icon: const Icon(Icons.code_rounded, size: 16),
                label: const Text('Raw JSON'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _startPipeline,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Regenerate'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LokaraBevelButton(
          label: 'Approve & Build World',
          icon: Icons.check_circle_outline_rounded,
          minHeight: 50,
          borderRadius: 18,
          onPressed: _approveAndBuildWorld,
        ),
      ],
    );
  }

  Widget _buildSequentialBuildStage(BuildContext context) {
    final plan = _plan;
    if (plan == null) return const SizedBox.shrink();
    final rawLighting = plan.worldSpecs['lighting'];
    final lighting = rawLighting is Map
        ? Map<String, dynamic>.from(rawLighting)
        : const <String, dynamic>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildOverallProgressCard(context, plan),
        if (_builtGlbPath != null && File(_builtGlbPath!).existsSync()) ...[
          const SizedBox(height: 10),
          LokaraFilamentWorldPreviewCard(
            key: _previewKey,
            glbPath: _builtGlbPath!,
            theme: plan.theme,
            environmentMood:
                lighting['time_of_day']?.toString() ??
                plan.theme.defaultLightingMood,
            sunElevationDeg: lighting['sun_elevation_deg'] is num
                ? (lighting['sun_elevation_deg'] as num).toDouble()
                : 28.0,
            fogDensity: lighting['fog_density'] is num
                ? (lighting['fog_density'] as num).toDouble()
                : plan.theme.defaultFogDensity,
            height: 190,
          ),
        ],
        const SizedBox(height: 10),
        for (var i = 0; i < plan.executionSteps.length; i++) ...[
          _buildStepCard(context, plan.executionSteps[i], i, editable: false),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        LokaraBevelButton(
          label: _runningTask ? 'Stop After Current Layer' : 'Resume / Review',
          minHeight: 48,
          onPressed: () {
            if (_runningTask) {
              _cancelRequested = true;
              LokaraAiRuntimeClient.cancelActive();
            } else {
              setState(() => _stage = _WorldGenStage.finalReview);
            }
          },
        ),
      ],
    );
  }

  Future<void> _upgradeLegacyPlanAndBuild() async {
    final current = _plan;
    if (current == null || _runningTask) return;
    final roster =
        _request?.roster ?? LokaraWorldGenRequest.buildRoster(_models);
    LokaraWorldGenPlan next;
    if (current.isLegacyOneStepPlan) {
      next = current.upgradeLegacyPlanIfNeeded(
        roster: roster,
        conceptFallback: _conceptCtrl.text.trim(),
        totalRamMb: widget.controller.deviceTotalRamMb,
        availRamMb: widget.controller.deviceAvailRamMb,
        qualityTier: widget.controller.activeProject.qualityTier.label,
      );
    } else {
      // Reset failed/skipped core 3D steps so world.glb & PBR assembly actually run.
      final resetSteps = current.executionSteps.map((s) {
        if ((s.assignedModelId == 'rust_world_builder' ||
                s.assignedModelId == 'filament_vista_capture' ||
                s.assignedModelId == 'pbr_world_assembler') &&
            s.status != LokaraWorldStepStatus.pending) {
          return s.copyWith(status: LokaraWorldStepStatus.pending, error: null);
        }
        return s;
      }).toList();
      next = current.copyWith(executionSteps: resetSteps, approved: false);
    }
    await LokaraWorldBundleStore.savePlan(
      widget.controller.runtimeDataDir,
      widget.controller.activeProject.projectId,
      next,
    );
    if (!mounted) return;
    setState(() {
      _plan = next;
      _builtGlbPath = null;
      _builtVistaPath = null;
      _builtUpscaledPath = null;
      _builtDepthPath = null;
    });
    await _approveAndBuildWorld();
  }

  Future<void> _acceptAndOpenWorldEditor(LokaraWorldGenPlan plan) async {
    final pid = widget.controller.activeProject.projectId;
    final dataRoot = widget.controller.runtimeDataDir;
    await LokaraWorldBundleStore.savePbrBundle(
      dataRoot,
      pid,
      plan,
      accepted: true,
    );
    final bundle = LokaraWorldBundleStore.buildPbrBundleMap(
      dataRoot,
      pid,
      plan,
      accepted: true,
    );
    if (_builtGlbPath != null && File(_builtGlbPath!).existsSync()) {
      bundle['glb_path'] = _builtGlbPath;
    }
    widget.controller.setActiveWorldPbrBundle(bundle);
    _sessions.markCompleted(_sessionId);
    await _sessions.flushNow();
    if (!mounted) return;
    (widget.onOpenWorldEditor ?? widget.onBack)?.call();
  }

  Future<void> _markReviewedAndClose() async {
    _sessions.markCompleted(_sessionId);
    await _sessions.flushNow();
    if (!mounted) return;
    widget.onBack?.call();
  }

  Future<void> _importPhotorealGlbPack() async {
    final messenger = ScaffoldMessenger.of(context);
    final pid = widget.controller.activeProject.projectId;
    final wid =
        _plan?.worldId ??
        'imported_${DateTime.now().millisecondsSinceEpoch % 100000}';
    final res = await LokaraPlatformChannels.pickAndImportGlbAsset(
      projectId: pid,
      worldId: wid,
    );
    if (!mounted || res == null) return;
    if (res['ok'] != true) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            res['error']?.toString() ?? 'Could not import selected .glb file.',
          ),
        ),
      );
      return;
    }
    final path = res['path']?.toString() ?? '';
    final fileName = res['fileName']?.toString() ?? 'imported_world.glb';
    final sizeBytes = (res['sizeBytes'] as num?)?.toInt() ?? 0;
    final enteredName = _nameCtrl.text.trim();
    final baseName = fileName
        .replaceAll(RegExp(r'\.glb$', caseSensitive: false), '')
        .replaceAll('_', ' ')
        .trim();
    final worldTitle = enteredName.isNotEmpty
        ? enteredName
        : (baseName.isNotEmpty ? baseName : 'Imported World');
    final bundle = await LokaraWorldBundleStore.saveImportedGlbBundle(
      dataRoot: widget.controller.runtimeDataDir,
      projectId: pid,
      worldId: wid,
      worldName: worldTitle,
      glbPath: path,
      sourceFileName: fileName,
      sizeBytes: sizeBytes,
    );
    if (!mounted || bundle == null) return;
    widget.controller.setActiveWorldPbrBundle(bundle);
    _sessions.markCompleted(_sessionId);
    await _sessions.flushNow();
    if (!mounted) return;
    final mb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Imported photoreal GLB "$worldTitle" ($mb MB) into Filament.',
        ),
      ),
    );
    (widget.onOpenWorldEditor ?? widget.onBack)?.call();
  }

  Future<void> _generatePhotorealPlateSd15(
    LokaraWorldGenPlan plan,
    String modelId,
  ) async {
    if (_runningTask) return;
    final messenger = ScaffoldMessenger.of(context);
    final pid = widget.controller.activeProject.projectId;
    final dataRoot = widget.controller.runtimeDataDir;
    final outPath =
        '${LokaraWorldBundleStore.bundleDir(dataRoot, pid, plan.worldId).path}/plates/key_vista_sd15.png';
    final taskId =
        'mnn_${plan.worldId}_${DateTime.now().millisecondsSinceEpoch}';
    final summary = plan.logline.trim().isNotEmpty
        ? plan.logline.trim()
        : plan.worldName.trim();
    // Stay crisp inside SD 1.5's 77-token CLIP encoder limit.
    final prompt =
        'ultra photorealistic wide landscape photograph of ${plan.worldName}, $summary, '
        'natural sunlight, crisp atmospheric sky, detailed vegetation and rock textures, 35mm DSLR, filmic lighting';
    final completer = Completer<LokaraAiRuntimeEvent>();
    setState(() {
      _runningTask = true;
      _activeTaskId = taskId;
      _activeTaskCompleter = completer;
      _liveTokens = 0;
      _activePhaseText = 'Preparing $modelId (memory-safe SD 1.5)...';
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Starting $modelId (6 LCM steps, CPU memory-safe mode). Keep the notification active; CPU rendering can take several minutes on mobile.',
        ),
      ),
    );
    try {
      await LokaraAiRuntimeClient.runMnnDiffusion(
        taskId: taskId,
        modelId: modelId,
        prompt: prompt,
        outputPath: outPath,
        steps: 6,
      );
      final ev = await completer.future.timeout(
        const Duration(minutes: 40),
        onTimeout: () => LokaraAiRuntimeEvent(
          type: 'error',
          taskId: taskId,
          modelId: modelId,
          message: 'SD 1.5 generation timed out after 40 minutes.',
        ),
      );
      if (!mounted) return;
      if (ev.type == 'completed' && File(outPath).existsSync()) {
        setState(() {
          _builtVistaPath = outPath;
          _activePhaseText = 'Photoreal SD 1.5 plate generated.';
        });
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Photoreal SD 1.5 plate saved to plates/key_vista_sd15.png!',
            ),
          ),
        );
      } else {
        final errText =
            ev.message ??
            'MNN SD 1.5 generation failed (${ev.code ?? "error"}).';
        setState(() {
          _activePhaseText = 'SD 1.5 skipped/failed: $errText';
        });
        messenger.showSnackBar(SnackBar(content: Text(errText)));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _activePhaseText = 'SD 1.5 error: $e';
        });
        messenger.showSnackBar(SnackBar(content: Text('MNN SD 1.5 error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _runningTask = false;
          _activeTaskId = '';
          _activeTaskCompleter = null;
        });
      }
    }
  }

  void _resetForNewWorld() {
    _stopBuildClock();
    _loadSavedDrafts();
    _restoring = true;
    _nameCtrl.clear();
    _conceptCtrl.clear();
    _restoring = false;
    setState(() {
      _sessionId = 'world_${DateTime.now().millisecondsSinceEpoch}';
      _request = null;
      _plan = null;
      _streamedText.clear();
      _activeTaskId = '';
      _activePhaseText = '';
      _runtimeError = null;
      _builtGlbPath = null;
      _builtVistaPath = null;
      _builtUpscaledPath = null;
      _builtDepthPath = null;
      _buildActiveStepIdx = -1;
      _buildActiveStepFraction = 0.0;
      _buildElapsedMs = 0;
      _lastUnloadedModelId = null;
      _buildTransitionLabel = null;
      _runningTask = false;
      _cancelRequested = false;
      _stage = _WorldGenStage.concept;
    });
  }

  Widget _buildFinalReviewStage(BuildContext context) {
    final c = LokaraColors.of(context);
    final plan = _plan;
    if (plan == null) return const SizedBox.shrink();

    final hasRealGlb =
        _builtGlbPath != null && File(_builtGlbPath!).existsSync();
    final isLegacyPlan = plan.isLegacyOneStepPlan;
    final doneCount = plan.executionSteps
        .where((s) => s.status == LokaraWorldStepStatus.checkpointed)
        .length;
    final failedCount = plan.executionSteps
        .where((s) => s.status == LokaraWorldStepStatus.failed)
        .length;
    final isCleanSuccess = hasRealGlb && failedCount == 0;
    final rawLighting = plan.worldSpecs['lighting'];
    final lighting = rawLighting is Map
        ? Map<String, dynamic>.from(rawLighting)
        : const <String, dynamic>{};
    final envMood =
        lighting['time_of_day']?.toString() ?? plan.theme.defaultLightingMood;
    final sunEl = lighting['sun_elevation_deg'] is num
        ? (lighting['sun_elevation_deg'] as num).toDouble()
        : 28.0;
    final fogDens = lighting['fog_density'] is num
        ? (lighting['fog_density'] as num).toDouble()
        : plan.theme.defaultFogDensity;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasRealGlb) ...[
          LokaraFilamentWorldPreviewCard(
            glbPath: _builtGlbPath!,
            theme: plan.theme,
            environmentMood: envMood,
            sunElevationDeg: sunEl,
            fogDensity: fogDens,
            height: 240,
          ),
          const SizedBox(height: 10),
        ],
        _buildPlatesStrip(context),
        if ((_builtVistaPath != null && File(_builtVistaPath!).existsSync()) ||
            (_builtUpscaledPath != null &&
                File(_builtUpscaledPath!).existsSync()) ||
            (_builtDepthPath != null && File(_builtDepthPath!).existsSync()))
          const SizedBox(height: 10),
        LokaraBevelCard(
          highlight: true,
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isCleanSuccess
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                    color: isCleanSuccess ? c.success : c.warning,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      !hasRealGlb
                          ? '${plan.worldName} — 3D World Not Built Yet'
                          : (failedCount > 0
                                ? '${plan.worldName} — $failedCount Layer${failedCount == 1 ? '' : 's'} Failed'
                                : '${plan.worldName} Ready for Review'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _metaChip(context, plan.theme.title),
                  _metaChip(context, plan.theme.renderingProfile),
                  _metaChip(
                    context,
                    '$doneCount/${plan.executionSteps.length} layers built',
                  ),
                  if (failedCount > 0)
                    _metaChip(context, '$failedCount failed'),
                  _metaChip(
                    context,
                    hasRealGlb ? 'world.glb ready' : 'world.glb missing',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!hasRealGlb)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    isLegacyPlan
                        ? 'This saved plan uses the older 1-step format with no Rust 3D world.glb mesh. Upgrade below to keep your generated story and build the real 7-layer Filament PBR world.'
                        : 'No scene/world.glb file was found on disk for this world. Rebuild the 3D mesh before opening it in World Editor so you never see a placeholder terrain.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.warning,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              Text(
                'Saved under worlds/${plan.worldId}/scene/world_pbr_bundle.json${hasRealGlb ? ' + world.glb' : ''}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted, fontSize: 10.6),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const LokaraSectionTitleBar(title: 'Layer Provenance Audit'),
        const SizedBox(height: 6),
        for (var i = 0; i < plan.executionSteps.length; i++) ...[
          _buildStepCard(context, plan.executionSteps[i], i, editable: true),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 10),
        if (hasRealGlb)
          LokaraBevelButton(
            label: 'Accept & Open in World Editor',
            icon: Icons.public_rounded,
            minHeight: 50,
            borderRadius: 18,
            onPressed: () => unawaited(_acceptAndOpenWorldEditor(plan)),
          )
        else ...[
          LokaraBevelButton(
            label: isLegacyPlan
                ? 'Upgrade & Build 3D World (.glb)'
                : 'Build 3D World (.glb)',
            icon: Icons.view_in_ar_rounded,
            minHeight: 50,
            borderRadius: 18,
            onPressed: () => unawaited(_upgradeLegacyPlanAndBuild()),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => unawaited(_markReviewedAndClose()),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Mark Reviewed & Close'),
          ),
        ],
        if (_models.isInstalled('realistic_vision_v6_lcm') ||
            _models.isInstalled('cyberrealistic_sd15')) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _runningTask
                ? null
                : () => unawaited(
                    _generatePhotorealPlateSd15(
                      plan,
                      _models.isInstalled('realistic_vision_v6_lcm')
                          ? 'realistic_vision_v6_lcm'
                          : 'cyberrealistic_sd15',
                    ),
                  ),
            icon: const Icon(Icons.auto_awesome_rounded, size: 16),
            label: Text(
              _runningTask
                  ? 'Generating SD 1.5 Plate ($_liveTokens%)...'
                  : 'Generate Photoreal Plate (SD 1.5)',
            ),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _importPhotorealGlbPack,
          icon: const Icon(Icons.view_in_ar_rounded, size: 16),
          label: const Text('Replace with Photoreal .glb Pack'),
        ),
        const SizedBox(height: 8),
        if (hasRealGlb &&
            plan.executionSteps.any(
              (s) =>
                  s.status == LokaraWorldStepStatus.pending ||
                  s.status == LokaraWorldStepStatus.failed ||
                  s.status == LokaraWorldStepStatus.skipped,
            ))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: _approveAndBuildWorld,
              icon: const Icon(Icons.replay_rounded, size: 16),
              label: const Text('Re-run Pending / Updated Layers'),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _resetForNewWorld,
          icon: const Icon(Icons.add_rounded, size: 16),
          label: const Text('Generate Another World'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => unawaited(
            LokaraProjectProgressReport.copyToClipboard(
              context,
              controller: widget.controller,
              projectId: widget.controller.activeProject.projectId,
              activePlan: plan,
              activeStageLabel: _stage.name,
              activePhaseText: _activePhaseText,
              activeElapsedMs: _buildElapsedMs,
              activeTokPerSec: _liveTokPerSec,
              activeRssMb: _liveRssMb,
              activeFreeRamMb: _liveAvailRamMb,
              activeGlbPath: _builtGlbPath,
              activeError: _runtimeError,
            ),
          ),
          icon: const Icon(Icons.copy_all_rounded, size: 16),
          label: const Text('Copy Detailed Progress Report'),
        ),
      ],
    );
  }

  String _modelDisplayLabel(String assignedId, LokaraModelMetadata? meta) {
    return switch (assignedId) {
      'rust_world_builder' => 'Rust lokara_core (.glb PBR builder)',
      'filament_vista_capture' => 'Google Filament 1.82.0 Snapshot',
      'system_tts_rig' => 'Rust IK Path + Android System TTS',
      'pbr_world_assembler' => 'Google Filament 1.82.0 PBR Assembler',
      _ => meta?.displayName ?? assignedId,
    };
  }

  Widget _buildStepCard(
    BuildContext context,
    LokaraWorldExecutionStep step,
    int index, {
    required bool editable,
  }) {
    final c = LokaraColors.of(context);
    final isBuiltIn = kLokaraBuiltInWorldEngineIds.contains(
      step.assignedModelId,
    );
    final meta = _models.findById(step.assignedModelId);
    final ready = isBuiltIn || _models.isInstalled(step.assignedModelId);
    final badgeTint = switch (step.status) {
      LokaraWorldStepStatus.checkpointed => c.success,
      LokaraWorldStepStatus.failed => c.error,
      LokaraWorldStepStatus.loading ||
      LokaraWorldStepStatus.running => LokaraConceptPalette.goldMid(context),
      LokaraWorldStepStatus.skipped => c.textMuted,
      _ => ready ? c.success : c.warning,
    };

    return LokaraBevelCard(
      borderRadius: 16,
      lipHeight: 2,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: badgeTint.withValues(alpha: 0.18),
                child: Text(
                  '${step.stepIndex}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: badgeTint,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  step.title,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeTint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  step.status == LokaraWorldStepStatus.pending
                      ? (ready ? 'Ready' : 'Needed')
                      : step.status.name.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: badgeTint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Model: ${_modelDisplayLabel(step.assignedModelId, meta)}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary, fontSize: 11),
          ),
          if (step.effectiveRolePurpose.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Purpose: ${step.effectiveRolePurpose}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textPrimary, fontSize: 10.6),
              ),
            ),
          if (step.promptPayload.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Directive: ${step.promptPayload}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted, fontSize: 10.2),
              ),
            ),
          if (step.outputSummary != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                step.outputSummary!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.info, fontSize: 10.5),
              ),
            ),
          if (step.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                step.error!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.error, fontSize: 10.5),
              ),
            ),
          if (editable && step.status == LokaraWorldStepStatus.failed) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.replay_rounded, size: 15),
              label: const Text('Retry This Layer'),
              onPressed: () {
                if (_plan == null || _runningTask) return;
                final updated = List<LokaraWorldExecutionStep>.from(
                  _plan!.executionSteps,
                );
                updated[index] = updated[index].copyWith(
                  status: LokaraWorldStepStatus.pending,
                  error: null,
                );
                setState(
                  () => _plan = _plan!.copyWith(executionSteps: updated),
                );
                unawaited(_approveAndBuildWorld());
              },
            ),
          ],
          if (editable && !isBuiltIn && !ready) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.swap_horiz_rounded, size: 15),
              label: const Text('Download / Use Another Model'),
              onPressed: () async {
                final chosen = await _showMissingModelSheet(
                  targetModelId: step.assignedModelId,
                  roleLabel: step.title,
                  allowSkip: true,
                );
                if (!mounted || chosen == null || _plan == null) return;
                final updated = List<LokaraWorldExecutionStep>.from(
                  _plan!.executionSteps,
                );
                updated[index] = chosen == '__SKIP__'
                    ? updated[index].copyWith(
                        status: LokaraWorldStepStatus.skipped,
                      )
                    : updated[index].copyWith(
                        assignedModelId: chosen,
                        status: LokaraWorldStepStatus.pending,
                        error: null,
                      );
                setState(
                  () => _plan = _plan!.copyWith(executionSteps: updated),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(BuildContext context, String label) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.chipBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.cardBorder.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: c.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ThemeChoiceCard extends StatelessWidget {
  const _ThemeChoiceCard({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final LokaraWorldTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: LokaraBevelCard(
        highlight: selected,
        borderRadius: 18,
        lipHeight: selected ? 4 : 2,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: (selected ? gold : c.info).withValues(alpha: 0.16),
                border: Border.all(
                  color: (selected ? gold : c.cardBorder).withValues(
                    alpha: selected ? 0.75 : 0.45,
                  ),
                ),
              ),
              child: Icon(
                theme.icon,
                size: 18,
                color: selected ? gold : c.heading,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    theme.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    theme.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted, fontSize: 9.8),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
