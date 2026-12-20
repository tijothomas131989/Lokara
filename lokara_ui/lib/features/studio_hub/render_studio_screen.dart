import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 14 (`RenderStudio.dc.html`) — 20-theme Render Studio built strictly from
/// [LokaraColorTokens], `LokaraAppEmblem`, and `LokaraThemeIconBadge` with zero
/// hardcoded colors and zero new image assets.
class RenderStudioScreen extends StatefulWidget {
  const RenderStudioScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onOpenExportCenter,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenExportCenter;

  @override
  State<RenderStudioScreen> createState() => _RenderStudioScreenState();
}

class _RenderJob {
  const _RenderJob({
    required this.title,
    required this.detail,
    required this.status,
  });

  final String title;
  final String detail;
  final String status;
}

class _RenderStudioScreenState extends State<RenderStudioScreen> {
  String _renderMode = 'Final';
  bool _paused = false;
  bool _rendering = false;
  String _resolution = '1080p';
  int _fps = 30;
  String _qualityPreset = 'Balanced';

  final List<_RenderJob> _jobs = [];

  static const double _defaultDurationS = 18.0;

  ({
    bool valid,
    int totalFrames,
    double estimatedMb,
    int width,
    int height,
    String codecProfile,
    String? error,
  })
  get _estimate => widget.controller.validateExportJob(
    resolution: _resolution,
    fps: _fps,
    durationS: _defaultDurationS,
    quality: _qualityPreset,
    includeAudio: true,
  );

  int get _estimatedFrames => _estimate.totalFrames;

  String get _estimatedTime => switch (_qualityPreset) {
    'Draft' => '~3 min',
    'Cinematic' => '~35 min',
    _ => '~12 min',
  };

  String get _estimatedSize => '~${_estimate.estimatedMb.round()} MB';

