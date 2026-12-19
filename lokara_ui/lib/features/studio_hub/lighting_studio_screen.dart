import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 13 (`LightingStudio.dc.html`) — 20-theme Lighting Studio built strictly
/// from [LokaraColorTokens], `LokaraAppEmblem`, and `LokaraThemeIconBadge` with
/// zero hardcoded colors and zero new image assets.
class LightingStudioScreen extends StatefulWidget {
  const LightingStudioScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

  @override
  State<LightingStudioScreen> createState() => _LightingStudioScreenState();
}

class _LightingStudioScreenState extends State<LightingStudioScreen> {
  String _mood = 'Golden';
  double _timeOfDayHr = 16.5;
  double _sunDirDeg = 235.0;
  double _sunIntensityPct = 80.0;
  bool _animateDayCycle = false;

  String _weather = 'Rain';
  double _weatherIntensityPct = 70.0;

  double _fogDensityPct = 35.0;
  double _cloudCoverPct = 60.0;
  final Set<String> _atmoEffects = {'God Rays'};

  String _shadows = 'Soft';
  bool _globalIllumination = true;

  String _envPreset = 'Sunset';
  double _ambientIntensityPct = 55.0;

  static const _weathers = <(String, IconData)>[
    ('Clear', Icons.wb_sunny_outlined),
    ('Cloudy', Icons.cloud_outlined),
    ('Rain', Icons.water_drop_outlined),
    ('Storm', Icons.thunderstorm_outlined),
    ('Snow', Icons.ac_unit_rounded),
    ('Mist', Icons.foggy),
  ];

  String _fmtHour(double hr) {
    final whole = hr.floor().clamp(0, 24);
    final mins = (((hr - whole) * 60).round()).clamp(0, 59);
    return '${whole.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
  }

  String get _moodDisplay => switch (_mood) {
    'Dawn' => 'Dawn',
    'Day' => 'Daylight',
    'Night' => 'Night',
    _ => 'Golden Hour',
  };

  void _selectMood(String next) {
    setState(() {
      _mood = next;
      switch (next) {
        case 'Dawn':
          _timeOfDayHr = 6.5;
          _sunDirDeg = 92;
          _sunIntensityPct = 58;
        case 'Day':
          _timeOfDayHr = 12.5;
          _sunDirDeg = 180;
          _sunIntensityPct = 95;
        case 'Night':
          _timeOfDayHr = 22.0;
          _sunDirDeg = 310;
          _sunIntensityPct = 22;
        default:
          _timeOfDayHr = 16.5;
          _sunDirDeg = 235;
          _sunIntensityPct = 80;
      }
    });
  }

