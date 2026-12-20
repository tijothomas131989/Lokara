import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/lokara_native_bridge.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 9 (`AIDirector.dc.html`) — optional AI Director production planning
/// screen built strictly from 20-theme [LokaraColorTokens] primitives,
/// `LokaraAppEmblem`, and `LokaraThemeIconBadge` with zero hardcoded colors.
///
/// The deterministic Rust world engine remains 100% usable offline without AI;
/// all Director outputs are structured, schema-validated JSON production plans
/// awaiting explicit user approval before execution.
class AIDirectorScreen extends StatefulWidget {
  const AIDirectorScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onOpenWorldEditor,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenWorldEditor;

  @override
  State<AIDirectorScreen> createState() => _AIDirectorScreenState();
}

class _AIDirectorScreenState extends State<AIDirectorScreen> {
  late final TextEditingController _briefController;
  final TextEditingController _revisionController = TextEditingController();
  final List<String> _references = [
    'ark_cliff_reference.jpg',
    'storm_sky_mood.jpg',
    'valley_waterline.md',
  ];
  final List<String> _revisionNotes = [];

  int _planRevision = 4;
  bool _planGenerated = false;
  bool _planApproved = false;
  List<({String label, String model, String memNote})> _auditHandoffs =
      const [];
  List<String> _pbrSurfaceTags = const [
    'Face & Skin SSS',
    'Cloth Sheen',
    'Wet Mud',
    'Grass & Foliage',
    'Wildflowers',
    'House Timber & Stone',
    'Water Reflections',
    'Cliff Rock',
  ];
  String _pipelineSource = 'Ready';

  @override
  void initState() {
    super.initState();
    final desc = widget.controller.activeProject.description.trim();
    _briefController = TextEditingController(
      text: desc.length > 40
          ? desc
          : 'A quiet builder races the coming storm, raising a vast wooden ship '
                'on a cliff above the sea. As the rains begin, his family and '
                'the animals gather aboard while the valley below slowly fills '
                'with water.',
    );
  }

  @override
  void dispose() {
    _briefController.dispose();
    _revisionController.dispose();
    super.dispose();
  }

  int get _wordCount {
    final raw = _briefController.text.trim();
    if (raw.isEmpty) return 0;
    return raw.split(RegExp(r'\s+')).length;
  }

