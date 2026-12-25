import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Pipeline 1 — New Project (`project.json` + atomic workspace directories).
class NewProjectPipelineScreen extends StatefulWidget {
  const NewProjectPipelineScreen({
    super.key,
    required this.controller,
    this.resumeSession,
    this.onBack,
    this.onFinished,
    this.onOpenModelHub,
  });

  final LokaraStudioController controller;
  final LokaraWorkSession? resumeSession;
  final VoidCallback? onBack;
  final VoidCallback? onFinished;
  final VoidCallback? onOpenModelHub;

  @override
  State<NewProjectPipelineScreen> createState() =>
      _NewProjectPipelineScreenState();
}

class _NewProjectPipelineScreenState extends State<NewProjectPipelineScreen> {
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  int _step = 0;
  String _format = 'Short Film';
  String _template = 'Blank';
  LokaraQualityTier _quality = LokaraQualityTier.balanced;
  bool _seedStory = true;
  bool _seedWorld = true;
  bool _seedCharacters = true;
  bool _seedScenes = true;
  bool _saving = false;
  late String _sessionId;
  bool _restoring = false;

  static const _stepLabels = ['Identity', 'Profile', 'Structure', 'Create'];

  LokaraWorkSessionManager get _sessions =>
      widget.controller.workSessionManager;

  @override
  void initState() {
    super.initState();
    _quality = switch (widget.controller.appSettings.defaultQuality) {
      'Simplified' => LokaraQualityTier.simplified,
      'Advanced' => LokaraQualityTier.advanced,
      _ => LokaraQualityTier.balanced,
    };
    final existing =
        widget.resumeSession ??
        _sessions.latestForKind(LokaraPipelineKind.newProject);
    _sessionId =
        existing?.sessionId ??
        'new_project_${DateTime.now().millisecondsSinceEpoch}';
    if (existing != null) {
      _restoring = true;
      final p = existing.payload;
      _titleCtrl.text = (p['title'] as String?) ?? '';
      _notesCtrl.text = (p['notes'] as String?) ?? '';
      _format = (p['format'] as String?) ?? _format;
      _template = (p['template'] as String?) ?? _template;
      _step = (int.tryParse(existing.stage) ?? 0).clamp(0, 3);
      _restoring = false;
    }
    _titleCtrl.addListener(_persistDraft);
    _notesCtrl.addListener(_persistDraft);
  }

  void _persistDraft() {
    if (_restoring || _saving) return;
    if (_titleCtrl.text.trim().isEmpty &&
        _notesCtrl.text.trim().isEmpty &&
        _step == 0) {
      return;
    }
    final active = widget.controller.activeProject;
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _sessions.sessionById(_sessionId);
    _sessions.upsertSession(
      LokaraWorkSession(
        sessionId: _sessionId,
        kind: LokaraPipelineKind.newProject,
        projectId: active.projectId,
        projectTitle: active.title,
        title: _titleCtrl.text.trim().isEmpty
            ? 'New $_format'
            : _titleCtrl.text.trim(),
        stage: _step.toString(),
        status: LokaraWorkStatus.draft,
        statusMessage: 'Draft saved · step ${_step + 1}/${_stepLabels.length}',
        progress: (_step + 1) / _stepLabels.length,
        payload: {
          'title': _titleCtrl.text.trim(),
          'notes': _notesCtrl.text.trim(),
          'format': _format,
          'template': _template,
        },
        createdAtUtc: existing?.createdAtUtc ?? now,
        updatedAtUtc: now,
      ),
    );
  }

