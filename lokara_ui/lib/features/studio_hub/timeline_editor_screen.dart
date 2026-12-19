import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 12 (`TimelineEditor.dc.html`) — 20-theme Timeline Editor built strictly
/// from [LokaraColorTokens], `LokaraAppEmblem`, and `LokaraThemeIconBadge` with
/// zero hardcoded colors and zero new image assets.
class TimelineEditorScreen extends StatefulWidget {
  const TimelineEditorScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
    this.onSendToRender,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onSendToRender;

  @override
  State<TimelineEditorScreen> createState() => _TimelineEditorScreenState();
}

class _TimelineEditorScreenState extends State<TimelineEditorScreen> {
  double _playheadSec = 4.0;
  bool _playing = false;
  int _selectedClipIdx = 1;
  String _easing = 'Ease In-Out';
  String _transition = 'Dissolve';
  double _transitionDurSec = 0.5;
  double _musicVolPct = 70.0;
  double _sfxVolPct = 55.0;
  final List<double> _keyframes = [3.0, 5.0, 7.5];

  static const _clips = <(String, String, double, double)>[
    ('Shot 1 · Cliff Dawn', 'Establishing', 0.0, 3.0),
    ('Shot 2 · Ark Arrives', 'Orbit', 3.0, 7.5),
    ('Shot 3 · Storm Builds', 'Crane', 7.5, 13.0),
    ('Shot 4 · Rising Valley', 'Drone', 13.0, 18.0),
  ];

  static const _transitions = <(String, IconData)>[
    ('Cut', Icons.content_cut_rounded),
    ('Fade', Icons.gradient_rounded),
    ('Dissolve', Icons.blur_on_rounded),
    ('Wipe', Icons.compare_rounded),
  ];

  String _fmtClock(double sec) {
    final whole = sec.floor();
    final mins = whole ~/ 60;
    final rem = whole % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  String _fmtPrecise(double sec) {
    final whole = sec.floor();
    final tenths = ((sec - whole) * 10).round();
    final mins = whole ~/ 60;
    final rem = whole % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}.$tenths';
  }

