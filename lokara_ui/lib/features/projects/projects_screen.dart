import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';
import '../../core/l10n/lokara_strings.dart';

enum _ProjectMenuAction {
  inspectStructure,
  rename,
  duplicate,
  toggleArchive,
  delete,
}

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
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(140, 48),
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.cardBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () =>
                              _openStructureInspectorSheet(context, active),
                          icon: const Icon(Icons.folder_copy_outlined),
                          label: const Text('Structure & Cache'),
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
                                  const PopupMenuItem(
                                    value: _ProjectMenuAction.inspectStructure,
                                    child: Text('Structure & Cache'),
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