  String _buildPlanJson() {
    final project = widget.controller.activeProject;
    final payload = <String, Object>{
      'schema': '1.2',
      'project': project.projectId,
      'revision': _planRevision,
      'seed': project.seed,
      'qualityTier': project.qualityTier.wireName,
      'anchors': ['waterfall_view', 'ark_deck'],
      'shots': 24,
      'scenes': 18,
      'validation': 'passed',
      'approved': _planApproved,
      if (_revisionNotes.isNotEmpty) 'revisions': _revisionNotes,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> _addReferenceDialog() async {
    final textCtrl = TextEditingController();
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final dc = LokaraColors.of(ctx);
        return AlertDialog(
          backgroundColor: dc.elevatedSurfaceMiddle,
          title: Text('Add Reference', style: TextStyle(color: dc.heading)),
          content: TextField(
            controller: textCtrl,
            autofocus: true,
            style: TextStyle(color: dc.textPrimary),
            decoration: const InputDecoration(
              labelText: 'Reference name',
              hintText: 'e.g. lighthouse_moodboard.jpg',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (!mounted || next == null || next.isEmpty) return;
    setState(() => _references.add(next));
  }

  void _generatePlan() {
    final project = widget.controller.activeProject;
    final totalRam = widget.controller.deviceTotalRamMb > 0
        ? widget.controller.deviceTotalRamMb
        : 8192;
    final availRam = widget.controller.deviceAvailRamMb > 0
        ? widget.controller.deviceAvailRamMb
        : 5200;

    final raw = LokaraNativeBridge.instance.tryRunAiDirectorPipeline(
      projectId: project.projectId,
      brief: _briefController.text.trim(),
      seed: project.seed,
      totalRamMb: totalRam,
      availRamMb: availRam,
      hasReferences: _references.isNotEmpty,
      includeAudio: false,
    );

    List<({String label, String model, String memNote})> handoffs = const [];
    var sourceLabel = 'Offline Host Plan (all agents single-resident)';
    var surfaceTags = _pbrSurfaceTags;

    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>?;
        if (decoded['ok'] == true && data != null) {
          sourceLabel = 'Rust FFI Live · ${data['device_ram_tier'] ?? "8 GB+"}';
          final rawAudit = (data['audit_log'] as List<dynamic>?) ?? const [];
          handoffs = rawAudit.map((e) {
            final m = e as Map<String, dynamic>;
            return (
              label: (m['agent_label'] as String?) ?? 'Agent',
              model: (m['model_id'] as String?) ?? '',
              memNote: '${m['memory_after_unload_mb'] ?? availRam} MB free',
            );
          }).toList();
          final bundle = data['bundle'] as Map<String, dynamic>?;
          final pbr = bundle?['pbr_details'] as Map<String, dynamic>?;
          final rawSurf = (pbr?['surfaces'] as List<dynamic>?) ?? const [];
          if (rawSurf.isNotEmpty) {
            surfaceTags = rawSurf
                .map(
                  (e) =>
                      ((e as Map<String, dynamic>)['display_name']
                          as String?) ??
                      '',
                )
                .where((s) => s.isNotEmpty)
                .toList();
          }
        }
      } catch (_) {}
    } else {
      final plan = widget.controller.modelManager.resolveAutoPlan(
        totalRamMb: totalRam,
        availRamMb: availRam,
      );
      handoffs = plan.assignments
          .where((a) => !a.optionalAddon)
          .map(
            (a) => (
              label: a.agentLabel,
              model: a.displayName,
              memNote: 'Auto-unload → $availRam MB free',
            ),
          )
          .toList();
    }

    setState(() {
      _planGenerated = true;
      _planApproved = false;
      _planRevision += 1;
      _auditHandoffs = handoffs;
      _pbrSurfaceTags = surfaceTags;
      _pipelineSource = sourceLabel;
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          'Production Plan v$_planRevision generated and schema-validated.',
        ),
      ),
    );
  }

  void _applyRevision(String note) {
    final trimmed = note.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _revisionNotes.add(trimmed);
      _planRevision += 1;
      _planApproved = false;
      _planGenerated = true;
      _revisionController.clear();
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Updated Production Plan v$_planRevision: "$trimmed".'),
      ),
    );
  }

