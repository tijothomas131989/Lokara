import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

/// Phase 3.7 Safe Execution Model inspector & interactive sandbox screen
/// surfacing evaluation limits, prohibited capabilities, unit conversions,
/// config-vs-algorithm classification, and all 11 reviewed Rust bindings.
class SafeExecutionScreen extends StatefulWidget {
  const SafeExecutionScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<SafeExecutionScreen> createState() => _SafeExecutionScreenState();
}

class _SafeExecutionScreenState extends State<SafeExecutionScreen> {
  late final TextEditingController _opCtrl;
  late final TextEditingController _exprCtrl;
  late final TextEditingController _explCtrl;
  late final LokaraSafeExecutionSpec _spec;
  LokaraSafeExecutionResult? _lastResult;

  @override
  void initState() {
    super.initState();
    _spec = widget.controller.getSafeExecutionSpec();
    _opCtrl = TextEditingController(text: 'physics.set_gravity_y');
    _exprCtrl = TextEditingController(text: '-9.80665');
    _explCtrl = TextEditingController(
      text: 'Apply terrestrial gravity along -Y.',
    );
    _lastResult = widget.controller.executeSafeRuleOp(
      opId: _opCtrl.text.trim(),
      expr: _exprCtrl.text.trim(),
      explanation: _explCtrl.text.trim(),
    );
  }

  @override
  void dispose() {
    _opCtrl.dispose();
    _exprCtrl.dispose();
    _explCtrl.dispose();
    super.dispose();
  }

  void _runSandbox() {
    setState(() {
      _lastResult = widget.controller.executeSafeRuleOp(
        opId: _opCtrl.text.trim(),
        expr: _exprCtrl.text.trim(),
        explanation: _explCtrl.text.trim(),
      );
    });
  }

  void _fillDemoBlocked() {
    _opCtrl.text = 'physics.set_gravity_y';
    _exprCtrl.text = 'system("rm -rf /")';
    _explCtrl.text = 'Attempt forbidden shell call.';
    _runSandbox();
  }

  void _fillDemoAlgorithm() {
    _opCtrl.text = 'custom.raytrace_solver';
    _exprCtrl.text = 'for x in 0..100 { raytrace }';
    _explCtrl.text = 'Request new custom fluid_cfd raytrace shader plugin.';
    _runSandbox();
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final lim = _spec.limits;
    final res = _lastResult;

    return Scaffold(
      backgroundColor: c.backgroundStart,
      appBar: AppBar(
        backgroundColor: c.elevatedSurfaceStart,
        foregroundColor: c.heading,
        title: const Text('Safe Execution Model (3.7)'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
          child: ListView(
            padding: EdgeInsets.all(metrics.horizontalPadding),
            children: [
              LokaraCard(
                type: LokaraCardType.blueprint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sandbox Limits & Security Boundary',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'AST depth <= ${lim.maxAstDepth}  •  nodes <= ${lim.maxAstNodes}  •  steps <= ${lim.maxSteps}\n'
                      'expr <= ${lim.maxExprBytes} bytes  •  vars <= ${lim.maxVars}  •  timeout <= ${lim.maxDurationUs} us',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textPrimary,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Prohibited Capabilities:',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ..._spec.forbiddenCapabilities.map(
                      (cap) => Text(
                        '• $cap',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Unit Conversions: ${_spec.supportedUnitConversions.join("  •  ")}',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: c.accentLight),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LokaraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Interactive Sandbox Evaluator',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _opCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Operation ID',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _exprCtrl,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        color: c.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Expression',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _explCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Rule Description',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _runSandbox,
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text('Execute in Sandbox'),
                        ),
                        OutlinedButton(
                          onPressed: _fillDemoBlocked,
                          child: const Text('Test Shell Block'),
                        ),
                        OutlinedButton(
                          onPressed: _fillDemoAlgorithm,
                          child: const Text('Test Algorithm Request'),
                        ),
                      ],
                    ),
                    if (res != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (res.allowed ? c.success : c.error).withValues(
                            alpha: 0.14,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: res.allowed ? c.success : c.error,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${res.allowed ? "ALLOWED" : "BLOCKED"} • ${res.classificationKind}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              res.summary,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textSecondary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              res.classificationGuidance,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: c.textMuted),
                            ),
                            if (res.rustBinding != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Binding: ${res.rustBinding}  •  steps=${res.stepsUsed}  •  ${res.elapsedUs} us',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.accentLight,
                                      fontFamily: 'monospace',
                                    ),
                              ),
                            ],
                            if (res.unitConversionsApplied.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Converted: ${res.unitConversionsApplied.join(", ")}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: c.accentLight),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Allowlisted Operations & Reviewed Rust Bindings (${_spec.operations.length})',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: c.heading),
              ),
              const SizedBox(height: 8),
              ..._spec.operations.map(
                (op) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LokaraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                op.opId,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontFamily: 'monospace',
                                    ),
                              ),
                            ),
                            Chip(
                              label: Text(
                                '${op.outputType} (${op.outputUnit})',
                              ),
                              backgroundColor: c.chipSelected,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          op.description,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textSecondary),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${op.rustBinding}\n${op.unitConversionNote}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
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
      ),
    );
  }
}
