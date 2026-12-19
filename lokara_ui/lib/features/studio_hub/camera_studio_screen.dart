import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 11 (`CameraStudio.dc.html`) — 20-theme Camera Studio built strictly from
/// [LokaraColorTokens], `LokaraAppEmblem`, and `LokaraThemeIconBadge` with zero
/// hardcoded colors and zero new image assets.
class CameraStudioScreen extends StatefulWidget {
  const CameraStudioScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onOpenWorldEditor,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenWorldEditor;

  @override
  State<CameraStudioScreen> createState() => _CameraStudioScreenState();
}

class _CameraShot {
  const _CameraShot({
    required this.name,
    required this.durationSec,
    required this.asset,
  });

  final String name;
  final double durationSec;
  final String asset;
}

class _CameraStudioScreenState extends State<CameraStudioScreen> {
  final List<_CameraShot> _shots = [
    const _CameraShot(
      name: 'Shot 01',
      durationSec: 3.0,
      asset: 'assets/concept/home/proj_forest_journey.jpg',
    ),
    const _CameraShot(
      name: 'Shot 02',
      durationSec: 4.0,
      asset: 'assets/concept/create/new_scene.jpg',
    ),
    const _CameraShot(
      name: 'Shot 03',
      durationSec: 5.5,
      asset: 'assets/concept/home/proj_tower_of_babel.jpg',
    ),
  ];

  int _selectedShotIdx = 1;
  String _camMode = 'Orbit';
  String _framing = 'Medium';
  double _focalMm = 35.0;
  double _aperture = 2.8;
  double _focusDistM = 12.0;
  String _movement = 'Orbit';
  double _pathSec = 4.0;
  final List<double> _keyframes = [0.0, 4.0, 9.0];

  static const _movements = <(String, String, IconData)>[
    ('Static', 'Locked off', Icons.center_focus_strong_rounded),
    ('Pan and Tilt', 'Turn in place', Icons.swap_horiz_rounded),
    ('Dolly', 'Push or pull', Icons.zoom_in_rounded),
    ('Orbit', 'Around a target', Icons.threesixty_rounded),
    ('Crane', 'Rise and fall', Icons.height_rounded),
    ('Drone', 'Free flight', Icons.flight_rounded),
    ('Track Subject', 'Keeps Noah in frame', Icons.track_changes_rounded),
  ];

  _CameraShot get _activeShot => _shots[_selectedShotIdx];

  void _selectFraming(String next) {
    setState(() {
      _framing = next;
      switch (next) {
        case 'Wide':
          _focalMm = 24.0;
        case 'Medium':
          _focalMm = 35.0;
        case 'Close-up':
          _focalMm = 85.0;
        case 'Aerial':
          _focalMm = 18.0;
      }
    });
  }