  void _resetDefaults() {
    setState(() {
      _mood = 'Golden';
      _timeOfDayHr = 16.5;
      _sunDirDeg = 235;
      _sunIntensityPct = 80;
      _animateDayCycle = false;
      _weather = 'Rain';
      _weatherIntensityPct = 70;
      _fogDensityPct = 35;
      _cloudCoverPct = 60;
      _atmoEffects
        ..clear()
        ..add('God Rays');
      _shadows = 'Soft';
      _globalIllumination = true;
      _envPreset = 'Sunset';
      _ambientIntensityPct = 55;
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Lighting reset to Golden Hour defaults.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    final moodTint = switch (_mood) {
      'Dawn' => c.accentLight.withValues(alpha: 0.24),
      'Day' => c.info.withValues(alpha: 0.08),
      'Night' => c.backgroundStart.withValues(alpha: 0.56),
      _ => c.warning.withValues(alpha: 0.22),
    };

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _LightingHeroHeader(
                onBack: widget.onBack,
                onOpenSettings: widget.onOpenSettings,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ATMOSPHERE PREVIEW STAGE
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        height: 218,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(21),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/concept/create/create_environment.jpg',
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.35),
                              ),
                              ColoredBox(color: moodTint),
                              ColoredBox(
                                color: c.heading.withValues(
                                  alpha: (_fogDensityPct / 100.0) * 0.20,
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0.0, 0.45, 1.0],
                                    colors: [
                                      c.backgroundStart.withValues(alpha: 0.65),
                                      c.backgroundStart.withValues(alpha: 0.0),
                                      c.backgroundStart.withValues(alpha: 0.85),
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
                                    _LitPill(
                                      label:
                                          '$_moodDisplay · ${_fmtHour(_timeOfDayHr)}',
                                      tint: gold,
                                    ),
                                    _LitPill(
                                      label:
                                          '$_weather · Fog ${_fogDensityPct.round()}%',
                                      tint: c.info,
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 10,
                                child: Row(
                                  children: [
                                    for (final (idx, mood) in [
                                      (0, 'Dawn'),
                                      (1, 'Day'),
                                      (2, 'Golden'),
                                      (3, 'Night'),
                                    ]) ...[
                                      if (idx > 0) const SizedBox(width: 6),
                                      Expanded(
                                        child: _LitOption(
                                          label: mood,
                                          selected: _mood == mood,
                                          onTap: () => _selectMood(mood),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // SUN AND TIME
                    const LokaraSectionTitleBar(title: 'Sun and Time'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      child: Column(
                        children: [
                          _LitSlider(
                            label: 'Time of Day',
                            valueLabel: _fmtHour(_timeOfDayHr),
                            value: _timeOfDayHr,
                            min: 0,
                            max: 24,
                            onChanged: (v) => setState(() => _timeOfDayHr = v),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (final t in const [
                                  '00:00',
                                  '06:00',
                                  '12:00',
                                  '18:00',
                                  '24:00',
                                ])
                                  Text(
                                    t,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: c.textMuted,
                                          fontSize: 9.8,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                          _LitSlider(
                            label: 'Sun Direction',
                            valueLabel: '${_sunDirDeg.round()} °',
                            value: _sunDirDeg,
                            min: 0,
                            max: 360,
                            onChanged: (v) => setState(() => _sunDirDeg = v),
                          ),
                          _LitSlider(
                            label: 'Sun Intensity',
                            valueLabel: '${_sunIntensityPct.round()} %',
                            value: _sunIntensityPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _sunIntensityPct = v),
                          ),
                          Divider(
                            height: 12,
                            color: c.divider.withValues(alpha: 0.35),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Animate Day Cycle',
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
                                      'Moves the sun along the timeline',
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
                              Switch(
                                value: _animateDayCycle,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) =>
                                    setState(() => _animateDayCycle = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // WEATHER
                    const LokaraSectionTitleBar(title: 'Weather'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (var row = 0; row < 2; row++) ...[
                            if (row > 0) const SizedBox(height: 7),
                            Row(
                              children: [
                                for (var col = 0; col < 3; col++) ...[
                                  if (col > 0) const SizedBox(width: 7),
                                  Expanded(
                                    child: Builder(
                                      builder: (_) {
                                        final item = _weathers[row * 3 + col];
                                        final selected = item.$1 == _weather;
                                        return LokaraBevelCard(
                                          borderRadius: 14,
                                          lipHeight: 2,
                                          goldTrim: selected,
                                          customBorderColor: selected
                                              ? gold
                                              : null,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 8,
                                          ),
                                          onTap: () => setState(
                                            () => _weather = item.$1,
                                          ),
                                          child: Column(
                                            children: [
                                              LokaraThemeIconBadge(
                                                icon: item.$2,
                                                tint: selected ? gold : c.info,
                                                size: 30,
                                              ),
                                              const SizedBox(height: 4),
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
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 10.6,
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
                          const SizedBox(height: 10),
                          _LitSlider(
                            label: 'Weather Intensity',
                            valueLabel: '${_weatherIntensityPct.round()} %',
                            value: _weatherIntensityPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _weatherIntensityPct = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ATMOSPHERE AND FOG
                    const LokaraSectionTitleBar(title: 'Atmosphere and Fog'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _LitSlider(
                            label: 'Fog Density',
                            valueLabel: '${_fogDensityPct.round()} %',
                            value: _fogDensityPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _fogDensityPct = v),
                          ),
                          _LitSlider(
                            label: 'Cloud Cover',
                            valueLabel: '${_cloudCoverPct.round()} %',
                            value: _cloudCoverPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _cloudCoverPct = v),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Atmospheric Effects',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              for (final fx in const [
                                'God Rays',
                                'Dust',
                                'Fireflies',
                              ])
                                FilterChip(
                                  label: Text(fx),
                                  selected: _atmoEffects.contains(fx),
                                  selectedColor: c.chipSelected,
                                  backgroundColor: c.chipBackground,
                                  onSelected: (v) => setState(() {
                                    if (v) {
                                      _atmoEffects.add(fx);
                                    } else {
                                      _atmoEffects.remove(fx);
                                    }
                                  }),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // SHADOWS AND ILLUMINATION
                    const LokaraSectionTitleBar(
                      title: 'Shadows and Illumination',
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Shadows',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final (idx, s) in [
                                (0, 'Off'),
                                (1, 'Soft'),
                                (2, 'Sharp'),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: _LitOption(
                                    label: s,
                                    selected: _shadows == s,
                                    onTap: () => setState(() => _shadows = s),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Global Illumination',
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
                                      'Balanced approximation',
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
                              Switch(
                                value: _globalIllumination,
                                activeThumbColor: c.heading,
                                activeTrackColor: c.warning,
                                onChanged: (v) =>
                                    setState(() => _globalIllumination = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ENVIRONMENT LIGHTING
                    const LokaraSectionTitleBar(title: 'Environment Lighting'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final p in const [
                                'Sunset',
                                'Overcast',
                                'Night',
                                'Clear Day',
                              ])
                                ChoiceChip(
                                  label: Text(p),
                                  selected: _envPreset == p,
                                  selectedColor: c.chipSelected,
                                  backgroundColor: c.chipBackground,
                                  onSelected: (_) =>
                                      setState(() => _envPreset = p),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _LitSlider(
                            label: 'Ambient Intensity',
                            valueLabel: '${_ambientIntensityPct.round()} %',
                            value: _ambientIntensityPct,
                            min: 0,
                            max: 100,
                            onChanged: (v) =>
                                setState(() => _ambientIntensityPct = v),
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
                            onPressed: _resetDefaults,
                            icon: Icon(
                              Icons.restart_alt_rounded,
                              size: 16,
                              color: gold,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Reset Lighting'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Save Lighting',
                            icon: Icons.save_rounded,
                            minHeight: 46,
                            borderRadius: 15,
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Saved "$_moodDisplay" lighting ($_weather · Shadows: $_shadows).',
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

class _LightingHeroHeader extends StatelessWidget {
  const _LightingHeroHeader({this.onBack, this.onOpenSettings});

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
              alignment: const Alignment(0.90, -0.30),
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
                  Icons.wb_sunny_rounded,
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
                        'Lighting Studio',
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
              'Set the sun, sky, weather and mood',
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

class _LitPill extends StatelessWidget {
  const _LitPill({required this.label, required this.tint});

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

class _LitOption extends StatelessWidget {
  const _LitOption({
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

class _LitSlider extends StatelessWidget {
  const _LitSlider({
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
