import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_router.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Pipeline 6 — Create Environment (focused set-piece, backdrop, 2.5D depth parallax,
/// lighting, weather, PBR dressing -> hands off to LightingStudioScreen or WorldEditorScreen).
class EnvironmentPipelineScreen extends StatefulWidget {
  const EnvironmentPipelineScreen({
    super.key,
    required this.controller,
    this.resumeSession,
    this.onBack,
    this.onOpenModelHub,
    this.onOpenLightingStudio,
    this.onOpenWorldEditor,
  });

  final LokaraStudioController controller;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenLightingStudio;
  final VoidCallback? onOpenWorldEditor;

  @override
  State<EnvironmentPipelineScreen> createState() =>
      _EnvironmentPipelineScreenState();
}

class _EnvironmentPipelineScreenState extends State<EnvironmentPipelineScreen> {
  final _nameCtrl = TextEditingController(text: 'Misty Riverbank Set');
  final _promptCtrl = TextEditingController(
    text: 'Mossy boulders beside calm shallow water, ferns, soft morning fog rays.',
  );
  int _step = 0;
  String _setting = 'Riverside';
  String _backdropMode = 'Procedural Sky';
  bool _depthParallax = true;
  String _timeOfDay = 'Golden Hour';
  String _weather = 'Morning Mist';
  String _ambience = 'Flowing River';
  final Set<String> _dressing = {'Rocks', 'Ferns', 'Puddles'};
  LokaraEnvironmentArtifact? _saved;
  bool _busy = false;
  late String _sessionId;
  bool _restoring = false;
  bool _savedFinal = false;

  static const _stepLabels = ['Setting', 'Backdrop', 'Lighting', 'Save'];

  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;

  @override
  void initState() {
    super.initState();
    final existing =
        widget.resumeSession ??
        _sessions.latestForKind(
          LokaraPipelineKind.createEnvironment,
          projectId: widget.controller.activeProject.projectId,
        );
    _sessionId =
        existing?.sessionId ?? 'env_${DateTime.now().millisecondsSinceEpoch}';
    if (existing != null) {
      _restoring = true;
      final p = existing.payload;
      _nameCtrl.text = (p['name'] as String?) ?? _nameCtrl.text;
      _promptCtrl.text = (p['prompt'] as String?) ?? _promptCtrl.text;
      _setting = (p['setting'] as String?) ?? _setting;
      _backdropMode = (p['backdropMode'] as String?) ?? _backdropMode;
      _depthParallax = (p['depthParallax'] as bool?) ?? _depthParallax;
      _timeOfDay = (p['timeOfDay'] as String?) ?? _timeOfDay;
      _weather = (p['weather'] as String?) ?? _weather;
      _ambience = (p['ambience'] as String?) ?? _ambience;
      _step = (int.tryParse(existing.stage) ?? 0).clamp(0, 3);
      _restoring = false;
    }
    _nameCtrl.addListener(_persistDraft);
    _promptCtrl.addListener(_persistDraft);
  }

  void _persistDraft() {
    if (_restoring || _savedFinal || _busy) return;
    final active = widget.controller.activeProject;
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.createEnvironment,
        projectId: active.projectId,
        projectTitle: active.title,
        title: _nameCtrl.text.trim().isEmpty
            ? 'New Environment'
            : _nameCtrl.text.trim(),
        stage: _step.toString(),
        status: LokaraWorkStatus.draft,
        statusMessage: 'Draft saved · step ${_step + 1}/${_stepLabels.length}',
        progress: (_step + 1) / _stepLabels.length,
        payload: {
          'name': _nameCtrl.text.trim(),
          'prompt': _promptCtrl.text.trim(),
          'setting': _setting,
          'backdropMode': _backdropMode,
          'depthParallax': _depthParallax,
          'timeOfDay': _timeOfDay,
          'weather': _weather,
          'ambience': _ambience,
        },
        createdAtUtc: existing?.createdAtUtc ?? now,
        updatedAtUtc: now,
      ),
    );
  }

  @override
  void dispose() {
    if (!_savedFinal && _step > 0) _persistDraft();
    _nameCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveEnv() async {
    setState(() => _busy = true);
    try {
      final name = _nameCtrl.text.trim().isEmpty
          ? 'Environment Set'
          : _nameCtrl.text.trim();
      final pid = widget.controller.activeProject.projectId;
      final engine = LokaraPipelineRouter.engineLabelFor(
        widget.controller.modelManager,
        'concept_image',
      );
      final artifact = LokaraEnvironmentArtifact(
        environmentId: LokaraPipelineWorkspaceStore.safeId(name),
        projectId: pid,
        name: name,
        setting: _setting,
        prompt: _promptCtrl.text.trim(),
        backdropMode: _backdropMode,
        depthParallax: _depthParallax,
        timeOfDay: _timeOfDay,
        weather: _weather,
        lightingMood: '$_timeOfDay · $_weather',
        dressingKit: _dressing.toList(),
        ambienceCue: _ambience,
        engineUsed: engine,
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      await LokaraPipelineWorkspaceStore.saveEnvironment(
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
    final imgSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'concept_image',
    );
    final depthSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'depth_map',
    );

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Create Environment',
                subtitle: 'Set-piece → Backdrop → Mood → Lighting',
                icon: Icons.landscape_outlined,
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
                    const SizedBox(height: 12),
                    if (_step == 0)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Environment Name',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _promptCtrl,
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: 'Atmosphere & Set Dressing Notes',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final s in const [
                                  'Riverside',
                                  'Forest Clearing',
                                  'Courtyard',
                                  'Indoor Room',
                                  'Street',
                                  'Rooftop',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      s,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _setting == s,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _setting = s),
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
                            LokaraModelSlotBadge(
                              slot: imgSlot,
                              onOpenModelHub: widget.onOpenModelHub,
                            ),
                            const SizedBox(height: 8),
                            LokaraModelSlotBadge(
                              slot: depthSlot,
                              onOpenModelHub: widget.onOpenModelHub,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in const [
                                  'Procedural Sky',
                                  'SD 1.5 + 4× Upscale',
                                  'Z-Image-Turbo Pack',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      m,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _backdropMode == m,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _backdropMode = m),
                                  ),
                              ],
                            ),
                            SwitchListTile.adaptive(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Compute 2.5D parallax depth map',
                              ),
                              value: _depthParallax,
                              onChanged: (v) =>
                                  setState(() => _depthParallax = v),
                            ),
                          ],
                        ),
                      ),
                    if (_step == 2)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in const [
                                  'Dawn',
                                  'Golden Hour',
                                  'Noon',
                                  'Blue Hour',
                                  'Night',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      t,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _timeOfDay == t,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _timeOfDay = t),
                                  ),
                                for (final w in const [
                                  'Clear',
                                  'Morning Mist',
                                  'Rain',
                                  'Storm',
                                ])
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
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final prop in const [
                                  'Rocks',
                                  'Ferns',
                                  'Puddles',
                                  'Lanterns',
                                  'Trees',
                                  'Props',
                                ])
                                  FilterChip(
                                    label: Text(
                                      prop,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _dressing.contains(prop),
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (sel) => setState(() {
                                      if (sel) {
                                        _dressing.add(prop);
                                      } else {
                                        _dressing.remove(prop);
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final a in const [
                                  'Flowing River',
                                  'Soft Rain',
                                  'Forest Birds',
                                  'Wind',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      a,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _ambience == a,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _ambience = a),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_step == 3 && _saved != null) ...[
                      LokaraPipelineChecklistCard(
                        steps: [
                          LokaraPipelineStep(
                            id: 'env',
                            title:
                                'environments/${_saved!.environmentId}.json saved',
                            subtitle:
                                '${_saved!.setting} · ${_saved!.lightingMood} · ${_saved!.dressingKit.join(', ')}',
                            status: LokaraPipelineStepStatus.done,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: widget.onOpenLightingStudio,
                              icon: const Icon(
                                Icons.wb_sunny_outlined,
                                size: 16,
                              ),
                              label: const Text('Lighting Studio'),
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
                        0 => 'Backdrop & Depth',
                        1 => 'Lighting & Dressing',
                        2 => 'Save Environment',
                        _ => 'Done',
                      },
                      onNext: switch (_step) {
                        0 => () => setState(() => _step = 1),
                        1 => () => setState(() => _step = 2),
                        2 => _saveEnv,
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
