import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 19 (`NotificationCenter.dc.html`) — 20-theme Notification Center built
/// strictly from [LokaraColorTokens] primitives with zero hardcoded colors.
class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenWorldEditor,
    this.onOpenRenderStudio,
    this.onOpenAiDirector,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenWorldEditor;
  final VoidCallback? onOpenRenderStudio;
  final VoidCallback? onOpenAiDirector;

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotifItem {
  _NotifItem({
    required this.id,
    required this.group,
    required this.category,
    required this.title,
    required this.detail,
    required this.time,
    required this.icon,
    this.actionLabel,
    this.unread = false,
  });

  final String id;
  final String group;
  final String category;
  final String title;
  final String detail;
  final String time;
  final IconData icon;
  final String? actionLabel;
  bool unread;
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  String _filter = 'All';
  bool _generationAlerts = true;
  bool _renderSound = true;

  final List<_NotifItem> _items = [
    _NotifItem(
      id: 'n1',
      group: 'Today',
      category: 'Generation',
      title: 'World generated',
      detail: 'Valley Region 2 is ready',
      time: '2 min',
      icon: Icons.public_rounded,
      actionLabel: 'Open',
      unread: true,
    ),
    _NotifItem(
      id: 'n2',
      group: 'Today',
      category: 'Rendering',
      title: 'Rendering 64%',
      detail: 'Great Flood · about 4 min left',
      time: '6 min',
      icon: Icons.movie_filter_rounded,
      unread: true,
    ),
    _NotifItem(
      id: 'n3',
      group: 'Today',
      category: 'Downloads',
      title: 'Model installed',
      detail: 'Story Planner v1.4',
      time: '1 h',
      icon: Icons.check_circle_outline_rounded,
      unread: true,
    ),
    _NotifItem(
      id: 'n4',
      group: 'Today',
      category: 'Downloads',
      title: 'Download interrupted',
      detail: 'World Generator · 38% saved',
      time: '2 h',
      icon: Icons.download_for_offline_outlined,
      actionLabel: 'Resume',
      unread: true,
    ),
    _NotifItem(
      id: 'n5',
      group: 'Earlier',
      category: 'System',
      title: 'Memory warning',
      detail: 'Runtime used 5.4 of 6 GB',
      time: 'Yesterday',
      icon: Icons.memory_rounded,
    ),
    _NotifItem(
      id: 'n6',
      group: 'Earlier',
      category: 'Generation',
      title: 'Director plan ready',
      detail: 'Production plan v4 awaits approval',
      time: 'Yesterday',
      icon: Icons.psychology_rounded,
      actionLabel: 'Review',
    ),
    _NotifItem(
      id: 'n7',
      group: 'Earlier',
      category: 'System',
      title: 'Backup completed',
      detail: 'The Great Flood · 1.2 GB',
      time: 'Mon',
      icon: Icons.backup_rounded,
    ),
  ];

  int get _unreadCount => _items.where((e) => e.unread).length;

  void _markAllRead() {
    setState(() {
      for (final item in _items) {
        item.unread = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    final filtered = _filter == 'All'
        ? _items
        : _items.where((e) => e.category == _filter).toList();
    final today = filtered.where((e) => e.group == 'Today').toList();
    final earlier = filtered.where((e) => e.group == 'Earlier').toList();

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Notifications',
                subtitle: 'Generation, downloads and system alerts',
                icon: Icons.notifications_rounded,
                onBack: widget.onBack,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final cat in const [
                          'All',
                          'Generation',
                          'Downloads',
                          'Rendering',
                          'System',
                        ])
                          ChoiceChip(
                            label: Text(cat),
                            selected: _filter == cat,
                            selectedColor: c.chipSelected,
                            backgroundColor: c.chipBackground,
                            onSelected: (_) => setState(() => _filter = cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$_unreadCount unread',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: _unreadCount > 0
                                      ? gold
                                      : c.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _unreadCount == 0 ? null : _markAllRead,
                          icon: const Icon(Icons.done_all_rounded, size: 16),
                          label: const Text('Mark all read'),
                        ),
                      ],
                    ),
                    if (today.isNotEmpty) ...[
                      const LokaraSectionTitleBar(title: 'Today'),
                      const SizedBox(height: 8),
                      _buildGroupCard(context, today, c, gold),
                      const SizedBox(height: 14),
                    ],
                    if (earlier.isNotEmpty) ...[
                      const LokaraSectionTitleBar(title: 'Earlier'),
                      const SizedBox(height: 8),
                      _buildGroupCard(context, earlier, c, gold),
                      const SizedBox(height: 14),
                    ],

                    // ALERTS SETTINGS
                    const LokaraSectionTitleBar(title: 'Alerts'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Generation alerts',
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
                                      'When a world or plan is ready',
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
                              Switch(
                                value: _generationAlerts,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) =>
                                    setState(() => _generationAlerts = v),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Render complete sound',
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
                                      'Plays when a render finishes',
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
                              Switch(
                                value: _renderSound,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) =>
                                    setState(() => _renderSound = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Quiet hours',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                              ),
                              Text(
                                '22:00 – 07:00',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w700,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupCard(
    BuildContext context,
    List<_NotifItem> list,
    LokaraColorTokens c,
    Color gold,
  ) {
    return LokaraBevelCard(
      borderRadius: 20,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Divider(
                  height: 1,
                  color: c.divider.withValues(alpha: 0.35),
                ),
              ),
            Builder(
              builder: (_) {
                final item = list[i];
                final tint = item.unread ? gold : c.info;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      LokaraThemeIconBadge(
                        icon: item.icon,
                        tint: tint,
                        size: 32,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: item.unread
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    fontSize: 13,
                                  ),
                            ),
                            Text(
                              '${item.detail} · ${item.time}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: c.textMuted,
                                    fontSize: 10.6,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      if (item.actionLabel != null) ...[
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(56, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            foregroundColor: c.heading,
                            side: BorderSide(
                              color: gold.withValues(alpha: 0.65),
                            ),
                          ),
                          onPressed: () {
                            setState(() => item.unread = false);
                            if (item.actionLabel == 'Open') {
                              widget.onOpenWorldEditor?.call();
                            } else if (item.actionLabel == 'Review') {
                              widget.onOpenAiDirector?.call();
                            }
                          },
                          child: Text(
                            item.actionLabel!,
                            style: const TextStyle(fontSize: 10.8),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
