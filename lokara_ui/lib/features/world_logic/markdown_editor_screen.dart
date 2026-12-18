import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';

/// Phase 3.6.4 dedicated full-screen Markdown & YAML rule editor backed by
/// non-destructive Phase 3.3 schema validation and confirmed atomic commits.
class WorldLogicMarkdownEditorScreen extends StatefulWidget {
  const WorldLogicMarkdownEditorScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<WorldLogicMarkdownEditorScreen> createState() =>
      _WorldLogicMarkdownEditorScreenState();
}

class _WorldLogicMarkdownEditorScreenState
    extends State<WorldLogicMarkdownEditorScreen> {
  late final TextEditingController _mdCtrl;
  String _templateCategory = 'physics';
  LokaraLogicValidationReport? _report;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _mdCtrl = TextEditingController(
      text: widget.controller.loadActiveWorldLogicMarkdownForEditor(),
    );
    _report = widget.controller.validateWorldLogicMarkdown(
      _mdCtrl.text,
      notify: false,
    );
  }

  @override
  void dispose() {
    _mdCtrl.dispose();
    super.dispose();
  }

  void _insertRuleTemplate() {
    final snippet = widget.controller.formatRuleMarkdownTemplate(
      _templateCategory,
    );
    final current = _mdCtrl.text.trimRight();
    final updated = current.isEmpty ? snippet : '$current\n\n---\n\n$snippet';
    _mdCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _runValidation();
  }

  void _runValidation() {
    setState(() {
      _statusMessage = null;
      _report = widget.controller.validateWorldLogicMarkdown(_mdCtrl.text);
    });
  }

  Future<void> _confirmAndCommit() async {
    final report = widget.controller.validateWorldLogicMarkdown(_mdCtrl.text);
    setState(() => _report = report);
    if (!report.valid) {
      setState(() {
        _statusMessage = 'Commit rejected: fix validation issues first; active WORLD_LOGIC_ACTIVE.md untouched.';
      });
      return;
    }

    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Activate Validated Markdown?',
      message:
          'This replaces WORLD_LOGIC_ACTIVE.md with ${report.ruleCount} validated rule(s). '
          'A pre-edit recovery copy (.bak) is saved automatically before committing.',
      confirmLabel: 'Confirm & Activate',
    );
    if (!confirmed || !mounted) return;

    final ok = widget.controller.commitActiveWorldLogicMarkdown(_mdCtrl.text);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.controller.logicStorageStatus.statusSummary),
        ),
      );
      Navigator.of(context).pop();
    } else {
      setState(() {
        _statusMessage =
            widget.controller.lastBridgeError ??
            'Commit rejected; active file preserved.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final spec = widget.controller.masterLogicSpec;
    final report = _report;

    return Scaffold(
      backgroundColor: c.backgroundStart,
      appBar: AppBar(
        backgroundColor: c.elevatedSurfaceStart,
        foregroundColor: c.heading,
        title: const Text('Markdown Logic Editor'),
        actions: [
          IconButton(
            tooltip: 'Validate Schema',
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: _runValidation,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
          child: Padding(
            padding: EdgeInsets.all(metrics.horizontalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LokaraCard(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 210,
                        child: DropdownButtonFormField<String>(
                          initialValue: _templateCategory,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Template Category',
                            isDense: true,
                          ),
                          items: spec.categories
                              .map(
                                (cat) => DropdownMenuItem(
                                  value: cat.key,
                                  child: Text(cat.key),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _templateCategory = v);
                            }
                          },
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _insertRuleTemplate,
                        icon: const Icon(Icons.add_box_outlined, size: 18),
                        label: const Text('Insert Rule Template'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _runValidation,
                        icon: const Icon(Icons.fact_check_outlined, size: 18),
                        label: const Text('Validate Schema'),
                      ),
                      FilledButton.icon(
                        onPressed: _confirmAndCommit,
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Commit Validated File'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (report != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (report.valid ? c.success : c.error).withValues(
                        alpha: 0.14,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: report.valid ? c.success : c.error,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.summary,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        if (report.issues.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          ...report.issues
                              .take(6)
                              .map(
                                (issue) => Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Text(
                                    'Line ${issue.line}${issue.ruleId != null ? " [${issue.ruleId}]" : ""} (${issue.field}): ${issue.message}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: c.textSecondary),
                                  ),
                                ),
                              ),
                        ],
                      ],
                    ),
                  ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.error),
                  ),
                ],
                const SizedBox(height: 10),
                Expanded(
                  child: TextField(
                    controller: _mdCtrl,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: c.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'WORLD_LOGIC_ACTIVE.md Source',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: c.inputBackground,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: c.inputBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: c.inputFocusedBorder,
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
