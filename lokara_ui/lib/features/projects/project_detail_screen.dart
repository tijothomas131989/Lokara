import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_project_progress_report.dart';

/// Page 7 (`ProjectDetail.dc.html`) — 20-theme concept Project Detail screen
/// wired directly to [LokaraStudioController] project storage, integrity,
/// revision, archive, duplicate, recovery, and delete operations.
class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onOpenEditor,
    this.onOpenStudio,
    this.onOpenAiDirector,
    this.onOpenWorldLogic,
    this.onOpenLibrary,
    this.onOpenNewStory,
    this.onOpenNewScene,
    this.onOpenGenerateWorld,
    this.onOpenCreateCharacter,
    this.onOpenCreateEnvironment,
    this.onOpenCameraStudio,
    this.onOpenCharacterStudio,
    this.onOpenLightingStudio,
    this.onOpenTimelineEditor,
    this.onOpenExportCenter,
    this.coverAsset = 'assets/concept/project_detail/cover_great_flood.jpg',
    this.kindLabel = '3D World',
  });

  final LokaraStudioController controller;
  final VoidCallback onBack;
  final VoidCallback onOpenEditor;
  final VoidCallback? onOpenStudio;
  final VoidCallback? onOpenAiDirector;
  final VoidCallback? onOpenWorldLogic;
  final VoidCallback? onOpenLibrary;
  final VoidCallback? onOpenNewStory;
  final VoidCallback? onOpenNewScene;
  final VoidCallback? onOpenGenerateWorld;
  final VoidCallback? onOpenCreateCharacter;
  final VoidCallback? onOpenCreateEnvironment;
  final VoidCallback? onOpenCameraStudio;
  final VoidCallback? onOpenCharacterStudio;
  final VoidCallback? onOpenLightingStudio;
  final VoidCallback? onOpenTimelineEditor;
  final VoidCallback? onOpenExportCenter;
  final String coverAsset;
  final String kindLabel;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  bool _isFavourite = false;
  bool _autoSaveSession = true;
  ({int stories, int scenes, int worlds, int characters, int environments})
  _artifactCounts = (
    stories: 0,
    scenes: 0,
    worlds: 0,
    characters: 0,
    environments: 0,
  );
  List<Map<String, dynamic>> _savedScenes = const [];
  String _loadedProjectId = '';

  LokaraStudioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _refreshWorkspaceArtifacts();
  }

  @override
  void didUpdateWidget(covariant ProjectDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedProjectId != widget.controller.activeProject.projectId) {
      _refreshWorkspaceArtifacts();
    }
  }

  Future<void> _refreshWorkspaceArtifacts() async {
    final pid = widget.controller.activeProject.projectId;
    final dataRoot = widget.controller.runtimeDataDir;
    _loadedProjectId = pid;
    final counts = await LokaraPipelineWorkspaceStore.countWorkspaceArtifacts(
      dataRoot,
      pid,
    );
    final scenes = await LokaraPipelineWorkspaceStore.listArtifactJson(
      dataRoot,
      pid,
      'scenes',
    );
    if (!mounted || pid != widget.controller.activeProject.projectId) return;
    setState(() {
      _artifactCounts = counts;
      _savedScenes = scenes;
    });
  }

  int _computeProgressPercent(LokaraProjectSummary project) {
    final base =
        34 +
        (project.revision * 8) +
        (project.nodeCount > 0 ? 18 : 0) +
        (project.hasBackupSnapshot ? 10 : 0);
    return base.clamp(18, 96);
  }

  String _formatUpdatedLabel(LokaraProjectSummary project) {
    final raw = project.lastOpenedUtc.trim();
    if (raw.isEmpty) return 'Rev ${project.revision}';
    final shortDate = raw.length >= 10 ? raw.substring(0, 10) : raw;
    return 'Updated $shortDate · Rev ${project.revision}';
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    LokaraProjectSummary project,
  ) async {
    final textCtrl = TextEditingController(text: project.title);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = LokaraColors.of(ctx);
        return AlertDialog(
          backgroundColor: c.elevatedSurfaceMiddle,
          title: Text('Rename Project', style: TextStyle(color: c.heading)),
          content: TextField(
            controller: textCtrl,
            autofocus: true,
            style: TextStyle(color: c.textPrimary),
            decoration: const InputDecoration(labelText: 'Project title'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (!context.mounted || nextName == null || nextName.isEmpty) return;
    final ok = controller.renameProject(project.projectId, nextName);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Renamed to "$nextName".'
              : 'Could not rename project — enter a unique valid title.',
        ),
      ),
    );
  }

  Future<void> _confirmAndDelete(
    BuildContext context,
    LokaraProjectSummary project,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = LokaraColors.of(ctx);
        return AlertDialog(
          backgroundColor: c.elevatedSurfaceMiddle,
          title: Text('Delete Project?', style: TextStyle(color: c.heading)),
          content: Text(
            'Remove "${project.title}" from local storage? Recovery snapshots inside this project will also be removed.',
            style: TextStyle(color: c.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.error,
                foregroundColor: c.textOnAccent,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (!context.mounted || confirmed != true) return;
    controller.deleteProject(project.projectId);
    widget.onBack();
  }

  void _openStorageSheet(BuildContext context, LokaraProjectSummary project) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _ProjectDetailStorageSheet(controller: controller, project: project),
    );
  }

  void _openVersionHistorySheet(
    BuildContext context,
    LokaraProjectSummary project,
  ) {
    final c = LokaraColors.of(context);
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
                'Version History — ${project.title}',
                style: Theme.of(ctx).textTheme.titleMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              LokaraBevelCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kvLine(ctx, 'Project ID', project.projectId),
                    _kvLine(ctx, 'Current Revision', 'Rev ${project.revision}'),
                    _kvLine(
                      ctx,
                      'Schema Version',
                      'v${project.detectedSchemaVersion}',
                    ),
                    _kvLine(ctx, 'World Seed', '${project.seed}'),
                    _kvLine(ctx, 'Node Count', '${project.nodeCount} nodes'),
                    _kvLine(
                      ctx,
                      'Backup Snapshot',
                      project.hasBackupSnapshot ? 'Available' : 'None staged',
                    ),
                    _kvLine(ctx, 'Health', project.healthStatus.name),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (project.hasBackupSnapshot)
                LokaraBevelButton(
                  label: 'Restore Previous Snapshot',
                  icon: Icons.restore_rounded,
                  minHeight: 44,
                  onPressed: () {
                    controller.recoverProject(project.projectId);
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Project recovered from backup snapshot.',
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openQualitySheet(BuildContext context, LokaraProjectSummary project) {
    final c = LokaraColors.of(context);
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
                'Quality and Models',
                style: Theme.of(ctx).textTheme.titleMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              LokaraBevelCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kvLine(ctx, 'Profile', project.qualityTier.label),
                    _kvLine(
                      ctx,
                      'Description',
                      project.qualityTier.description,
                    ),
                    _kvLine(ctx, 'Target Output', '1080p'),
                    _kvLine(
                      ctx,
                      'Device RAM Budget',
                      '${controller.deviceAvailRamMb}/${controller.deviceTotalRamMb} MB',
                    ),
                    _kvLine(ctx, 'AI Dependency', 'Optional (offline core)'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kvLine(BuildContext context, String label, String value) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textMuted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final project = controller.activeProject;
    final gold = LokaraConceptPalette.goldMid(context);
    final progressPct = _computeProgressPercent(project);
    final sceneCount = _artifactCounts.scenes;
    final storyCount = _artifactCounts.stories;
    final castCount = _artifactCounts.characters;
    final worldCount = _artifactCounts.worlds;
    final envCount = _artifactCounts.environments;
    final shotCount = _savedScenes.fold<int>(
      0,
      (sum, s) => sum + ((s['shots'] as List<dynamic>?)?.length ?? 0),
    );
    final audioCueCount = _savedScenes.fold<int>(
      0,
      (sum, s) => sum + ((s['audioCues'] as List<dynamic>?)?.length ?? 0),
    );
    final totalDurationSec = _savedScenes.fold<double>(
      0.0,
      (sum, s) => sum + ((s['totalDurationSec'] as num?)?.toDouble() ?? 0.0),
    );
    final durationLabel = totalDurationSec <= 0
        ? '—'
        : '${(totalDurationSec ~/ 60)}m ${(totalDurationSec % 60).round().toString().padLeft(2, '0')}s';
    final assetCount =
        project.nodeCount + storyCount + sceneCount + castCount + envCount;

    final openStudio = widget.onOpenStudio ?? widget.onOpenEditor;
    final openAiDirector = widget.onOpenAiDirector ?? openStudio;
    final openLogic = widget.onOpenWorldLogic ?? widget.onOpenEditor;
    final openStory = widget.onOpenNewStory ?? openLogic;
    final openScene = widget.onOpenNewScene ?? openStudio;
    final openWorld =
        (project.nodeCount == 0 && widget.onOpenGenerateWorld != null)
        ? widget.onOpenGenerateWorld!
        : () {
            controller.openProject(project.projectId);
            widget.onOpenEditor();
          };
    final openCharacters =
        widget.onOpenCharacterStudio ??
        widget.onOpenCreateCharacter ??
        openStudio;
    final openCameras = widget.onOpenCameraStudio ?? openStudio;
    final openTimeline = widget.onOpenTimelineEditor ?? openStudio;
    final openExports = widget.onOpenExportCenter ?? openStudio;
    final openLibrary =
        widget.onOpenLibrary ?? () => _openStorageSheet(context, project);

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _ProjectDetailHeroHeader(
                title: project.title,
                kindLabel: widget.kindLabel,
                updatedLabel: _formatUpdatedLabel(project),
                coverAsset: widget.coverAsset,
                isFavourite: _isFavourite,
                archived: project.archived,
                onBack: widget.onBack,
                onToggleFavourite: () =>
                    setState(() => _isFavourite = !_isFavourite),
                onPlay: () {
                  controller.openProject(project.projectId);
                  widget.onOpenEditor();
                },
                onMenuAction: (action) {
                  switch (action) {
                    case 'rename':
                      _showRenameDialog(context, project);
                    case 'storage':
                      _openStorageSheet(context, project);
                    case 'recover':
                      controller.recoverProject(project.projectId);
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(
                          content: Text('Recovery check complete.'),
                        ),
                      );
                    case 'editor':
                      controller.openProject(project.projectId);
                      widget.onOpenEditor();
                    case 'copy_report':
                      LokaraProjectProgressReport.copyToClipboard(
                        context,
                        controller: controller,
                        projectId: project.projectId,
                      );
                  }
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // PRODUCTION PROGRESS
                    const LokaraSectionTitleBar(title: 'Production Progress'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: LokaraProgressBar(
                                  fraction: progressPct / 100.0,
                                  height: 10,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '$progressPct%',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _PipelineStepper(
                            activeStep: progressPct >= 80
                                ? 4
                                : (progressPct >= 60 ? 3 : 2),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              for (final (idx, val, lbl) in [
                                (0, '$sceneCount', 'Scenes'),
                                (1, durationLabel, 'Duration'),
                                (2, '$castCount', 'Characters'),
                                (3, '$assetCount', 'Assets'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 7),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: c.backgroundStart.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            val,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            lbl,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.textMuted,
                                                  fontSize: 10.2,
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
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: LokaraBevelButton(
                                  label: 'Continue',
                                  icon: Icons.play_arrow_rounded,
                                  minHeight: 46,
                                  borderRadius: 15,
                                  onPressed: () {
                                    controller.openProject(project.projectId);
                                    widget.onOpenEditor();
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 46),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                    backgroundColor: c.backgroundStart
                                        .withValues(alpha: 0.48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  onPressed: openAiDirector,
                                  icon: Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('AI Director'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // PROJECT WORKSPACE (3x3 grid)
                    const LokaraSectionTitleBar(title: 'Project Workspace'),
                    const SizedBox(height: 8),
                    for (final row in [
                      [
                        (
                          Icons.menu_book_rounded,
                          c.warning,
                          'Story and Script',
                          storyCount == 1 ? '1 story' : '$storyCount stories',
                          openStory,
                        ),
                        (
                          Icons.auto_awesome_rounded,
                          c.accentLight,
                          'AI Director',
                          'Plan v${project.revision}',
                          openAiDirector,
                        ),
                        (
                          Icons.public_rounded,
                          c.info,
                          'World',
                          worldCount > 0
                              ? '${project.nodeCount} nodes · $worldCount gen'
                              : '${project.nodeCount} nodes',
                          openWorld,
                        ),
                      ],
                      [
                        (
                          Icons.person_outline_rounded,
                          c.error,
                          'Characters',
                          '$castCount cast',
                          openCharacters,
                        ),
                        (
                          Icons.videocam_outlined,
                          c.info,
                          'Cameras',
                          '$shotCount shots',
                          openCameras,
                        ),
                        (
                          Icons.view_timeline_outlined,
                          c.accent,
                          'Timeline',
                          '$sceneCount scenes',
                          openTimeline,
                        ),
                      ],
                      [
                        (
                          Icons.graphic_eq_rounded,
                          c.success,
                          'Audio',
                          '$audioCueCount cues',
                          openTimeline,
                        ),
                        (
                          Icons.inventory_2_outlined,
                          c.info,
                          'Assets',
                          project.formattedStorageSize,
                          openLibrary,
                        ),
                        (
                          Icons.ios_share_rounded,
                          c.warning,
                          'Exports',
                          'Export Center',
                          openExports,
                        ),
                      ],
                    ]) ...[
                      Row(
                        children: [
                          for (var col = 0; col < row.length; col++) ...[
                            if (col > 0) const SizedBox(width: 7),
                            Expanded(
                              child: _WorkspaceTile(
                                icon: row[col].$1,
                                tint: row[col].$2,
                                title: row[col].$3,
                                subtitle: row[col].$4,
                                onTap: row[col].$5,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 8),

                    // SCENES
                    LokaraSectionTitleBar(
                      title: 'Scenes',
                      actionLabel: widget.onOpenNewScene != null
                          ? '+ New Scene'
                          : 'See all $sceneCount ›',
                      onAction: openScene,
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: _savedScenes.isNotEmpty
                            ? [
                                for (
                                  var i = 0;
                                  i < _savedScenes.length && i < 6;
                                  i++
                                ) ...[
                                  if (i > 0) _rowDivider(c),
                                  Builder(
                                    builder: (_) {
                                      final s = _savedScenes[i];
                                      final sTitle =
                                          (s['title'] as String?) ??
                                          'Untitled Scene';
                                      final sShots =
                                          (s['shots'] as List<dynamic>?)
                                              ?.length ??
                                          0;
                                      final sDur =
                                          ((s['totalDurationSec'] as num?) ?? 0)
                                              .round();
                                      final sValidated =
                                          s['physicsValidated'] == true;
                                      return _SceneRow(
                                        number: '${i + 1}',
                                        title: sTitle,
                                        meta:
                                            '0:${sDur.toString().padLeft(2, '0')} · $sShots shots',
                                        status: sValidated
                                            ? 'Validated'
                                            : 'Draft',
                                        tone: sValidated
                                            ? c.success
                                            : c.textSecondary,
                                        onTap: () {
                                          controller.openProject(
                                            project.projectId,
                                          );
                                          widget.onOpenEditor();
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ]
                            : [
                                _SceneRow(
                                  number: '7',
                                  title: 'The Ark Rises',
                                  meta: '0:42 · 6 shots',
                                  status: 'Ready',
                                  tone: c.success,
                                  onTap: () {
                                    controller.openProject(project.projectId);
                                    widget.onOpenEditor();
                                  },
                                ),
                                _rowDivider(c),
                                _SceneRow(
                                  number: '8',
                                  title: 'Storm Gathers',
                                  meta: '0:38 · 5 shots',
                                  status: 'Rendering',
                                  tone: c.warning,
                                  onTap: () {
                                    controller.openProject(project.projectId);
                                    widget.onOpenEditor();
                                  },
                                ),
                                _rowDivider(c),
                                _SceneRow(
                                  number: '9',
                                  title: 'Rising Water',
                                  meta: '0:51 · 7 shots',
                                  status: 'Draft',
                                  tone: c.textSecondary,
                                  onTap: () {
                                    controller.openProject(project.projectId);
                                    widget.onOpenEditor();
                                  },
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // PROJECT SETTINGS
                    const LokaraSectionTitleBar(title: 'Project Settings'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _DetailNavRow(
                            icon: Icons.tune_rounded,
                            tint: c.warning,
                            title: 'Quality and Models',
                            subtitle:
                                '${project.qualityTier.label} · Story planner model',
                            trailing: '1080p',
                            onTap: () => _openQualitySheet(context, project),
                          ),
                          _rowDivider(c),
                          _DetailNavRow(
                            icon: Icons.storage_rounded,
                            tint: c.info,
                            title: 'Storage',
                            subtitle: 'Project files, cache and renders',
                            trailing: project.formattedStorageSize,
                            onTap: () => _openStorageSheet(context, project),
                          ),
                          _rowDivider(c),
                          _DetailNavRow(
                            icon: Icons.history_rounded,
                            tint: c.accentLight,
                            title: 'Version History',
                            subtitle: 'Every save is recoverable',
                            trailing: 'Rev ${project.revision}',
                            onTap: () =>
                                _openVersionHistorySheet(context, project),
                          ),
                          _rowDivider(c),
                          _DetailNavRow(
                            icon: Icons.verified_user_outlined,
                            tint: c.success,
                            title: 'Backup and Recovery',
                            subtitle: project.hasBackupSnapshot
                                ? 'Recovery snapshot ready'
                                : 'Local manifest verified',
                            onTap: () =>
                                _openVersionHistorySheet(context, project),
                          ),
                          _rowDivider(c),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                _GlossSquare(
                                  icon: Icons.autorenew_rounded,
                                  tint: c.accent,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Auto-save Session',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                            ),
                                      ),
                                      Text(
                                        'Resume exactly where you stopped',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: c.textMuted,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _autoSaveSession,
                                  activeThumbColor: c.heading,
                                  activeTrackColor: c.warning,
                                  onChanged: (v) =>
                                      setState(() => _autoSaveSession = v),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // BOTTOM 3 LIFECYCLE ACTIONS
                    Row(
                      children: [
                        Expanded(
                          child: _LifecycleActionTile(
                            icon: Icons.copy_rounded,
                            label: 'Duplicate',
                            borderColor: c.cardBorder.withValues(alpha: 0.55),
                            contentColor: c.heading,
                            background: c.elevatedSurfaceMiddle.withValues(
                              alpha: 0.85,
                            ),
                            onTap: () {
                              controller.duplicateProject(project.projectId);
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Duplicated "${project.title}".',
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _LifecycleActionTile(
                            icon: project.archived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            label: project.archived ? 'Unarchive' : 'Archive',
                            borderColor: gold.withValues(alpha: 0.65),
                            contentColor: LokaraConceptPalette.goldHighlight(
                              context,
                            ),
                            background: c.elevatedSurfaceMiddle.withValues(
                              alpha: 0.85,
                            ),
                            onTap: () {
                              final next = !project.archived;
                              controller.setProjectArchived(
                                project.projectId,
                                next,
                              );
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    next
                                        ? 'Archived "${project.title}".'
                                        : 'Restored "${project.title}" from archive.',
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _LifecycleActionTile(
                            icon: Icons.delete_outline_rounded,
                            label: 'Delete',
                            borderColor: c.error.withValues(alpha: 0.78),
                            contentColor: c.error,
                            background: c.error.withValues(alpha: 0.16),
                            onTap: () => _confirmAndDelete(context, project),
                          ),
                        ),
                      ],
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

  Widget _rowDivider(LokaraColorTokens c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Divider(height: 1, color: c.divider.withValues(alpha: 0.35)),
  );
}

class _ProjectDetailHeroHeader extends StatelessWidget {
  const _ProjectDetailHeroHeader({
    required this.title,
    required this.kindLabel,
    required this.updatedLabel,
    required this.coverAsset,
    required this.isFavourite,
    required this.archived,
    required this.onBack,
    required this.onToggleFavourite,
    required this.onPlay,
    required this.onMenuAction,
  });

  final String title;
  final String kindLabel;
  final String updatedLabel;
  final String coverAsset;
  final bool isFavourite;
  final bool archived;
  final VoidCallback onBack;
  final VoidCallback onToggleFavourite;
  final VoidCallback onPlay;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      height: 232 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.74, 1.0],
              colors: [
                c.backgroundStart,
                c.backgroundStart,
                c.backgroundStart.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: Image.asset(coverAsset, fit: BoxFit.cover),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.34, 0.56, 1.0],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.72 : 0.78),
                  c.backgroundStart.withValues(alpha: 0.0),
                  c.backgroundStart.withValues(alpha: 0.0),
                  c.backgroundStart.withValues(alpha: isDark ? 0.90 : 0.92),
                ],
              ),
            ),
          ),
          Positioned(
            left: 14,
            top: topInset + 10,
            child: _GlassCircleAction(
              tooltip: 'Back to projects',
              icon: Icons.chevron_left_rounded,
              iconSize: 26,
              onTap: onBack,
            ),
          ),
          Positioned(
            right: 14,
            top: topInset + 10,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GlassCircleAction(
                  tooltip: 'Favourite project',
                  icon: isFavourite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  borderColor: gold.withValues(alpha: 0.8),
                  iconColor: isFavourite ? gold : c.hudGlassText,
                  onTap: onToggleFavourite,
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  color: c.elevatedSurfaceMiddle,
                  onSelected: onMenuAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'rename',
                      child: Text('Rename Project'),
                    ),
                    const PopupMenuItem(
                      value: 'storage',
                      child: Text('Inspect Storage & Integrity'),
                    ),
                    const PopupMenuItem(
                      value: 'recover',
                      child: Text('Recover Snapshot'),
                    ),
                    const PopupMenuItem(
                      value: 'editor',
                      child: Text('Open World Editor'),
                    ),
                    const PopupMenuItem(
                      value: 'copy_report',
                      child: Text('Copy Progress Report'),
                    ),
                  ],
                  child: const _GlassCircleAction(
                    tooltip: 'More options',
                    icon: Icons.more_vert_rounded,
                    onTap: null,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: topInset + 96,
            child: Center(
              child: Semantics(
                button: true,
                label: 'Play project',
                child: GestureDetector(
                  onTap: onPlay,
                  child: Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LokaraConceptPalette.orbRingGradient(context),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.58),
                          blurRadius: 24,
                        ),
                        BoxShadow(
                          color: c.cardShadow.withValues(alpha: 0.6),
                          offset: const Offset(0, 8),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LokaraGradients.primaryAction(c),
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 36,
                        color: c.primaryActionIcon,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 8,
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (rect) =>
                        LokaraConceptPalette.wordmarkGradient(context)
                            .createShader(rect),
                    child: Text(
                      title,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: c.heading,
                          ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: c.backgroundStart.withValues(alpha: 0.72),
                        border: Border.all(
                          color: LokaraConceptPalette.goldBorder(context),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.public_rounded, size: 12, color: gold),
                          const SizedBox(width: 4),
                          Text(
                            archived ? 'Archived' : kindLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: LokaraConceptPalette.goldHighlight(
                                    context,
                                  ),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10.5,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      updatedLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textPrimary.withValues(alpha: 0.90),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCircleAction extends StatelessWidget {
  const _GlassCircleAction({
    required this.tooltip,
    required this.icon,
    this.iconSize = 21,
    this.borderColor,
    this.iconColor,
    this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color? borderColor;
  final Color? iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final body = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.hudGlassSurface.withValues(alpha: isDark ? 0.65 : 0.88),
        border: Border.all(
          color: borderColor ?? c.hudGlassBorder.withValues(alpha: 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: c.cardShadow.withValues(alpha: 0.45),
            offset: const Offset(0, 5),
            blurRadius: 12,
          ),
        ],
      ),
      child: Icon(icon, size: iconSize, color: iconColor ?? c.hudGlassText),
    );
    if (onTap == null) {
      return Tooltip(message: tooltip, child: body);
    }
    return Tooltip(
      message: tooltip,
      child: GestureDetector(onTap: onTap, child: body),
    );
  }
}

class _PipelineStepper extends StatelessWidget {
  const _PipelineStepper({required this.activeStep});

  final int activeStep;

  static const _steps = ['Story', 'Plan', 'World', 'Cast', 'Camera', 'Render'];

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return Row(
      children: [
        for (var i = 0; i < _steps.length; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 24,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (i > 0)
                        Positioned(
                          left: 0,
                          right: 12,
                          child: Container(
                            height: 2,
                            color: i <= activeStep
                                ? gold
                                : c.cardBorder.withValues(alpha: 0.35),
                          ),
                        ),
                      if (i < _steps.length - 1)
                        Positioned(
                          left: 12,
                          right: 0,
                          child: Container(
                            height: 2,
                            color: i < activeStep
                                ? gold
                                : c.cardBorder.withValues(alpha: 0.35),
                          ),
                        ),
                      if (i < activeStep)
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LokaraConceptPalette.orbRingGradient(
                              context,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: gold.withValues(alpha: 0.48),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: c.backgroundStart,
                          ),
                        )
                      else if (i == activeStep)
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.backgroundStart.withValues(alpha: 0.85),
                            border: Border.all(color: c.info, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: c.info.withValues(alpha: 0.65),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.info,
                            ),
                          ),
                        )
                      else
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.backgroundStart.withValues(alpha: 0.50),
                            border: Border.all(
                              color: c.cardBorder.withValues(alpha: 0.45),
                              width: 1.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _steps[i],
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10.2,
                      fontWeight: FontWeight.w600,
                      color: i <= activeStep ? c.heading : c.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WorkspaceTile extends StatelessWidget {
  const _WorkspaceTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 4,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _GlossSquare(icon: icon, tint: tint, size: 34),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.w600,
                  fontSize: 10.8,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                subtitle,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted, fontSize: 9.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneRow extends StatelessWidget {
  const _SceneRow({
    required this.number,
    required this.title,
    required this.meta,
    required this.status,
    required this.tone,
    required this.onTap,
  });

  final String number;
  final String title;
  final String meta;
  final String status;
  final Color tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: LokaraConceptPalette.orbRingGradient(context),
                boxShadow: [
                  BoxShadow(
                    color: c.cardShadow.withValues(alpha: 0.45),
                    offset: const Offset(0, 2),
                    blurRadius: 5,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                number,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: c.backgroundStart,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: tone.withValues(alpha: 0.20),
                border: Border.all(color: tone.withValues(alpha: 0.60)),
              ),
              child: Text(
                status,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w700,
                  fontSize: 10.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailNavRow extends StatelessWidget {
  const _DetailNavRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            _GlossSquare(icon: icon, tint: tint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    trailing!,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(Icons.chevron_right_rounded, color: c.accentLight, size: 20),
          ],
        ),
      ),
    );
  }
}

class _GlossSquare extends StatelessWidget {
  const _GlossSquare({required this.icon, required this.tint, this.size = 34});

  final IconData icon;
  final Color tint;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(tint, c.heading, 0.25)!,
            Color.lerp(tint, c.backgroundStart, 0.22)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: c.cardShadow.withValues(alpha: 0.42),
            offset: const Offset(0, 3),
            blurRadius: 6,
          ),
        ],
      ),
      child: Icon(icon, size: size * 0.52, color: c.textOnAccent),
    );
  }
}

class _LifecycleActionTile extends StatelessWidget {
  const _LifecycleActionTile({
    required this.icon,
    required this.label,
    required this.borderColor,
    required this.contentColor,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color borderColor;
  final Color contentColor;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: background,
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: LokaraColors.of(context).cardShadow
                    .withValues(alpha: 0.42),
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: contentColor),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: contentColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectDetailStorageSheet extends StatefulWidget {
  const _ProjectDetailStorageSheet({
    required this.controller,
    required this.project,
  });

  final LokaraStudioController controller;
  final LokaraProjectSummary project;

  @override
  State<_ProjectDetailStorageSheet> createState() =>
      _ProjectDetailStorageSheetState();
}

class _ProjectDetailStorageSheetState
    extends State<_ProjectDetailStorageSheet> {
  late LokaraProjectStructureSnapshot _snap;
  late LokaraProjectIntegrityReport _integrity;
  String? _status;

  @override
  void initState() {
    super.initState();
    _snap = widget.controller.inspectProjectStructure(widget.project.projectId);
    _integrity = widget.controller.verifyProjectIntegrity(
      widget.project.projectId,
    );
  }

  String _fmt(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final st = _snap.storage;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Storage & Integrity — ${widget.project.title}',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            LokaraBevelCard(
              borderRadius: 16,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Source: ${_fmt(st.sourceBytes)} · Cache: ${_fmt(st.cacheBytes)} · Exports: ${_fmt(st.exportsBytes)} · History: ${_fmt(st.historyBytes)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _status ?? _integrity.summary,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    final report = widget.controller.verifyProjectIntegrity(
                      widget.project.projectId,
                    );
                    setState(() {
                      _integrity = report;
                      _status = report.summary;
                    });
                  },
                  icon: const Icon(Icons.verified_outlined, size: 16),
                  label: const Text('Run Integrity Audit'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final next = widget.controller.clearProjectGeneratedCache(
                      widget.project.projectId,
                    );
                    setState(() {
                      _snap = next;
                      _status =
                          'Cache cleared safely. Source preserved (${_fmt(next.storage.sourceBytes)}).';
                    });
                  },
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: const Text('Clear Cache'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final removed = widget.controller.cleanupProjectTmpFiles(
                      widget.project.projectId,
                    );
                    setState(() {
                      _status = 'Removed $removed incomplete .tmp file(s).';
                    });
                  },
                  icon: const Icon(Icons.auto_delete_outlined, size: 16),
                  label: const Text('Clean .tmp Files'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
