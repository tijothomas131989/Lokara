import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';

/// Phase 3.8 Testing, Scenario Runner, Revision History, Diff Comparison,
/// Import/Export Master Markdown & Malformed-File Recovery screen.
class LogicTestingHistoryScreen extends StatefulWidget {
  const LogicTestingHistoryScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<LogicTestingHistoryScreen> createState() =>
      _LogicTestingHistoryScreenState();
}

class _LogicTestingHistoryScreenState extends State<LogicTestingHistoryScreen> {
  LokaraRuleScenarioSuiteReport? _suiteReport;
  List<LokaraLogicRevisionEntry> _revisions =
      const <LokaraLogicRevisionEntry>[];
  LokaraLogicRevisionDiff? _diff;
  LokaraLogicRecoveryReport? _recoveryReport;
  late final TextEditingController _importCtrl;

  @override
  void initState() {
    super.initState();
    _importCtrl = TextEditingController();
    _revisions = widget.controller.listLogicRevisions();
    _suiteReport = widget.controller.runLogicScenarioSuite();
  }

  @override
  void dispose() {
    _importCtrl.dispose();
    super.dispose();
  }

  void _refreshRevisions() {
    setState(() {
      _revisions = widget.controller.listLogicRevisions();
    });
  }

  void _runScenarios() {
    setState(() {
      _suiteReport = widget.controller.runLogicScenarioSuite();
    });
  }

  void _compareWithActive(String baseRevId) {
    setState(() {
      _diff = widget.controller.compareLogicRevisions(baseRevId, 'active');
    });
  }

  Future<void> _confirmRestoreRevision(String revId) async {
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Restore Revision $revId?',
      message:
          'Validates the SHA-256 checksum of $revId and replaces WORLD_LOGIC_ACTIVE.md atomically. '
          'Your current active file is saved to history first.',
      confirmLabel: 'Restore Revision',
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.restoreLogicRevision(revId);
    if (!mounted) return;
    _refreshRevisions();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Restored verified revision $revId.'
              : (widget.controller.lastBridgeError ??
                    'Revision restore failed.'),
        ),
      ),
    );
  }

  Future<void> _exportMarkdown() async {
    final exp = widget.controller.exportWorldLogicMarkdown();
    await Clipboard.setData(ClipboardData(text: exp.markdown));
    if (!mounted) return;
    _importCtrl.text = exp.markdown;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Exported ${exp.fileName} (${exp.ruleCount} rules, ${exp.byteSize} bytes, SHA: ${exp.sha256.length > 12 ? exp.sha256.substring(0, 12) : exp.sha256}...). Copied to clipboard.',
        ),
      ),
    );
  }

  Future<void> _confirmImportMarkdown() async {
    final raw = _importCtrl.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste Markdown content before importing.'),
        ),
      );
      return;
    }
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Import Master Markdown?',
      message:
          'Strictly validates schema, AST syntax, and unit tests before replacing WORLD_LOGIC_ACTIVE.md. '
          'If validation fails, the existing valid file remains untouched.',
      confirmLabel: 'Validate & Import',
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.importWorldLogicMarkdown(raw);
    if (!mounted) return;
    _refreshRevisions();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Imported validated master Markdown atomically.'
              : (widget.controller.lastBridgeError ??
                    'Import rejected; previous valid active file preserved.'),
        ),
      ),
    );
  }

  void _runRecoveryCheck() {
    final rep = widget.controller.recoverWorldLogicIfMalformed();
    setState(() => _recoveryReport = rep);
    _refreshRevisions();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final suite = _suiteReport;
    final diff = _diff;
    final rec = _recoveryReport;

    return Scaffold(
      backgroundColor: c.backgroundStart,
      appBar: AppBar(
        backgroundColor: c.elevatedSurfaceStart,
        foregroundColor: c.heading,
        title: const Text('Testing & History (3.8)'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
          child: ListView(
            padding: EdgeInsets.all(metrics.horizontalPadding),
            children: [
              // 1. Test Scenario Runner (3.8.2)
              LokaraCard(
                type: LokaraCardType.blueprint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Test Scenario Runner',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: c.heading),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _runScenarios,
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text('Run Scenario Suite'),
                        ),
                      ],
                    ),
                    if (suite != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (suite.allPassed ? c.success : c.error)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: suite.allPassed ? c.success : c.error,
                          ),
                        ),
                        child: Text(
                          suite.summary,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...suite.results
                          .take(6)
                          .map(
                            (r) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    r.passed
                                        ? Icons.check_circle_outline
                                        : Icons.cancel_outlined,
                                    size: 16,
                                    color: r.passed ? c.success : c.error,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${r.ruleId} [${r.scenarioName}]: ${r.actualValue ?? r.message}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: c.textSecondary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Revision History, Compare & Restore (3.8.4–3.8.6)
              LokaraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Revision History (${_revisions.length})',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: 6),
                    ..._revisions.map(
                      (rev) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.elevatedSurfaceEnd,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${rev.revisionId} • ${rev.reason} (${rev.ruleCount} rules)',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              Text(
                                'SHA: ${rev.sha256.length > 14 ? "${rev.sha256.substring(0, 14)}..." : rev.sha256} • ${rev.byteSize} bytes',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.textMuted,
                                      fontFamily: 'monospace',
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () =>
                                        _compareWithActive(rev.revisionId),
                                    child: const Text('Compare w/ Active'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _confirmRestoreRevision(rev.revisionId),
                                    child: const Text('Restore'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (diff != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.inputBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.inputBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              diff.summary,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: c.accentLight,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            ...diff.changes.map(
                              (ch) => Text(
                                '• [${ch.changeKind}] ${ch.summary}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: c.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Import / Export Master Markdown & Recovery (3.8.7–3.8.8)
              LokaraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Import / Export & Malformed-File Recovery',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _exportMarkdown,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Export Markdown'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _runRecoveryCheck,
                          icon: const Icon(
                            Icons.health_and_safety_outlined,
                            size: 18,
                          ),
                          label: const Text('Check & Recover File'),
                        ),
                      ],
                    ),
                    if (rec != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Recovery status (${rec.recoveredFrom}): ${rec.summary}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: rec.wasCorrupted ? c.warning : c.success,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _importCtrl,
                      maxLines: 5,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        color: c.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Paste Master Markdown to Import',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _confirmImportMarkdown,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('Import Validated Markdown'),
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
