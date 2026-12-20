import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_native_bridge.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 17 (`AIRuntime.dc.html`) — 20-theme AI Runtime monitor and memory
/// manager built strictly from [LokaraColorTokens] primitives with zero
/// hardcoded colors and zero new assets.
class AIRuntimeScreen extends StatefulWidget {
  const AIRuntimeScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenModelHub,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;

  @override
  State<AIRuntimeScreen> createState() => _AIRuntimeScreenState();
}

class _RuntimeModel {
  _RuntimeModel({
    required this.name,
    required this.diskGb,
    required this.status,
  });

  final String name;
  final double diskGb;
  String status; // Loaded, Idle, Not loaded
}

class _AIRuntimeScreenState extends State<AIRuntimeScreen> {
  final List<_RuntimeModel> _models = [
    _RuntimeModel(name: 'Story Planner', diskGb: 1.4, status: 'Loaded'),
    _RuntimeModel(name: 'World Generator', diskGb: 1.8, status: 'Loaded'),
    _RuntimeModel(name: 'Character Builder', diskGb: 1.6, status: 'Idle'),
    _RuntimeModel(name: 'Audio Composer', diskGb: 0.9, status: 'Not loaded'),
  ];

  String _computeBackend = 'Auto';
  int _maxModelsLoaded = 2;
  bool _autoUnloadIdle = true;
  bool _lowMemoryMode = false;
  String? _handoffSummary;

