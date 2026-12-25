import 'package:flutter/material.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_ongoing_work_banner.dart';
import '../../core/pipelines/lokara_work_session_manager.dart';

/// Redesigned LOKARA Studio Hub implementing `Studio.dc.html` from the concept
/// archive with 100% live [LokaraColorTokens] support across all 20 themes
/// (10 families × Light/Dark) and preserving AI Director Plan Review,
/// Timeline Scrubber, MediaCodec Export Studio, and Specialist Model Hub.
class StudioProductionScreen extends StatefulWidget {
  const StudioProductionScreen({
    super.key,
    required this.controller,
    required this.onOpenDiagnostics,
    this.onOpenWorldEditor,
    this.onOpenProjects,
    this.onOpenSettings,
    this.onOpenAiDirector,
    this.onOpenCharacterStudio,
    this.onOpenCameraStudio,
    this.onOpenTimelineEditor,
    this.onOpenLightingStudio,
    this.onOpenRenderStudio,
    this.onResumeWorkSession,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenDiagnostics;
  final VoidCallback? onOpenWorldEditor;
  final VoidCallback? onOpenProjects;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenAiDirector;
  final VoidCallback? onOpenCharacterStudio;
  final VoidCallback? onOpenCameraStudio;
  final VoidCallback? onOpenTimelineEditor;
  final VoidCallback? onOpenLightingStudio;
  final VoidCallback? onOpenRenderStudio;
  final ValueChanged<LokaraWorkSession>? onResumeWorkSession;

  @override
  State<StudioProductionScreen> createState() => _StudioProductionScreenState();
}

class _StudioProductionScreenState extends State<StudioProductionScreen> {
  double _playheadSec = 2.0;
  bool _planApproved = false;
  String _exportStatus = 'Ready for Video, Still, glTF 2.0, or STL/3MF export';
  String _selectedPurpose = 'Story Planning';

  static const _shots = [
    ('shot_establishing', '1. Establishing Orbit', 0.0, 4.0),
    ('shot_tracking', '2. Traveller Tracking', 4.0, 9.0),
    ('shot_reveal', '3. Waterfall & Deer Reveal', 9.0, 13.5),
  ];

  static const _modelsByPurpose = <String, List<(String, String, String)>>{
    'Story Planning': [
      ('lokara-story-1.5b-q4', 'GGUF Q4_K_M • Apache-2.0', '1.4 GB peak RAM'),
      ('lokara-story-3b-q4', 'GGUF Q4_K_M • Apache-2.0', '2.6 GB peak RAM'),
    ],
    'World Planning': [
      ('lokara-world-2b-q4', 'GGUF Q4_K_M • MIT', '1.8 GB peak RAM'),
    ],
    'Camera Direction': [
      ('lokara-cam-1b-q4', 'GGUF Q4_0 • Apache-2.0', '1.1 GB peak RAM'),
    ],
  };

  String get _activeShotLabel {
    for (final (_, label, start, end) in _shots) {
      if (_playheadSec >= start && _playheadSec <= end) return label;
    }
    return _shots.first.$2;
  }

  Future<void> _triggerVideoExport() async {
    setState(() => _exportStatus = 'Preparing Android MediaCodec H.264/MP4...');
    final project = widget.controller.activeProject;
    final out = await LokaraPlatformChannels.startVideoExport(
      outputPath: 'Documents/LOKARA/Export/${project.projectId}.mp4',
      width: 1280,
      height: 720,
      fps: 30,
      durationSeconds: 13.5,
    );
    if (!mounted) return;
    setState(() {
      _exportStatus = out == null
          ? 'MediaCodec hardware pipeline staged (attach Android runtime to encode .mp4)'
          : 'Exported hardware MP4 to $out';
    });
  }

  void _openAiDirectorSheet(BuildContext context) {
    final c = LokaraColors.of(context);
    final project = widget.controller.activeProject;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LokaraSectionTitleBar(title: 'AI Director Plan Review'),
                const SizedBox(height: 6),
                Text(
                  '${project.title} • Semantic anchors resolved deterministically by Rust',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      label: const Text('forest_path_start'),
                      backgroundColor: c.chipBackground,
                    ),
                    Chip(
                      label: const Text('waterfall_viewpoint'),
                      backgroundColor: c.chipBackground,
                    ),
                    Chip(
                      label: const Text('traveller_01 (Walk)'),
                      backgroundColor: c.chipSelected,
                    ),
                    Chip(
                      label: const Text('deer_01 (HeadLook)'),
                      backgroundColor: c.chipSelected,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LokaraBevelButton(
                  label: _planApproved
                      ? 'Plan Approved & Built'
                      : 'Approve & Build Plan',
                  icon: _planApproved
                      ? Icons.verified_rounded
                      : Icons.fact_check_rounded,
                  minHeight: 44,
                  onPressed: () {
                    setState(() => _planApproved = true);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 14),
                const LokaraSectionTitleBar(title: 'Specialist Model Hub'),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: _modelsByPurpose.keys.map((p) {
                    final sel = p == _selectedPurpose;
                    return ChoiceChip(
                      label: Text(p),
                      selected: sel,
                      selectedColor: c.chipSelected,
                      onSelected: (_) {
                        setState(() => _selectedPurpose = p);
                        setSheetState(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                for (final m
                    in (_modelsByPurpose[_selectedPurpose] ?? const []))
                  Text(
                    '${m.$1} • ${m.$2} (${m.$3})',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTimelineSheet(BuildContext context) {
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LokaraSectionTitleBar(
                  title: 'Camera & Animation Timeline',
                ),
                const SizedBox(height: 6),
                Text(
                  'Playhead: ${_playheadSec.toStringAsFixed(1)}s / 13.5s • $_activeShotLabel',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                Slider(
                  value: _playheadSec,
                  min: 0.0,
                  max: 13.5,
                  divisions: 27,
                  activeColor: c.sliderActive,
                  inactiveColor: c.sliderTrack,
                  onChanged: (v) {
                    setState(() => _playheadSec = v);
                    setSheetState(() {});
                  },
                ),
                for (final s in _shots) ...[
                  Builder(
                    builder: (_) {
                      final active =
                          _playheadSec >= s.$3 && _playheadSec <= s.$4;
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? c.navigationSelected
                              : c.surfaceMiddle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active ? c.cardSelectedBorder : c.cardBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.videocam_rounded,
                              size: 18,
                              color: active ? c.iconSelected : c.iconSecondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.$2,
                                style: Theme.of(ctx).textTheme.bodyMedium
                                    ?.copyWith(color: c.textPrimary),
                              ),
                            ),
                            Text(
                              '${s.$3.toStringAsFixed(1)}s – ${s.$4.toStringAsFixed(1)}s',
                              style: Theme.of(ctx).textTheme.bodySmall
                                  ?.copyWith(color: c.textMuted),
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
        ),
      ),
    );
  }

  void _openRenderSheet(BuildContext context) {
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LokaraSectionTitleBar(title: 'Export Studio'),
                const SizedBox(height: 8),
                Text(
                  _exportStatus,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 14),
                LokaraBevelButton(
                  label: 'Export 720p MP4',
                  icon: Icons.movie_creation_rounded,
                  minHeight: 44,
                  onPressed: () async {
                    await _triggerVideoExport();
                    if (ctx.mounted) setSheetState(() {});
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.onOpenDiagnostics();
                  },
                  icon: const Icon(Icons.health_and_safety_rounded),
                  label: const Text('Open Diagnostics Center'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final project = widget.controller.activeProject;
    final openWorld = widget.onOpenWorldEditor ?? widget.onOpenDiagnostics;
    final gold = LokaraConceptPalette.goldMid(context);
    final badgeCount = widget.controller.unreadNotificationCount;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _StudioHeroHeader(
                showActions: isCompact,
                notificationCount: badgeCount,
                onTapSearch: widget.onOpenProjects ?? openWorld,
                onTapNotifications: widget.onOpenDiagnostics,
                onTapSettings:
                    widget.onOpenSettings ?? widget.onOpenDiagnostics,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.onResumeWorkSession != null)
                      LokaraOngoingWorkSection(
                        manager: widget.controller.workSessionManager,
                        onResumeSession: widget.onResumeWorkSession!,
                        heading: 'Running & Saved Drafts',
                      ),
                    // CONTINUE SESSION
                    LokaraSectionTitleBar(
                      title: 'Continue Session',
                      actionLabel: 'See all ›',
                      onAction: widget.onOpenProjects ?? openWorld,
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: Image.asset(
                              'assets/concept/home/continue_lost_kingdom.jpg',
                              width: 126,
                              height: 98,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  project.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: c.heading,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.view_in_ar_outlined,
                                        size: 13,
                                        color: c.textSecondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'World Editor · Rev ${project.revision}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: c.textSecondary,
                                              fontSize: 11.2,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    const Expanded(
                                      child: LokaraProgressBar(
                                        fraction: 0.78,
                                        height: 8,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      '78%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                LokaraBevelButton(
                                  label: 'Resume Session',
                                  icon: Icons.play_arrow_rounded,
                                  minHeight: 38,
                                  onPressed: openWorld,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // STUDIO TOOLS (2x3)
                    const LokaraSectionTitleBar(title: 'Studio Tools'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _StudioToolCard(
                            title: 'AI Director',
                            desc: 'Plan scenes from a story',
                            onTap:
                                widget.onOpenAiDirector ??
                                () => _openAiDirectorSheet(context),
                            media: Stack(
                              fit: StackFit.expand,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      colors: [
                                        c.accent.withValues(alpha: 0.45),
                                        c.backgroundStart,
                                      ],
                                    ),
                                  ),
                                ),
                                Center(
                                  child: LokaraThemeIconBadge(
                                    icon: Icons.psychology_rounded,
                                    badgeIcon: Icons.auto_awesome_rounded,
                                    tint: c.accentLight,
                                    size: 52,
                                    circular: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _StudioToolCard(
                            title: 'World Editor',
                            desc: 'Terrain, zones and props',
                            onTap: openWorld,
                            media: Image.asset(
                              'assets/concept/create/generate_world.jpg',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: _StudioToolCard(
                            title: 'Character Studio',
                            desc: 'Humans, animals, rigs',
                            onTap: widget.onOpenCharacterStudio ?? openWorld,
                            media: Image.asset(
                              'assets/concept/create/create_character.jpg',
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, -0.2),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _StudioToolCard(
                            title: 'Camera Studio',
                            desc: 'Paths, lenses, keyframes',
                            onTap: widget.onOpenCameraStudio ?? openWorld,
                            media: Image.asset(
                              'assets/concept/create/new_scene.jpg',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: _StudioToolCard(
                            title: 'Timeline Editor',
                            desc: 'Tracks, audio, transitions',
                            onTap:
                                widget.onOpenTimelineEditor ??
                                () => _openTimelineSheet(context),
                            media: const _MiniTimelineGraphic(),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _StudioToolCard(
                            title: 'Lighting Studio',
                            desc: 'Sun, weather, atmosphere',
                            onTap: widget.onOpenLightingStudio ?? openWorld,
                            media: Image.asset(
                              'assets/concept/create/create_environment.jpg',
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, -0.4),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // RENDER STUDIO
                    LokaraSectionTitleBar(
                      title: 'Render Studio',
                      actionLabel: 'See all ›',
                      onAction: () => _openRenderSheet(context),
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: Icons.ios_share_rounded,
                                tint: c.warning,
                                size: 42,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      'Render Queue',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Preview, final render and export',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textSecondary,
                                            fontSize: 11,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _QueueItemRow(
                            title: project.title,
                            meta: '· 1080p · 30 fps',
                            fraction: 0.64,
                            statusLabel: '64%',
                          ),
                          const SizedBox(height: 8),
                          const _QueueItemRow(
                            title: 'Tower of Babel',
                            meta: '· 4K · 24 fps',
                            fraction: 0.0,
                            statusLabel: 'Queued',
                          ),
                          const SizedBox(height: 10),
                          Semantics(
                            button: true,
                            label: 'Open Render Studio',
                            child: GestureDetector(
                              onTap:
                                  widget.onOpenRenderStudio ??
                                  () => _openRenderSheet(context),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: LokaraGradients.primaryAction(c),
                                  border: Border.all(
                                    color: LokaraConceptPalette.goldBorder(
                                      context,
                                    ),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LokaraConceptPalette.lipShadow(c)
                                          .withValues(alpha: 0.8),
                                      offset: const Offset(0, 3),
                                      blurRadius: 0,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.upload_rounded,
                                      size: 18,
                                      color: gold,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Open Render Studio',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: c.primaryActionIcon,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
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

class _StudioHeroHeader extends StatelessWidget {
  const _StudioHeroHeader({
    required this.showActions,
    required this.notificationCount,
    required this.onTapSearch,
    required this.onTapNotifications,
    required this.onTapSettings,
  });

  final bool showActions;
  final int notificationCount;
  final VoidCallback onTapSearch;
  final VoidCallback onTapNotifications;
  final VoidCallback onTapSettings;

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
              alignment: const Alignment(1.0, -0.64),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.78],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          Positioned(
            left: 6,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 80),
          ),
          if (showActions)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: 'Search projects',
                    child: GestureDetector(
                      onTap: onTapSearch,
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
                          Icons.search_rounded,
                          size: 20,
                          color: c.hudGlassText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  LokaraConceptHeroTopButtons(
                    notificationCount: notificationCount,
                    onTapNotifications: onTapNotifications,
                    onTapProfileSettings: onTapSettings,
                  ),
                ],
              ),
            ),
          Positioned(
            left: 14,
            top: topInset + 90,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.view_in_ar_rounded,
                  size: 32,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (rect) =>
                      LokaraConceptPalette.wordmarkGradient(context)
                          .createShader(rect),
                  child: Text(
                    'Studio',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 29,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: c.heading,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            top: topInset + 128,
            child: Text(
              'Direct, build and render your worlds',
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

class _StudioToolCard extends StatelessWidget {
  const _StudioToolCard({
    required this.title,
    required this.desc,
    required this.media,
    required this.onTap,
  });

  final String title;
  final String desc;
  final Widget media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 20,
      padding: EdgeInsets.zero,
      onTap: onTap,
      semanticLabel: '$title: $desc',
      child: Column(
        children: [
          SizedBox(
            height: 74,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                media,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.5, 1.0],
                      colors: [
                        c.backgroundStart.withValues(alpha: 0.0),
                        c.cardStart.withValues(alpha: isDark ? 0.92 : 0.86),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.backgroundStart.withValues(alpha: 0.70),
                      border: Border.all(color: gold, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.42),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: gold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 6, 11),
            child: SizedBox(
              height: 44,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary, fontSize: 10.6),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTimelineGraphic extends StatelessWidget {
  const _MiniTimelineGraphic();

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.surfaceEnd, c.backgroundStart],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          Widget clipBar(double left, double width, double top, Color col) =>
              Positioned(
                left: w * left,
                width: w * width,
                top: top,
                height: 8.5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: col,
                    borderRadius: BorderRadius.circular(4.5),
                  ),
                ),
              );
          return Stack(
            children: [
              clipBar(0.08, 0.38, 10, gold),
              clipBar(0.52, 0.34, 10, gold.withValues(alpha: 0.85)),
              clipBar(0.14, 0.30, 26, c.info),
              clipBar(0.48, 0.40, 26, c.info.withValues(alpha: 0.85)),
              clipBar(0.06, 0.22, 42, c.success),
              clipBar(0.32, 0.34, 42, c.success.withValues(alpha: 0.85)),
              clipBar(0.70, 0.22, 42, c.success.withValues(alpha: 0.72)),
              clipBar(0.20, 0.50, 57, c.accentLight),
              Positioned(
                left: w * 0.46,
                top: 2,
                bottom: 2,
                width: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: gold,
                    boxShadow: [BoxShadow(color: gold, blurRadius: 8)],
                  ),
                ),
              ),
              Positioned(
                left: w * 0.46 - 4,
                top: 0,
                width: 10,
                height: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: gold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QueueItemRow extends StatelessWidget {
  const _QueueItemRow({
    required this.title,
    required this.meta,
    required this.fraction,
    required this.statusLabel,
  });

  final String title;
  final String meta;
  final double fraction;
  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      meta,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              LokaraProgressBar(
                fraction: fraction,
                height: 7,
                showGlow: fraction > 0,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 58,
          child: Text(
            statusLabel,
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }
}
