import 'package:flutter/material.dart';

import '../../core/bridge/lokara_app_settings.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 19 (`NotificationCenter.dc.html`) — 20-theme Notification Center backed
/// directly by real `LokaraStudioController.notifications` (zero hardcoded items
/// or fake `'3 new'` counts).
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

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  String _filter = 'All';
  bool _generationAlerts = true;
  bool _renderSound = true;

  IconData _iconFor(String category) {
    return switch (category) {
      'Generation' => Icons.public_rounded,
      'Rendering' => Icons.movie_filter_rounded,
      'Downloads' => Icons.download_for_offline_outlined,
      _ => Icons.info_outline_rounded,
    };
  }

  String _formatTime(String isoUtc) {
    final dt = DateTime.tryParse(isoUtc)?.toLocal();
    if (dt == null) return 'now';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min';
    if (diff.inDays < 1) return '${diff.inHours} h';
    return '${diff.inDays} d';
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final allItems = widget.controller.notifications;
        final unreadCount = widget.controller.unreadNotificationCount;
        final filtered = _filter == 'All'
            ? allItems
            : allItems.where((e) => e.category == _filter).toList();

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
                                onSelected: (_) =>
                                    setState(() => _filter = cat),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$unreadCount unread',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: unreadCount > 0
                                          ? gold
                                          : c.textSecondary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: unreadCount == 0
                                  ? null
                                  : widget.controller.markAllNotificationsRead,
                              icon: const Icon(
                                Icons.done_all_rounded,
                                size: 16,
                              ),
                              label: const Text('Mark all read'),
                            ),
                            if (allItems.isNotEmpty)
                              TextButton(
                                onPressed: widget.controller.clearNotifications,
                                child: const Text('Clear'),
                              ),
                          ],
                        ),
                        if (filtered.isEmpty) ...[
                          LokaraBevelCard(
                            borderRadius: 20,
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 36,
                                  color: c.textMuted,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'All caught up',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Live alerts for backups, downloads, renders, and thermal protection appear here.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ] else ...[
                          const LokaraSectionTitleBar(title: 'Recent'),
                          const SizedBox(height: 8),
                          _buildGroupCard(context, filtered, c, gold),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: c.textSecondary),
                                    ),
                                  ),
                                  Text(
                                    '22:00 – 07:00',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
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
      },
    );
  }

  Widget _buildGroupCard(
    BuildContext context,
    List<LokaraNotificationEntry> list,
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
                final tint = !item.read ? gold : c.info;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      LokaraThemeIconBadge(
                        icon: _iconFor(item.category),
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
                                    fontWeight: !item.read
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    fontSize: 13,
                                  ),
                            ),
                            Text(
                              '${item.detail} · ${_formatTime(item.timestampUtc)}',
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
                            widget.controller.markNotificationRead(item.id);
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
