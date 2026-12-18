import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';
import '../../core/l10n/lokara_strings.dart';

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

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final projects = controller.projects;
    final active = controller.activeProject;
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
            // Type C Folio Highlight for Active Project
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
                      _MetricPill(label: 'Nodes', value: '${active.nodeCount}'),
                      _MetricPill(label: 'Rev', value: 'v${active.revision}'),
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
                        onPressed: onOpenEditor,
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
            const SizedBox(height: 20),
            LokaraSectionHeader(
              title: s.persistentProjectsTitle,
              subtitle: s.persistentProjectsSubtitle,
            ),
            const SizedBox(height: 8),
            if (projects.isEmpty)
              LokaraEmptyState(
                icon: Icons.landscape_rounded,
                title: 'No Worlds Created Yet',
                message: 'Start from a story or procedural seed to generate your first explorable 3D world.',
                actionLabel: 'Create First World',
                onAction: onOpenCreate,
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: projects.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: metrics.gridColumns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 210,
                ),
                itemBuilder: (context, index) {
                  final p = projects[index];
                  final selected = p.projectId == controller.activeProjectId;
                  return LokaraCard(
                    type: selected
                        ? LokaraCardType.highlight
                        : LokaraCardType.standard,
                    selected: selected,
                    onTap: () => controller.selectProject(p.projectId),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.layers_rounded,
                          color: selected ? c.iconSelected : c.accent,
                          size: 28,
                        ),
                        const SizedBox(height: 8),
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
                          'Seed ${p.seed} • ${p.qualityTier.label}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.sectionHeading,
                                fontWeight: FontWeight.w600,
                              ),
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
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600),
      ),
    );
  }
}