  @override
  void dispose() {
    _persistDraft();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _commit() async {
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Untitled $_format Project'
        : _titleCtrl.text.trim();
    setState(() => _saving = true);
    try {
      widget.controller.createProject(
        title: title,
        description: _notesCtrl.text.trim().isEmpty
            ? '$_format workspace ($_template template)'
            : _notesCtrl.text.trim(),
        quality: _quality,
      );
      final pid = widget.controller.activeProject.projectId;
      await LokaraPipelineWorkspaceStore.seedProjectWorkspace(
        widget.controller.runtimeDataDir,
        pid,
        title: title,
        format: _format,
        languageCode: widget.controller.appSettings.activeLanguageCode,
        qualityTier: _quality.label,
        template: _template,
      );
      _sessions.markCompleted(_sessionId);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Project "$title" created with workspace folders.'),
        ),
      );
      widget.onFinished?.call();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isCompact =
        LokaraAdaptiveMetrics.fromContext(context).sizeClass ==
        LokaraWindowSizeClass.compact;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'New Project',
                subtitle: 'Set up workspace, language & structure',
                icon: Icons.create_new_folder_outlined,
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
                    if (_step == 0) _buildIdentityCard(c),
                    if (_step == 1) _buildProfileCard(c),
                    if (_step == 2) _buildStructureCard(c),
                    if (_step == 3) _buildReviewCard(c),
                    const SizedBox(height: 14),
                    LokaraPipelineNavButtons(
                      busy: _saving,
                      onBack: _step == 0
                          ? widget.onBack
                          : () => setState(() => _step--),
                      nextLabel: _step == 3 ? 'Create Project' : 'Next',
                      nextIcon: _step == 3
                          ? Icons.check_circle_outline_rounded
                          : Icons.arrow_forward_rounded,
                      onNext: _step == 3
                          ? _commit
                          : () => setState(() => _step++),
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

  Widget _buildIdentityCard(LokaraColorTokens c) => LokaraBevelCard(
    borderRadius: 20,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Project Title',
            hintText: 'e.g. Monsoon Valley Short',
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notesCtrl,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Creator Notes (Optional)',
            hintText: 'Vision, mood, audience or reference notes...',
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Project Format',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final fmt in const [
              'Short Film',
              '3D World',
              'Illustrated Story',
              '3D Print Pack',
              'Vertical 9:16',
            ])
              ChoiceChip(
                label: Text(fmt, style: const TextStyle(fontSize: 11.5)),
                selected: _format == fmt,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) => setState(() => _format = fmt),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _buildProfileCard(LokaraColorTokens c) {
    final readyCount = widget.controller.modelManager.installedIds.length;
    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quality & Device Profile',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tier in LokaraQualityTier.values)
                ChoiceChip(
                  label: Text(tier.label),
                  selected: _quality == tier,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) => setState(() => _quality = tier),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _quality.description,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          Text(
            'Active Language: ${widget.controller.appSettings.activeLanguageCode.toUpperCase()}',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'AI Models Ready on Phone Memory: $readyCount (optional — works offline with Rust planner)',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildStructureCard(LokaraColorTokens c) => LokaraBevelCard(
    borderRadius: 20,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Starter Template',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tpl in const [
              'Blank',
              'Forest Expedition',
              'Folk Tale Short',
              'Sci-Fi Outpost',
            ])
              ChoiceChip(
                label: Text(tpl, style: const TextStyle(fontSize: 11.5)),
                selected: _template == tpl,
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                onSelected: (_) => setState(() => _template = tpl),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Story workspace (story/)'),
          value: _seedStory,
          onChanged: (v) => setState(() => _seedStory = v),
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('World & terrain workspace (worlds/)'),
          value: _seedWorld,
          onChanged: (v) => setState(() => _seedWorld = v),
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Characters workspace (characters/)'),
          value: _seedCharacters,
          onChanged: (v) => setState(() => _seedCharacters = v),
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Scenes & shots workspace (scenes/)'),
          value: _seedScenes,
          onChanged: (v) => setState(() => _seedScenes = v),
        ),
      ],
    ),
  );

  Widget _buildReviewCard(LokaraColorTokens c) => LokaraPipelineChecklistCard(
    steps: [
      LokaraPipelineStep(
        id: 'meta',
        title: _titleCtrl.text.trim().isEmpty
            ? 'Untitled $_format Project'
            : _titleCtrl.text.trim(),
        subtitle: '$_format · $_template · ${_quality.label}',
        status: LokaraPipelineStepStatus.checkpointed,
      ),
      const LokaraPipelineStep(
        id: 'dirs',
        title: 'Create atomic project folders',
        subtitle:
            'story/, scenes/, worlds/, environments/, characters/, recovery/',
        status: LokaraPipelineStepStatus.pending,
      ),
      const LokaraPipelineStep(
        id: 'repo',
        title: 'Register in Rust FileProjectRepository',
        subtitle: 'Opens Project Detail with launchers for all pipelines',
        status: LokaraPipelineStepStatus.pending,
      ),
    ],
  );
}
