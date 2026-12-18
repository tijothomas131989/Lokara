import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/lokara_top_bar.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

/// Dedicated full-screen Diagnostics & Health Control Center (`settings/diagnostics`).
class DiagnosticsControlCenterScreen extends StatefulWidget {
  const DiagnosticsControlCenterScreen({
    super.key,
    required this.controller,
    required this.themeController,
  });

  final LokaraStudioController controller;
  final LokaraThemeController themeController;

  @override
  State<DiagnosticsControlCenterScreen> createState() =>
      _DiagnosticsControlCenterScreenState();
}

class _DiagnosticsControlCenterScreenState
    extends State<DiagnosticsControlCenterScreen> {
  bool _showHistory = false;

  @override
  void initState() {
    super.initState();
    // Run asynchronously after first frame — never block UI startup
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.controller.diagnosticsReport == null) {
        widget.controller.runFullDiagnostics();
      }
    });
  }

  void _showRootCause(LokaraSubsystemHealth sub) {
    final c = LokaraColors.of(context);
    final rc =
        sub.rootCause ??
        LokaraRootCause(
          whatHappened: '${sub.name}: ${sub.status.label}',
          whyItHappened: sub.summary,
          whatWasAffected: sub.name,
          whatWasDone:
              'Live non-blocking probe executed (${sub.latencyMs} ms).',
          currentStatus: sub.status.label,
          howToVerify: 'Tap RUN FULL DIAGNOSTIC to re-verify live state.',
        );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.elevatedSurfaceMiddle,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sub.name,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge
                    ?.copyWith(color: c.heading),
              ),
              const SizedBox(height: 14),
              _RootCauseField('WHAT HAPPENED', rc.whatHappened),
              _RootCauseField('WHY IT HAPPENED', rc.whyItHappened),
              _RootCauseField('WHAT WAS AFFECTED', rc.whatWasAffected),
              _RootCauseField('WHAT WAS DONE', rc.whatWasDone),
              _RootCauseField('CURRENT STATUS', rc.currentStatus),
              _RootCauseField('HOW TO VERIFY', rc.howToVerify),
              const SizedBox(height: 12),
              LokaraPrimaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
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

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final report = widget.controller.diagnosticsReport;
        return Scaffold(
          appBar: LokaraTopBar(
            title: 'LOKARA Health',
            themeController: widget.themeController,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: c.iconPrimary),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: DecoratedBox(
            decoration: BoxDecoration(gradient: LokaraGradients.background(c)),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
                child: ListView(
                  padding: EdgeInsets.all(metrics.horizontalPadding),
                  children: [
                    // Health Summary Header
                    LokaraCard(
                      type: LokaraCardType.highlight,
                      child: Column(
                        children: [
                          Text(
                            report == null
                                ? '--/100'
                                : '${report.healthScore}/100',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            report == null
                                ? 'Running live audit...'
                                : 'Last Full Audit: ${report.auditedAtUtc}',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textSecondary),
                          ),
                          const SizedBox(height: 14),
                          if (report != null)
                            GridView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount:
                                        metrics.sizeClass ==
                                            LokaraWindowSizeClass.compact
                                        ? 2
                                        : 4,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 10,
                                    mainAxisExtent: 140,
                                  ),
                              children: [
                                LokaraKpiTile(
                                  icon: Icons.check_circle_rounded,
                                  label: 'Checks Passed',
                                  value: '${report.checksPassed}',
                                  accentColor: c.success,
                                ),
                                LokaraKpiTile(
                                  icon: Icons.warning_amber_rounded,
                                  label: 'Warnings',
                                  value: '${report.warningsCount}',
                                  accentColor: c.warning,
                                ),
                                LokaraKpiTile(
                                  icon: Icons.error_outline_rounded,
                                  label: 'Active Issues',
                                  value: '${report.activeIssuesCount}',
                                  accentColor: c.error,
                                ),
                                LokaraKpiTile(
                                  icon: Icons.history_rounded,
                                  label: 'Resolved History',
                                  value: '${report.resolvedIncidentsCount}',
                                  accentColor: c.info,
                                ),
                              ],
                            ),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              LokaraPrimaryButton(
                                label: widget.controller.diagnosticsRunning
                                    ? 'AUDITING...'
                                    : 'RUN FULL DIAGNOSTIC',
                                icon: Icons.play_arrow_rounded,
                                onPressed: widget.controller.diagnosticsRunning
                                    ? null
                                    : widget.controller.runFullDiagnostics,
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(140, 48),
                                  foregroundColor: c.heading,
                                ),
                                onPressed: widget
                                    .controller
                                    .copyDiagnosticsToClipboard,
                                icon: const Icon(Icons.copy_rounded),
                                label: const Text('COPY DIAGNOSTIC REPORT'),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(140, 48),
                                  foregroundColor: c.heading,
                                ),
                                onPressed: widget
                                    .controller
                                    .exportDiagnosticsToDocuments,
                                icon: const Icon(Icons.save_alt_rounded),
                                label: const Text('EXPORT DIAGNOSTIC REPORT'),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(110, 48),
                                  foregroundColor: c.heading,
                                ),
                                onPressed: widget.controller.runFullDiagnostics,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('REFRESH'),
                              ),
                            ],
                          ),
                          if (widget.controller.lastExportMessage != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              widget.controller.lastExportMessage!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.success),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Section 1: CURRENT HEALTH (Live only)
                    const LokaraSectionHeader(
                      title: 'CURRENT HEALTH',
                      subtitle: 'Live measurable checks across all 14 LOKARA subsystems',
                    ),
                    if (report != null &&
                        report.activeIssuesCount == 0 &&
                        report.warningsCount == 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LokaraCard(
                          child: Text(
                            '✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: c.success),
                          ),
                        ),
                      ),
                    if (report != null)
                      ...report.subsystems.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LokaraCard(
                            onTap: () => _showRootCause(s),
                            child: Row(
                              children: [
                                Icon(
                                  s.status == LokaraSubsystemStatus.healthy
                                      ? Icons.verified_rounded
                                      : Icons.info_outline_rounded,
                                  color:
                                      s.status == LokaraSubsystemStatus.healthy
                                      ? c.success
                                      : c.warning,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(color: c.heading),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        s.summary,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: c.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Chip(
                                  label: Text(s.status.label),
                                  backgroundColor: c.chipBackground,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    // Section 2: INCIDENT HISTORY (Expandable RESOLVED ledger)
                    LokaraCard(
                      onTap: () => setState(() => _showHistory = !_showHistory),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'INCIDENT HISTORY',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(color: c.sectionHeading),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                _showHistory
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: c.iconPrimary,
                              ),
                            ],
                          ),
                          if (_showHistory) ...[
                            const SizedBox(height: 10),
                            if (report == null ||
                                report.incidentHistory.isEmpty)
                              Text(
                                'No resolved historical incidents recorded.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: c.textSecondary),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RootCauseField extends StatelessWidget {
  const _RootCauseField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: c.sectionHeading,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }
}
