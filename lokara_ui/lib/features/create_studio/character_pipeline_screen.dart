import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_native_bridge.dart';
import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_router.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Pipeline 5 — Create Character & Animation (identity, rig preset, optional cut-out/portrait,
/// voice preview, motion pack -> hands off directly into CharacterStudioScreen).
class CharacterPipelineScreen extends StatefulWidget {
  const CharacterPipelineScreen({
    super.key,
    required this.controller,
    this.resumeSession,
    this.onBack,
    this.onOpenModelHub,
    this.onOpenCharacterStudio,
  });

  final LokaraStudioController controller;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenCharacterStudio;

  @override
  State<CharacterPipelineScreen> createState() =>
      _CharacterPipelineScreenState();
}

class _CharacterPipelineScreenState extends State<CharacterPipelineScreen> {
  final _nameCtrl = TextEditingController(text: 'Aarav');
  final _roleCtrl = TextEditingController(text: 'Traveller');
  final _traitsCtrl = TextEditingController(text: 'Curious, calm, observant');
  final _outfitCtrl = TextEditingController(
    text: 'Weathered rain cloak, linen shirt, boots',
  );
  final _lineCtrl = TextEditingController(
    text: 'We can reach the waterfall before dusk.',
  );
  int _step = 0;
  String _ageGroup = 'Adult';
  int _heightCm = 172;
  String _buildType = 'Athletic';
  final Set<String> _animations = {'Idle', 'Walk', 'Speak', 'Look Around'};
  LokaraCharacterArtifact? _saved;
  bool _busy = false;
  late String _sessionId;
  bool _restoring = false;
  bool _savedFinal = false;

  static const _stepLabels = ['Identity', 'Rig', 'Voice', 'Motion', 'Save'];

  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;

  @override
  void initState() {
    super.initState();
    final existing =
        widget.resumeSession ??
        _sessions.latestForKind(
          LokaraPipelineKind.createCharacter,
          projectId: widget.controller.activeProject.projectId,
        );
    _sessionId =
        existing?.sessionId ?? 'char_${DateTime.now().millisecondsSinceEpoch}';
    if (existing != null) {
      _restoring = true;
      final p = existing.payload;
      _nameCtrl.text = (p['name'] as String?) ?? _nameCtrl.text;
      _roleCtrl.text = (p['role'] as String?) ?? _roleCtrl.text;
      _traitsCtrl.text = (p['traits'] as String?) ?? _traitsCtrl.text;
      _outfitCtrl.text = (p['outfit'] as String?) ?? _outfitCtrl.text;
      _lineCtrl.text = (p['line'] as String?) ?? _lineCtrl.text;
      _ageGroup = (p['ageGroup'] as String?) ?? _ageGroup;
      _heightCm = ((p['heightCm'] as num?) ?? _heightCm).toInt();
      _buildType = (p['buildType'] as String?) ?? _buildType;
      _step = (int.tryParse(existing.stage) ?? 0).clamp(0, 4);
      _restoring = false;
    }
    _nameCtrl.addListener(_persistDraft);
    _roleCtrl.addListener(_persistDraft);
    _traitsCtrl.addListener(_persistDraft);
    _outfitCtrl.addListener(_persistDraft);
    _lineCtrl.addListener(_persistDraft);
  }

  void _persistDraft() {
    if (_restoring || _savedFinal || _busy) return;
    final active = widget.controller.activeProject;
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.createCharacter,
        projectId: active.projectId,
        projectTitle: active.title,
        title: _nameCtrl.text.trim().isEmpty
            ? 'New Character'
            : _nameCtrl.text.trim(),
        stage: _step.toString(),
        status: LokaraWorkStatus.draft,
        statusMessage: 'Draft saved · step ${_step + 1}/${_stepLabels.length}',
        progress: (_step + 1) / _stepLabels.length,
        payload: {
          'name': _nameCtrl.text.trim(),
          'role': _roleCtrl.text.trim(),
          'traits': _traitsCtrl.text.trim(),
          'outfit': _outfitCtrl.text.trim(),
          'line': _lineCtrl.text.trim(),
          'ageGroup': _ageGroup,
          'heightCm': _heightCm,
          'buildType': _buildType,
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
    _roleCtrl.dispose();
    _traitsCtrl.dispose();
    _outfitCtrl.dispose();
    _lineCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCharacter() async {
    setState(() => _busy = true);
    try {
      final name = _nameCtrl.text.trim().isEmpty
          ? 'Character'
          : _nameCtrl.text.trim();
      final pid = widget.controller.activeProject.projectId;
      final lang = widget.controller.appSettings.activeLanguageCode;
      final voiceSlot = LokaraPipelineRouter.resolveSlot(
        widget.controller.modelManager,
        'voice_tts',
        languageCode: lang,
      );
      final engine = LokaraPipelineRouter.engineLabelFor(
        widget.controller.modelManager,
        'character_design',
      );
      var rigEngine = engine;
      var rigPreset = 'Procedural Rust Humanoid ($_ageGroup · $_buildType)';
      final pathRaw = LokaraNativeBridge.instance.tryRunCharacterPathDemo(
        name.hashCode.abs() % 99999 + 1,
      );
      if (pathRaw != null) {
        try {
          final decoded = jsonDecode(pathRaw) as Map<String, dynamic>;
          if (decoded['ok'] == true) {
            rigEngine = 'Rust FFI + $engine';
            rigPreset =
                'Rust IK/Path Humanoid ($_ageGroup · $_buildType · validated)';
          }
        } catch (_) {}
      }
      final artifact = LokaraCharacterArtifact(
        characterId: LokaraPipelineWorkspaceStore.safeId(name),
        projectId: pid,
        name: name,
        role: _roleCtrl.text.trim(),
        ageGroup: _ageGroup,
        heightCm: _heightCm,
        buildType: _buildType,
        traits: _traitsCtrl.text.trim(),
        outfit: _outfitCtrl.text.trim(),
        rigPreset: rigPreset,
        voiceEngine: voiceSlot.statusLabel,
        languageCode: lang,
        sampleLine: _lineCtrl.text.trim(),
        animations: _animations.toList(),
        engineUsed: rigEngine,
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      await LokaraPipelineWorkspaceStore.saveCharacter(
        widget.controller.runtimeDataDir,
        artifact,
      );
      _savedFinal = true;
      _sessions.markCompleted(_sessionId);
      if (!mounted) return;
      setState(() {
        _saved = artifact;
        _step = 4;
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
    final lang = widget.controller.appSettings.activeLanguageCode;
    final charSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'character_design',
    );
    final voiceSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'voice_tts',
      languageCode: lang,
    );
    final cutoutSlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'cutout_mask',
    );

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Create Character',
                subtitle: 'Identity → Rig → Voice → Motion Pack',
                icon: Icons.accessibility_new_rounded,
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
                      slot: charSlot,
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
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Character Name',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _roleCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Story Role',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _traitsCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Personality & Mood Traits',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _outfitCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Outfit & Materials',
                                isDense: true,
                              ),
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
                            Text(
                              'Built-in Procedural Rust Rig (works offline today; Anny adapter pending)',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.info, fontSize: 10.6),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final a in const [
                                  'Child',
                                  'Youth',
                                  'Adult',
                                  'Elder',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      a,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _ageGroup == a,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _ageGroup = a),
                                  ),
                                for (final b in const [
                                  'Slim',
                                  'Athletic',
                                  'Broad',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      b,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _buildType == b,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _buildType = b),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Height: $_heightCm cm',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: c.heading),
                            ),
                            Slider(
                              value: _heightCm.toDouble(),
                              min: 95,
                              max: 210,
                              onChanged: (v) =>
                                  setState(() => _heightCm = v.round()),
                            ),
                            LokaraModelSlotBadge(
                              slot: cutoutSlot,
                              onOpenModelHub: widget.onOpenModelHub,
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
                            LokaraModelSlotBadge(
                              slot: voiceSlot,
                              onOpenModelHub: widget.onOpenModelHub,
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _lineCtrl,
                              minLines: 2,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Sample Spoken Line',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () {
                                LokaraPlatformChannels.speakTtsPreview(
                                  languageCode: lang,
                                  text: _lineCtrl.text.trim(),
                                );
                              },
                              icon: const Icon(
                                Icons.volume_up_outlined,
                                size: 16,
                              ),
                              label: const Text('Preview Voice'),
                            ),
                          ],
                        ),
                      ),
                    if (_step == 3)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Animation Clips & IK Grounding',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final clip in const [
                                  'Idle',
                                  'Walk',
                                  'Run',
                                  'Wave',
                                  'Speak',
                                  'Look Around',
                                  'Sit',
                                ])
                                  FilterChip(
                                    label: Text(
                                      clip,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _animations.contains(clip),
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (sel) => setState(() {
                                      if (sel) {
                                        _animations.add(clip);
                                      } else {
                                        _animations.remove(clip);
                                      }
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_step == 4 && _saved != null)
                      LokaraPipelineChecklistCard(
                        steps: [
                          LokaraPipelineStep(
                            id: 'char',
                            title:
                                'characters/${_saved!.characterId}.json saved',
                            subtitle:
                                '${_saved!.ageGroup} · ${_saved!.heightCm} cm · ${_saved!.animations.length} motion clips',
                            status: LokaraPipelineStepStatus.done,
                          ),
                          LokaraPipelineStep(
                            id: 'rig',
                            title: 'Rig ready for Character Studio',
                            subtitle: _saved!.rigPreset,
                            status: LokaraPipelineStepStatus.done,
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    LokaraPipelineNavButtons(
                      busy: _busy,
                      onBack: _step == 0
                          ? widget.onBack
                          : () => setState(() => _step--),
                      nextLabel: switch (_step) {
                        0 => 'Body & Rig',
                        1 => 'Voice Profile',
                        2 => 'Motion Clips',
                        3 => 'Save Character',
                        _ => 'Open Character Studio',
                      },
                      onNext: switch (_step) {
                        0 => () => setState(() => _step = 1),
                        1 => () => setState(() => _step = 2),
                        2 => () => setState(() => _step = 3),
                        3 => _saveCharacter,
                        _ => widget.onOpenCharacterStudio ?? widget.onBack,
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
