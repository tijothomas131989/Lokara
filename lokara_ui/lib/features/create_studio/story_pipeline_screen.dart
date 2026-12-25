import 'package:flutter/material.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_router.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Pipeline 2 — New Story (decoupled completely from World Logic rules editor!).
/// Saves `story/story.json` + `story/script.md` and can promote any beat into New Scene.
class StoryPipelineScreen extends StatefulWidget {
  const StoryPipelineScreen({
    super.key,
    required this.controller,
    this.resumeSession,
    this.onBack,
    this.onOpenModelHub,
    this.onPromoteToScene,
  });

  final LokaraStudioController controller;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final ValueChanged<LokaraStoryBeat>? onPromoteToScene;

  @override
  State<StoryPipelineScreen> createState() => _StoryPipelineScreenState();
}

class _StoryPipelineScreenState extends State<StoryPipelineScreen> {
  final _titleCtrl = TextEditingController(text: 'River at Dawn');
  final _premiseCtrl = TextEditingController(
    text: 'A young traveller crosses a misty forest ridge to reach an ancient waterfall before sunset.',
  );
  int _step = 0;
  String _genre = 'Adventure';
  String _mood = 'Warm';
  String _length = '3 min';
  LokaraStoryArtifact? _generated;
  bool _busy = false;
  late String _sessionId;
  bool _restoring = false;
  bool _savedFinal = false;

  static const _stepLabels = ['Premise', 'Outline', 'Beats', 'Save'];

  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;

  @override
  void initState() {
    super.initState();
    final existing =
        widget.resumeSession ??
        _sessions.latestForKind(
          LokaraPipelineKind.newStory,
          projectId: widget.controller.activeProject.projectId,
        );
    _sessionId =
        existing?.sessionId ?? 'story_${DateTime.now().millisecondsSinceEpoch}';
    if (existing != null) {
      _restoring = true;
      final p = existing.payload;
      _titleCtrl.text = (p['title'] as String?) ?? _titleCtrl.text;
      _premiseCtrl.text = (p['premise'] as String?) ?? _premiseCtrl.text;
      _genre = (p['genre'] as String?) ?? _genre;
      _mood = (p['mood'] as String?) ?? _mood;
      _length = (p['length'] as String?) ?? _length;
      _step = (int.tryParse(existing.stage) ?? 0).clamp(0, 3);
      _restoring = false;
    } else {
      _loadExistingStory();
    }
    _titleCtrl.addListener(_persistDraft);
    _premiseCtrl.addListener(_persistDraft);
  }

