import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';
import '../../core/l10n/lokara_strings.dart';

enum _ProjectMenuAction { rename, duplicate, toggleArchive, delete }

class ProjectsHomeScreen extends StatelessWidget {
  const ProjectsHomeScreen({
    super.key,
    required this.controller,
    required this.onOpenEditor,
    required this.onOpenCreate,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenEditor;
  final VoidCallback onOpenCreate;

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

  Future<void> _handleMenuAction(
    BuildContext context,
    LokaraProjectSummary project,
    _ProjectMenuAction action,
  ) async {
    switch (action) {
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

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final visible = controller.visibleProjects;
    final issues = controller.issueProjects;
    final active = controller.activeProject;
    final hasActive = controller.hasHealthyProjects;
    final s = LokaraStrings.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
            if (controller.lastBridgeError != null) ...[
              LokaraErrorView(
                title: s.runtimeErrorTitle,
                message: controller.lastBridgeError!,
                retryLabel: s.retryLabel,
                onRetry: () => controller.initializeRuntime(),
                onDismiss: controller.dismissBridgeError,
              ),
              const SizedBox(height: 16),
            ],
            if (hasActive)
              LokaraCard(
                type: LokaraCardType.folio,
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/icons/lokara_icon.png',
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                        semanticLabel: 'Active project emblem',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      active.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      active.description,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        _MetricPill(label: 'Seed', value: '${active.seed}'),
                        _MetricPill(
                          label: 'Quality',
                          value: active.qualityTier.label,
                        ),
                        _MetricPill(
                          label: 'Nodes',
                          value: '${active.nodeCount}',
                        ),
                        _MetricPill(label: 'Rev', value: 'v${active.revision}'),
                        _MetricPill(
                          label: 'Size',
                          value: active.formattedStorageSize,
                        ),
                        _MetricPill(
                          label: 'Opened',
                          value: active.formattedLastOpened,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        LokaraPrimaryButton(
                          label: s.openWorldLabel,
                          icon: Icons.public_rounded,
                          onPressed: () {
                            controller.openProject(active.projectId);
                            onOpenEditor();
                          },
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(140, 48),
                            foregroundColor: c.heading,
                            side: BorderSide(color: c.cardSelectedBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: onOpenCreate,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                          label: Text(s.newStoryWorldLabel),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (issues.isNotEmpty) ...[
              const SizedBox(height: 16),
              LokaraCard(
                type: LokaraCardType.highlight,
                child: Column(
                  children: [
                    LokaraSectionHeader(
                      title: 'Project Health & Recovery (${issues.length})',
                      subtitle: 'Corrupted manifests or unsupported future schema versions detected safely on disk',
                    ),
                    const SizedBox(height: 10),
                    for (final issue in issues) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          children: [
                            Text(
                              '${issue.projectId} • ${issue.healthStatus.label} (v${issue.detectedSchemaVersion}, ${issue.formattedStorageSize})',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(color: c.warning),
                            ),
                            if (issue.diagnosticMessage != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                issue.diagnosticMessage!,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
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
                                    LokaraProjectHealthStatus.needsRecovery)
                                  FilledButton.icon(
                                    onPressed: () => controller.recoverProject(
                                      issue.projectId,
                                    ),
                                    icon: const Icon(Icons.restore_rounded),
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
            const SizedBox(height: 20),
            LokaraSectionHeader(
              title: s.persistentProjectsTitle,
              subtitle: s.persistentProjectsSubtitle,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: Text(s.showArchivedLabel),
                  selected: controller.showArchivedProjects,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  side: BorderSide(
                    color: controller.showArchivedProjects
                        ? c.cardSelectedBorder
                        : c.chipBorder,
                  ),
                  onSelected: (_) => controller.toggleShowArchivedProjects(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (visible.isEmpty)
              LokaraEmptyState(
                icon: Icons.landscape_rounded,
                title: 'No Active Worlds Visible',
                message: controller.projects.any((p) => p.archived)
                    ? 'Only archived worlds exist. Enable "${s.showArchivedLabel}" or create a new world.'
                    : 'Start from a story or procedural seed to generate your first explorable 3D world.',
                actionLabel: 'Create First World',
                onAction: onOpenCreate,
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visible.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: metrics.gridColumns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 256,
                ),
                itemBuilder: (context, index) {
                  final p = visible[index];
                  final selected = p.projectId == controller.activeProjectId;
                  return LokaraCard(
                    type: selected
                        ? LokaraCardType.highlight
                        : LokaraCardType.standard,
                    selected: selected,
                    onTap: () => controller.openProject(p.projectId),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(
                              p.archived
                                  ? Icons.archive_outlined
                                  : (selected
                                        ? Icons.check_circle_rounded
                                        : Icons.layers_rounded),
                              color: selected ? c.iconSelected : c.accent,
                              size: 24,
                            ),
                            Semantics(
                              label: 'Actions for ${p.title}',
                              child: PopupMenuButton<_ProjectMenuAction>(
                                tooltip: 'Actions for ${p.title}',
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  color: c.iconPrimary,
                                ),
                                onSelected: (action) =>
                                    _handleMenuAction(context, p, action),
                                itemBuilder: (_) => [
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
                                      p.archived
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
                        const SizedBox(height: 4),
                        Text(
                          p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: c.heading),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(
                            p.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textSecondary),
                          ),
                        ),
                        Text(
                          'Seed ${p.seed} • ${p.qualityTier.label} • v${p.revision}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.sectionHeading,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${p.formattedStorageSize} • ${p.formattedLastOpened}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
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