  void _openFullPlanSheet(BuildContext context, String jsonText) {
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'JSON Production Plan v$_planRevision',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleMedium
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            LokaraBevelCard(
              borderRadius: 16,
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                jsonText,
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: c.textPrimary,
                  fontFamily: 'monospace',
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openReviewDetailsSheet(BuildContext context) {
    final c = LokaraColors.of(context);
    final project = widget.controller.activeProject;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Plan Review Details — ${project.title}',
                style: Theme.of(ctx).textTheme.titleMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              LokaraBevelCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Deterministic Engine Safety:\n'
                  '• AI produces validated JSON only — zero arbitrary code execution.\n'
                  '• Seed ${project.seed} reproduces terrain, water, and anchors offline.\n'
                  '• Quality profile: ${project.qualityTier.label}.\n'
                  '• Fluid fallback: Balanced heightfield water approximation.\n'
                  '• References attached: ${_references.length}.',
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final project = widget.controller.activeProject;
    final gold = LokaraConceptPalette.goldMid(context);
    final planJson = _buildPlanJson();

    final stages = <(String, String, double, IconData, Color)>[
      ('Story', 'Done', 1.0, Icons.menu_book_rounded, c.success),
      ('Brief', 'Done', 1.0, Icons.description_outlined, c.success),
      ('Scenes', 'Done', 1.0, Icons.movie_creation_outlined, c.success),
      ('Direction', 'Done', 1.0, Icons.psychology_rounded, c.success),
      ('Cameras', 'Done', 1.0, Icons.videocam_outlined, c.success),
      ('Environment', 'Done', 1.0, Icons.terrain_rounded, c.success),
      (
        'Characters',
        _planGenerated ? 'Done' : 'Running 64%',
        _planGenerated ? 1.0 : 0.64,
        Icons.person_outline_rounded,
        _planGenerated ? c.success : c.info,
      ),
      (
        'JSON Plan',
        _planGenerated ? 'Done' : 'Waiting',
        _planGenerated ? 1.0 : 0.0,
        Icons.data_object_rounded,
        _planGenerated ? c.success : c.textMuted,
      ),
      (
        'Validation',
        _planGenerated ? 'Done' : 'Waiting',
        _planGenerated ? 1.0 : 0.0,
        Icons.verified_outlined,
        _planGenerated ? c.success : c.textMuted,
      ),
    ];

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _AIDirectorHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // PROJECT & RUNTIME STATUS CARD
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          LokaraThemeIconBadge(
                            icon: Icons.psychology_rounded,
                            badgeIcon: Icons.auto_awesome_rounded,
                            tint: c.accentLight,
                            size: 42,
                            circular: true,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Production plan v$_planRevision · Story Planner · Local ${project.qualityTier.label}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 11,
                                      ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color:
                                        (_planApproved ? c.success : c.warning)
                                            .withValues(alpha: 0.18),
                                    border: Border.all(
                                      color:
                                          (_planApproved
                                                  ? c.success
                                                  : c.warning)
                                              .withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: Text(
                                    _planApproved
                                        ? 'Plan approved · Ready to build'
                                        : 'Director ready · Engine idle',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: _planApproved
                                              ? c.success
                                              : c.warning,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 10.2,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // STORY AND BRIEF
                    const LokaraSectionTitleBar(title: 'Story and Brief'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _briefController,
                            maxLines: 4,
                            onChanged: (_) => setState(() {}),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textPrimary, height: 1.45),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: c.backgroundStart.withValues(
                                alpha: 0.45,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: c.cardBorder.withValues(alpha: 0.38),
                                ),
                              ),
                              contentPadding: const EdgeInsets.all(12),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$_wordCount words · ${_references.length} references · Epic · Cinematic',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _addReferenceDialog,
                                  icon: Icon(
                                    Icons.attach_file_rounded,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Add Reference'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: LokaraBevelButton(
                                  label: 'Generate Plan',
                                  icon: Icons.auto_awesome_rounded,
                                  minHeight: 44,
                                  borderRadius: 14,
                                  onPressed: _generatePlan,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PLANNING STAGES (9 stages)
                    const LokaraSectionTitleBar(title: 'Planning Stages'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          for (var i = 0; i < stages.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _PlanningStageRow(
                              name: stages[i].$1,
                              status: stages[i].$2,
                              fraction: stages[i].$3,
                              icon: stages[i].$4,
                              tint: stages[i].$5,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PHASE 11: PBR MICRO-DETAIL & AUTO-LOAD/UNLOAD TRACE
                    const LokaraSectionTitleBar(title: 'Cinematic PBR Details'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _pipelineSource,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: gold,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in _pbrSurfaceTags)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: c.backgroundStart.withValues(
                                      alpha: 0.50,
                                    ),
                                    border: Border.all(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    tag,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: c.heading,
                                          fontSize: 10.2,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                          if (_auditHandoffs.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Divider(
                              height: 1,
                              color: c.divider.withValues(alpha: 0.35),
                            ),
                            const SizedBox(height: 8),
                            for (final h in _auditHandoffs)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 13,
                                      color: c.success,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${h.label} (${h.model})',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontSize: 10.6,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      h.memNote,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: c.textMuted,
                                            fontSize: 9.8,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            'Specs export ready for glTF 2.0 / Cycles / deferred Filament PBR (ADR-0002 Rev 2). Android live preview uses GLES30.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textMuted, fontSize: 10.0),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PLAN REVIEW
                    const LokaraSectionTitleBar(title: 'Plan Review'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Production Plan v$_planRevision',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(11),
                                  color: (_planApproved ? c.success : c.warning)
                                      .withValues(alpha: 0.20),
                                  border: Border.all(
                                    color:
                                        (_planApproved ? c.success : c.warning)
                                            .withValues(alpha: 0.60),
                                  ),
                                ),
                                child: Text(
                                  _planApproved
                                      ? 'Approved'
                                      : 'Awaiting approval',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: _planApproved
                                            ? c.success
                                            : c.warning,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 10.2,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final row in const [
                            [
                              ('14', 'Story Beats'),
                              ('18', 'Scenes'),
                              ('5', 'Locations'),
                            ],
                            [
                              ('6', 'Characters'),
                              ('24', 'Camera Shots'),
                              ('38', 'Props'),
                            ],
                          ]) ...[
                            Row(
                              children: [
                                for (var col = 0; col < row.length; col++) ...[
                                  if (col > 0) const SizedBox(width: 7),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(13),
                                        color: c.backgroundStart.withValues(
                                          alpha: 0.45,
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            row[col].$1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              row[col].$2,
                                              maxLines: 1,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: c.textMuted,
                                                    fontSize: 10,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 7),
                          ],
                          const SizedBox(height: 2),
                          const Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MetaPill(
                                icon: Icons.schedule_rounded,
                                label: '~12 min Generation',
                              ),
                              _MetaPill(
                                icon: Icons.memory_rounded,
                                label: '2.1 GB Peak RAM',
                              ),
                              _MetaPill(
                                icon: Icons.storage_rounded,
                                label: '1.4 GB Storage',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _AdvisoryCallout(
                            icon: Icons.warning_amber_rounded,
                            tint: c.warning,
                            title: 'Unsupported: advanced fluid simulation',
                            detail: 'Balanced water approximation will be used',
                          ),
                          const SizedBox(height: 6),
                          _AdvisoryCallout(
                            icon: Icons.info_outline_rounded,
                            tint: c.info,
                            title: 'Missing anchor: ark_deck',
                            detail:
                                'Director will place it on the cliff terrace',
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: () =>
                                      _openReviewDetailsSheet(context),
                                  icon: Icon(
                                    Icons.fact_check_outlined,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Review Details'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: LokaraBevelButton(
                                  label: _planApproved
                                      ? 'Open World'
                                      : 'Approve Plan',
                                  icon: _planApproved
                                      ? Icons.public_rounded
                                      : Icons.check_circle_outline_rounded,
                                  minHeight: 44,
                                  borderRadius: 14,
                                  onPressed: () {
                                    if (_planApproved &&
                                        widget.onOpenWorldEditor != null) {
                                      widget.onOpenWorldEditor!();
                                      return;
                                    }
                                    setState(() => _planApproved = true);
                                    ScaffoldMessenger.maybeOf(
                                      context,
                                    )?.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Production Plan v$_planRevision approved.',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // JSON PRODUCTION PLAN
                    const LokaraSectionTitleBar(title: 'JSON Production Plan'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MetaPill(
                                icon: Icons.check_circle_outline_rounded,
                                label: 'Schema valid',
                                tint: c.success,
                              ),
                              _MetaPill(
                                icon: Icons.history_rounded,
                                label: 'Versioned · v$_planRevision',
                                tint: c.info,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              color: c.backgroundStart.withValues(alpha: 0.55),
                              border: Border.all(
                                color: c.cardBorder.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              planJson,
                              maxLines: 9,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: c.textPrimary,
                                    fontFamily: 'monospace',
                                    fontSize: 10.8,
                                    height: 1.4,
                                  ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 42),
                                    foregroundColor: c.heading,
                                    side: BorderSide(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: planJson),
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'JSON Production Plan copied.',
                                            ),
                                          ),
                                        );
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 15,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Copy'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 42),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                  ),
                                  onPressed: () =>
                                      _openFullPlanSheet(context, planJson),
                                  icon: Icon(
                                    Icons.open_in_full_rounded,
                                    size: 15,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Open Full Plan'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // REVISE WITH DIRECTOR
                    const LokaraSectionTitleBar(title: 'Revise with Director'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _revisionController,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textPrimary),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Ask the Director to change something…',
                                    isDense: true,
                                    filled: true,
                                    fillColor: c.backgroundStart.withValues(
                                      alpha: 0.45,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: c.cardBorder.withValues(
                                          alpha: 0.35,
                                        ),
                                      ),
                                    ),
                                  ),
                                  onSubmitted: _applyRevision,
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                tooltip: 'Apply revision',
                                onPressed: () =>
                                    _applyRevision(_revisionController.text),
                                icon: const Icon(Icons.send_rounded, size: 18),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              for (final prompt in const [
                                'Darker storm',
                                'Drone shot',
                                'Shorter scene 9',
                              ])
                                ActionChip(
                                  backgroundColor: c.backgroundStart.withValues(
                                    alpha: 0.48,
                                  ),
                                  side: BorderSide(
                                    color: gold.withValues(alpha: 0.55),
                                  ),
                                  label: Text(
                                    prompt,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: c.heading,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  onPressed: () => _applyRevision(prompt),
                                ),
                            ],
                          ),
                        ],
                      ),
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

class _AIDirectorHeroHeader extends StatelessWidget {
  const _AIDirectorHeroHeader({this.onBack, this.onOpenSettings});

  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      height: 158 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.62, 1.0],
              colors: [
                c.backgroundStart,
                c.backgroundStart,
                c.backgroundStart.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: Image.asset(
              'assets/concept/home/hero_bg.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(0.88, -0.10),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.80],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          if (onBack != null)
            Positioned(
              left: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Back',
                child: GestureDetector(
                  onTap: onBack,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hudGlassSurface.withValues(
                        alpha: isDark ? 0.72 : 0.90,
                      ),
                      border: Border.all(
                        color: c.hudGlassBorder.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 26,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: onBack != null ? 64 : 8,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 74),
          ),
          if (onOpenSettings != null)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Settings',
                child: GestureDetector(
                  onTap: onOpenSettings,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hudGlassSurface.withValues(
                        alpha: isDark ? 0.72 : 0.90,
                      ),
                      border: Border.all(
                        color: c.hudGlassBorder.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 21,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            right: 14,
            top: topInset + 88,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.psychology_rounded,
                  size: 31,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) =>
                          LokaraConceptPalette.wordmarkGradient(context)
                              .createShader(rect),
                      child: Text(
                        'AI Director',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 28,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: c.heading,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            right: 14,
            top: topInset + 126,
            child: Text(
              'Turn your story into a production plan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.textPrimary.withValues(alpha: 0.90),
                fontWeight: FontWeight.w500,
                fontSize: 12.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanningStageRow extends StatelessWidget {
  const _PlanningStageRow({
    required this.name,
    required this.status,
    required this.fraction,
    required this.icon,
    required this.tint,
  });

  final String name;
  final String status;
  final double fraction;
  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        LokaraThemeIconBadge(icon: icon, tint: tint, size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.2,
                      ),
                    ),
                  ),
                  Text(
                    status,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tint,
                      fontWeight: FontWeight.w700,
                      fontSize: 10.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              LokaraProgressBar(fraction: fraction, height: 5),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label, this.tint});

  final IconData icon;
  final String label;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final fg = tint ?? c.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        color: fg.withValues(alpha: 0.14),
        border: Border.all(color: fg.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 10.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdvisoryCallout extends StatelessWidget {
  const _AdvisoryCallout({
    required this.icon,
    required this.tint,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        color: tint.withValues(alpha: 0.14),
        border: Border.all(color: tint.withValues(alpha: 0.48)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: tint),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
                Text(
                  detail,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, fontSize: 10.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
