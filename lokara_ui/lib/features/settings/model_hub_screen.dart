import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 16 (`ModelHub.dc.html`) — 20-theme AI Model Hub built strictly from
/// [LokaraColorTokens] primitives with zero hardcoded colors and zero new assets.
class ModelHubScreen extends StatefulWidget {
  const ModelHubScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenStorage,
    this.onOpenRuntime,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenStorage;
  final VoidCallback? onOpenRuntime;

  @override
  State<ModelHubScreen> createState() => _ModelHubScreenState();
}

class _ModelEntry {
  const _ModelEntry({
    required this.name,
    required this.badge,
    required this.meta,
  });

  final String name;
  final String badge;
  final String meta;
}

class _TaskGroup {
  const _TaskGroup({
    required this.filterKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.models,
  });

  final String filterKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<_ModelEntry> models;
}

class _ModelHubScreenState extends State<ModelHubScreen> {
  String _taskFilter = 'All';
  final Set<String> _installed = {
    'Qwen3.5 2B',
    'Depth Anything V2 Small',
    'Kokoro 82M',
  };

  static const _filters = [
    'All',
    'Story',
    'World',
    'Character',
    'Camera',
    'Vision',
    'Depth',
    'Voice',
  ];

  static const _groups = <_TaskGroup>[
    _TaskGroup(
      filterKey: 'Story',
      title: 'Story and Narrative',
      subtitle: 'Plots, scenes and dialogue outlines',
      icon: Icons.menu_book_rounded,
      models: [
        _ModelEntry(
          name: 'Qwen3.5 4B',
          badge: 'Top pick',
          meta: '2.8 GB · ~3.6 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Phi-4 Mini 3.8B',
          badge: 'Reasoning',
          meta: '2.5 GB · ~3.4 GB RAM · MIT',
        ),
        _ModelEntry(
          name: 'Gemma 4 E2B',
          badge: '128K context',
          meta: '2.9 GB · ~3.0 GB RAM · Apache 2.0',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'World',
      title: 'World and Environment',
      subtitle: 'Biomes, layouts and world rules',
      icon: Icons.public_rounded,
      models: [
        _ModelEntry(
          name: 'Qwen3 4B Instruct 2507',
          badge: 'Top pick',
          meta: '2.5 GB · ~3.4 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'SmolLM3 3B',
          badge: 'Balanced',
          meta: '1.8 GB · ~2.6 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Qwen3.5 2B',
          badge: 'Lightest',
          meta: '1.4 GB · ~2.1 GB RAM · Apache 2.0',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'Character',
      title: 'Character and Animation',
      subtitle: 'Roles, moods, actions and poses',
      icon: Icons.accessibility_new_rounded,
      models: [
        _ModelEntry(
          name: 'Ministral 3 3B',
          badge: 'Top pick',
          meta: '2.1 GB · ~3.0 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Granite 4.0 Micro 3B',
          badge: 'Balanced',
          meta: '2.1 GB · ~2.9 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Llama 3.2 3B',
          badge: 'Most tested',
          meta: '2.0 GB · ~2.9 GB RAM · Llama licence',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'Camera',
      title: 'Camera and Cinematic',
      subtitle: 'Shot lists, lenses and camera moves',
      icon: Icons.videocam_outlined,
      models: [
        _ModelEntry(
          name: 'Granite 4.1 3B',
          badge: 'Top pick',
          meta: '2.1 GB · ~2.9 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Qwen3 1.7B',
          badge: 'Balanced',
          meta: '1.1 GB · ~1.7 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Qwen3.5 0.8B',
          badge: 'Lightest',
          meta: '0.6 GB · ~1.1 GB RAM · Apache 2.0',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'Vision',
      title: 'Image Understanding',
      subtitle: 'Read reference images and sketches',
      icon: Icons.image_search_rounded,
      models: [
        _ModelEntry(
          name: 'Qwen3-VL 2B',
          badge: 'Top pick',
          meta: '2.3 GB · ~3.0 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'SmolVLM2 2.2B',
          badge: 'Balanced',
          meta: '1.8 GB · ~2.8 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'SmolVLM2 500M',
          badge: 'Lightest',
          meta: '0.6 GB · ~1.2 GB RAM · Apache 2.0',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'Depth',
      title: 'Depth Estimation',
      subtitle: 'Turn a photo into scene depth',
      icon: Icons.layers_rounded,
      models: [
        _ModelEntry(
          name: 'Depth Anything V2 Small',
          badge: 'Top pick',
          meta: '50 MB · ~0.4 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'MiDaS v2.1 Small',
          badge: 'Lightest',
          meta: '66 MB · ~0.3 GB RAM · MIT',
        ),
        _ModelEntry(
          name: 'DPT-Hybrid MiDaS',
          badge: 'More detail',
          meta: '0.25 GB · ~1.0 GB RAM · Apache 2.0',
        ),
      ],
    ),
    _TaskGroup(
      filterKey: 'Voice',
      title: 'Voice, Dialogue and Sound',
      subtitle: 'Narration, listening and sound effects',
      icon: Icons.graphic_eq_rounded,
      models: [
        _ModelEntry(
          name: 'Kokoro 82M',
          badge: 'Voice',
          meta: '0.1 GB · ~0.5 GB RAM · Apache 2.0',
        ),
        _ModelEntry(
          name: 'Whisper Base',
          badge: 'Listen',
          meta: '57 MB · ~0.3 GB RAM · MIT',
        ),
        _ModelEntry(
          name: 'Stable Audio Open Small',
          badge: 'Sound FX',
          meta: '1.2 GB · ~2.0 GB RAM · Community licence',
        ),
      ],
    ),
  ];

  void _toggleInstall(String name) {
    setState(() {
      if (_installed.contains(name)) {
        _installed.remove(name);
      } else {
        _installed.add(name);
      }
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          _installed.contains(name)
              ? 'Queued "$name" for local install.'
              : 'Removed "$name" from active selection.',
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
    final ramGb = (widget.controller.deviceTotalRamMb / 1024).round().clamp(
      4,
      16,
    );
    final visibleGroups = _taskFilter == 'All'
        ? _groups
        : _groups.where((g) => g.filterKey == _taskFilter).toList();

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Model Hub',
                subtitle: 'AI models for every creative task',
                icon: Icons.hub_rounded,
                onBack: widget.onBack,
                onRightAction: widget.onOpenRuntime,
                rightActionIcon: Icons.memory_rounded,
                rightActionTooltip: 'AI Runtime',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // DEVICE FIT
                    const LokaraSectionTitleBar(title: 'Device Fit'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          LokaraThemeIconBadge(
                            icon: Icons.phone_android_rounded,
                            tint: c.success,
                            size: 38,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Every pick fits an $ramGb GB phone',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Peak RAM stays under 3.7 GB · one model at a time',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 11,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'RAM is an estimate with a 4K context. LOKARA measures real use on your phone after install.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textMuted,
                                        fontSize: 10.2,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RECOMMENDED
                    const LokaraSectionTitleBar(title: 'Recommended'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      goldTrim: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          LokaraThemeIconBadge(
                            icon: Icons.auto_awesome_rounded,
                            tint: gold,
                            size: 40,
                            circular: true,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ministral 3 3B',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                Text(
                                  'Character and Animation · 2.1 GB · ~3.0 GB RAM',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 10.8,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 96,
                            child: LokaraBevelButton(
                              label: _installed.contains('Ministral 3 3B')
                                  ? 'Installed'
                                  : 'Download',
                              minHeight: 36,
                              borderRadius: 12,
                              onPressed: () => _toggleInstall('Ministral 3 3B'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // MODELS BY TASK
                    const LokaraSectionTitleBar(title: 'Models by Task'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < _filters.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            ChoiceChip(
                              label: Text(_filters[i]),
                              selected: _taskFilter == _filters[i],
                              selectedColor: c.chipSelected,
                              backgroundColor: c.chipBackground,
                              onSelected: (_) =>
                                  setState(() => _taskFilter = _filters[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final group in visibleGroups) ...[
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                LokaraThemeIconBadge(
                                  icon: group.icon,
                                  tint: c.info,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        group.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        group.subtitle,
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
                            const SizedBox(height: 8),
                            for (var m = 0; m < group.models.length; m++) ...[
                              if (m > 0)
                                Divider(
                                  height: 10,
                                  color: c.divider.withValues(alpha: 0.35),
                                ),
                              Builder(
                                builder: (_) {
                                  final model = group.models[m];
                                  final isInst = _installed.contains(
                                    model.name,
                                  );
                                  return Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 2,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  model.name,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color: c.heading,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                                Text(
                                                  model.badge,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: gold,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              model.meta,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: c.textMuted,
                                                    fontSize: 10.2,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(68, 32),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          foregroundColor: isInst
                                              ? c.success
                                              : c.heading,
                                          side: BorderSide(
                                            color: isInst
                                                ? c.success
                                                : gold.withValues(alpha: 0.65),
                                          ),
                                        ),
                                        onPressed: () =>
                                            _toggleInstall(model.name),
                                        child: Text(
                                          isInst ? 'Installed' : 'Get',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // INSTALLED MODELS
                    const LokaraSectionTitleBar(title: 'Installed Models'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (final (idx, name, sub, status, tone) in [
                            (
                              0,
                              'Qwen3.5 2B',
                              'World planning · 1.4 GB',
                              'Loaded',
                              c.success,
                            ),
                            (
                              1,
                              'Depth Anything V2 Small',
                              'Depth · 50 MB',
                              'Idle',
                              c.textSecondary,
                            ),
                            (
                              2,
                              'Kokoro 82M',
                              'Voice · 0.1 GB',
                              'Update',
                              c.warning,
                            ),
                          ]) ...[
                            if (idx > 0)
                              Divider(
                                height: 12,
                                color: c.divider.withValues(alpha: 0.35),
                              ),
                            Row(
                              children: [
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
                                        sub,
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
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: tone,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Model storage',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                              ),
                              Text(
                                '1.6 GB of 24 GB',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          const LokaraProgressBar(fraction: 0.08, height: 6),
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
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'All model manifests checked (offline catalog).',
                                  ),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Check Updates'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Manage Storage',
                            icon: Icons.storage_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: widget.onOpenStorage,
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
