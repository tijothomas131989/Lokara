import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 18 (`AgentsLogic.dc.html`) — 20-theme Agents and World Logic overview
/// built strictly from [LokaraColorTokens] primitives with zero hardcoded colors.
class AgentsLogicScreen extends StatefulWidget {
  const AgentsLogicScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenWorldLogic,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenWorldLogic;

  @override
  State<AgentsLogicScreen> createState() => _AgentsLogicScreenState();
}

class _AgentsLogicScreenState extends State<AgentsLogicScreen> {
  final Set<String> _resolvedConflicts = {};

  static const _agents = <(String, String, String, IconData)>[
    (
      'Story Planner',
      'Story beats and scenes',
      'Active',
      Icons.menu_book_rounded,
    ),
    ('World Builder', 'Terrain and objects', 'Active', Icons.public_rounded),
    (
      'Character Builder',
      'Looks and rigs',
      'Idle',
      Icons.accessibility_new_rounded,
    ),
    ('Camera Director', 'Shots and paths', 'Idle', Icons.videocam_outlined),
    ('Logic Agent', 'Checks world rules', 'Active', Icons.rule_rounded),
    ('Validator', 'Checks the final plan', 'Idle', Icons.verified_outlined),
  ];

  static const _ruleCategories = <(String, String, IconData)>[
    ('Physics', '24 rules', Icons.science_outlined),
    ('Water and Weather', '18 rules', Icons.water_rounded),
    ('Terrain', '21 rules', Icons.terrain_rounded),
    ('Characters', '12 rules', Icons.person_outline_rounded),
    ('Objects', '15 rules', Icons.view_in_ar_rounded),
    ('Camera', '6 rules', Icons.videocam_outlined),
  ];

  static const _conflicts = <(String, String, String)>[
    (
      'rope_ark',
      'Rope strength vs ark weight',
      'Structure rules · 2 rules disagree',
    ),
    (
      'rain_light',
      'Rain vs indoor lighting',
      'Weather and lighting · needs a choice',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final openConflicts = _conflicts
        .where((cf) => !_resolvedConflicts.contains(cf.$1))
        .toList();

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Agents and Logic',
                subtitle: 'AI agents and world rules',
                icon: Icons.rule_rounded,
                onBack: widget.onBack,
                onRightAction: widget.onOpenWorldLogic,
                rightActionIcon: Icons.description_outlined,
                rightActionTooltip: 'Master World Logic',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // OVERVIEW
                    const LokaraSectionTitleBar(title: 'Overview'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final (idx, val, lbl, tone) in [
                          (0, '6', 'Agents', c.info),
                          (1, '96', 'World rules', c.success),
                          (
                            2,
                            '${openConflicts.length}',
                            'Conflicts',
                            openConflicts.isEmpty ? c.success : c.warning,
                          ),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 8),
                          Expanded(
                            child: LokaraBevelCard(
                              borderRadius: 16,
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 4,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    val,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: tone,
                                          fontWeight: FontWeight.w800,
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
                                            fontSize: 10.6,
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
                    const SizedBox(height: 14),

                    // AI AGENTS
                    const LokaraSectionTitleBar(title: 'AI Agents'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < _agents.length; i++) ...[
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
                                final (name, desc, status, icon) = _agents[i];
                                final active = status == 'Active';
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      LokaraThemeIconBadge(
                                        icon: icon,
                                        tint: active ? c.success : c.info,
                                        size: 32,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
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
                                              desc,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: c.textMuted,
                                                    fontSize: 10.6,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        status,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: active
                                                  ? c.success
                                                  : c.textMuted,
                                              fontWeight: FontWeight.w700,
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

                    // WORLD LOGIC RULES
                    const LokaraSectionTitleBar(title: 'World Logic Rules'),
                    const SizedBox(height: 8),
                    for (var row = 0; row < 2; row++) ...[
                      if (row > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var col = 0; col < 3; col++) ...[
                            if (col > 0) const SizedBox(width: 7),
                            Expanded(
                              child: LokaraBevelCard(
                                borderRadius: 16,
                                lipHeight: 2,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 9,
                                ),
                                onTap: widget.onOpenWorldLogic,
                                child: Column(
                                  children: [
                                    LokaraThemeIconBadge(
                                      icon: _ruleCategories[row * 3 + col].$3,
                                      tint: gold,
                                      size: 30,
                                    ),
                                    const SizedBox(height: 5),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _ruleCategories[row * 3 + col].$1,
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 10.4,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      _ruleCategories[row * 3 + col].$2,
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textMuted,
                                            fontSize: 9.8,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // RULE CONFLICTS
                    const LokaraSectionTitleBar(title: 'Rule Conflicts'),
                    const SizedBox(height: 8),
                    if (openConflicts.isEmpty)
                      LokaraBevelCard(
                        borderRadius: 18,
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'All rule conflicts resolved.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: c.success,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      )
                    else
                      for (final (id, title, detail) in openConflicts) ...[
                        LokaraBevelCard(
                          borderRadius: 18,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    size: 18,
                                    color: c.warning,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                        ),
                                        Text(
                                          detail,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textMuted,
                                                fontSize: 10.6,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 36),
                                        foregroundColor: c.heading,
                                        side: BorderSide(
                                          color: c.cardBorder.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                      ),
                                      onPressed: () => setState(
                                        () => _resolvedConflicts.add(id),
                                      ),
                                      child: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('Keep both'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LokaraBevelButton(
                                      label: 'Resolve',
                                      minHeight: 36,
                                      borderRadius: 11,
                                      onPressed: () => setState(
                                        () => _resolvedConflicts.add(id),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    const SizedBox(height: 8),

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
                            onPressed: widget.onOpenWorldLogic,
                            icon: Icon(
                              Icons.history_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Rule History'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Add Rule',
                            icon: Icons.add_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: widget.onOpenWorldLogic,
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
