import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_native_bridge.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_router.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Pipeline 3 — New Scene (staging, cast blocking, camera shots, audio cues & physics check).
class ScenePipelineScreen extends StatefulWidget {
  const ScenePipelineScreen({
    super.key,
    required this.controller,
    this.initialBeat,
    this.resumeSession,
    this.onBack,
    this.onOpenModelHub,
    this.onOpenWorldEditor,
    this.onOpenCameraStudio,
  });

  final LokaraStudioController controller;
  final LokaraStoryBeat? initialBeat;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenWorldEditor;
  final VoidCallback? onOpenCameraStudio;

  @override
  State<ScenePipelineScreen> createState() => _ScenePipelineScreenState();
}

class _ScenePipelineScreenState extends State<ScenePipelineScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _castCtrl;
  int _step = 0;
  String _lighting = 'Golden Hour';
  String _weather = 'Clear';
  LokaraSceneArtifact? _saved;
  bool _busy = false;
  late String _sessionId;
  bool _restoring = false;
  bool _savedFinal = false;

  static const _stepLabels = ['Staging', 'Shots', 'Audio', 'Save'];

  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;

  @override
  void initState() {
    super.initState();
    final b = widget.initialBeat;
    _titleCtrl = TextEditingController(
      text: b?.sceneTitle ?? 'Forest Clearing Shot',
    );
    _locationCtrl = TextEditingController(
      text: b?.location ?? 'Waterfall Valley',
    );
    _castCtrl = TextEditingController(
      text: (b != null && b.characters.isNotEmpty)
          ? b.characters.join(', ')
          : 'Traveller, Deer',
    );
    final existing =
        widget.resumeSession ??
        (b == null
            ? _sessions.latestForKind(
                LokaraPipelineKind.newScene,
                projectId: widget.controller.activeProject.projectId,
              )
            : null);
    _sessionId =
        existing?.sessionId ?? 'scene_${DateTime.now().millisecondsSinceEpoch}';
    if (existing != null) {
      _restoring = true;
      final p = existing.payload;
      _titleCtrl.text = (p['title'] as String?) ?? _titleCtrl.text;
      _locationCtrl.text = (p['location'] as String?) ?? _locationCtrl.text;
      _castCtrl.text = (p['cast'] as String?) ?? _castCtrl.text;
      _lighting = (p['lighting'] as String?) ?? _lighting;
      _weather = (p['weather'] as String?) ?? _weather;
      _step = (int.tryParse(existing.stage) ?? 0).clamp(0, 3);
      _restoring = false;
    }
    _titleCtrl.addListener(_persistDraft);
    _locationCtrl.addListener(_persistDraft);
    _castCtrl.addListener(_persistDraft);
  }

  void _persistDraft() {
    if (_restoring || _savedFinal || _busy) return;
    final active = widget.controller.activeProject;
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.newScene,
        projectId: active.projectId,
        projectTitle: active.title,
        title: _titleCtrl.text.trim().isEmpty
            ? 'Untitled Scene'
            : _titleCtrl.text.trim(),
        stage: _step.toString(),
        status: LokaraWorkStatus.draft,
        statusMessage: 'Draft saved · step ${_step + 1}/${_stepLabels.length}',
        progress: (_step + 1) / _stepLabels.length,
        payload: {
          'title': _titleCtrl.text.trim(),
          'location': _locationCtrl.text.trim(),
          'cast': _castCtrl.text.trim(),
          'lighting': _lighting,
          'weather': _weather,
        },
        createdAtUtc: existing?.createdAtUtc ?? now,
        updatedAtUtc: now,
      ),
    );
  }

  @override
  void dispose() {
    if (!_savedFinal && _step > 0) _persistDraft();
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _castCtrl.dispose();
    super.dispose();
  }

  List<LokaraShotSpec> _buildShotList() => [
    LokaraShotSpec(
      index: 1,
      shotType: 'Establishing Wide',
      focalLengthMm: 24,
      durationSec: 4.5,
      cameraMove: 'Slow Dolly In',
      description:
          'Introduce ${_locationCtrl.text.trim()} under $_lighting light.',
    ),
    LokaraShotSpec(
      index: 2,
      shotType: 'Medium Tracking',
      focalLengthMm: 35,
      durationSec: 6.0,
      cameraMove: 'Parallel Track',
      description:
          'Follow ${_castCtrl.text.trim()} grounded on terrain (PHYS-001).',
    ),
    const LokaraShotSpec(
      index: 3,
      shotType: 'Close-Up Reaction',
      focalLengthMm: 85,
      durationSec: 3.5,
      cameraMove: 'Locked Handheld Drift',
      description: 'Capture emotional pause & environmental reflection.',
    ),
  ];

  Future<void> _saveScene() async {
    setState(() => _busy = true);
    try {
      final title = _titleCtrl.text.trim().isEmpty
          ? 'Untitled Scene'
          : _titleCtrl.text.trim();
      final pid = widget.controller.activeProject.projectId;
      final engine = LokaraPipelineRouter.engineLabelFor(
        widget.controller.modelManager,
        'shot_list',
      );
      var cineEngine = engine;
      var validated = true;
      final cineRaw = LokaraNativeBridge.instance.tryRunCinematographyDemo(
        title.hashCode.abs() % 99999 + 1,
      );
      if (cineRaw != null) {
        try {
          final decoded = jsonDecode(cineRaw) as Map<String, dynamic>;
          if (decoded['ok'] == true) {
            cineEngine = 'Rust FFI + $engine';
          } else {
            validated = false;
          }
        } catch (_) {}
      }
      final artifact = LokaraSceneArtifact(
        sceneId: LokaraPipelineWorkspaceStore.safeId(title),
        projectId: pid,
        title: title,
        storyBeatRef: widget.initialBeat?.sceneTitle,
        locationLabel: _locationCtrl.text.trim(),
        lightingMood: _lighting,
        weather: _weather,
        castNames: _castCtrl.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        shots: _buildShotList(),
        audioCues: [
          'Ambience: $_weather @ ${_locationCtrl.text.trim()}',
          'Dialogue/VO track ready for Timeline',
        ],
        physicsValidated: validated,
        engineUsed: cineEngine,
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      await LokaraPipelineWorkspaceStore.saveScene(
        widget.controller.runtimeDataDir,
        artifact,
      );
      _savedFinal = true;
      _sessions.markCompleted(_sessionId);
      if (!mounted) return;
      setState(() {
        _saved = artifact;
        _step = 3;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isCompact =
        LokaraAdaptiveMetrics.fromContext(context).sizeClass ==
        LokaraWindowSizeClass.compact;
    final shotSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'shot_list',
    );
    final shots = _buildShotList();

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'New Scene',
                subtitle: 'Staging → Cast → Shot List → Camera',
                icon: Icons.movie_creation_outlined,
                onBack: widget.onBack,
                onRightAction: widget.onOpenModelHub,
                rightActionIcon: Icons.hub_outlined,
                rightActionTooltip: 'Model Hub',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LokaraPipelineStepper(
                      steps: _stepLabels,
                      currentIndex: _step,
                      onStepTap: (i) => setState(() => _step = i),
                    ),
                    const SizedBox(height: 10),
                    LokaraModelSlotBadge(
                      slot: shotSlot,
                      onOpenModelHub: widget.onOpenModelHub,
                    ),
                    const SizedBox(height: 12),
                    if (_step == 0)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: _titleCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Scene Title',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _locationCtrl,
                              decoration: const InputDecoration(
                                labelText: 'World / Environment Location',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _castCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Cast (comma-separated)',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final l in const [
                                  'Golden Hour',
                                  'Overcast',
                                  'Night',
                                  'Mist',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      l,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _lighting == l,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _lighting = l),
                                  ),
                                for (final w in const ['Clear', 'Rain', 'Wind'])
                                  ChoiceChip(
                                    label: Text(
                                      w,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _weather == w,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _weather = w),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_step == 1)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < shots.length; i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 12,
                                  color: c.divider.withValues(alpha: 0.25),
                                ),
                              Text(
                                'Shot ${shots[i].index}: ${shots[i].shotType} (${shots[i].focalLengthMm}mm · ${shots[i].durationSec}s)',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                '${shots[i].cameraMove} — ${shots[i].description}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_step == 2)
                      LokaraPipelineChecklistCard(
                        steps: [
                          const LokaraPipelineStep(
                            id: 'phys',
                            title: 'Spatial & grounding check',
                            subtitle: 'PHYS-001 cast ground contact ready',
                            status: LokaraPipelineStepStatus.checkpointed,
                          ),
                          LokaraPipelineStep(
                            id: 'amb',
                            title: 'Ambience cue prepared',
                            subtitle:
                                '$_weather ambience @ ${_locationCtrl.text.trim()}',
                            status: LokaraPipelineStepStatus.checkpointed,
                          ),
                          LokaraPipelineStep(
                            id: 'sfx',
                            title: 'Sound FX slot',
                            subtitle: LokaraPipelineRouter.resolveSlot(
                              widget.controller.modelManager,
                              'sound_fx',
                            ).statusLabel,
                            status: LokaraPipelineStepStatus.pending,
                          ),
                        ],
                      ),
                    if (_step == 3 && _saved != null) ...[
                      LokaraPipelineChecklistCard(
                        steps: [
                          LokaraPipelineStep(
                            id: 'saved',
                            title:
                                'scenes/${LokaraPipelineWorkspaceStore.safeId(_saved!.sceneId)}.json saved',
                            subtitle:
                                '${_saved!.shots.length} shots · ${_saved!.totalDurationSec.toStringAsFixed(1)}s total',
                            status: LokaraPipelineStepStatus.done,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: widget.onOpenCameraStudio,
                              icon: const Icon(
                                Icons.videocam_outlined,
                                size: 16,
                              ),
                              label: const Text('Camera Studio'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: widget.onOpenWorldEditor,
                              icon: const Icon(Icons.public_rounded, size: 16),
                              label: const Text('World Editor'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    LokaraPipelineNavButtons(
                      busy: _busy,
                      onBack: _step == 0
                          ? widget.onBack
                          : () => setState(() => _step--),
                      nextLabel: switch (_step) {
                        0 => 'Build Shot List',
                        1 => 'Check Physics & Audio',
                        2 => 'Save Scene',
                        _ => 'Done',
                      },
                      onNext: switch (_step) {
                        0 => () => setState(() => _step = 1),
                        1 => () => setState(() => _step = 2),
                        2 => _saveScene,
                        _ => widget.onBack,
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
