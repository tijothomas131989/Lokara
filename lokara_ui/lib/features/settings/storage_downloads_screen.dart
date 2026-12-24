import 'package:flutter/material.dart';

import '../../core/bridge/lokara_model_hub.dart';
import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 20 (`StorageDownloads.dc.html`) — Live 20-theme Storage & Download
/// Manager wired directly to real on-disk directory byte counts (`StatFs` +
/// recursive directory scan) and [LokaraModelManager] for real Pause, Resume,
/// Cancel, Retry, and Delete controls.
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
  bool _autoResume = true;
  bool _notifGranted = false;
  int _sdkInt = 0;

  @override
  void initState() {
    super.initState();
    _refreshNotifStatus();
  }

  Future<void> _refreshNotifStatus() async {
    final s = await LokaraPlatformChannels.getNotificationStatus();
    if (!mounted) return;
    setState(() {
      _notifGranted = s.granted;
      _sdkInt = s.sdkInt;
    });
  }

  LokaraModelManager get _mgr => widget.controller.modelManager;

  String _fmtBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  void _msg(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  void _clearCache() {
    final freed = widget.controller.clearGlobalDisposableCache();
    setState(() {});
    _msg(
      freed > 0
          ? 'Cleared ${_fmtBytes(freed)} of disposable cache. Projects preserved.'
          : 'Cache is already clean. Projects preserved.',
    );
  }

  void _deletePreviews() {
    final freed = widget.controller.deleteOldRenderPreviews();
    setState(() {});
    _msg(
      freed > 0
          ? 'Deleted ${_fmtBytes(freed)} of old render previews.'
          : 'No old render previews to delete.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, _mgr]),
      builder: (context, _) {
        final s = widget.controller.computeStorageBreakdown();
        final appUsedBytes =
            s.projectsBytes +
            s.modelsBytes +
            s.assetsBytes +
            s.cacheBytes +
            s.previewsBytes;
        final deviceCapBytes = s.deviceTotalBytes > 0
            ? s.deviceTotalBytes
            : (appUsedBytes > 0 ? appUsedBytes : 1);
        final usedDisplay = s.deviceTotalBytes > 0
            ? (s.deviceTotalBytes - s.deviceAvailBytes).clamp(
                0,
                s.deviceTotalBytes,
              )
            : appUsedBytes;
        final freeDisplay = s.deviceTotalBytes > 0 ? s.deviceAvailBytes : 0;
        final usageFrac = (usedDisplay / deviceCapBytes).clamp(0.0, 1.0);

        final activeTasks = _mgr.tasks.values.toList();
        final installedModels = _mgr.catalog
            .where((m) => _mgr.installedIds.contains(m.modelId))
            .toList();
        final availMb = widget.controller.deviceAvailStorageMb > 0
            ? widget.controller.deviceAvailStorageMb
            : 24 * 1024;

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
                        // STORAGE OVERVIEW (real device + recursive app bytes)
                        const LokaraSectionTitleBar(title: 'Storage'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          highlight: true,
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Text(
                                s.deviceTotalBytes > 0
                                    ? '${_fmtBytes(usedDisplay)} of ${_fmtBytes(s.deviceTotalBytes)}'
                                    : 'App data: ${_fmtBytes(appUsedBytes)}',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: c.heading,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              if (s.deviceTotalBytes > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Free ${_fmtBytes(freeDisplay)} · LOKARA uses ${_fmtBytes(appUsedBytes)}',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: c.success,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              LokaraProgressBar(fraction: usageFrac, height: 8),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  _LegendDot(
                                    label:
                                        'Projects ${_fmtBytes(s.projectsBytes)}',
                                    color: c.info,
                                  ),
                                  _LegendDot(
                                    label: 'Models ${_fmtBytes(s.modelsBytes)}',
                                    color: c.accentLight,
                                  ),
                                  _LegendDot(
                                    label: 'Assets ${_fmtBytes(s.assetsBytes)}',
                                    color: c.success,
                                  ),
                                  _LegendDot(
                                    label: 'Cache ${_fmtBytes(s.cacheBytes)}',
                                    color: c.warning,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // CLEAN UP (real on-disk actions)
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
                                    '${_fmtBytes(s.cacheBytes)} · rebuilt when needed',
                                actionLabel: 'Clear',
                                onTap: _clearCache,
                              ),
                              _rowDivider(c),
                              _CleanRow(
                                icon: Icons.delete_sweep_outlined,
                                tint: c.error,
                                title: 'Render Previews',
                                subtitle:
                                    '${_fmtBytes(s.previewsBytes)} · disposable previews',
                                actionLabel: 'Delete',
                                onTap: _deletePreviews,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // BACKGROUND WORK & NOTIFICATIONS
                        const LokaraSectionTitleBar(
                          title: 'Background & Notifications',
                        ),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              _CleanRow(
                                icon: _notifGranted
                                    ? Icons.notifications_active_rounded
                                    : Icons.notifications_off_outlined,
                                tint: _notifGranted ? c.success : c.warning,
                                title: 'Notifications',
                                subtitle: _notifGranted
                                    ? 'Live progress & completion alerts active'
                                    : (_sdkInt >= 33
                                          ? 'Required on Android 13+ for progress alerts'
                                          : 'Local offline alerts (tap to check)'),
                                actionLabel: _notifGranted
                                    ? 'Settings'
                                    : 'Allow',
                                onTap: () async {
                                  if (_notifGranted) {
                                    await LokaraPlatformChannels.openNotificationSettings();
                                  } else {
                                    await LokaraPlatformChannels.requestNotificationPermission();
                                    await _refreshNotifStatus();
                                  }
                                },
                              ),
                              _rowDivider(c),
                              _CleanRow(
                                icon: Icons.battery_saver_rounded,
                                tint: c.info,
                                title: 'Background Running',
                                subtitle: 'Downloads, worlds & renders run via Foreground Service',
                                actionLabel: 'Allow',
                                onTap: () async {
                                  final ok =
                                      await LokaraPlatformChannels.openBatteryOptimizationSettings();
                                  if (!ok) {
                                    _msg(
                                      'Battery settings are available on Android devices.',
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // LIVE DOWNLOADS MANAGER
                        const LokaraSectionTitleBar(title: 'Downloads'),
                        const SizedBox(height: 8),
                        if (activeTasks.isEmpty)
                          LokaraBevelCard(
                            borderRadius: 20,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                LokaraThemeIconBadge(
                                  icon: Icons.download_done_rounded,
                                  tint: c.info,
                                  size: 38,
                                  circular: true,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'No active downloads',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tap Get on any model in AI Model Hub to download directly.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 11,
                                      ),
                                ),
                              ],
                            ),
                          )
                        else
                          for (final task in activeTasks) ...[
                            _DownloadTaskCard(
                              modelName:
                                  _mgr.findById(task.modelId)?.displayName ??
                                  task.modelId,
                              task: task,
                              onPause: () => _mgr.pauseDownload(task.modelId),
                              onResume: () async {
                                final err = await _mgr.resumeDownload(
                                  modelId: task.modelId,
                                  availableStorageMb: availMb,
                                );
                                if (err != null) _msg(err);
                              },
                              onCancel: () {
                                _mgr.cancelDownload(task.modelId);
                                _msg('Cancelled and removed partial file.');
                              },
                            ),
                            const SizedBox(height: 8),
                          ],
                        const SizedBox(height: 14),

                        // INSTALLED MODELS (DELETE)
                        const LokaraSectionTitleBar(title: 'Installed Models'),
                        const SizedBox(height: 8),
                        if (installedModels.isEmpty)
                          LokaraBevelCard(
                            borderRadius: 18,
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              '0 models installed. Core 3D world generation works offline without AI models.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textSecondary),
                            ),
                          )
                        else
                          LokaraBevelCard(
                            borderRadius: 20,
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                for (
                                  var i = 0;
                                  i < installedModels.length;
                                  i++
                                ) ...[
                                  if (i > 0) _rowDivider(c),
                                  _CleanRow(
                                    icon: Icons.hub_rounded,
                                    tint: c.accentLight,
                                    title: installedModels[i].displayName,
                                    subtitle:
                                        '${installedModels[i].downloadSizeLabel} · ${installedModels[i].taskCategory}',
                                    actionLabel: 'Delete',
                                    onTap: () {
                                      final err = _mgr.deleteInstalledModel(
                                        installedModels[i].modelId,
                                      );
                                      _msg(
                                        err ??
                                            'Deleted ${installedModels[i].displayName}.',
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: 14),

                        // RECOVERY BACKUP
                        const LokaraSectionTitleBar(title: 'Recovery Backups'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: EdgeInsets.zero,
                          child: _CleanRow(
                            icon: Icons.backup_rounded,
                            tint: c.success,
                            title: 'Backup All Projects Now',
                            subtitle:
                                widget.controller.appSettings.lastBackupUtc ==
                                    null
                                ? 'No recovery snapshot saved yet'
                                : 'Last: ${widget.controller.appSettings.lastBackupUtc!.split('T').first}',
                            actionLabel: widget.controller.autoBackupRunning
                                ? 'Saving...'
                                : 'Backup',
                            onTap: () async {
                              final count = await widget.controller
                                  .backupAllProjectsNow();
                              _msg(
                                count > 0
                                    ? 'Saved $count recovery snapshot(s) locally.'
                                    : 'No projects available to back up yet.',
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),

                        // DOWNLOAD SETTINGS
                        const LokaraSectionTitleBar(title: 'Download Settings'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              SwitchListTile(
                                title: Text(
                                  'Wi-Fi only',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                subtitle: Text(
                                  'Protect mobile data on large downloads',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                                value: widget
                                    .controller
                                    .appSettings
                                    .wifiOnlyDownloads,
                                onChanged: (v) async {
                                  await widget.controller.setWifiOnlyDownloads(
                                    v,
                                  );
                                },
                              ),
                              _rowDivider(c),
                              SwitchListTile(
                                title: Text(
                                  'Auto-resume interrupted downloads',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                subtitle: Text(
                                  'Continues from partial file with HTTP Range',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.textSecondary),
                                ),
                                value: _autoResume,
                                onChanged: (v) =>
                                    setState(() => _autoResume = v),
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

  Widget _rowDivider(LokaraColorTokens c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Divider(height: 1, color: c.divider.withValues(alpha: 0.35)),
  );
}

class _DownloadTaskCard extends StatelessWidget {
  const _DownloadTaskCard({
    required this.modelName,
    required this.task,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
  });

  final String modelName;
  final LokaraModelDownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isPausedOrFailed =
        task.state == LokaraDownloadState.paused ||
        task.state == LokaraDownloadState.failed ||
        task.state == LokaraDownloadState.interrupted;
    final pct = (task.progress * 100).round();

    return LokaraBevelCard(
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            modelName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            task.message ?? task.state.name,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: task.state == LokaraDownloadState.failed
                  ? c.error
                  : c.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: LokaraProgressBar(fraction: task.progress, height: 7),
              ),
              const SizedBox(width: 8),
              Text(
                '$pct%',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (task.state != LokaraDownloadState.installed)
                OutlinedButton.icon(
                  onPressed: isPausedOrFailed ? onResume : onPause,
                  icon: Icon(
                    isPausedOrFailed
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 16,
                  ),
                  label: Text(isPausedOrFailed ? 'Resume' : 'Pause'),
                ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onCancel,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: c.error,
                ),
                label: Text('Delete', style: TextStyle(color: c.error)),
              ),
            ],
          ),
        ],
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
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: c.textSecondary, fontSize: 10.6),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          LokaraThemeIconBadge(icon: icon, tint: tint, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
                ),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, fontSize: 10.8),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: onTap, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
