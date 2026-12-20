import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_feedback.dart';
import 'markdown_editor_screen.dart';
import 'rule_detail_screen.dart';
import 'safe_execution_sheet.dart';
import 'testing_history_screen.dart';

class WorldLogicScreen extends StatefulWidget {
  const WorldLogicScreen({
    super.key,
    required this.controller,
    this.onOpenAgentsLogic,
  });

  final LokaraStudioController controller;
  final VoidCallback? onOpenAgentsLogic;

  @override
  State<WorldLogicScreen> createState() => _WorldLogicScreenState();
}

class _WorldLogicScreenState extends State<WorldLogicScreen> {
  String _search = '';
  String _selectedCategory = 'all';
  String _selectedScope = 'all';
  String _selectedRuleType = 'all';
  bool _showCategoryBrowser = false;

  Future<void> _openAddRuleDialog({LokaraWorldRuleItem? initialRule}) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AddWorldRuleDialog(
        controller: widget.controller,
        initialRule: initialRule,
      ),
    );
  }

  void _openRuleDetail(String ruleId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: widget.controller,
          builder: (ctx, _) => RuleDetailScreen(
            controller: widget.controller,
            ruleId: ruleId,
            onEditRule: (rule) => _openAddRuleDialog(initialRule: rule),
          ),
        ),
      ),
    );
  }

  void _openMarkdownEditorScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WorldLogicMarkdownEditorScreen(controller: widget.controller),
      ),
    );
  }

  void _openSafeExecutionScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SafeExecutionScreen(controller: widget.controller),
      ),
    );
  }

  void _openTestingHistoryScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            LogicTestingHistoryScreen(controller: widget.controller),
      ),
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
                  SegmentedButton<bool>(
                    segments: [
                      const ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.list_alt_rounded, size: 16),
                        label: Text('Rule List'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: const Icon(Icons.category_outlined, size: 16),
                        label: Text('Categories (${spec.categories.length})'),
                      ),
                    ],
                    selected: <bool>{_showCategoryBrowser},
                    onSelectionChanged: (selection) {
                      setState(() => _showCategoryBrowser = selection.first);
                    },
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
                        onPressed: () => _openAddRuleDialog(),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openMarkdownEditorScreen,
                        icon: const Icon(Icons.edit_document),
                        label: const Text('Open Markdown Editor'),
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
                        onPressed: _openSafeExecutionScreen,
                        icon: const Icon(Icons.shield_outlined),
                        label: const Text('Safe Execution (3.7)'),
                      ),
                      if (widget.onOpenAgentsLogic != null)
                        OutlinedButton.icon(
                          onPressed: widget.onOpenAgentsLogic,
                          icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                          label: const Text('Agents & Logic'),
                        ),
                      OutlinedButton.icon(
                        onPressed: _openTestingHistoryScreen,
                        icon: const Icon(Icons.history_edu_outlined),
                        label: const Text('Testing & History (3.8)'),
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
            if (_showCategoryBrowser)
              ...spec.categories.map((cat) {
                final catRules = widget.controller.rules
                    .where((r) => r.category == cat.key)
                    .toList();
                final scopes = catRules.map((r) => r.scope).toSet().toList();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat.key;
                        _showCategoryBrowser = false;
                      });
                    },
                    child: LokaraCard(
                      child: Row(
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            color: c.accentLight,
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${cat.label} (${cat.key})',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(color: c.heading),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  cat.description,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                                if (scopes.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Scopes: ${scopes.join(", ")}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: c.textMuted),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Chip(
                            label: Text('${catRules.length}'),
                            backgroundColor: c.chipSelected,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              })
            else if (filtered.isEmpty)
              LokaraCard(
                child: Column(
                  children: [
                    Icon(
                      Icons.filter_alt_off_outlined,
                      color: c.iconMuted,
                      size: 28,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No rules match your current filters.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _search = '';
                          _selectedCategory = 'all';
                          _selectedScope = 'all';
                          _selectedRuleType = 'all';
                        });
                      },
                      child: const Text('Clear Filters'),
                    ),
                  ],
                ),
              )
            else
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
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.accentLight,
                                fontFamily: 'monospace',
                              ),
                        ),
                        if (r.variables.isNotEmpty ||
                            r.dependencies.isNotEmpty ||
                            r.conditions.isNotEmpty ||
                            r.tests.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (r.conditions.isNotEmpty)
                                'cond: ${r.conditions.length}',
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
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 6,
                          children: [
                            TextButton.icon(
                              onPressed: () => _openRuleDetail(r.id),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                              ),
                              label: const Text('Rule Details'),
                            ),
                            TextButton.icon(
                              onPressed: () => _openDependenciesDialog(r.id),
                              icon: const Icon(
                                Icons.account_tree_outlined,
                                size: 16,
                              ),
                              label: const Text('Deps Graph'),
                            ),
                          ],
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
  const _AddWorldRuleDialog({required this.controller, this.initialRule});

  final LokaraStudioController controller;
  final LokaraWorldRuleItem? initialRule;

  @override
  State<_AddWorldRuleDialog> createState() => _AddWorldRuleDialogState();
}

