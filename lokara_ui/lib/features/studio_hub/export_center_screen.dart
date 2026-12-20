import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 15 (`ExportCenter.dc.html`) — 20-theme Export Center built strictly from
/// [LokaraColorTokens], `LokaraAppEmblem`, and `LokaraThemeIconBadge` with zero
/// hardcoded colors and zero new image assets.
class ExportCenterScreen extends StatefulWidget {
  const ExportCenterScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onOpenPrintStudio,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenPrintStudio;

  @override
  State<ExportCenterScreen> createState() => _ExportCenterScreenState();
}

class _ExportCenterScreenState extends State<ExportCenterScreen> {
  String _exportType = 'Video';
  String _format = 'MP4';
  bool _includeAudio = true;
  bool _embedMetadata = true;
  String _saveTarget = 'Gallery';
  bool _exporting = false;

  static const _types = <(String, String, IconData, List<String>, String)>[
    (
      'Video',
      'MP4 · MOV',
      Icons.movie_creation_outlined,
      ['MP4', 'MOV', 'WebM'],
      '~182 MB',
    ),
    (
      'Images',
      'PNG · JPG',
      Icons.image_outlined,
      ['PNG', 'JPG', 'WebP'],
      '~14 MB',
    ),
    (
      '3D Model',
      'GLB · OBJ',
      Icons.view_in_ar_rounded,
      ['GLB', 'OBJ', 'glTF'],
      '~24 MB',
    ),
    ('3D Print', 'STL · 3MF', Icons.print_outlined, ['STL', '3MF'], '~38 MB'),
    ('Scene Plan', 'JSON', Icons.data_object_rounded, ['JSON'], '0.2 MB'),
    ('Backup', '.lokara', Icons.archive_outlined, ['.lokara'], '~410 MB'),
  ];