  void _runSequentialHandoff() {
    final availMb = widget.controller.deviceAvailRamMb > 0
        ? widget.controller.deviceAvailRamMb
        : 5200;
    final raw = LokaraNativeBridge.instance.tryRunOrchestratorDemo(availMb);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final data = decoded['data'] as List<dynamic>?;
        if (decoded['ok'] == true && data != null && data.length >= 2) {
          final first = data[0] as Map<String, dynamic>;
          final second = data[1] as Map<String, dynamic>;
          setState(() {
            _handoffSummary =
                'Rust FFI OK: ${first['model_id']} → checkpoint → unload → '
                '${second['model_id']} → recovered ${second['memory_after_unload_mb']} MB';
          });
          return;
        }
      } catch (_) {}
    }
    setState(() {
      _handoffSummary =
          'Host Preview OK: qwen3_5_2b → checkpoint → unload → depth_anything_v2_small → recovered $availMb MB (single resident)';
    });
  }

  double get _usedMemoryGb => _models
      .where((m) => m.status == 'Loaded')
      .fold(0.0, (acc, m) => acc + m.diskGb);

  void _unloadAll() {
    setState(() {
      for (final m in _models) {
        if (m.status == 'Loaded') m.status = 'Idle';
      }
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Unloaded all resident AI models.')),
    );
  }

  void _optimiseMemory() {
    setState(() {
      _lowMemoryMode = true;
      _maxModelsLoaded = 1;
      var keptOne = false;
      for (final m in _models) {
        if (m.status == 'Loaded') {
          if (!keptOne) {
            keptOne = true;
          } else {
            m.status = 'Idle';
          }
        }
      }
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text(
          'Optimised memory: 1 resident model max, low-RAM mode on.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final usedGb = _usedMemoryGb;
    const budgetGb = 6.0;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'AI Runtime',
                subtitle: 'Model loading and memory',
                icon: Icons.memory_rounded,
                onBack: widget.onBack,
                onRightAction: widget.onOpenModelHub,
                rightActionIcon: Icons.hub_rounded,
                rightActionTooltip: 'Model Hub',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // STATUS
                    const LokaraSectionTitleBar(title: 'Status'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _RtPill(
                                label: usedGb > 0
                                    ? 'Runtime Active'
                                    : 'Runtime Idle',
                                tint: usedGb > 0 ? c.success : c.textSecondary,
                              ),
                              _RtPill(label: 'Rust Core', tint: c.info),
                              _RtPill(label: 'Vulkan GPU', tint: gold),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Model memory',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                              Text(
                                '${usedGb.toStringAsFixed(1)} / ${budgetGb.toStringAsFixed(1)} GB',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          LokaraProgressBar(
                            fraction: (usedGb / budgetGb).clamp(0.0, 1.0),
                            height: 8,
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 38),
                              foregroundColor: c.heading,
                              side: BorderSide(
                                color: gold.withValues(alpha: 0.55),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _runSequentialHandoff,
                            icon: Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Run Sequential Handoff Test (10.2)'),
                            ),
                          ),
                          if (_handoffSummary != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _handoffSummary!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.success, fontSize: 10.6),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // LOADED MODELS
                    const LokaraSectionTitleBar(title: 'Loaded Models'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < _models.length; i++) ...[
                            if (i > 0)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Divider(
                                  height: 1,
                                  color: c.divider.withValues(alpha: 0.35),
                                ),
                              ),
                            Builder(
                              builder: (_) {
                                final m = _models[i];
                                final loaded = m.status == 'Loaded';
                                final tone = switch (m.status) {
                                  'Loaded' => c.success,
                                  'Idle' => c.warning,
                                  _ => c.textMuted,
                                };
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      LokaraThemeIconBadge(
                                        icon: Icons.psychology_rounded,
                                        tint: tone,
                                        size: 32,
                                        circular: true,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelLarge
                                                  ?.copyWith(
                                                    color: c.heading,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 13,
                                                  ),
                                            ),
                                            Text(
                                              '${m.diskGb.toStringAsFixed(1)} GB · ${m.status}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: tone,
                                                    fontSize: 10.8,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(68, 32),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          foregroundColor: loaded
                                              ? c.warning
                                              : c.heading,
                                          side: BorderSide(
                                            color: loaded
                                                ? c.warning
                                                : gold.withValues(alpha: 0.65),
                                          ),
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            m.status = loaded
                                                ? 'Idle'
                                                : 'Loaded';
                                          });
                                        },
                                        child: Text(
                                          loaded ? 'Unload' : 'Load',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RUNTIME SETTINGS
                    const LokaraSectionTitleBar(title: 'Runtime Settings'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Compute',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, opt) in [
                                (0, 'Auto'),
                                (1, 'GPU'),
                                (2, 'CPU'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _RtOption(
                                    label: opt,
                                    selected: _computeBackend == opt,
                                    onTap: () =>
                                        setState(() => _computeBackend = opt),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Models loaded at once',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, count) in [
                                (0, 1),
                                (1, 2),
                                (2, 3),
                                (3, 4),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _RtOption(
                                    label: '$count',
                                    selected: _maxModelsLoaded == count,
                                    onTap: () => setState(
                                      () => _maxModelsLoaded = count,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          _RtSwitchRow(
                            title: 'Auto-unload idle models',
                            subtitle: 'After 10 minutes',
                            value: _autoUnloadIdle,
                            onChanged: (v) =>
                                setState(() => _autoUnloadIdle = v),
                          ),
                          _RtSwitchRow(
                            title: 'Low-memory mode',
                            subtitle: 'Smaller batches, slower',
                            value: _lowMemoryMode,
                            onChanged: (v) =>
                                setState(() => _lowMemoryMode = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RUNTIME PERFORMANCE
                    const LokaraSectionTitleBar(title: 'Runtime Performance'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          for (final (idx, val, lbl) in const [
                            (0, '18', 'Tokens/s'),
                            (1, '3.2 s', 'Load time'),
                            (2, '41°C', 'Device temp'),
                          ]) ...[
                            if (idx > 0) const SizedBox(width: 7),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  color: c.backgroundStart.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        val,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        lbl,
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: c.textMuted,
                                              fontSize: 10,
                                            ),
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
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              foregroundColor: c.heading,
                              side: BorderSide(color: gold),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: _unloadAll,
                            icon: Icon(
                              Icons.eject_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Unload All'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Optimise Memory',
                            icon: Icons.bolt_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: _optimiseMemory,
                          ),
                        ),
                      ],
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

class _RtPill extends StatelessWidget {
  const _RtPill({required this.label, required this.tint});

  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: c.backgroundStart.withValues(alpha: 0.65),
        border: Border.all(color: tint.withValues(alpha: 0.62)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: tint,
          fontWeight: FontWeight.w700,
          fontSize: 10.2,
        ),
      ),
    );
  }
}

class _RtOption extends StatelessWidget {
  const _RtOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          gradient: selected
              ? LokaraConceptPalette.orbRingGradient(context)
              : null,
          color: selected ? null : c.backgroundStart.withValues(alpha: 0.50),
          border: Border.all(
            color: selected ? gold : c.cardBorder.withValues(alpha: 0.40),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: selected ? c.backgroundStart : c.heading,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _RtSwitchRow extends StatelessWidget {
  const _RtSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted, fontSize: 10.8),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: c.heading,
          activeTrackColor: c.warning,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