  void _addKeyframe() {
    setState(() {
      if (!_keyframes.any((k) => (k - _playheadSec).abs() < 0.25)) {
        _keyframes.add(double.parse(_playheadSec.toStringAsFixed(1)));
        _keyframes.sort();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final activeClip = _clips[_selectedClipIdx];
    final clipLen = activeClip.$4 - activeClip.$3;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _TimelineHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // MONITOR PREVIEW
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 184,
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(21),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    'assets/concept/home/continue_lost_kingdom.jpg',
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
                                            alpha: 0.85,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    top: 10,
                                    child: Row(
                                      children: [
                                        _TimePill(
                                          label:
                                              'Shot ${_selectedClipIdx + 1} · ${activeClip.$2}',
                                          tint: gold,
                                        ),
                                        const Spacer(),
                                        _TimePill(
                                          label: '30 fps',
                                          tint: c.info,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 8,
                                    child: Row(
                                      children: [
                                        Text(
                                          '${_fmtClock(_playheadSec)} / 0:18',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const Spacer(),
                                        _TimePill(
                                          label: _playing ? 'Playing' : 'Ready',
                                          tint: _playing
                                              ? c.success
                                              : c.accentLight,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: 'Previous shot',
                                  onPressed: () => setState(() {
                                    _selectedClipIdx = (_selectedClipIdx - 1)
                                        .clamp(0, 3);
                                    _playheadSec = _clips[_selectedClipIdx].$3;
                                  }),
                                  icon: Icon(
                                    Icons.skip_previous_rounded,
                                    color: c.heading,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 136,
                                  child: LokaraBevelButton(
                                    label: _playing ? 'Pause' : 'Play',
                                    icon: _playing
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    minHeight: 40,
                                    borderRadius: 14,
                                    onPressed: () =>
                                        setState(() => _playing = !_playing),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: 'Next shot',
                                  onPressed: () => setState(() {
                                    _selectedClipIdx = (_selectedClipIdx + 1)
                                        .clamp(0, 3);
                                    _playheadSec = _clips[_selectedClipIdx].$3;
                                  }),
                                  icon: Icon(
                                    Icons.skip_next_rounded,
                                    color: c.heading,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // SCENE TIMELINE
                    const LokaraSectionTitleBar(title: 'Scene Timeline'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              _InlineStat(label: 'Duration 0:18'),
                              _InlineStat(label: '4 shots'),
                              _InlineStat(label: '7 tracks'),
                            ],
                          ),
                          const SizedBox(height: 8),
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
                              value: _playheadSec,
                              min: 0,
                              max: 18,
                              onChanged: (v) =>
                                  setState(() => _playheadSec = v),
                            ),
                          ),
                          // Visual shot lane blocks
                          Row(
                            children: [
                              for (var i = 0; i < _clips.length; i++) ...[
                                if (i > 0) const SizedBox(width: 4),
                                Expanded(
                                  flex: ((_clips[i].$4 - _clips[i].$3) * 10)
                                      .round(),
                                  child: GestureDetector(
                                    onTap: () => setState(() {
                                      _selectedClipIdx = i;
                                      _playheadSec = _clips[i].$3 + 0.5;
                                    }),
                                    child: Container(
                                      height: 36,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(9),
                                        color: i == _selectedClipIdx
                                            ? gold.withValues(alpha: 0.32)
                                            : c.accent.withValues(alpha: 0.25),
                                        border: Border.all(
                                          color: i == _selectedClipIdx
                                              ? gold
                                              : c.cardBorder.withValues(
                                                  alpha: 0.45,
                                                ),
                                          width: i == _selectedClipIdx
                                              ? 1.8
                                              : 1.0,
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Shot ${i + 1}',
                                          maxLines: 1,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 10.2,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          // 4 mini timeline tool buttons
                          Row(
                            children: [
                              for (final (idx, label, icon, tint) in [
                                (0, 'Split', Icons.content_cut_rounded, c.info),
                                (1, 'Copy', Icons.copy_rounded, c.accentLight),
                                (
                                  2,
                                  'Transition',
                                  Icons.blur_on_rounded,
                                  c.warning,
                                ),
                                (
                                  3,
                                  'Delete',
                                  Icons.delete_outline_rounded,
                                  c.error,
                                ),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: LokaraBevelCard(
                                    borderRadius: 13,
                                    lipHeight: 2,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 7,
                                    ),
                                    onTap: () {
                                      ScaffoldMessenger.maybeOf(
                                        context,
                                      )?.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '$label action queued on ${activeClip.$1}.',
                                          ),
                                        ),
                                      );
                                    },
                                    child: Column(
                                      children: [
                                        Icon(icon, size: 17, color: tint),
                                        const SizedBox(height: 3),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            label,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 10.2,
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

                    // SELECTED CLIP
                    const LokaraSectionTitleBar(title: 'Selected Clip'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            activeClip.$1,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Shots track',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textMuted, fontSize: 11),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (final (idx, lbl, val) in [
                                (0, 'Start', _fmtPrecise(activeClip.$3)),
                                (
                                  1,
                                  'Length',
                                  '${clipLen.toStringAsFixed(1)} s',
                                ),
                                (2, 'Ends', _fmtPrecise(activeClip.$4)),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 7),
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
                                        Text(
                                          lbl,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textMuted,
                                                fontSize: 10,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Easing',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, mode) in [
                                (0, 'Linear'),
                                (1, 'Ease In-Out'),
                                (2, 'Bounce'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _TmPill(
                                    label: mode,
                                    selected: _easing == mode,
                                    onTap: () => setState(() => _easing = mode),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Keyframes',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final k in _keyframes)
                                _TimePill(label: _fmtPrecise(k), tint: c.info),
                              ActionChip(
                                backgroundColor: c.backgroundStart.withValues(
                                  alpha: 0.35,
                                ),
                                side: BorderSide(color: gold),
                                label: Text(
                                  '+ Key',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color:
                                            LokaraConceptPalette.goldHighlight(
                                              context,
                                            ),
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                onPressed: _addKeyframe,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // TRANSITIONS
                    const LokaraSectionTitleBar(title: 'Transitions'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (var i = 0; i < _transitions.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: LokaraBevelCard(
                                    borderRadius: 14,
                                    lipHeight: 2,
                                    goldTrim: _transitions[i].$1 == _transition,
                                    customBorderColor:
                                        _transitions[i].$1 == _transition
                                        ? gold
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 7,
                                    ),
                                    onTap: () => setState(
                                      () => _transition = _transitions[i].$1,
                                    ),
                                    child: Column(
                                      children: [
                                        LokaraThemeIconBadge(
                                          icon: _transitions[i].$2,
                                          tint:
                                              _transitions[i].$1 == _transition
                                              ? gold
                                              : c.accentLight,
                                          size: 28,
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            _transitions[i].$1,
                                            maxLines: 1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 10.2,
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
                          const SizedBox(height: 10),
                          _AudioSliderRow(
                            label: 'Duration',
                            valueLabel:
                                '${_transitionDurSec.toStringAsFixed(1)} s',
                            value: _transitionDurSec,
                            min: 0.1,
                            max: 2.0,
                            onChanged: (v) =>
                                setState(() => _transitionDurSec = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // AUDIO TRACKS
                    const LokaraSectionTitleBar(title: 'Audio Tracks'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          _AudioSliderRow(
                            label: 'Music · Epic Rain Theme',
                            valueLabel: '${_musicVolPct.round()} %',
                            value: _musicVolPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) => setState(() => _musicVolPct = v),
                          ),
                          _AudioSliderRow(
                            label: 'Effects',
                            valueLabel: '${_sfxVolPct.round()} %',
                            value: _sfxVolPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) => setState(() => _sfxVolPct = v),
                          ),
                          const SizedBox(height: 8),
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
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Add Music picker queued.',
                                            ),
                                          ),
                                        );
                                  },
                                  icon: const Icon(
                                    Icons.music_note_rounded,
                                    size: 16,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Add Music'),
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
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Add Sound SFX picker queued.',
                                            ),
                                          ),
                                        );
                                  },
                                  icon: Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Add Sound'),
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
                                    'Previewing scene ($_transition · $_easing).',
                                  ),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.play_circle_outline_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Preview Scene'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Send to Render',
                            icon: Icons.movie_filter_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: () {
                              if (widget.onSendToRender != null) {
                                widget.onSendToRender!();
                                return;
                              }
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Queued scene in Render Studio.',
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

class _TimelineHeroHeader extends StatelessWidget {
  const _TimelineHeroHeader({this.onBack, this.onOpenSettings});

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
              alignment: const Alignment(0.90, 0.14),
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
                  Icons.view_timeline_rounded,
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
                        'Timeline Editor',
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
              'Arrange shots, motion and sound',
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

class _TimePill extends StatelessWidget {
  const _TimePill({required this.label, required this.tint});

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

class _InlineStat extends StatelessWidget {
  const _InlineStat({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: c.textSecondary,
        fontWeight: FontWeight.w700,
        fontSize: 10.8,
      ),
    );
  }
}

class _TmPill extends StatelessWidget {
  const _TmPill({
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

class _AudioSliderRow extends StatelessWidget {
  const _AudioSliderRow({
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