  Future<void> _addShotDialog() async {
    final textCtrl = TextEditingController(text: 'Shot 0${_shots.length + 1}');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final dc = LokaraColors.of(ctx);
        return AlertDialog(
          backgroundColor: dc.elevatedSurfaceMiddle,
          title: Text('New Camera Shot', style: TextStyle(color: dc.heading)),
          content: TextField(
            controller: textCtrl,
            autofocus: true,
            style: TextStyle(color: dc.textPrimary),
            decoration: const InputDecoration(labelText: 'Shot name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (!mounted || name == null || name.isEmpty) return;
    setState(() {
      _shots.add(
        _CameraShot(
          name: name,
          durationSec: 4.0,
          asset: 'assets/concept/home/proj_future_city.jpg',
        ),
      );
      _selectedShotIdx = _shots.length - 1;
    });
  }

  String _fmtSec(double sec) {
    final total = sec.round();
    final mins = total ~/ 60;
    final rem = total % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final shot = _activeShot;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _CameraStudioHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // VIEWFINDER PREVIEW
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        height: 220,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(21),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform.scale(
                                scale: (_focalMm / 35.0).clamp(0.88, 1.45),
                                child: Image.asset(
                                  shot.asset,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              CustomPaint(
                                painter: _ViewfinderGridPainter(
                                  lineColor: c.heading.withValues(alpha: 0.28),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0.0, 0.42, 1.0],
                                    colors: [
                                      c.backgroundStart.withValues(alpha: 0.68),
                                      c.backgroundStart.withValues(alpha: 0.0),
                                      c.backgroundStart.withValues(alpha: 0.84),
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
                                    _HudPill(label: shot.name, tint: gold),
                                    _HudPill(
                                      label: '${_focalMm.round()} mm',
                                      tint: c.info,
                                    ),
                                    _HudPill(label: '16:9', tint: c.heading),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 10,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'f/${_aperture.toStringAsFixed(1)} · Focus ${_focusDistM.round()} m',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      '${_fmtSec(_pathSec)} / 0:09',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: c.textPrimary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final (idx, mode) in [
                          (0, 'Orbit'),
                          (1, 'Free-fly'),
                          (2, 'Track'),
                        ]) ...[
                          if (idx > 0) const SizedBox(width: 7),
                          Expanded(
                            child: _CamPill(
                              label: mode,
                              selected: _camMode == mode,
                              onTap: () => setState(() => _camMode = mode),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    // SHOTS STRIP
                    const LokaraSectionTitleBar(title: 'Shots'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 86,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < _shots.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            SizedBox(
                              width: 112,
                              child: LokaraBevelCard(
                                borderRadius: 16,
                                lipHeight: 3,
                                goldTrim: i == _selectedShotIdx,
                                customBorderColor: i == _selectedShotIdx
                                    ? gold
                                    : null,
                                padding: const EdgeInsets.all(6),
                                onTap: () =>
                                    setState(() => _selectedShotIdx = i),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.asset(
                                          _shots[i].asset,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            _shots[i].name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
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
                                          '${_shots[i].durationSec.toStringAsFixed(1)} s',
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
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 92,
                            child: LokaraBevelCard(
                              borderRadius: 16,
                              lipHeight: 3,
                              padding: const EdgeInsets.all(6),
                              onTap: _addShotDialog,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  LokaraThemeIconBadge(
                                    icon: Icons.add_rounded,
                                    tint: c.accentLight,
                                    size: 32,
                                    circular: true,
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'New Shot',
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
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // LENS AND FRAMING
                    const LokaraSectionTitleBar(title: 'Lens and Framing'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (final (idx, preset) in [
                                (0, 'Wide'),
                                (1, 'Medium'),
                                (2, 'Close-up'),
                                (3, 'Aerial'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _CamPill(
                                    label: preset,
                                    selected: _framing == preset,
                                    onTap: () => _selectFraming(preset),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          _CamSlider(
                            label: 'Focal Length',
                            valueLabel: '${_focalMm.round()} mm',
                            value: _focalMm,
                            min: 14,
                            max: 120,
                            onChanged: (v) => setState(() => _focalMm = v),
                          ),
                          _CamSlider(
                            label: 'Depth of Field',
                            valueLabel: '${_aperture.toStringAsFixed(1)} f/',
                            value: _aperture,
                            min: 1.4,
                            max: 16.0,
                            onChanged: (v) => setState(() => _aperture = v),
                          ),
                          _CamSlider(
                            label: 'Focus Distance',
                            valueLabel: '${_focusDistM.round()} m',
                            value: _focusDistM,
                            min: 1,
                            max: 80,
                            onChanged: (v) => setState(() => _focusDistM = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // CAMERA MOVEMENT
                    const LokaraSectionTitleBar(title: 'Camera Movement'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < _movements.length; i++) ...[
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
                                final (title, desc, icon) = _movements[i];
                                final selected = title == _movement;
                                return InkWell(
                                  onTap: () =>
                                      setState(() => _movement = title),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        LokaraThemeIconBadge(
                                          icon: icon,
                                          tint: selected ? gold : c.info,
                                          size: 30,
                                        ),
                                        const SizedBox(width: 10),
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
                                                      fontWeight:
                                                          FontWeight.w600,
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
                                                      fontSize: 10.8,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (selected)
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 18,
                                            color: gold,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // CAMERA PATH
                    const LokaraSectionTitleBar(title: 'Camera Path'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final mark in const [
                                '0:00',
                                '0:02',
                                '0:04',
                                '0:06',
                                '0:09',
                              ])
                                Text(
                                  mark,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: c.textMuted,
                                        fontSize: 10,
                                      ),
                                ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 5,
                              activeTrackColor: c.warning,
                              inactiveTrackColor: c.cardBorder.withValues(
                                alpha: 0.35,
                              ),
                              thumbColor: c.heading,
                            ),
                            child: Slider(
                              value: _pathSec,
                              min: 0,
                              max: 9,
                              onChanged: (v) => setState(() => _pathSec = v),
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final k in _keyframes)
                                _HudPill(label: 'KF ${_fmtSec(k)}', tint: gold),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 42),
                                    foregroundColor: c.heading,
                                    side: BorderSide(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                  ),
                                  onPressed: () {
                                    ScaffoldMessenger.maybeOf(
                                      context,
                                    )?.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Previewing $_movement path (${_keyframes.length} keyframes).',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.play_circle_outline_rounded,
                                    size: 16,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Preview Path'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 42),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      if (!_keyframes.any(
                                        (k) => (k - _pathSec).abs() < 0.25,
                                      )) {
                                        _keyframes.add(_pathSec);
                                        _keyframes.sort();
                                      }
                                    });
                                  },
                                  icon: Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Add Keyframe'),
                                  ),
                                ),
                              ),
                            ],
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
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Sent "${shot.name}" to Timeline.',
                                  ),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.view_timeline_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Send to Timeline'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Save Shot',
                            icon: Icons.save_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Saved "${shot.name}" (${_focalMm.round()} mm · $_movement).',
                                  ),
                                ),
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

class _CameraStudioHeroHeader extends StatelessWidget {
  const _CameraStudioHeroHeader({this.onBack, this.onOpenSettings});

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
              alignment: const Alignment(0.85, 0.08),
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
                  Icons.videocam_rounded,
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
                        'Camera Studio',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 28,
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
              'Frame shots and direct camera moves',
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

class _ViewfinderGridPainter extends CustomPainter {
  const _ViewfinderGridPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 2; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ViewfinderGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

class _HudPill extends StatelessWidget {
  const _HudPill({required this.label, required this.tint});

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

class _CamPill extends StatelessWidget {
  const _CamPill({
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

class _CamSlider extends StatelessWidget {
  const _CamSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: c.warning,
            inactiveTrackColor: c.cardBorder.withValues(alpha: 0.35),
            thumbColor: c.heading,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