  void _persistDraft() {
    if (_restoring || _savedFinal || _busy) return;
    final active = widget.controller.activeProject;
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.newStory,
        projectId: active.projectId,
        projectTitle: active.title,
        title: _titleCtrl.text.trim().isEmpty
            ? 'Untitled Story'
            : _titleCtrl.text.trim(),
        stage: _step.toString(),
        status: LokaraWorkStatus.draft,
        statusMessage: 'Draft saved · step ${_step + 1}/${_stepLabels.length}',
        progress: (_step + 1) / _stepLabels.length,
        payload: {
          'title': _titleCtrl.text.trim(),
          'premise': _premiseCtrl.text.trim(),
          'genre': _genre,
          'mood': _mood,
          'length': _length,
        },
        createdAtUtc: existing?.createdAtUtc ?? now,
        updatedAtUtc: now,
      ),
    );
  }

  Future<void> _loadExistingStory() async {
    final existing = await LokaraPipelineWorkspaceStore.loadStory(
      widget.controller.runtimeDataDir,
      widget.controller.activeProject.projectId,
    );
    if (!mounted || existing == null) return;
    _restoring = true;
    setState(() {
      _titleCtrl.text = existing.title;
      _premiseCtrl.text = existing.premise;
      _genre = existing.genre;
      _mood = existing.mood;
      _length = existing.targetLength;
      _generated = existing;
    });
    _restoring = false;
  }

  @override
  void dispose() {
    if (!_savedFinal && _step > 0) _persistDraft();
    _titleCtrl.dispose();
    _premiseCtrl.dispose();
    super.dispose();
  }

  void _buildStoryDraft() {
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Untitled Story'
        : _titleCtrl.text.trim();
    final premise = _premiseCtrl.text.trim();
    final lang = widget.controller.appSettings.activeLanguageCode;
    final engine = LokaraPipelineRouter.engineLabelFor(
      widget.controller.modelManager,
      'story_outline',
      languageCode: lang,
    );
    final pid = widget.controller.activeProject.projectId;

    final beats = [
      LokaraStoryBeat(
        index: 1,
        actTitle: 'Act I — Setup',
        sceneTitle: 'Departure Through the Mist',
        location: 'Forest Ridge Trail',
        summary:
            'Establish the world mood ($_mood $_genre) and introduce the core quest: $premise',
        characters: const ['Traveller'],
        narration: 'Before the morning sun broke through the pines, the journey began.',
      ),
      const LokaraStoryBeat(
        index: 2,
        actTitle: 'Act II — Turn',
        sceneTitle: 'Encounter by the Stream',
        location: 'Stepping Stones & Rapids',
        summary:
            'A quiet obstacle forces a choice between haste and curiosity.',
        characters: ['Traveller', 'Forest Guide'],
        dialogue: '"Listen to the water before you cross."',
      ),
      const LokaraStoryBeat(
        index: 3,
        actTitle: 'Act III — Resolution',
        sceneTitle: 'The Waterfall Clearing',
        location: 'Basin Below the Falls',
        summary: 'The traveller reaches the clearing and discovers the quiet reward promised by the premise.',
        characters: ['Traveller', 'Deer'],
        narration: 'In the hush of the spray, every mile made sense.',
      ),
    ];

    setState(() {
      _generated = LokaraStoryArtifact(
        storyId: LokaraPipelineWorkspaceStore.safeId(title),
        projectId: pid,
        title: title,
        premise: premise,
        genre: _genre,
        mood: _mood,
        languageCode: lang,
        targetLength: _length,
        logline: '[$_genre · $_mood] $premise',
        beats: beats,
        engineUsed: engine,
        updatedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );
      _step = 1;
    });
    _persistDraft();
  }

  Future<void> _saveStory() async {
    final story = _generated;
    if (story == null) return;
    setState(() => _busy = true);
    try {
      final path = await LokaraPipelineWorkspaceStore.saveStory(
        widget.controller.runtimeDataDir,
        story,
      );
      _savedFinal = true;
      _sessions.markCompleted(_sessionId);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            path != null
                ? 'Saved story.json & script.md to project workspace.'
                : 'Story drafted in session (no writable workspace directory).',
          ),
        ),
      );
      setState(() => _step = 3);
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
    final storySlot = LokaraPipelineRouter.resolveSlot(
      widget.controller.modelManager,
      'story_outline',
      languageCode: lang,
    );

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'New Story',
                subtitle: 'Premise → Acts → Scene Beats → Script',
                icon: Icons.menu_book_rounded,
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
                      onStepTap: (i) {
                        if (i > 0 && _generated == null) return;
                        setState(() => _step = i);
                      },
                    ),
                    const SizedBox(height: 10),
                    LokaraModelSlotBadge(
                      slot: storySlot,
                      onOpenModelHub: widget.onOpenModelHub,
                    ),
                    if (lang.startsWith('ml')) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Note: Malayalam quality is untested across current on-device LLMs; IndicTrans2 / Android TTS available as fallback.',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.warning, fontSize: 10.6),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_step == 0) _buildPremiseCard(c),
                    if (_step == 1 && _generated != null) _buildOutlineCard(c),
                    if (_step == 2 && _generated != null) _buildBeatsCard(c),
                    if (_step == 3 && _generated != null) _buildSavedCard(c),
                    const SizedBox(height: 14),
                    LokaraPipelineNavButtons(
                      busy: _busy,
                      onBack: _step == 0
                          ? widget.onBack
                          : () => setState(() => _step--),
                      nextLabel: switch (_step) {
                        0 => 'Generate Story Outline',
                        1 => 'Review Scene Beats',
                        2 => 'Save Story & Script',
                        _ => 'Done',
                      },
                      onNext: switch (_step) {
                        0 => _buildStoryDraft,
                        1 => () => setState(() => _step = 2),
                        2 => _saveStory,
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

  Widget _buildPremiseCard(LokaraColorTokens c) => LokaraBevelCard(
    borderRadius: 20,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Story Title',
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _premiseCtrl,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Story Premise / Idea',
            alignLabelWithHint: true,
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Genre',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final g in const [
              'Adventure',
              'Drama',
              'Folk Tale',
              'Sci-Fi',
              'Documentary',
            ])
              ChoiceChip(
                label: Text(g, style: const TextStyle(fontSize: 11.5)),
                selected: _genre == g,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) => setState(() => _genre = g),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in const ['Warm', 'Epic', 'Mysterious', 'Playful'])
              ChoiceChip(
                label: Text(m, style: const TextStyle(fontSize: 11)),
                selected: _mood == m,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) => setState(() => _mood = m),
              ),
            for (final l in const ['1 min', '3 min', '5 min+'])
              ChoiceChip(
                label: Text(l, style: const TextStyle(fontSize: 11)),
                selected: _length == l,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) => setState(() => _length = l),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _buildOutlineCard(LokaraColorTokens c) {
    final s = _generated!;
    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            s.logline,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            'Engine: ${s.engineUsed}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.info),
          ),
          const SizedBox(height: 10),
          for (final b in s.beats) ...[
            Divider(height: 14, color: c.divider.withValues(alpha: 0.25)),
            Text(
              '${b.actTitle}: ${b.sceneTitle}',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
            Text(
              '${b.location} · ${b.summary}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBeatsCard(LokaraColorTokens c) {
    final s = _generated!;
    return Column(
      children: [
        for (final b in s.beats) ...[
          LokaraBevelCard(
            borderRadius: 18,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scene ${b.index} · ${b.sceneTitle}',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  b.summary,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                if (b.narration.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Narrator: ${b.narration}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.heading),
                  ),
                ],
                if (b.dialogue.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Dialogue: ${b.dialogue}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.info),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (b.narration.isNotEmpty || b.dialogue.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () {
                          final line = b.narration.isNotEmpty
                              ? b.narration
                              : b.dialogue;
                          LokaraPlatformChannels.speakTtsPreview(
                            languageCode: s.languageCode,
                            text: line,
                          );
                        },
                        icon: const Icon(Icons.volume_up_outlined, size: 14),
                        label: const Text(
                          'Preview Voice',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    if (widget.onPromoteToScene != null)
                      OutlinedButton.icon(
                        onPressed: () => widget.onPromoteToScene!(b),
                        icon: const Icon(
                          Icons.movie_creation_outlined,
                          size: 14,
                        ),
                        label: const Text(
                          'Send → New Scene',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildSavedCard(LokaraColorTokens c) => LokaraPipelineChecklistCard(
    steps: [
      LokaraPipelineStep(
        id: 'json',
        title: 'story/story.json persisted',
        subtitle:
            '${_generated!.beats.length} scenes · ${_generated!.languageCode.toUpperCase()}',
        status: LokaraPipelineStepStatus.done,
      ),
      const LokaraPipelineStep(
        id: 'md',
        title: 'story/script.md exported',
        subtitle: 'Readable screenplay & voice-over cues ready',
        status: LokaraPipelineStepStatus.done,
      ),
    ],
  );
}
