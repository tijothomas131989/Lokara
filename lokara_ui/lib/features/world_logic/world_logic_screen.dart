import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

class WorldLogicScreen extends StatefulWidget {
  const WorldLogicScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<WorldLogicScreen> createState() => _WorldLogicScreenState();
}

class _WorldLogicScreenState extends State<WorldLogicScreen> {
  String _search = '';

  Future<void> _openAddRuleDialog() async {
    final headingCtrl = TextEditingController(text: 'Custom Gravity Override');
    final exprCtrl = TextEditingController(text: '0.0');
    String selectedOp = 'physics.set_gravity_y';
    String selectedScope = 'project';

    final c = LokaraColors.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final candidate = LokaraWorldRuleItem(
              id: 'USER-${widget.controller.rules.length + 1}',
              heading: headingCtrl.text.trim().isEmpty
                  ? 'Custom Rule'
                  : headingCtrl.text.trim(),
              category: 'physics',
              ruleType: 'creative_override',
              scope: selectedScope,
              opId: selectedOp,
              expression: exprCtrl.text.trim(),
              explanation: 'User-authored declarative rule.',
            );
            final conflict = widget.controller.detectRuleConflict(candidate);

            return AlertDialog(
              backgroundColor: c.elevatedSurfaceMiddle,
              title: Text(
                'Add World Logic Rule',
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge
                    ?.copyWith(color: c.heading),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: headingCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(labelText: 'Heading'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: selectedOp,
                      decoration: const InputDecoration(
                        labelText: 'Allowlisted Engine Operation',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'physics.set_gravity_y',
                          child: Text('physics.set_gravity_y'),
                        ),
                        DropdownMenuItem(
                          value: 'scatter.allow_vegetation',
                          child: Text('scatter.allow_vegetation'),
                        ),
                        DropdownMenuItem(
                          value: 'camera.enforce_clearance',
                          child: Text('camera.enforce_clearance'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedOp = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: selectedScope,
                      decoration: const InputDecoration(
                        labelText: 'Rule Scope',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'project',
                          child: Text('project'),
                        ),
                        DropdownMenuItem(value: 'scene', child: Text('scene')),
                        DropdownMenuItem(
                          value: 'temporary_preview',
                          child: Text('temporary_preview'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedScope = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: exprCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Declarative Expression',
                      ),
                    ),
                    if (conflict != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.error.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.error),
                        ),
                        child: Text(
                          conflict,
                          textAlign: TextAlign.start,
                          style: Theme.of(ctx).textTheme.bodySmall
                              ?.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                if (conflict == null)
                  LokaraPrimaryButton(
                    label: 'Activate Rule',
                    onPressed: () {
                      widget.controller.addRuleConfirmed(candidate);
                      Navigator.of(ctx).pop();
                    },
                  )
                else
                  OutlinedButton(
                    onPressed: () {
                      // Explicit user decision to keep both with distinct condition note
                      widget.controller.addRuleConfirmed(
                        LokaraWorldRuleItem(
                          id: candidate.id,
                          heading: '${candidate.heading} (Conditional)',
                          category: candidate.category,
                          ruleType: candidate.ruleType,
                          scope: candidate.scope,
                          opId: candidate.opId,
                          expression: candidate.expression,
                          explanation:
                              '${candidate.explanation} [Approved conditional override]',
                        ),
                      );
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Keep Both (Conditional)'),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final filtered = widget.controller.rules.where((r) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return r.id.toLowerCase().contains(q) ||
          r.heading.toLowerCase().contains(q) ||
          r.category.toLowerCase().contains(q);
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'WORLD_LOGIC_MASTER.md',
                    subtitle: 'Declarative AST sandbox • Zero arbitrary code execution • Conflict-checked',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    textAlign: TextAlign.start,
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: c.iconMuted,
                      ),
                      hintText: 'Filter rules by ID, category, or heading...',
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
                  const SizedBox(height: 12),
                  LokaraPrimaryButton(
                    label: 'Add & Validate Rule',
                    icon: Icons.rule_rounded,
                    onPressed: _openAddRuleDialog,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...filtered.map(
              (r) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LokaraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Chip(
                            label: Text(r.id),
                            backgroundColor: c.chipSelected,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              r.heading,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(color: c.heading),
                            ),
                          ),
                          Text(
                            r.scope,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.sectionHeading),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.explanation,
                        textAlign: TextAlign.start,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'op: ${r.opId}  |  expr: ${r.expression}',
                        textAlign: TextAlign.start,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.accentLight,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