class _AddWorldRuleDialogState extends State<_AddWorldRuleDialog> {
  late final TextEditingController _headingCtrl;
  late final TextEditingController _explanationCtrl;
  late final TextEditingController _exprCtrl;
  late final TextEditingController _priorityCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _depsCtrl;
  late final TextEditingController _condFieldCtrl;
  late final TextEditingController _condValueCtrl;

  late String _ruleId;
  late String _selectedCategory;
  late String _selectedRuleType;
  late String _selectedOp;
  late String _selectedScope;
  late String _selectedOverridePolicy;
  String _selectedCondOp = 'lte';
  late List<LokaraRuleCondition> _conditions;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialRule;
    _selectedCategory = initial?.category ?? 'physics';
    _ruleId =
        initial?.id ??
        widget.controller.generateUniqueRuleId(_selectedCategory);
    _headingCtrl = TextEditingController(
      text: initial?.heading ?? 'Custom Gravity Override',
    );
    _explanationCtrl = TextEditingController(
      text:
          initial?.explanation ??
          'User-authored declarative rule guiding world simulation.',
    );
    _exprCtrl = TextEditingController(text: initial?.expression ?? '0.0');
    _priorityCtrl = TextEditingController(
      text: (initial?.priority ?? 50).toString(),
    );
    _tagsCtrl = TextEditingController(
      text: (initial?.tags ?? const []).join(', '),
    );
    _depsCtrl = TextEditingController(
      text: (initial?.dependencies ?? const []).join(', '),
    );
    _condFieldCtrl = TextEditingController(text: 'terrain.slope_deg');
    _condValueCtrl = TextEditingController(text: '45.0');
    _selectedRuleType = initial?.ruleType ?? 'creative_override';
    _selectedOp = initial?.opId ?? 'physics.set_gravity_y';
    _selectedScope = initial?.scope ?? 'project';
    _selectedOverridePolicy = initial?.overridePolicy ?? 'allow_within_scope';
    _conditions = List<LokaraRuleCondition>.from(
      initial?.conditions ?? const <LokaraRuleCondition>[],
    );
  }

  @override
  void dispose() {
    _headingCtrl.dispose();
    _explanationCtrl.dispose();
    _exprCtrl.dispose();
    _priorityCtrl.dispose();
    _tagsCtrl.dispose();
    _depsCtrl.dispose();
    _condFieldCtrl.dispose();
    _condValueCtrl.dispose();
    super.dispose();
  }

  List<String> _parseCsv(String raw) =>
      raw.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  Object _parseConditionValue(String raw) {
    final trimmed = raw.trim();
    if (trimmed == 'true') return true;
    if (trimmed == 'false') return false;
    final asNum = double.tryParse(trimmed);
    if (asNum != null) return asNum;
    return trimmed;
  }

  void _addCondition() {
    final field = _condFieldCtrl.text.trim();
    final rawVal = _condValueCtrl.text.trim();
    if (field.isEmpty || rawVal.isEmpty) return;
    setState(() {
      _conditions.add(
        LokaraRuleCondition(
          field: field,
          op: _selectedCondOp,
          value: _parseConditionValue(rawVal),
        ),
      );
    });
  }

  LokaraWorldRuleItem _buildCandidate() {
    final priority = int.tryParse(_priorityCtrl.text.trim()) ?? 50;
    return LokaraWorldRuleItem(
      id: _ruleId,
      heading: _headingCtrl.text.trim(),
      category: _selectedCategory,
      ruleType: _selectedRuleType,
      scope: _selectedScope,
      priority: priority,
      overridePolicy: _selectedOverridePolicy,
      opId: _selectedOp,
      expression: _exprCtrl.text.trim(),
      explanation: _explanationCtrl.text.trim(),
      author: 'lokara_user',
      tags: _parseCsv(_tagsCtrl.text),
      dependencies: _parseCsv(_depsCtrl.text),
      conditions: List<LokaraRuleCondition>.from(_conditions),
      tests: widget.initialRule?.tests ?? const <LokaraRuleTestCase>[],
      variables:
          widget.initialRule?.variables ?? const <LokaraRuleVariableSpec>[],
    );
  }

  Future<void> _confirmActivate(
    LokaraWorldRuleItem candidate,
    LokaraRuleEvaluationReport evalReport,
  ) async {
    if (!evalReport.allPassing) return;
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Confirm Rule Activation?',
      message:
          'Activate ${candidate.id} (${candidate.heading}) at ${candidate.scope} scope?\n'
          'Validation: passed • Tests: ${evalReport.testsPassed}/${evalReport.testResults.length} passed.',
      confirmLabel: 'Confirm Activate',
    );
    if (!confirmed || !mounted) return;
    widget.controller.addRuleConfirmed(candidate);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Activated rule ${candidate.id}.')));
    Navigator.of(context).pop();
  }

  Future<void> _confirmKeepBoth(
    LokaraWorldRuleItem candidate,
    LokaraRuleEvaluationReport evalReport,
  ) async {
    final altId = widget.initialRule != null
        ? widget.controller.generateUniqueRuleId(candidate.category)
        : candidate.id;
    final conditionalRule = candidate.copyWith(
      id: altId,
      heading: '${candidate.heading} (Conditional)',
      explanation: '${candidate.explanation} [Approved conditional override]',
    );
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Keep Both Rules?',
      message:
          'Save ${conditionalRule.id} alongside the existing rule as a conditional variant.\n'
          'Tests: ${evalReport.testsPassed}/${evalReport.testResults.length} passed.',
      confirmLabel: 'Confirm Keep Both',
    );
    if (!confirmed || !mounted) return;
    widget.controller.addRuleConfirmed(conditionalRule);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Kept both rules (added ${conditionalRule.id}).')),
    );
    Navigator.of(context).pop();
  }

  Future<void> _confirmReplace(
    LokaraWorldRuleItem existing,
    LokaraWorldRuleItem candidate,
  ) async {
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Replace ${existing.id}?',
      message:
          'Replaces "${existing.heading}" (${existing.expression}) with "${candidate.heading}" (${candidate.expression}). '
          'A .bak recovery copy is saved automatically.',
      confirmLabel: 'Confirm Replace',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.replaceRuleConfirmed(existing.id, candidate);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Replaced ${existing.id} with updated definition.'
              : (widget.controller.lastBridgeError ??
                    'Replace blocked by rule policy.'),
        ),
      ),
    );
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _confirmMerge(
    LokaraWorldRuleItem existing,
    LokaraWorldRuleItem candidate,
  ) async {
    final confirmed = await LokaraConfirmDialog.show(
      context,
      title: 'Merge into ${existing.id}?',
      message:
          'Combines tags, dependencies, conditions, and explanations from ${candidate.id} into ${existing.id}, keeping the higher authority scope and incoming expression.',
      confirmLabel: 'Confirm Merge',
    );
    if (!confirmed || !mounted) return;
    final ok = widget.controller.mergeRulesConfirmed(existing.id, candidate);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Merged ${candidate.id} into ${existing.id}.'
              : (widget.controller.lastBridgeError ??
                    'Merge blocked by rule policy.'),
        ),
      ),
    );
    if (ok) Navigator.of(context).pop();
  }

  void _keepExisting() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Kept existing rule; incoming proposal discarded.'),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final spec = widget.controller.masterLogicSpec;
    final candidate = _buildCandidate();
    final evalReport = widget.controller.evaluateRuleTests(candidate);
    final analysis = widget.controller.analyzeRuleConflicts(candidate);
    final hasBlocking = analysis.hasBlockingContradiction;
    final hasAdvisory = analysis.hasAdvisoryCandidates;
    final primaryConflict = analysis.conflicts.isNotEmpty
        ? analysis.conflicts.first
        : null;
    final conflictingExisting = primaryConflict?.existingRuleId != null
        ? widget.controller.findRuleById(primaryConflict!.existingRuleId!)
        : null;
    final canMutateTarget =
        conflictingExisting != null &&
        widget.controller.canOverrideRule(conflictingExisting);

    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      title: Text(
        widget.initialRule == null
            ? 'Add World Logic Rule'
            : 'Edit / Resolve ${widget.initialRule!.id}',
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
              Row(
                children: [
                  Chip(
                    label: Text('ID: $_ruleId'),
                    backgroundColor: c.chipSelected,
                  ),
                  const SizedBox(width: 8),
                  if (widget.initialRule == null)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _ruleId = widget.controller.generateUniqueRuleId(
                            _selectedCategory,
                          );
                        });
                      },
                      icon: const Icon(Icons.autorenew_rounded, size: 16),
                      label: const Text('Regenerate ID'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _headingCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Heading *'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Logic For / Category *',
                ),
                items: spec.categories
                    .map(
                      (cat) => DropdownMenuItem(
                        value: cat.key,
                        child: Text('${cat.label} (${cat.key})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _selectedCategory = v;
                    if (widget.initialRule == null) {
                      _ruleId = widget.controller.generateUniqueRuleId(v);
                    }
                  });
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _explanationCtrl,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Plain-Language Explanation *',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: spec.allowlistedOps.contains(_selectedOp)
                    ? _selectedOp
                    : spec.allowlistedOps.first,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Allowlisted Engine Operation',
                ),
                items: spec.allowlistedOps
                    .map((op) => DropdownMenuItem(value: op, child: Text(op)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedOp = v);
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          spec.scopes.any((s) => s.key == _selectedScope)
                          ? _selectedScope
                          : 'project',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Rule Scope',
                      ),
                      items: spec.scopes
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.key,
                              child: Text(s.key),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedScope = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          spec.ruleTypes.any((t) => t.key == _selectedRuleType)
                          ? _selectedRuleType
                          : 'creative_override',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Rule Type'),
                      items: spec.ruleTypes
                          .map(
                            (t) => DropdownMenuItem(
                              value: t.key,
                              child: Text(t.key),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedRuleType = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _priorityCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Priority'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          spec.overridePolicies.contains(
                            _selectedOverridePolicy,
                          )
                          ? _selectedOverridePolicy
                          : spec.overridePolicies.first,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Override Policy',
                      ),
                      items: spec.overridePolicies
                          .map(
                            (p) => DropdownMenuItem(value: p, child: Text(p)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _selectedOverridePolicy = v);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _exprCtrl,
                onChanged: (_) => setState(() {}),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace', color: c.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Declarative Expression',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Structured Conditions (${_conditions.length})',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: c.heading),
              ),
              const SizedBox(height: 4),
              if (_conditions.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _conditions.asMap().entries.map((entry) {
                    return InputChip(
                      label: Text(entry.value.displayLabel),
                      onDeleted: () {
                        setState(() => _conditions.removeAt(entry.key));
                      },
                    );
                  }).toList(),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _condFieldCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Field',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedCondOp,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Op',
                        isDense: true,
                      ),
                      items:
                          const <String>['eq', 'neq', 'lt', 'lte', 'gt', 'gte']
                              .map(
                                (op) => DropdownMenuItem(
                                  value: op,
                                  child: Text(op),
                                ),
                              )
                              .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedCondOp = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _condValueCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Value',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add Condition',
                    onPressed: _addCondition,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tagsCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma-separated)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _depsCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Dependencies (IDs)',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (evalReport.allPassing ? c.success : c.error)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: evalReport.allPassing ? c.success : c.error,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Validation & Test Results',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      evalReport.summary,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: c.textPrimary),
                    ),
                    ...evalReport.schemaErrors.map(
                      (err) => Text(
                        '• Schema: $err',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.error),
                      ),
                    ),
                    if (evalReport.expressionError != null)
                      Text(
                        '• Expression: ${evalReport.expressionError}',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: c.error),
                      ),
                    ...evalReport.testResults.map(
                      (tc) => Text(
                        '${tc.passed ? "PASS" : "FAIL"} [${tc.name}]: ${tc.message}',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: tc.passed ? c.success : c.error),
                      ),
                    ),
                  ],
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
                    border: Border.all(
                      color: hasBlocking ? c.error : c.warning,
                    ),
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
                      if (conflictingExisting != null) ...[
                        const SizedBox(height: 8),
                        _ConflictComparisonCard(
                          existing: conflictingExisting,
                          incoming: candidate,
                        ),
                      ],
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
                      if (conflictingExisting != null && !canMutateTarget)
                        Text(
                          "Policy guard: '${conflictingExisting.id}' (${conflictingExisting.scope}, forbid) blocks direct Replace/Merge.",
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: c.error),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (analysis.conflicts.isNotEmpty) ...[
          OutlinedButton(
            onPressed: _keepExisting,
            child: const Text('Keep Existing'),
          ),
          if (conflictingExisting != null)
            OutlinedButton(
              onPressed: canMutateTarget && evalReport.allPassing
                  ? () => _confirmReplace(conflictingExisting, candidate)
                  : null,
              child: const Text('Replace'),
            ),
          if (conflictingExisting != null)
            OutlinedButton(
              onPressed: canMutateTarget && evalReport.allPassing
                  ? () => _confirmMerge(conflictingExisting, candidate)
                  : null,
              child: const Text('Merge'),
            ),
          OutlinedButton(
            onPressed: evalReport.allPassing
                ? () => _confirmKeepBoth(candidate, evalReport)
                : null,
            child: const Text('Keep Both'),
          ),
        ] else
          LokaraPrimaryButton(
            label: 'Activate Rule',
            onPressed: evalReport.allPassing
                ? () => _confirmActivate(candidate, evalReport)
                : null,
          ),
      ],
    );
  }
}

class _ConflictComparisonCard extends StatelessWidget {
  const _ConflictComparisonCard({
    required this.existing,
    required this.incoming,
  });

  final LokaraWorldRuleItem existing;
  final LokaraWorldRuleItem incoming;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.elevatedSurfaceEnd,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Existing (${existing.id})',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${existing.scope} • P${existing.priority} • ${existing.overridePolicy}\n'
                  'op: ${existing.opId}\n'
                  'expr: ${existing.expression}\n'
                  'cond: ${existing.conditions.isEmpty ? "none" : existing.conditions.map((x) => x.displayLabel).join("; ")}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.elevatedSurfaceEnd,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Incoming (${incoming.id})',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.accentLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${incoming.scope} • P${incoming.priority} • ${incoming.overridePolicy}\n'
                  'op: ${incoming.opId}\n'
                  'expr: ${incoming.expression}\n'
                  'cond: ${incoming.conditions.isEmpty ? "none" : incoming.conditions.map((x) => x.displayLabel).join("; ")}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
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