  void _clearDone() {
    setState(
      () => _jobs.removeWhere(
        (j) =>
            j.status == 'Done' ||
            j.status == 'Failed' ||
            j.status == 'Cancelled',
      ),
    );
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Cleared completed render jobs.')),
    );
  }

  Future<void> _enqueueAndRun({required bool isPreview}) async {
    final est = _estimate;
    final project = widget.controller.activeProject;
    final modeLabel = isPreview ? 'Preview' : 'Final';
    if (!est.valid) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(est.error ?? 'Render validation failed.')),
      );
      return;
    }
    final title = '${project.title} · $modeLabel';
    final detail = '$_resolution · $_fps fps · ${est.totalFrames} frames';
    setState(() {
      _renderMode = modeLabel;
      _paused = false;
      _rendering = true;
      _jobs.insert(
        0,
        _RenderJob(title: title, detail: detail, status: 'Rendering'),
      );
    });
    final res = await widget.controller.exportProjectMedia(
      exportType: 'Video',
      format: 'MP4',
      includeAudio: true,
      embedMetadata: true,
      width: isPreview ? 1280 : est.width,
      height: isPreview ? 720 : est.height,
      fps: _fps,
      durationS: isPreview ? 2.0 : 3.0,
    );
    if (!mounted) return;
    setState(() {
      _rendering = false;
      final idx = _jobs.indexWhere(
        (j) => j.title == title && j.status == 'Rendering',
      );
      if (idx >= 0) {
        _jobs[idx] = _RenderJob(
          title: title,
          detail: res.message,
          status: res.ok ? 'Done' : (_paused ? 'Cancelled' : 'Failed'),
        );
      }
    });
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(res.message)));
  }

  Future<void> _togglePause() async {
    final nextPaused = !_paused;
    setState(() => _paused = nextPaused);
    if (nextPaused && _rendering) {
      await widget.controller.cancelActiveExport();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final project = widget.controller.activeProject;
    final est = _estimate;
    final codecProbe = widget.controller.codecProbe;
    final hasDone = _jobs.any((j) => j.status == 'Done');
    final monitorStatus = _rendering
        ? (_paused ? 'Paused · $_renderMode' : 'Rendering · $_renderMode')
        : (hasDone ? 'Ready · Done' : 'Idle · $_renderMode');
    final monitorFraction = _rendering ? 0.5 : (hasDone ? 1.0 : 0.0);
    final monitorPercent = '${(monitorFraction * 100).round()}%';

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _RenderHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ACTIVE RENDER MONITOR
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 190,
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(21),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  LokaraProjectSnapshot(
                                    snapshotPath: widget.controller
                                        .getProjectSnapshotPath(
                                          project.projectId,
                                        ),
                                    seed: project.seed,
                                    fit: BoxFit.cover,
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        stops: const [0.0, 0.45, 1.0],
                                        colors: [
                                          c.backgroundStart.withValues(
                                            alpha: 0.65,
                                          ),
                                          c.backgroundStart.withValues(
                                            alpha: 0.0,
                                          ),
                                          c.backgroundStart.withValues(
                                            alpha: 0.88,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    top: 10,
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _RndPill(
                                          label: monitorStatus,
                                          tint: _paused
                                              ? c.warning
                                              : (_rendering ? gold : c.success),
                                        ),
                                        _RndPill(
                                          label: '$_resolution · $_fps fps',
                                          tint: c.info,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 10,
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                _rendering
                                                    ? 'Encoding $_estimatedFrames frames (${est.codecProfile})'
                                                    : (hasDone
                                                          ? 'Complete · $_estimatedFrames frames'
                                                          : '0 / $_estimatedFrames frames queued'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: c.heading,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            Text(
                                              monitorPercent,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: gold,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        LokaraProgressBar(
                                          fraction: monitorFraction,
                                          height: 7,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                for (final (idx, mode) in [
                                  (0, 'Preview'),
                                  (1, 'Final'),
                                ]) ...[
                                  if (idx > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _RndOption(
                                      label: mode,
                                      selected: _renderMode == mode,
                                      onTap: () =>
                                          setState(() => _renderMode = mode),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RENDER QUEUE
                    const LokaraSectionTitleBar(title: 'Render Queue'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          if (_jobs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No active jobs in queue.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.textMuted),
                              ),
                            )
                          else
                            for (var i = 0; i < _jobs.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Divider(
                                    height: 1,
                                    color: c.divider.withValues(alpha: 0.35),
                                  ),
                                ),
                              Builder(
                                builder: (_) {
                                  final job = _jobs[i];
                                  final tone = switch (job.status) {
                                    'Done' => c.success,
                                    'Rendering' => _paused ? c.warning : c.info,
                                    _ => c.textSecondary,
                                  };
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      children: [
                                        LokaraThemeIconBadge(
                                          icon: job.status == 'Done'
                                              ? Icons
                                                    .check_circle_outline_rounded
                                              : Icons.movie_filter_rounded,
                                          tint: tone,
                                          size: 32,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                job.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelLarge
                                                    ?.copyWith(
                                                      color: c.heading,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 13,
                                                    ),
                                              ),
                                              Text(
                                                job.detail,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: c.textMuted,
                                                      fontSize: 10.8,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        _RndPill(label: job.status, tint: tone),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    foregroundColor: c.heading,
                                    side: BorderSide(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                  ),
                                  onPressed: _togglePause,
                                  icon: Icon(
                                    _paused
                                        ? Icons.play_arrow_rounded
                                        : Icons.pause_rounded,
                                    size: 16,
                                  ),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _paused ? 'Resume All' : 'Pause All',
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                  ),
                                  onPressed: _clearDone,
                                  icon: Icon(
                                    Icons.cleaning_services_outlined,
                                    size: 15,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Clear Done'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // OUTPUT SETTINGS
                    const LokaraSectionTitleBar(title: 'Output Settings'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Resolution',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, res) in [
                                (0, '720p'),
                                (1, '1080p'),
                                (2, '2K'),
                                (3, '4K'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _RndOption(
                                    label: res,
                                    selected: _resolution == res,
                                    onTap: () =>
                                        setState(() => _resolution = res),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Frame Rate',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, fps) in [
                                (0, 24),
                                (1, 30),
                                (2, 60),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _RndOption(
                                    label: '$fps fps',
                                    selected: _fps == fps,
                                    onTap: () => setState(() => _fps = fps),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Quality Preset',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, name, est) in [
                                (0, 'Draft', '~3 min'),
                                (1, 'Balanced', '~12 min'),
                                (2, 'Cinematic', '~35 min'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: LokaraBevelCard(
                                    borderRadius: 13,
                                    lipHeight: 2,
                                    goldTrim: _qualityPreset == name,
                                    customBorderColor: _qualityPreset == name
                                        ? gold
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 7,
                                    ),
                                    onTap: () =>
                                        setState(() => _qualityPreset = name),
                                    child: Column(
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            name,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 10.8,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          est,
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
                          const SizedBox(height: 10),
                          Text(
                            'Estimate',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, val, lbl) in [
                                (0, '$_estimatedFrames', 'Frames'),
                                (1, _estimatedTime, 'Render time'),
                                (2, _estimatedSize, 'Output size'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 7,
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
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
                                                .labelLarge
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
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                est.valid
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.warning_amber_rounded,
                                size: 14,
                                color: est.valid ? c.success : c.warning,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  est.valid
                                      ? 'Validated (${est.codecProfile})'
                                      : (est.error ??
                                            'Insufficient storage or invalid job'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 11,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // EXPORT PREPARATION
                    const LokaraSectionTitleBar(title: 'Export Preparation'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (final (label, ok, badge) in [
                            (
                              'Timeline validated',
                              est.valid,
                              est.valid ? 'Ready' : 'Check',
                            ),
                            (
                              'Android MediaCodec AVC',
                              codecProbe?.hardwareAvcAvailable ?? false,
                              (codecProbe?.hardwareAvcAvailable ?? false)
                                  ? 'HW Ready'
                                  : 'Device check',
                            ),
                            (
                              'Storage headroom',
                              est.valid,
                              est.valid ? 'OK' : 'Low',
                            ),
                          ]) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    ok
                                        ? Icons.check_circle_rounded
                                        : Icons.info_outline_rounded,
                                    size: 16,
                                    color: ok ? c.success : c.warning,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  _RndPill(
                                    label: badge,
                                    tint: ok ? c.success : c.warning,
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Divider(
                            height: 14,
                            color: c.divider.withValues(alpha: 0.35),
                          ),
                          InkWell(
                            onTap: widget.onOpenExportCenter,
                            child: Row(
                              children: [
                                LokaraThemeIconBadge(
                                  icon: Icons.ios_share_rounded,
                                  tint: gold,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Output: MP4 · H.264',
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
                                        'Change format in Export Center',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: c.textMuted,
                                              fontSize: 10.8,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: c.accentLight,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // BOTTOM ACTIONS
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
                            onPressed: _rendering
                                ? null
                                : () => _enqueueAndRun(isPreview: true),
                            icon: Icon(
                              Icons.preview_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Preview Render'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Start Final Render',
                            icon: Icons.rocket_launch_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: _rendering
                                ? null
                                : () => _enqueueAndRun(isPreview: false),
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

class _RenderHeroHeader extends StatelessWidget {
  const _RenderHeroHeader({this.onBack, this.onOpenSettings});

  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      height: 158 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.62, 1.0],
              colors: [
                c.backgroundStart,
                c.backgroundStart,
                c.backgroundStart.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: Image.asset(
              'assets/concept/home/hero_bg.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(0.95, 0.02),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.80],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          if (onBack != null)
            Positioned(
              left: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Back',
                child: GestureDetector(
                  onTap: onBack,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hudGlassSurface.withValues(
                        alpha: isDark ? 0.72 : 0.90,
                      ),
                      border: Border.all(
                        color: c.hudGlassBorder.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 26,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: onBack != null ? 64 : 8,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 74),
          ),
          if (onOpenSettings != null)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Settings',
                child: GestureDetector(
                  onTap: onOpenSettings,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hudGlassSurface.withValues(
                        alpha: isDark ? 0.72 : 0.90,
                      ),
                      border: Border.all(
                        color: c.hudGlassBorder.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 21,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            right: 14,
            top: topInset + 88,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.movie_filter_rounded,
                  size: 31,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) =>
                          LokaraConceptPalette.wordmarkGradient(context)
                              .createShader(rect),
                      child: Text(
                        'Render Studio',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 27,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: c.heading,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            right: 14,
            top: topInset + 126,
            child: Text(
              'Preview, render and prepare exports',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.textPrimary.withValues(alpha: 0.90),
                fontWeight: FontWeight.w500,
                fontSize: 12.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RndPill extends StatelessWidget {
  const _RndPill({required this.label, required this.tint});

  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: c.backgroundStart.withValues(alpha: 0.72),
        border: Border.all(color: tint.withValues(alpha: 0.65)),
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

class _RndOption extends StatelessWidget {
  const _RndOption({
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
          color: selected ? null : c.backgroundStart.withValues(alpha: 0.56),
          border: Border.all(
            color: selected ? gold : c.cardBorder.withValues(alpha: 0.42),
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
