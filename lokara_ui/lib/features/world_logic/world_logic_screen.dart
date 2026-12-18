import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';

class WorldLogicScreen extends StatefulWidget {
  const WorldLogicScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<WorldLogicScreen> createState() => _WorldLogicScreenState();
}

class _WorldLogicScreenState extends State<WorldLogicScreen> {
  String _search = '';
  String _selectedCategory = 'all';
  String _selectedScope = 'all';
  String _selectedRuleType = 'all';

  Future<void> _openAddRuleDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AddWorldRuleDialog(controller: widget.controller),
    );
  }

  Future<void> _openMarkdownValidatorDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MarkdownValidatorDialog(controller: widget.controller),
    );
  }

  Future<void> _openTaskRetrievalDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _TaskRetrievalDialog(controller: widget.controller),
    );
  }

  Future<void> _openDependenciesDialog(String ruleId) async {
    final lookup = widget.controller.lookupRuleDependencies(ruleId);
    final c = LokaraColors.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.elevatedSurfaceMiddle,
        title: Text(
          'Dependency Graph: ${lookup.ruleId}',
          textAlign: TextAlign.center,
          style: Theme.of(ctx).textTheme.titleMedium
              ?.copyWith(color: c.heading),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Direct dependencies: ${lookup.directDependencies.isEmpty ? "None" : lookup.directDependencies.join(", ")}',
              style: Theme.of(ctx).textTheme.bodySmall
                  ?.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              'Transitive dependencies: ${lookup.transitiveDependencies.isEmpty ? "None" : lookup.transitiveDependencies.join(" -> ")}',
              style: Theme.of(ctx).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 8),
            Text(
              'Reverse dependents (rules relying on ${lookup.ruleId}): ${lookup.reverseDependents.isEmpty ? "None" : lookup.reverseDependents.join(", ")}',
              style: Theme.of(ctx).textTheme.bodySmall
                  ?.copyWith(color: c.accentLight),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRestoreDefault() async {
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Restore Default Seed Rules?',
      message:
          'This replaces WORLD_LOGIC_ACTIVE.md with the read-only curated master seed. Your current customized rules are saved to ${widget.controller.logicStorageStatus.recoveryFileName} before resetting.',
      confirmLabel: 'Restore Seed',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.restoreDefaultWorldLogic();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? widget.controller.logicStorageStatus.statusSummary
              : (widget.controller.lastBridgeError ??
                    'Restore default failed.'),
        ),
      ),
    );
  }

  Future<void> _confirmRollbackRecovery() async {
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Restore Recovery Copy (.bak)?',
      message:
          'Replaces WORLD_LOGIC_ACTIVE.md with your validated pre-edit recovery copy from ${widget.controller.logicStorageStatus.recoveryFileName}.',
      confirmLabel: 'Restore Recovery',
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.rollbackWorldLogicRecovery();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? widget.controller.logicStorageStatus.statusSummary
              : (widget.controller.lastBridgeError ??
                    'No recovery snapshot available.'),
        ),
      ),
    );
  }

  Future<void> _openMasterSpecSheet() async {
    final spec = widget.controller.masterLogicSpec;
    final c = LokaraColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceStart,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'WORLD_LOGIC_MASTER Spec v${spec.schemaVersion}',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(color: c.heading),
                ),
                const SizedBox(height: 6),
                Text(
                  spec.introduction,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 14),
                _SpecDetailCard(
                  title: 'Rule ID & Metadata Block Contract',
                  body:
                      '${spec.ruleIdConvention}\n\n${spec.metadataBlockSyntax}',
                ),
                const SizedBox(height: 10),
                _SpecDetailCard(
                  title: 'Priority & Override Hierarchy',
                  body:
                      '${spec.priorityOverrideRule}\nAllowed policies: ${spec.overridePolicies.join(", ")}',
                ),
                const SizedBox(height: 10),
                _SpecDetailCard(
                  title: 'Formula Syntax & Physical Units',
                  body:
                      '${spec.formulaUnitSyntax}\nUnits: ${spec.allowedUnits.join(", ")}',
                ),
                const SizedBox(height: 10),
                _SpecEntryListCard(
                  title: '10-Category Taxonomy (${spec.categories.length})',
                  entries: spec.categories,
                ),
                const SizedBox(height: 10),
                _SpecEntryListCard(
                  title: '4 Rule Types (${spec.ruleTypes.length})',
                  entries: spec.ruleTypes,
                ),
                const SizedBox(height: 10),
                _SpecEntryListCard(
                  title: '6-Tier Scope Hierarchy (${spec.scopes.length})',
                  entries: spec.scopes,
                ),
                const SizedBox(height: 10),
                _SpecDetailCard(
                  title:
                      'Allowlisted Engine Operations (${spec.allowlistedOps.length})',
                  body: spec.allowlistedOps.join(' • '),
                ),
                const SizedBox(height: 10),
                _SpecDetailCard(
                  title: 'Honest Limitations',
                  body: spec.limitations.map((e) => '• $e').join('\n'),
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
    final spec = widget.controller.masterLogicSpec;
    final idxStatus = widget.controller.registryIndexStatus;
    final filtered = widget.controller.rules.where((r) {
      if (_selectedCategory != 'all' && r.category != _selectedCategory) {
        return false;
      }
      if (_selectedScope != 'all' && r.scope != _selectedScope) {
        return false;
      }
      if (_selectedRuleType != 'all' && r.ruleType != _selectedRuleType) {
        return false;
      }
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return r.id.toLowerCase().contains(q) ||
          r.heading.toLowerCase().contains(q) ||
          r.category.toLowerCase().contains(q) ||
          r.opId.toLowerCase().contains(q) ||
          r.tags.any((t) => t.toLowerCase().contains(q));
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
                  LokaraSectionHeader(
                    title: 'WORLD_LOGIC_MASTER.md',
                    subtitle:
                        'Schema v${spec.schemaVersion} • ${widget.controller.rules.length} curated rules • ${spec.categories.length} categories',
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
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              'all (${widget.controller.rules.length})',
                            ),
                            selected: _selectedCategory == 'all',
                            selectedColor: c.chipSelected,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = 'all'),
                          ),
                        ),
                        ...spec.categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat.key),
                              selected: _selectedCategory == cat.key,
                              selectedColor: c.chipSelected,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = cat.key),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedScope,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Scope Filter',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('all scopes'),
                            ),
                            ...spec.scopes.map(
                              (s) => DropdownMenuItem(
                                value: s.key,
                                child: Text(s.key),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedScope = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedRuleType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Rule-Type Filter',
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('all types'),
                            ),
                            ...spec.ruleTypes.map(
                              (t) => DropdownMenuItem(
                                value: t.key,
                                child: Text(t.key),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _selectedRuleType = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      LokaraPrimaryButton(
                        label: 'Add & Validate Rule',
                        icon: Icons.rule_rounded,
                        onPressed: _openAddRuleDialog,
                      ),
                      OutlinedButton.icon(
                        onPressed: _openMasterSpecSheet,
                        icon: const Icon(Icons.menu_book_rounded),
                        label: const Text('Inspect 3.1 Spec & Taxonomies'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openMarkdownValidatorDialog,
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('Validate & Edit Markdown'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openTaskRetrievalDialog,
                        icon: const Icon(Icons.hub_outlined),
                        label: const Text('Task Retrieval (3.4)'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          final nextIdx = widget.controller
                              .rebuildWorldLogicIndex(reason: 'user_rebuild');
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Rebuilt disposable index gen ${nextIdx.indexGeneration} (${nextIdx.ruleCount} rules, ${nextIdx.keywordCount} keywords).',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          'Rebuild Index (gen ${idxStatus.indexGeneration})',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _ActiveCopyStatusCard(
              status: widget.controller.logicStorageStatus,
              onRestoreDefault: _confirmRestoreDefault,
              onRollbackRecovery: _confirmRollbackRecovery,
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
                            '${r.scope} • P${r.priority}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.sectionHeading),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${r.category} • ${r.ruleType} • policy: ${r.overridePolicy}',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.textMuted),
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
                      if (r.variables.isNotEmpty ||
                          r.dependencies.isNotEmpty ||
                          r.tests.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (r.variables.isNotEmpty)
                              'vars: ${r.variables.map((v) => "${v.name} (${v.unit})").join(", ")}',
                            if (r.dependencies.isNotEmpty)
                              'deps: ${r.dependencies.join(", ")}',
                            if (r.tests.isNotEmpty)
                              'tests: ${r.tests.length} declared',
                          ].join('  •  '),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textSecondary),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () => _openDependenciesDialog(r.id),
                          icon: const Icon(
                            Icons.account_tree_outlined,
                            size: 16,
                          ),
                          label: const Text('Deps Graph'),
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

class _SpecDetailCard extends StatelessWidget {
  const _SpecDetailCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SpecEntryListCard extends StatelessWidget {
  const _SpecEntryListCard({required this.title, required this.entries});

  final String title;
  final List<LokaraLogicSpecEntry> entries;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 6),
          ...entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${e.key} (${e.label}): ${e.description}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddWorldRuleDialog extends StatefulWidget {
  const _AddWorldRuleDialog({required this.controller});

  final LokaraStudioController controller;

  @override
  State<_AddWorldRuleDialog> createState() => _AddWorldRuleDialogState();
}

class _AddWorldRuleDialogState extends State<_AddWorldRuleDialog> {
  late final TextEditingController _headingCtrl;
  late final TextEditingController _exprCtrl;
  String _selectedOp = 'physics.set_gravity_y';
  String _selectedScope = 'project';

  @override
  void initState() {
    super.initState();
    _headingCtrl = TextEditingController(text: 'Custom Gravity Override');
    _exprCtrl = TextEditingController(text: '0.0');
  }

  @override
  void dispose() {
    _headingCtrl.dispose();
    _exprCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final seq = (widget.controller.rules.length + 1).toString().padLeft(3, '0');
    final candidate = LokaraWorldRuleItem(
      id: 'USER-$seq',
      heading: _headingCtrl.text.trim().isEmpty
          ? 'Custom Rule'
          : _headingCtrl.text.trim(),
      category: 'physics',
      ruleType: 'creative_override',
      scope: _selectedScope,
      opId: _selectedOp,
      expression: _exprCtrl.text.trim(),
      explanation: 'User-authored declarative rule.',
    );
    final analysis = widget.controller.analyzeRuleConflicts(candidate);
    final hasBlocking = analysis.hasBlockingContradiction;
    final hasAdvisory = analysis.hasAdvisoryCandidates;

    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      title: Text(
        'Add World Logic Rule',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: c.heading),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _headingCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Heading'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedOp,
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
                if (v != null) setState(() => _selectedOp = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedScope,
              decoration: const InputDecoration(labelText: 'Rule Scope'),
              items: const [
                DropdownMenuItem(value: 'project', child: Text('project')),
                DropdownMenuItem(value: 'scene', child: Text('scene')),
                DropdownMenuItem(value: 'object', child: Text('object')),
                DropdownMenuItem(
                  value: 'temporary_preview',
                  child: Text('temporary_preview'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedScope = v);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _exprCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Declarative Expression',
              ),
            ),
            if (analysis.conflicts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (hasBlocking ? c.error : c.warning).withValues(
                    alpha: 0.14,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: hasBlocking ? c.error : c.warning),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      analysis.summary,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...analysis.conflicts.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${item.kind}: ${item.explanation}${item.scopeRelation.isNotEmpty ? " [${item.scopeRelation}]" : ""}',
                          textAlign: TextAlign.start,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ),
                    if (!hasBlocking && hasAdvisory)
                      Text(
                        'Advisory similarity alone is never treated as proof of contradiction.',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.accentLight),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (!hasBlocking)
          LokaraPrimaryButton(
            label: 'Activate Rule',
            onPressed: () {
              widget.controller.addRuleConfirmed(candidate);
              Navigator.of(context).pop();
            },
          )
        else
          OutlinedButton(
            onPressed: () {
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
              Navigator.of(context).pop();
            },
            child: const Text('Keep Both (Conditional)'),
          ),
      ],
    );
  }
}

class _ActiveCopyStatusCard extends StatelessWidget {
  const _ActiveCopyStatusCard({
    required this.status,
    required this.onRestoreDefault,
    required this.onRollbackRecovery,
  });

  final LokaraLogicStorageStatus status;
  final VoidCallback onRestoreDefault;
  final VoidCallback onRollbackRecovery;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final shaPrefix = status.activeSha256.length >= 12
        ? '${status.activeSha256.substring(0, 12)}...'
        : 'host-seed';
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, color: c.accentLight, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Writable Active Copy: ${status.activeFileName}',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: c.heading),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status.customizedFromSeed
                      ? c.warning.withValues(alpha: 0.16)
                      : c.success.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  status.customizedFromSeed ? 'CUSTOMIZED' : 'CLEAN SEED',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: status.customizedFromSeed ? c.warning : c.success,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            status.statusSummary,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            'Recovery (.bak): ${status.recoveryCopyExists ? "Ready" : "None yet"}  •  Active SHA: $shaPrefix  •  Seed untouched',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onRestoreDefault,
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: const Text('Restore Default Seed'),
              ),
              if (status.recoveryCopyExists)
                OutlinedButton.icon(
                  onPressed: onRollbackRecovery,
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: const Text('Restore Recovery (.bak)'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MarkdownValidatorDialog extends StatefulWidget {
  const _MarkdownValidatorDialog({required this.controller});

  final LokaraStudioController controller;

  @override
  State<_MarkdownValidatorDialog> createState() =>
      _MarkdownValidatorDialogState();
}

class _MarkdownValidatorDialogState extends State<_MarkdownValidatorDialog> {
  late final TextEditingController _mdCtrl;
  LokaraLogicValidationReport? _report;
  String? _commitMessage;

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

  void _runValidation() {
    setState(() {
      _commitMessage = null;
      _report = widget.controller.validateWorldLogicMarkdown(_mdCtrl.text);
    });
  }

  void _commitChanges() {
    final report = widget.controller.validateWorldLogicMarkdown(_mdCtrl.text);
    setState(() => _report = report);
    if (!report.valid) {
      setState(() {
        _commitMessage = 'Commit rejected: fix validation issues first; active file untouched.';
      });
      return;
    }
    final ok = widget.controller.commitActiveWorldLogicMarkdown(_mdCtrl.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.controller.logicStorageStatus.statusSummary),
        ),
      );
    } else {
      setState(() {
        _commitMessage =
            widget.controller.lastBridgeError ??
            'Commit rejected; active file preserved.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final report = _report;
    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      title: Text(
        'Schema & Parser Validator (Phase 3.3)',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: c.heading),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _mdCtrl,
                maxLines: 9,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace', color: c.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Active WORLD_LOGIC_ACTIVE.md Source',
                  alignLabelWithHint: true,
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
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (report.issues.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        ...report.issues
                            .take(5)
                            .map(
                              (issue) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  'Line ${issue.line}${issue.ruleId != null ? " [${issue.ruleId}]" : ""} (${issue.field}): ${issue.message}',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              if (_commitMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _commitMessage!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        OutlinedButton(
          onPressed: _runValidation,
          child: const Text('Validate Schema'),
        ),
        LokaraPrimaryButton(
          label: 'Commit Validated File',
          onPressed: _commitChanges,
        ),
      ],
    );
  }
}

class _TaskRetrievalDialog extends StatefulWidget {
  const _TaskRetrievalDialog({required this.controller});

  final LokaraStudioController controller;

  @override
  State<_TaskRetrievalDialog> createState() => _TaskRetrievalDialogState();
}

class _TaskRetrievalDialogState extends State<_TaskRetrievalDialog> {
  late final TextEditingController _taskCtrl;
  late LokaraRuleRetrievalResult _result;

  @override
  void initState() {
    super.initState();
    _taskCtrl = TextEditingController(
      text: 'waterfall mist spray and downhill river flow',
    );
    _result = widget.controller.queryRelevantRulesForTask(
      _taskCtrl.text,
      maxRules: 4,
    );
  }

  @override
  void dispose() {
    _taskCtrl.dispose();
    super.dispose();
  }

  void _runQuery() {
    setState(() {
      _result = widget.controller.queryRelevantRulesForTask(
        _taskCtrl.text,
        maxRules: 4,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      title: Text(
        'Bounded Agent Task Retrieval (Phase 3.4)',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: c.heading),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _taskCtrl,
                decoration: const InputDecoration(
                  labelText: 'Agent Task Brief / Keywords',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Index Gen ${_result.indexGeneration} • ${_result.totalIndexedRules} rules • ${_result.uniqueKeywordCount} keywords • Matched ${_result.matchedRules.length} (cap 4)',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c.textSecondary),
              ),
              if (_result.includedDependencyIds.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Auto-included dependencies: ${_result.includedDependencyIds.join(", ")}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.accentLight),
                ),
              ],
              const SizedBox(height: 8),
              ..._result.matchedRules.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: LokaraCard(
                    child: Text(
                      '${r.id} (${r.category} • ${r.scope}): ${r.heading}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textPrimary),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _result.disposableIndexNote,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c.textMuted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        LokaraPrimaryButton(
          label: 'Retrieve Relevant Rules',
          onPressed: _runQuery,
        ),
      ],
    );
  }
}
