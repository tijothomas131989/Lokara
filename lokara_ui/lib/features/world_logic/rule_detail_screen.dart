import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import 'markdown_editor_screen.dart';

/// Phase 3.6.3 dedicated Rule Detail Screen showing metadata, conditions,
/// variables, dependency graph, validation diagnostics, and live test results.
class RuleDetailScreen extends StatefulWidget {
  const RuleDetailScreen({
    super.key,
    required this.controller,
    required this.ruleId,
    this.onEditRule,
  });

  final LokaraStudioController controller;
  final String ruleId;
  final void Function(LokaraWorldRuleItem rule)? onEditRule;

  @override
  State<RuleDetailScreen> createState() => _RuleDetailScreenState();
}

class _RuleDetailScreenState extends State<RuleDetailScreen> {
  LokaraRuleEvaluationReport? _evalReport;

  @override
  void initState() {
    super.initState();
    final rule = widget.controller.findRuleById(widget.ruleId);
    if (rule != null) {
      _evalReport = widget.controller.evaluateRuleTests(rule);
    }
  }

  void _rerunTests(LokaraWorldRuleItem rule) {
    setState(() {
      _evalReport = widget.controller.evaluateRuleTests(rule);
    });
  }

  void _openLinkedRule(String linkedId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.controller,
          builder: (ctx, _) => RuleDetailScreen(
            controller: widget.controller,
            ruleId: linkedId,
            onEditRule: widget.onEditRule,
          ),
        ),
      ),
    );
  }

  void _openMarkdownEditor() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WorldLogicMarkdownEditorScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final rule = widget.controller.findRuleById(widget.ruleId);

    return Scaffold(
      backgroundColor: c.backgroundStart,
      appBar: AppBar(
        backgroundColor: c.elevatedSurfaceStart,
        foregroundColor: c.heading,
        title: Text(rule?.id ?? widget.ruleId),
        actions: [
          if (rule != null && widget.onEditRule != null)
            IconButton(
              tooltip: 'Edit Rule',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                Navigator.of(context).pop();
                widget.onEditRule!(rule);
              },
            ),
          IconButton(
            tooltip: 'Open Markdown Editor',
            icon: const Icon(Icons.code_rounded),
            onPressed: _openMarkdownEditor,
          ),
        ],
      ),
      body: rule == null
          ? Center(
              child: Text(
                "Rule '${widget.ruleId}' is no longer in the active registry.",
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: c.textSecondary),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
                child: ListView(
                  padding: EdgeInsets.all(metrics.horizontalPadding),
                  children: [
                    _buildHeaderCard(context, c, rule),
                    const SizedBox(height: 12),
                    _buildExplanationCard(context, c, rule),
                    const SizedBox(height: 12),
                    _buildOperationCard(context, c, rule),
                    const SizedBox(height: 12),
                    _buildConditionsCard(context, c, rule),
                    if (rule.variables.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildVariablesCard(context, c, rule),
                    ],
                    const SizedBox(height: 12),
                    _buildDependenciesCard(context, c, rule),
                    const SizedBox(height: 12),
                    _buildValidationAndTestsCard(context, c, rule),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        if (widget.onEditRule != null)
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onEditRule!(rule);
                            },
                            icon: const Icon(Icons.edit_note_rounded),
                            label: const Text('Edit / Resolve Rule'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _openMarkdownEditor,
                          icon: const Icon(Icons.edit_document),
                          label: const Text('Edit in Markdown'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    final protected = !widget.controller.canOverrideRule(rule);
    return LokaraCard(
      type: LokaraCardType.blueprint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(label: Text(rule.id), backgroundColor: c.chipSelected),
              Chip(
                label: Text(rule.scope),
                backgroundColor: c.elevatedSurfaceEnd,
              ),
              Chip(
                label: Text('P${rule.priority}'),
                backgroundColor: c.elevatedSurfaceEnd,
              ),
              if (protected)
                Chip(
                  avatar: Icon(Icons.lock_outline, size: 14, color: c.warning),
                  label: const Text('PROTECTED'),
                  backgroundColor: c.warning.withValues(alpha: 0.14),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            rule.heading,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          Text(
            'Category: ${rule.category}  •  Type: ${rule.ruleType}  •  Policy: ${rule.overridePolicy}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            'Status: ${rule.status}  •  Version: ${rule.version}  •  Author: ${rule.author}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted),
          ),
          if (rule.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: rule.tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.chipBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '#$tag',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.accentLight),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExplanationCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Plain-Language Explanation',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          Text(
            rule.explanation,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildOperationCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Allowlisted Operation & Expression',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          Text(
            'op_id: ${rule.opId}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.sectionHeading),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.inputBackground,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.inputBorder),
            ),
            child: SelectableText(
              rule.expression,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: c.accentLight, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConditionsCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Structured Conditions (${rule.conditions.length})',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          if (rule.conditions.isEmpty)
            Text(
              'Unconditional rule — applies whenever its scope matches.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary),
            )
          else
            ...rule.conditions.map(
              (cond) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• ${cond.field} ${cond.op} ${cond.value}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textPrimary, fontFamily: 'monospace'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVariablesCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Typed Variables (${rule.variables.length})',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          ...rule.variables.map(
            (v) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${v.name}: ${v.valueType} (${v.unit}) = ${v.defaultValue}'
                '${v.minValue != null || v.maxValue != null ? " [${v.minValue ?? '-∞'} .. ${v.maxValue ?? '∞'}]" : ""}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDependenciesCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    final lookup = widget.controller.lookupRuleDependencies(rule.id);
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dependency Graph',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          _buildDepRow(
            context,
            c,
            'Direct dependencies',
            lookup.directDependencies,
          ),
          const SizedBox(height: 4),
          _buildDepRow(
            context,
            c,
            'Transitive dependencies',
            lookup.transitiveDependencies,
          ),
          const SizedBox(height: 4),
          _buildDepRow(
            context,
            c,
            'Reverse dependents',
            lookup.reverseDependents,
          ),
        ],
      ),
    );
  }

  Widget _buildDepRow(
    BuildContext context,
    LokaraColorTokens c,
    String label,
    List<String> ids,
  ) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$label:',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: c.textSecondary),
        ),
        if (ids.isEmpty)
          Text(
            'None',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textMuted),
          )
        else
          ...ids.map(
            (id) => ActionChip(
              label: Text(id),
              onPressed: () => _openLinkedRule(id),
            ),
          ),
      ],
    );
  }

  Widget _buildValidationAndTestsCard(
    BuildContext context,
    LokaraColorTokens c,
    LokaraWorldRuleItem rule,
  ) {
    final report = _evalReport ?? widget.controller.evaluateRuleTests(rule);
    final statusColor = report.allPassing ? c.success : c.error;
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Validation & Test Results',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: c.heading),
                ),
              ),
              TextButton.icon(
                onPressed: () => _rerunTests(rule),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Run Tests'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: statusColor),
            ),
            child: Text(
              report.summary,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600),
            ),
          ),
          if (report.schemaErrors.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...report.schemaErrors.map(
              (err) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• Schema Error: $err',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.error),
                ),
              ),
            ),
          ],
          if (report.testResults.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...report.testResults.map(
              (tc) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      tc.passed
                          ? Icons.check_circle_outline
                          : Icons.cancel_outlined,
                      size: 16,
                      color: tc.passed ? c.success : c.error,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${tc.name}: ${tc.message}',
                        style: Theme.of(context).textTheme.bodySmall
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
    );
  }
}