  (String, String, IconData, List<String>, String) get _activeType =>
      _types.firstWhere((t) => t.$1 == _exportType, orElse: () => _types.first);

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final project = widget.controller.activeProject;
    final activeType = _activeType;
    final diskExports = widget.controller.listRealExports();
    final recentExports = <(String, String, IconData, Color)>[
      for (final exp in diskExports)
        (
          exp.name,
          '${exp.kind} · ${exp.sizeLabel}',
          exp.kind == 'Video'
              ? Icons.movie_creation_outlined
              : exp.kind == 'Image'
              ? Icons.image_outlined
              : exp.kind == '3D Print'
              ? Icons.print_outlined
              : Icons.data_object_rounded,
          exp.kind == 'Video'
              ? c.info
              : exp.kind == 'Image'
              ? c.accentLight
              : c.success,
        ),
    ];

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _ExportHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // EXPORT TYPE (3x2 grid)
                    const LokaraSectionTitleBar(title: 'Export Type'),
                    const SizedBox(height: 8),
                    for (var row = 0; row < 2; row++) ...[
                      if (row > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var col = 0; col < 3; col++) ...[
                            if (col > 0) const SizedBox(width: 7),
                            Expanded(
                              child: Builder(
                                builder: (_) {
                                  final item = _types[row * 3 + col];
                                  final selected = item.$1 == _exportType;
                                  return LokaraBevelCard(
                                    borderRadius: 16,
                                    lipHeight: 3,
                                    goldTrim: selected,
                                    customBorderColor: selected ? gold : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 8,
                                    ),
                                    onTap: () => setState(() {
                                      _exportType = item.$1;
                                      _format = item.$4.first;
                                    }),
                                    child: Column(
                                      children: [
                                        LokaraThemeIconBadge(
                                          icon: item.$3,
                                          tint: selected ? gold : c.info,
                                          size: 32,
                                        ),
                                        const SizedBox(height: 5),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            item.$1,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 10.6,
                                                ),
                                          ),
                                        ),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            item.$2,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.textMuted,
                                                  fontSize: 9.8,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),

                    // SETTINGS CARD (dynamic by Export Type)
                    LokaraSectionTitleBar(title: '$_exportType Settings'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: activeType.$3,
                                tint: gold,
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${project.title} · Final render',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      '1080p · 30 fps · 0:18',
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
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: c.success.withValues(alpha: 0.20),
                                  border: Border.all(
                                    color: c.success.withValues(alpha: 0.60),
                                  ),
                                ),
                                child: Text(
                                  'Ready',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: c.success,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 10.2,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Format',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (
                                var i = 0;
                                i < activeType.$4.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _ExpOption(
                                    label: activeType.$4[i],
                                    selected: _format == activeType.$4[i],
                                    onTap: () => setState(
                                      () => _format = activeType.$4[i],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          _ExpSwitchRow(
                            title: 'Include audio',
                            subtitle: 'Music, effects and voice',
                            value: _includeAudio,
                            onChanged: (v) => setState(() => _includeAudio = v),
                          ),
                          _ExpSwitchRow(
                            title: 'Embed project info',
                            subtitle: 'Title, author and date',
                            value: _embedMetadata,
                            onChanged: (v) =>
                                setState(() => _embedMetadata = v),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Save to',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, target) in [
                                (0, 'Gallery'),
                                (1, 'Files'),
                                (2, 'Share'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _ExpOption(
                                    label: target,
                                    selected: _saveTarget == target,
                                    onTap: () =>
                                        setState(() => _saveTarget = target),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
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
                                (0, activeType.$5, 'File size'),
                                (1, '0:18', 'Length'),
                                (2, '~2 min', 'Export time'),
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // RECENT EXPORTS
                    const LokaraSectionTitleBar(title: 'Recent Exports'),
                    const SizedBox(height: 8),
                    if (recentExports.isEmpty)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'No exports yet. Tap Export Now to create a real file.',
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
                            for (var i = 0; i < recentExports.length; i++) ...[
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
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: [
                                    LokaraThemeIconBadge(
                                      icon: recentExports[i].$3,
                                      tint: recentExports[i].$4,
                                      size: 32,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            recentExports[i].$1,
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
                                            recentExports[i].$2,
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
                                    Icon(
                                      Icons.ios_share_rounded,
                                      size: 18,
                                      color: c.accentLight,
                                    ),
                                  ],
                                ),
                              ),
                            ],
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
                            onPressed: () {
                              final msg = recentExports.isEmpty
                                  ? 'Export a file first to share.'
                                  : 'Ready to share: ${recentExports.first.$1}';
                              ScaffoldMessenger.maybeOf(context)
                                  ?.showSnackBar(SnackBar(content: Text(msg)));
                            },
                            icon: Icon(
                              Icons.share_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Share'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: _exporting ? 'Exporting...' : 'Export Now',
                            icon: Icons.file_download_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: () async {
                              if (_exporting) return;
                              if (_exportType == '3D Print' &&
                                  widget.onOpenPrintStudio != null) {
                                widget.onOpenPrintStudio!();
                                return;
                              }
                              final messenger = ScaffoldMessenger.maybeOf(
                                context,
                              );
                              setState(() => _exporting = true);
                              final res = await widget.controller
                                  .exportProjectMedia(
                                    exportType: _exportType,
                                    format: _format,
                                    includeAudio: _includeAudio,
                                    embedMetadata: _embedMetadata,
                                  );
                              if (!mounted) return;
                              setState(() => _exporting = false);
                              messenger?.showSnackBar(
                                SnackBar(content: Text(res.message)),
                              );
                            },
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

class _ExportHeroHeader extends StatelessWidget {
  const _ExportHeroHeader({this.onBack, this.onOpenSettings});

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
              alignment: const Alignment(0.88, 0.22),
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
                  Icons.ios_share_rounded,
                  size: 30,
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
                        'Export Center',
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
              'Video, image and 3D model exports',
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

class _ExpOption extends StatelessWidget {
  const _ExpOption({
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

class _ExpSwitchRow extends StatelessWidget {
  const _ExpSwitchRow({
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
