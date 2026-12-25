import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';
import '../../core/l10n/lokara_strings.dart';
import '../../core/pipelines/lokara_ongoing_work_banner.dart';
import '../../core/pipelines/lokara_project_progress_report.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

enum _ProjectMenuAction {
  inspectStructure,
  toggleFavourite,
  rename,
  duplicate,
  toggleArchive,
  delete,
}

enum _ProjectFilterTab { all, recent, favourites, archived }

enum _ProjectSortMode { recent, name, size }

class ProjectsHomeScreen extends StatefulWidget {
  const ProjectsHomeScreen({
    super.key,
    required this.controller,
    required this.onOpenEditor,
    required this.onOpenCreate,
    this.onOpenProjectDetail,
    this.onOpenStudio,
    this.onOpenSettings,
    this.onOpenDiagnostics,
    this.onResumeWorkSession,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenEditor;
  final VoidCallback onOpenCreate;
  final VoidCallback? onOpenProjectDetail;
  final VoidCallback? onOpenStudio;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenDiagnostics;
  final ValueChanged<LokaraWorkSession>? onResumeWorkSession;

  @override
  State<ProjectsHomeScreen> createState() => _ProjectsHomeScreenState();
}

class _ProjectsHomeScreenState extends State<ProjectsHomeScreen> {
  _ProjectFilterTab _filterTab = _ProjectFilterTab.all;
  _ProjectSortMode _sortMode = _ProjectSortMode.recent;
  bool _searchOpen = false;
  String _searchQuery = '';
  final Set<String> _favouriteIds = <String>{};
  final TextEditingController _searchCtrl = TextEditingController();

  static const _kinds = [
    ('3D World', Icons.view_in_ar_rounded),
    ('Cinematic', Icons.movie_outlined),
    ('3D World', Icons.view_in_ar_rounded),
    ('Sci-Fi', Icons.rocket_launch_outlined),
  ];

  static const _tagSets = [
    ['World', 'Territories', 'Seed'],
    ['World', 'VFX', 'Exported'],
    ['World', 'Forest', 'Camera'],
    ['World', 'Lighting', 'Stream'],
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  LokaraStudioController get controller => widget.controller;

  Future<void> _showRenameDialog(
    BuildContext context,
    LokaraProjectSummary project,
  ) async {
    final s = LokaraStrings.of(context);
    final nextTitle = await showDialog<String>(
      context: context,
      builder: (_) => _RenameProjectDialog(
        initialTitle: project.title,
        renameLabel: s.renameLabel,
        cancelLabel: s.cancelLabel,
      ),
    );
    if (nextTitle != null && nextTitle.isNotEmpty) {
      controller.renameProject(project.projectId, nextTitle);
    }
  }

  Future<void> _confirmAndDelete(
    BuildContext context,
    LokaraProjectSummary project,
  ) async {
    final s = LokaraStrings.of(context);
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: '${s.deleteLabel} "${project.title}"?',
      message:
          'This removes "${project.title}" and its local snapshots from device storage (${project.formattedStorageSize}). This cannot be undone.',
      confirmLabel: s.deleteLabel,
      cancelLabel: s.cancelLabel,
      destructive: true,
    );
    if (confirmed) {
      controller.deleteProject(project.projectId);
    }
  }

  void _openStructureInspectorSheet(
    BuildContext context,
    LokaraProjectSummary project,
  ) {
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _ProjectStructureSheet(controller: controller, project: project),
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    LokaraProjectSummary project,
    _ProjectMenuAction action,
  ) async {
    switch (action) {
      case _ProjectMenuAction.inspectStructure:
        _openStructureInspectorSheet(context, project);
      case _ProjectMenuAction.toggleFavourite:
        setState(() {
          if (!_favouriteIds.add(project.projectId)) {
            _favouriteIds.remove(project.projectId);
          }
        });
      case _ProjectMenuAction.rename:
        await _showRenameDialog(context, project);
      case _ProjectMenuAction.duplicate:
        controller.duplicateProject(project.projectId);
      case _ProjectMenuAction.toggleArchive:
        controller.setProjectArchived(project.projectId, !project.archived);
      case _ProjectMenuAction.delete:
        await _confirmAndDelete(context, project);
    }
  }

  List<LokaraProjectSummary> _filteredProjects() {
    final healthy = controller.projects
        .where((p) => p.healthStatus == LokaraProjectHealthStatus.ok)
        .toList();
    Iterable<LokaraProjectSummary> out = switch (_filterTab) {
      _ProjectFilterTab.all =>
        controller.showArchivedProjects
            ? healthy
            : healthy.where((p) => !p.archived),
      _ProjectFilterTab.recent => healthy.where((p) => !p.archived),
      _ProjectFilterTab.favourites => healthy.where(
        (p) => _favouriteIds.contains(p.projectId),
      ),
      _ProjectFilterTab.archived => healthy.where((p) => p.archived),
    };
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      out = out.where(
        (p) =>
            p.title.toLowerCase().contains(q) ||
            p.description.toLowerCase().contains(q),
      );
    }
    final list = out.toList();
    switch (_sortMode) {
      case _ProjectSortMode.name:
        list.sort((a, b) => a.title.compareTo(b.title));
      case _ProjectSortMode.size:
        list.sort((a, b) => b.storageBytes.compareTo(a.storageBytes));
      case _ProjectSortMode.recent:
        break;
    }
    return list;
  }

  void _cycleSortMode() {
    setState(() {
      _sortMode = switch (_sortMode) {
        _ProjectSortMode.recent => _ProjectSortMode.name,
        _ProjectSortMode.name => _ProjectSortMode.size,
        _ProjectSortMode.size => _ProjectSortMode.recent,
      };
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Sorted by ${_sortMode.name}'),
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final s = LokaraStrings.of(context);

    final healthyAll = controller.projects
        .where((p) => p.healthStatus == LokaraProjectHealthStatus.ok)
        .toList();
    final archivedCount = healthyAll.where((p) => p.archived).length;
    final recentCount = healthyAll.where((p) => !p.archived).length;
    final favCount = healthyAll
        .where((p) => _favouriteIds.contains(p.projectId))
        .length;

    final visible = _filteredProjects();
    final issues = controller.issueProjects;
    final active = controller.activeProject;
    final hasActive = controller.hasHealthyProjects;
    final gold = LokaraConceptPalette.goldMid(context);
    final badgeCount =
        issues.length + (controller.lowMemoryWarningActive ? 1 : 0) + 1;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _ProjectsHeroHeader(
                showActions: isCompact,
                notificationCount: badgeCount,
                searchActive: _searchOpen,
                onToggleSearch: () =>
                    setState(() => _searchOpen = !_searchOpen),
                onCycleSort: _cycleSortMode,
                onTapNotifications:
                    widget.onOpenDiagnostics ?? () => _cycleSortMode(),
                onTapSettings: widget.onOpenSettings ?? () {},
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.onResumeWorkSession != null)
                      LokaraOngoingWorkSection(
                        manager: controller.workSessionManager,
                        onResumeSession: widget.onResumeWorkSession!,
                        heading: 'Ongoing & Saved Work',
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () =>
                            LokaraProjectProgressReport.copyToClipboard(
                              context,
                              controller: controller,
                            ),
                        icon: const Icon(Icons.copy_all_rounded, size: 15),
                        label: const Text('Copy Progress Report'),
                      ),
                    ),
                    if (controller.lastBridgeError != null) ...[
                      LokaraErrorView(
                        title: s.runtimeErrorTitle,
                        message: controller.lastBridgeError!,
                        retryLabel: s.retryLabel,
                        onRetry: () => controller.initializeRuntime(),
                        onDismiss: controller.dismissBridgeError,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_searchOpen) ...[
                      LokaraBevelCard(
                        borderRadius: 16,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          style: TextStyle(color: c.textPrimary),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: 'Search projects...',
                            hintStyle: TextStyle(color: c.textMuted),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: c.iconSecondary,
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: Icon(
                                      Icons.close_rounded,
                                      color: c.iconSecondary,
                                    ),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    // 4-UP FILTER TABS WITH BADGES
                    Row(
                      children: [
                        for (final (idx, tab, label, icon, count) in [
                          (
                            0,
                            _ProjectFilterTab.all,
                            'All',
                            Icons.folder_outlined,
                            healthyAll.length,
                          ),
                          (
                            1,
                            _ProjectFilterTab.recent,
                            'Recent',
                            Icons.schedule_rounded,
                            recentCount,
                          ),
                          (
                            2,
                            _ProjectFilterTab.favourites,
                            'Favourites',
                            Icons.star_outline_rounded,
                            favCount,
                          ),
                          (
                            3,
                            _ProjectFilterTab.archived,
                            'Archived',
                            Icons.inventory_2_outlined,
                            archivedCount,
                          ),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 7),
                          Expanded(
                            child: _FilterChipCard(
                              label: label,
                              icon: icon,
                              count: count,
                              selected: _filterTab == tab,
                              onTap: () => setState(() => _filterTab = tab),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (issues.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      LokaraBevelCard(
                        customBorderColor: c.warning,
                        borderRadius: 20,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            LokaraSectionHeader(
                              title:
                                  'Project Health & Recovery (${issues.length})',
                              subtitle: 'Corrupted manifests or unsupported future schema versions detected safely on disk',
                            ),
                            const SizedBox(height: 8),
                            for (final issue in issues) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  children: [
                                    Text(
                                      '${issue.projectId} • ${issue.healthStatus.label} (v${issue.detectedSchemaVersion}, ${issue.formattedStorageSize})',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(color: c.warning),
                                    ),
                                    if (issue.diagnosticMessage != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        issue.diagnosticMessage!,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: c.textSecondary),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (issue.healthStatus ==
                                            LokaraProjectHealthStatus
                                                .needsRecovery)
                                          FilledButton.icon(
                                            onPressed: () =>
                                                controller.recoverProject(
                                                  issue.projectId,
                                                ),
                                            icon: const Icon(
                                              Icons.restore_rounded,
                                            ),
                                            label: Text(s.recoverLabel),
                                          ),
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _confirmAndDelete(context, issue),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                          ),
                                          label: Text(s.deleteLabel),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    // PROJECT LIST
                    if (visible.isEmpty)
                      LokaraEmptyState(
                        icon: Icons.landscape_rounded,
                        title: 'No Matching Worlds',
                        message: _filterTab == _ProjectFilterTab.favourites
                            ? 'Tap the menu on any project to mark it as a favourite.'
                            : (_filterTab == _ProjectFilterTab.archived
                                  ? 'No archived projects found.'
                                  : 'Create a new story or procedural world to get started.'),
                        actionLabel: 'Create First World',
                        onAction: widget.onOpenCreate,
                      )
                    else
                      for (var i = 0; i < visible.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _ConceptProjectCard(
                          project: visible[i],
                          index: i,
                          selected:
                              visible[i].projectId ==
                              controller.activeProjectId,
                          isFavourite: _favouriteIds.contains(
                            visible[i].projectId,
                          ),
                          snapshotPath: controller.getProjectSnapshotPath(
                            visible[i].projectId,
                          ),
                          snapshotVersion: controller.snapshotVersion,
                          kindLabel: _kinds[i % _kinds.length].$1,
                          kindIcon: _kinds[i % _kinds.length].$2,
                          tags: _tagSets[i % _tagSets.length],
                          onOpen: () {
                            controller.openProject(visible[i].projectId);
                            (widget.onOpenProjectDetail ??
                                widget.onOpenEditor)();
                          },
                          onMenuAction: (action) =>
                              _handleMenuAction(context, visible[i], action),
                        ),
                      ],
                    const SizedBox(height: 16),
                    // PROJECT ACTIONS (4-up)
                    const LokaraSectionTitleBar(title: 'Project Actions'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final (idx, icon, badge, tint, label, onTap) in [
                          (
                            0,
                            Icons.movie_creation_outlined,
                            Icons.add_rounded,
                            c.accent,
                            'New Project',
                            widget.onOpenCreate,
                          ),
                          (
                            1,
                            Icons.layers_rounded,
                            null,
                            c.warning,
                            'Clone Project',
                            () {
                              if (hasActive) {
                                controller.duplicateProject(active.projectId);
                              }
                            },
                          ),
                          (
                            2,
                            Icons.move_to_inbox_rounded,
                            null,
                            c.info,
                            'Import Project',
                            () {
                              if (hasActive) {
                                _openStructureInspectorSheet(context, active);
                              }
                            },
                          ),
                          (
                            3,
                            Icons.cloud_sync_rounded,
                            null,
                            c.success,
                            'Backup & Sync',
                            () {
                              if (hasActive) {
                                _openStructureInspectorSheet(context, active);
                              }
                            },
                          ),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 7),
                          Expanded(
                            child: _IconGridTile(
                              icon: icon,
                              badgeIcon: badge,
                              tint: tint,
                              label: label,
                              onTap: onTap,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    // PROJECT TOOLS (4-up)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2),
                              gradient: LinearGradient(
                                colors: [gold.withValues(alpha: 0.0), gold],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.build_outlined, size: 16, color: gold),
                        const SizedBox(width: 5),
                        Text(
                          'Project Tools',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(flex: 2, child: SizedBox.shrink()),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final (idx, icon, badge, tint, label, onTap) in [
                          (
                            0,
                            Icons.psychology_rounded,
                            Icons.auto_awesome_rounded,
                            c.accentLight,
                            'AI Director',
                            widget.onOpenStudio ?? widget.onOpenEditor,
                          ),
                          (
                            1,
                            Icons.terrain_rounded,
                            null,
                            c.info,
                            'World Editor',
                            widget.onOpenEditor,
                          ),
                          (
                            2,
                            Icons.view_timeline_rounded,
                            null,
                            c.accent,
                            'Timeline',
                            widget.onOpenStudio ?? widget.onOpenEditor,
                          ),
                          (
                            3,
                            Icons.ios_share_rounded,
                            null,
                            c.warning,
                            'Export Center',
                            widget.onOpenStudio ?? widget.onOpenEditor,
                          ),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 7),
                          Expanded(
                            child: _IconGridTile(
                              icon: icon,
                              badgeIcon: badge,
                              tint: tint,
                              label: label,
                              onTap: onTap,
                            ),
                          ),
                        ],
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
}

class _ProjectsHeroHeader extends StatelessWidget {
  const _ProjectsHeroHeader({
    required this.showActions,
    required this.notificationCount,
    required this.searchActive,
    required this.onToggleSearch,
    required this.onCycleSort,
    required this.onTapNotifications,
    required this.onTapSettings,
  });

  final bool showActions;
  final int notificationCount;
  final bool searchActive;
  final VoidCallback onToggleSearch;
  final VoidCallback onCycleSort;
  final VoidCallback onTapNotifications;
  final VoidCallback onTapSettings;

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
              alignment: const Alignment(1.0, -0.32),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.78],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          Positioned(
            left: 6,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 80),
          ),
          if (showActions)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GlassCircleBtn(
                    icon: Icons.search_rounded,
                    tooltip: 'Search projects',
                    active: searchActive,
                    onTap: onToggleSearch,
                  ),
                  const SizedBox(width: 6),
                  _GlassCircleBtn(
                    icon: Icons.tune_rounded,
                    tooltip: 'Sort and filter',
                    onTap: onCycleSort,
                  ),
                  const SizedBox(width: 6),
                  LokaraConceptHeroTopButtons(
                    notificationCount: notificationCount,
                    onTapNotifications: onTapNotifications,
                    onTapProfileSettings: onTapSettings,
                  ),
                ],
              ),
            ),
          Positioned(
            left: 14,
            top: topInset + 90,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_rounded,
                  size: 32,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (rect) =>
                      LokaraConceptPalette.wordmarkGradient(context)
                          .createShader(rect),
                  child: Text(
                    'Projects',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 29,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: c.heading,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            top: topInset + 128,
            child: Text(
              'Create, manage and continue your worlds',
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

class _GlassCircleBtn extends StatelessWidget {
  const _GlassCircleBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.hudGlassSurface.withValues(alpha: isDark ? 0.72 : 0.90),
            border: Border.all(
              color: active
                  ? LokaraConceptPalette.goldMid(context)
                  : c.hudGlassBorder.withValues(alpha: 0.65),
              width: active ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: c.cardShadow.withValues(alpha: 0.42),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 20,
            color: active
                ? LokaraConceptPalette.goldMid(context)
                : c.hudGlassText,
          ),
        ),
      ),
    );
  }
}

class _FilterChipCard extends StatelessWidget {
  const _FilterChipCard({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        LokaraBevelCard(
          highlight: selected,
          borderRadius: 18,
          borderWidth: selected ? 1.5 : 1.0,
          customBorderColor: selected ? gold : null,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          onTap: onTap,
          semanticLabel: '$label ($count)',
          child: SizedBox(
            width: double.infinity,
            height: 42,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: selected ? gold : c.iconSecondary),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? c.heading : c.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -3,
          child: Container(
            constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: selected
                  ? LokaraConceptPalette.orbRingGradient(context)
                  : LokaraGradients.primaryAction(c),
              border: Border.all(color: c.backgroundStart, width: 1),
              boxShadow: [
                BoxShadow(
                  color: c.cardShadow.withValues(alpha: 0.45),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? c.backgroundStart : c.primaryActionIcon,
                fontWeight: FontWeight.w800,
                fontSize: 10.5,
                height: 1.0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ConceptProjectCard extends StatelessWidget {
  const _ConceptProjectCard({
    required this.project,
    required this.index,
    required this.selected,
    required this.isFavourite,
    required this.snapshotPath,
    required this.snapshotVersion,
    required this.kindLabel,
    required this.kindIcon,
    required this.tags,
    required this.onOpen,
    required this.onMenuAction,
  });

  final LokaraProjectSummary project;
  final int index;
  final bool selected;
  final bool isFavourite;
  final String? snapshotPath;
  final int snapshotVersion;
  final String kindLabel;
  final IconData kindIcon;
  final List<String> tags;
  final VoidCallback onOpen;
  final ValueChanged<_ProjectMenuAction> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final s = LokaraStrings.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    final pctVal = (0.34 + ((project.revision * 0.22 + index * 0.17) % 0.66))
        .clamp(0.28, 1.0);
    final pctText = '${(pctVal * 100).round()}%';

    return LokaraBevelCard(
      highlight: selected,
      goldTrim: selected,
      borderRadius: 22,
      lipHeight: 5,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 112,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LokaraProjectSnapshot(
                    snapshotPath: snapshotPath,
                    title: project.title,
                    snapshotVersion: snapshotVersion,
                    showCenterIcon: true,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(20),
                    ),
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(5, 3, 7, 3),
                      decoration: BoxDecoration(
                        color: c.backgroundStart.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: LokaraConceptPalette.goldBorder(context),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(kindIcon, size: 11, color: gold),
                          const SizedBox(width: 3),
                          Text(
                            kindLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: LokaraConceptPalette.goldHighlight(
                                    context,
                                  ),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 9.2,
                                  height: 1.0,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        if (isFavourite)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.star_rounded,
                              size: 15,
                              color: gold,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            project.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                          ),
                        ),
                        Semantics(
                          label: 'Actions for ${project.title}',
                          child: PopupMenuButton<_ProjectMenuAction>(
                            tooltip: 'Actions for ${project.title}',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            icon: Icon(
                              Icons.more_vert_rounded,
                              color: c.textSecondary,
                              size: 19,
                            ),
                            onSelected: onMenuAction,
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: _ProjectMenuAction.inspectStructure,
                                child: Text('Structure & Cache'),
                              ),
                              PopupMenuItem(
                                value: _ProjectMenuAction.toggleFavourite,
                                child: Text(
                                  isFavourite
                                      ? 'Remove Favourite'
                                      : 'Favourite',
                                ),
                              ),
                              PopupMenuItem(
                                value: _ProjectMenuAction.rename,
                                child: Text(s.renameLabel),
                              ),
                              PopupMenuItem(
                                value: _ProjectMenuAction.duplicate,
                                child: Text(s.duplicateLabel),
                              ),
                              PopupMenuItem(
                                value: _ProjectMenuAction.toggleArchive,
                                child: Text(
                                  project.archived
                                      ? s.unarchiveLabel
                                      : s.archiveLabel,
                                ),
                              ),
                              PopupMenuItem(
                                value: _ProjectMenuAction.delete,
                                child: Text(s.deleteLabel),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.movie_outlined,
                            size: 12,
                            color: c.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${project.nodeCount} Nodes',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 10.6,
                                ),
                          ),
                          const SizedBox(width: 7),
                          Icon(
                            Icons.schedule_rounded,
                            size: 12,
                            color: c.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'v${project.revision}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 10.6,
                                ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            project.formattedLastOpened,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 10.6,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: LokaraProgressBar(
                                      fraction: pctVal,
                                      height: 7,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    pctText,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: pctVal >= 0.99
                                              ? c.success
                                              : c.heading,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var t = 0; t < tags.length; t++) ...[
                                    if (t > 0) const SizedBox(width: 3),
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          color: c.backgroundStart.withValues(
                                            alpha: 0.45,
                                          ),
                                          border: Border.all(
                                            color: c.cardBorder.withValues(
                                              alpha: 0.52,
                                            ),
                                            width: 0.8,
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            tags[t],
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.textPrimary,
                                                  fontSize: 9.2,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.0,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Open ${project.title}',
                          child: GestureDetector(
                            onTap: onOpen,
                            child: Container(
                              width: 46,
                              height: 46,
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LokaraConceptPalette.orbRingGradient(
                                  context,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: gold.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                  ),
                                  BoxShadow(
                                    color: c.cardShadow.withValues(alpha: 0.48),
                                    offset: const Offset(0, 4),
                                    blurRadius: 8,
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
                                  color: gold,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconGridTile extends StatelessWidget {
  const _IconGridTile({
    required this.icon,
    required this.tint,
    required this.label,
    required this.onTap,
    this.badgeIcon,
  });

  final IconData icon;
  final Color tint;
  final String label;
  final VoidCallback onTap;
  final IconData? badgeIcon;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraBevelCard(
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      onTap: onTap,
      semanticLabel: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          LokaraThemeIconBadge(
            icon: icon,
            tint: tint,
            badgeIcon: badgeIcon,
            size: 38,
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: c.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 10.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: c.chipBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.chipBorder),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _RenameProjectDialog extends StatefulWidget {
  const _RenameProjectDialog({
    required this.initialTitle,
    required this.renameLabel,
    required this.cancelLabel,
  });

  final String initialTitle;
  final String renameLabel;
  final String cancelLabel;

  @override
  State<_RenameProjectDialog> createState() => _RenameProjectDialogState();
}

class _RenameProjectDialogState extends State<_RenameProjectDialog> {
  late final TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      title: Text(
        widget.renameLabel,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: c.heading),
      ),
      content: TextField(
        controller: _textCtrl,
        autofocus: true,
        maxLength: 120,
        decoration: InputDecoration(
          labelText: 'Project Title',
          filled: true,
          fillColor: c.inputBackground,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.inputBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.inputFocusedBorder, width: 1.8),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_textCtrl.text.trim()),
          child: Text(widget.renameLabel),
        ),
      ],
    );
  }
}

class _ProjectStructureSheet extends StatefulWidget {
  const _ProjectStructureSheet({
    required this.controller,
    required this.project,
  });

  final LokaraStudioController controller;
  final LokaraProjectSummary project;

  @override
  State<_ProjectStructureSheet> createState() => _ProjectStructureSheetState();
}

class _ProjectStructureSheetState extends State<_ProjectStructureSheet> {
  late LokaraProjectStructureSnapshot _snap;
  late LokaraProjectIntegrityReport _integrity;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _snap = widget.controller.inspectProjectStructure(widget.project.projectId);
    _integrity = widget.controller.verifyProjectIntegrity(
      widget.project.projectId,
    );
  }

  void _clearCache() {
    final next = widget.controller.clearProjectGeneratedCache(
      widget.project.projectId,
    );
    setState(() {
      _snap = next;
      _statusMessage =
          'Regenerable cache cleared safely. All Source Data preserved (${formatBytesReadable(next.storage.sourceBytes)}).';
    });
  }

  void _runIntegrityAudit() {
    final report = widget.controller.verifyProjectIntegrity(
      widget.project.projectId,
    );
    setState(() {
      _integrity = report;
      _statusMessage = report.summary;
    });
  }

  void _cleanOrphanTmp() {
    final removed = widget.controller.cleanupProjectTmpFiles(
      widget.project.projectId,
    );
    final report = widget.controller.verifyProjectIntegrity(
      widget.project.projectId,
    );
    setState(() {
      _integrity = report;
      _statusMessage =
          'Removed $removed incomplete .tmp file(s). ${report.summary}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final st = _snap.storage;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Phase 2.2 — Structure & Storage (${widget.project.title})',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: c.heading),
            ),
            const SizedBox(height: 6),
            Text(
              _snap.loadedFromRustFfi
                  ? 'Inspected live on disk via lokara_inspect_project_structure FFI'
                  : 'Host preview mode (attach Android runtime for on-disk FFI layout)',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _snap.loadedFromRustFfi ? c.success : c.warning,
              ),
            ),
            const SizedBox(height: 14),
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Column(
                children: [
                  Text(
                    'Manifest Schema v${_snap.schemaVersion} • Rev v${_snap.revision} • Seed ${_snap.deterministicSeed}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: c.heading),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Engine v${_snap.engineVersion} • Generator v${_snap.generatorVersion}\n'
                    'Stable Object IDs: ${_snap.stableObjectIdCount} (${_snap.uniqueObjectIdsVerified ? "All Unique & Valid" : "Needs Check"})',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              type: LokaraCardType.highlight,
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Cache vs Source Data Classification',
                    subtitle: 'Clearing generated/ cache reclaims storage without ever touching story, world, or logic source files',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetricPill(
                        label: 'Source Data',
                        value: formatBytesReadable(st.sourceBytes),
                      ),
                      _MetricPill(
                        label: 'Generated Cache',
                        value: formatBytesReadable(st.cacheBytes),
                      ),
                      _MetricPill(
                        label: 'Exports',
                        value: formatBytesReadable(st.exportsBytes),
                      ),
                      _MetricPill(
                        label: 'Snapshots (.bak)',
                        value: formatBytesReadable(st.historyBytes),
                      ),
                    ],
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  LokaraPrimaryButton(
                    label: 'Clear Generated Cache',
                    icon: Icons.cleaning_services_rounded,
                    onPressed: _clearCache,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Integrity & Reliability Audit',
                    subtitle: 'Verifies SHA-256 sidecars, .bak recovery snapshots, incomplete .tmp writes & free disk space',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetricPill(
                        label: 'Manifest SHA-256',
                        value: _integrity.manifestChecksumValid
                            ? 'PASS'
                            : 'FAIL',
                      ),
                      _MetricPill(
                        label: 'Scene SHA-256',
                        value: _integrity.sceneChecksumValid ? 'PASS' : 'FAIL',
                      ),
                      _MetricPill(
                        label: 'Orphan .tmp',
                        value: '${_integrity.orphanTmpFiles.length}',
                      ),
                      _MetricPill(
                        label: 'Free Disk',
                        value: '${_integrity.availableStorageMb} MB',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _integrity.summary,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _integrity.integrityPassed ? c.success : c.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _runIntegrityAudit,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text('Run Integrity Audit'),
                      ),
                      if (_integrity.orphanTmpFiles.isNotEmpty)
                        FilledButton.icon(
                          onPressed: _cleanOrphanTmp,
                          icon: const Icon(Icons.delete_sweep_outlined),
                          label: const Text('Clean Incomplete .tmp'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Migration Policy Contract',
                    subtitle: 'Protects newer schemas from silent corruption and repairs legacy folders safely',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Supported schemas: v${_snap.migrationPolicy.minSupportedSchema}..=v${_snap.migrationPolicy.maxSupportedSchema} • Snapshot before migrate: ${_snap.migrationPolicy.snapshotBeforeMigration ? "Required" : "No"}\n'
                    '• ${_snap.migrationPolicy.forwardIncompatibleAction}\n'
                    '• ${_snap.migrationPolicy.additiveRepairRule}',
                    textAlign: TextAlign.start,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              child: Column(
                children: [
                  LokaraSectionHeader(
                    title:
                        'Versioned Folder Layout (${_snap.entries.length} paths)',
                    subtitle:
                        'All asset paths are strictly relative to project root',
                  ),
                  const SizedBox(height: 8),
                  for (final entry in _snap.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(
                            entry.isDir
                                ? Icons.folder_rounded
                                : Icons.description_outlined,
                            size: 18,
                            color: entry.exists ? c.accent : c.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              entry.relativePath,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textPrimary),
                            ),
                          ),
                          Text(
                            '${entry.classification.label} • ${entry.exists ? formatBytesReadable(entry.sizeBytes) : "STAGED"}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: entry.exists ? c.success : c.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
