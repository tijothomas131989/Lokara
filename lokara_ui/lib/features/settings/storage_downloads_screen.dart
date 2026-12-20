import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 20 (`StorageDownloads.dc.html`) — 20-theme Storage and Downloads screen
/// built strictly from [LokaraColorTokens] primitives with zero hardcoded colors.
class StorageDownloadsScreen extends StatefulWidget {
  const StorageDownloadsScreen({
    super.key,
    required this.controller,
    this.onBack,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;

  @override
  State<StorageDownloadsScreen> createState() => _StorageDownloadsScreenState();
}

class _StorageDownloadsScreenState extends State<StorageDownloadsScreen> {
  double _cacheGb = 1.8;
  bool _wifiOnly = true;
  bool _autoResume = true;
  bool _downloadsPaused = false;
  bool _audioCancelled = false;

  void _clearCache() {
    setState(() => _cacheGb = 0.0);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text(
          'Disposable cache cleared safely. All projects preserved.',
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
    final totalUsedGb = 12.8 + _cacheGb;
    const capacityGb = 24.0;
    final freeGb = (capacityGb - totalUsedGb).clamp(0.0, capacityGb);

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Storage',
                subtitle: 'Space, cache and downloads',
                icon: Icons.storage_rounded,
                onBack: widget.onBack,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // STORAGE OVERVIEW
                    const LokaraSectionTitleBar(title: 'Storage'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${totalUsedGb.toStringAsFixed(1)} of ${capacityGb.toStringAsFixed(0)} GB',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                              Text(
                                'Free ${freeGb.toStringAsFixed(1)} GB',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.success,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LokaraProgressBar(
                            fraction: (totalUsedGb / capacityGb).clamp(
                              0.0,
                              1.0,
                            ),
                            height: 8,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              _LegendDot(
                                label: 'Projects 5.8 GB',
                                color: c.info,
                              ),
                              _LegendDot(
                                label: 'Models 4.1 GB',
                                color: c.accentLight,
                              ),
                              _LegendDot(
                                label: 'Assets 2.9 GB',
                                color: c.success,
                              ),
                              _LegendDot(
                                label:
                                    'Cache ${_cacheGb.toStringAsFixed(1)} GB',
                                color: c.warning,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // CLEAN UP
                    const LokaraSectionTitleBar(title: 'Clean Up'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _CleanRow(
                            icon: Icons.cleaning_services_outlined,
                            tint: c.warning,
                            title: 'Cache',
                            subtitle:
                                '${_cacheGb.toStringAsFixed(1)} GB · rebuilt when needed',
                            actionLabel: 'Clear',
                            onTap: _clearCache,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Divider(
                              height: 1,
                              color: c.divider.withValues(alpha: 0.35),
                            ),
                          ),
                          _CleanRow(
                            icon: Icons.hub_rounded,
                            tint: c.accentLight,
                            title: 'Unused models',
                            subtitle: '0.9 GB · not used for 30 days',
                            actionLabel: 'Review',
                            onTap: () {},
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Divider(
                              height: 1,
                              color: c.divider.withValues(alpha: 0.35),
                            ),
                          ),
                          _CleanRow(
                            icon: Icons.delete_sweep_outlined,
                            tint: c.error,
                            title: 'Old render previews',
                            subtitle: '0.6 GB · older than a week',
                            actionLabel: 'Delete',
                            onTap: () {},
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // DOWNLOADS
                    const LokaraSectionTitleBar(title: 'Downloads'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: Icons.terrain_rounded,
                                tint: c.info,
                                size: 32,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Terrain Pack',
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
                                      _downloadsPaused
                                          ? 'Paused · 72% · 1.3 of 1.8 GB'
                                          : 'Downloading · 72% · 1.3 of 1.8 GB',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textMuted,
                                            fontSize: 10.6,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    const LokaraProgressBar(
                                      fraction: 0.72,
                                      height: 5,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(62, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: () => setState(
                                  () => _downloadsPaused = !_downloadsPaused,
                                ),
                                child: Text(
                                  _downloadsPaused ? 'Resume' : 'Pause',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          Divider(
                            height: 16,
                            color: c.divider.withValues(alpha: 0.35),
                          ),
                          Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: Icons.warning_amber_rounded,
                                tint: c.warning,
                                size: 32,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'World Generator v2.0',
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
                                      'Interrupted · 38% saved',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.warning,
                                            fontSize: 10.6,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(62, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: () {},
                                child: const Text(
                                  'Resume',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          if (!_audioCancelled) ...[
                            Divider(
                              height: 16,
                              color: c.divider.withValues(alpha: 0.35),
                            ),
                            Row(
                              children: [
                                LokaraThemeIconBadge(
                                  icon: Icons.music_note_rounded,
                                  tint: c.accentLight,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Audio Composer',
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
                                        'Queued · 0.9 GB',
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
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(62, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    foregroundColor: c.error,
                                    side: BorderSide(
                                      color: c.error.withValues(alpha: 0.65),
                                    ),
                                  ),
                                  onPressed: () =>
                                      setState(() => _audioCancelled = true),
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          Divider(
                            height: 16,
                            color: c.divider.withValues(alpha: 0.35),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Wi-Fi only · Save mobile data',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                              Switch(
                                value: _wifiOnly,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) => setState(() => _wifiOnly = v),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Auto-resume · Continue after interruptions',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                              Switch(
                                value: _autoResume,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) =>
                                    setState(() => _autoResume = v),
                              ),
                            ],
                          ),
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
                            onPressed: () => setState(
                              () => _downloadsPaused = !_downloadsPaused,
                            ),
                            icon: Icon(
                              _downloadsPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _downloadsPaused ? 'Resume All' : 'Pause All',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Clear Cache',
                            icon: Icons.cleaning_services_outlined,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: _clearCache,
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: c.textSecondary, fontSize: 10.4),
        ),
      ],
    );
  }
}

class _CleanRow extends StatelessWidget {
  const _CleanRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          LokaraThemeIconBadge(icon: icon, tint: tint, size: 32),
          const SizedBox(width: 10),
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
                      ?.copyWith(color: c.textMuted, fontSize: 10.6),
                ),
              ],
            ),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(62, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onTap,
            child: Text(actionLabel, style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}
