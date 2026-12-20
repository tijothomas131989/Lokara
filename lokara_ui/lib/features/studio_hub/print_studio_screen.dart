import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 22 (`PrintStudio.dc.html`) — 20-theme 3D Print Studio built strictly
/// from [LokaraColorTokens], `LokaraConceptSubpageHeader`, and
/// `LokaraThemeIconBadge` with zero hardcoded colors and zero new image assets.
class PrintStudioScreen extends StatefulWidget {
  const PrintStudioScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

  @override
  State<PrintStudioScreen> createState() => _PrintStudioScreenState();
}

class _PrintStudioScreenState extends State<PrintStudioScreen> {
  String _viewMode = 'Model';
  String _exportFormat = '3MF';
  double _modelScale = 55;
  double _wallThickness = 1.2;
  bool _hollowModel = false;
  bool _addSupports = true;
  bool _flatBase = true;
  bool _wallFixed = false;
  int _rotationDeg = 0;
  bool _showMeasure = true;

  void _repairMesh() {
    setState(() {
      _wallFixed = true;
      if (_wallThickness < 1.2) _wallThickness = 1.2;
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text(
          'Mesh repaired: thin areas reinforced to minimum printable wall.',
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

    final scaleFactor = _modelScale / 55.0;
    final dimX = (82 * scaleFactor).round();
    final dimZ = (96 * scaleFactor).round();
    final baseVolume = 62 * scaleFactor * scaleFactor * scaleFactor;
    final estVolume = (_hollowModel ? baseVolume * 0.58 : baseVolume).round();
    final estFilament = (estVolume * 1.19).round();

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: '3D Print Studio',
                subtitle: 'Prepare models for printing',
                icon: Icons.view_in_ar_rounded,
                onBack: widget.onBack,
                onRightAction: widget.onOpenSettings,
                rightActionIcon: Icons.tune_rounded,
                rightActionTooltip: 'Settings',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // PRINT PREVIEW (PrintStudio.dc.html)
                    LokaraBevelCard(
                      highlight: true,
                      goldTrim: true,
                      borderRadius: 22,
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: SizedBox(
                              height: 196,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    'assets/concept/create/generate_world.jpg',
                                    fit: BoxFit.cover,
                                  ),
                                  CustomPaint(
                                    painter: _PrintBedOverlayPainter(
                                      gridColor: c.hudGlassBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                      boxColor: gold,
                                      shadeColor: c.backgroundStart,
                                      labelColor: c.heading,
                                      viewMode: _viewMode,
                                      showMeasure: _showMeasure,
                                      dimX: dimX,
                                      dimZ: dimZ,
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    top: 10,
                                    child: Container(
                                      height: 28,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        color: c.hudGlassSurface.withValues(
                                          alpha: 0.72,
                                        ),
                                        border: Border.all(
                                          color: c.hudGlassBorder.withValues(
                                            alpha: 0.5,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.view_in_ar_rounded,
                                            size: 13,
                                            color: gold,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Ark_Model.glb',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.hudGlassText,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 11,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 10,
                                    top: 10,
                                    child: Container(
                                      height: 28,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        color: c.hudGlassSurface.withValues(
                                          alpha: 0.72,
                                        ),
                                        border: Border.all(
                                          color: c.hudGlassBorder.withValues(
                                            alpha: 0.5,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        '148k triangles',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: c.hudGlassText,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ),
                                  ),
                                  if (_rotationDeg != 0)
                                    Positioned(
                                      left: 10,
                                      bottom: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          color: c.hudGlassSurface.withValues(
                                            alpha: 0.72,
                                          ),
                                        ),
                                        child: Text(
                                          'Rot $_rotationDeg°',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: c.hudGlassText,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 46,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    color: c.backgroundStart.withValues(
                                      alpha: 0.55,
                                    ),
                                    border: Border.all(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      for (final m in const [
                                        'Model',
                                        'Layers',
                                        'Supports',
                                      ])
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () =>
                                                setState(() => _viewMode = m),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 140,
                                              ),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                                gradient: _viewMode == m
                                                    ? LokaraConceptPalette.orbRingGradient(
                                                        context,
                                                      )
                                                    : null,
                                              ),
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  m,
                                                  maxLines: 1,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall
                                                      ?.copyWith(
                                                        color: _viewMode == m
                                                            ? c.backgroundStart
                                                            : c.textSecondary,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _SquareToolBtn(
                                tooltip: 'Rotate',
                                icon: Icons.rotate_right_rounded,
                                onTap: () => setState(
                                  () =>
                                      _rotationDeg = (_rotationDeg + 90) % 360,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _SquareToolBtn(
                                tooltip: 'Measure',
                                icon: Icons.straighten_rounded,
                                active: _showMeasure,
                                onTap: () => setState(
                                  () => _showMeasure = !_showMeasure,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // MESH VALIDATION
                    const LokaraSectionTitleBar(title: 'Mesh Validation'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          _ValidationRow(
                            icon: Icons.check_rounded,
                            tint: c.success,
                            title: 'Watertight',
                            subtitle: 'No holes in the surface',
                            badge: 'Passed',
                          ),
                          const SizedBox(height: 8),
                          _ValidationRow(
                            icon: Icons.check_rounded,
                            tint: c.success,
                            title: 'Non-manifold edges',
                            subtitle: '0 found',
                            badge: 'Passed',
                          ),
                          const SizedBox(height: 8),
                          _ValidationRow(
                            icon: _wallFixed
                                ? Icons.check_rounded
                                : Icons.warning_amber_rounded,
                            tint: _wallFixed ? c.success : c.warning,
                            title: 'Wall thickness',
                            subtitle: _wallFixed
                                ? 'All walls >= ${_wallThickness.toStringAsFixed(1)} mm'
                                : '3 thin areas under 0.8 mm',
                            badge: _wallFixed ? 'Passed' : null,
                            actionLabel: _wallFixed ? null : 'Fix',
                            onAction: _repairMesh,
                          ),
                          const SizedBox(height: 8),
                          _ValidationRow(
                            icon: Icons.warning_amber_rounded,
                            tint: c.warning,
                            title: 'Overhangs',
                            subtitle: 'Supports recommended',
                            badge: 'Check',
                            warmBadge: true,
                          ),
                          const SizedBox(height: 8),
                          _ValidationRow(
                            icon: Icons.check_rounded,
                            tint: c.success,
                            title: 'Surface normals',
                            subtitle: 'All facing outward',
                            badge: 'Passed',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PRINT SETTINGS
                    const LokaraSectionTitleBar(title: 'Print Settings'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Export format',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: c.backgroundStart.withValues(alpha: 0.55),
                              border: Border.all(
                                color: c.cardBorder.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                for (final fmt in const ['STL', '3MF', 'OBJ'])
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _exportFormat = fmt),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 140,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                          gradient: _exportFormat == fmt
                                              ? LokaraConceptPalette.orbRingGradient(
                                                  context,
                                                )
                                              : null,
                                        ),
                                        child: Text(
                                          fmt,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: _exportFormat == fmt
                                                    ? c.backgroundStart
                                                    : c.textSecondary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _PrintSlider(
                            label: 'Model Scale',
                            valueText: '${_modelScale.round()} %',
                            value: _modelScale,
                            min: 20,
                            max: 100,
                            onChanged: (v) => setState(() => _modelScale = v),
                          ),
                          const SizedBox(height: 8),
                          _PrintSlider(
                            label: 'Wall Thickness',
                            valueText:
                                '${_wallThickness.toStringAsFixed(1)} mm',
                            value: _wallThickness,
                            min: 0.4,
                            max: 3.0,
                            onChanged: (v) =>
                                setState(() => _wallThickness = v),
                          ),
                          const SizedBox(height: 10),
                          _PrintSwitchTile(
                            icon: Icons.view_in_ar_rounded,
                            tint: c.accentLight,
                            title: 'Hollow model',
                            subtitle: 'Saves material',
                            value: _hollowModel,
                            onChanged: (v) => setState(() => _hollowModel = v),
                          ),
                          const SizedBox(height: 8),
                          _PrintSwitchTile(
                            icon: Icons.layers_rounded,
                            tint: c.info,
                            title: 'Add supports',
                            subtitle: 'Where overhangs need them',
                            value: _addSupports,
                            onChanged: (v) => setState(() => _addSupports = v),
                          ),
                          const SizedBox(height: 8),
                          _PrintSwitchTile(
                            icon: Icons.foundation_rounded,
                            tint: c.accent,
                            title: 'Flat base',
                            subtitle: 'Sits flat on the bed',
                            value: _flatBase,
                            onChanged: (v) => setState(() => _flatBase = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ESTIMATE
                    const LokaraSectionTitleBar(title: 'Estimate'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          for (final (idx, val, lbl) in [
                            (0, '$estVolume cm³', 'Volume'),
                            (1, '$estFilament g', 'Filament'),
                            (2, '$dimX×$dimX×$dimZ', 'Size in mm'),
                          ]) ...[
                            if (idx > 0) const SizedBox(width: 7),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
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
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      lbl,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textSecondary,
                                            fontSize: 10.5,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ACTION BAR
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              foregroundColor: c.heading,
                              side: BorderSide(
                                color: c.cardBorder.withValues(alpha: 0.55),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: _repairMesh,
                            icon: Icon(
                              Icons.build_outlined,
                              size: 16,
                              color: c.info,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Repair Mesh'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LokaraBevelButton(
                            label: 'Export $_exportFormat',
                            icon: Icons.file_upload_outlined,
                            minHeight: 48,
                            borderRadius: 15,
                            onPressed: () {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Prepared Ark_Model.${_exportFormat.toLowerCase()} ($dimX×$dimX×$dimZ mm, $estFilament g).',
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

class _SquareToolBtn extends StatelessWidget {
  const _SquareToolBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            color: c.backgroundStart.withValues(alpha: 0.62),
            border: Border.all(
              color: active ? gold : c.cardBorder.withValues(alpha: 0.45),
            ),
          ),
          child: Icon(icon, size: 20, color: active ? gold : c.info),
        ),
      ),
    );
  }
}

class _ValidationRow extends StatelessWidget {
  const _ValidationRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    this.badge,
    this.warmBadge = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final String? badge;
  final bool warmBadge;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final badgeColor = warmBadge ? c.warning : c.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: c.backgroundStart.withValues(alpha: 0.45),
      ),
      child: Row(
        children: [
          LokaraThemeIconBadge(icon: icon, tint: tint, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (actionLabel != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(52, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: c.heading,
                side: BorderSide(color: c.cardBorder.withValues(alpha: 0.55)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onAction,
              child: Text(actionLabel!, style: const TextStyle(fontSize: 11.5)),
            )
          else if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: badgeColor.withValues(alpha: 0.22),
                border: Border.all(color: badgeColor.withValues(alpha: 0.65)),
              ),
              child: Text(
                badge!,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: badgeColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 10.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PrintSlider extends StatelessWidget {
  const _PrintSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
            ),
            Text(
              valueText,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: gold, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: c.success,
            inactiveTrackColor: c.backgroundStart.withValues(alpha: 0.65),
            thumbColor: gold,
            overlayColor: gold.withValues(alpha: 0.2),
            trackHeight: 7,
          ),
          child: Slider(value: value, min: min, max: max, onChanged: onChanged),
        ),
      ],
    );
  }
}

class _PrintSwitchTile extends StatelessWidget {
  const _PrintSwitchTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: c.backgroundStart.withValues(alpha: 0.45),
      ),
      child: Row(
        children: [
          LokaraThemeIconBadge(icon: icon, tint: tint, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, fontSize: 10.5),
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
      ),
    );
  }
}

class _PrintBedOverlayPainter extends CustomPainter {
  const _PrintBedOverlayPainter({
    required this.gridColor,
    required this.boxColor,
    required this.shadeColor,
    required this.labelColor,
    required this.viewMode,
    required this.showMeasure,
    required this.dimX,
    required this.dimZ,
  });

  final Color gridColor;
  final Color boxColor;
  final Color shadeColor;
  final Color labelColor;
  final String viewMode;
  final bool showMeasure;
  final int dimX;
  final int dimZ;

  @override
  void paint(Canvas canvas, Size size) {
    // Bottom print bed fade
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.56, size.width, size.height * 0.44),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                shadeColor.withValues(alpha: 0.0),
                shadeColor.withValues(alpha: 0.90),
              ],
            ).createShader(
              Rect.fromLTWH(
                0,
                size.height * 0.56,
                size.width,
                size.height * 0.44,
              ),
            ),
    );

    // Perspective bed grid lines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final topY = size.height * 0.66;
    for (var i = 0; i <= 6; i++) {
      final t = i / 6.0;
      final bx = size.width * t;
      final tx = size.width * (0.24 + 0.52 * t);
      canvas.drawLine(Offset(tx, topY), Offset(bx, size.height), gridPaint);
    }
    for (final frac in const [0.68, 0.76, 0.85, 0.94]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Optional layer lines when viewing Layers mode
    if (viewMode == 'Layers') {
      final layerPaint = Paint()
        ..color = boxColor.withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      for (var y = size.height * 0.28; y < size.height * 0.80; y += 7) {
        canvas.drawLine(
          Offset(size.width * 0.25, y),
          Offset(size.width * 0.75, y),
          layerPaint,
        );
      }
    }

    // Optional support struts when viewing Supports mode
    if (viewMode == 'Supports') {
      final supPaint = Paint()
        ..color = boxColor.withValues(alpha: 0.75)
        ..strokeWidth = 2;
      for (final fx in const [0.32, 0.42, 0.58, 0.68]) {
        canvas.drawLine(
          Offset(size.width * fx, size.height * 0.48),
          Offset(size.width * fx, size.height * 0.82),
          supPaint,
        );
      }
    }

    if (showMeasure) {
      final rect = Rect.fromLTWH(
        size.width * 0.25,
        size.height * 0.26,
        size.width * 0.50,
        size.height * 0.56,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = boxColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final tpX = TextPainter(
        text: TextSpan(
          text: 'X $dimX mm',
          style: TextStyle(
            color: labelColor,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tpX.paint(canvas, Offset(rect.center.dx - tpX.width / 2, rect.top - 14));

      final tpZ = TextPainter(
        text: TextSpan(
          text: 'Z $dimZ mm',
          style: TextStyle(
            color: labelColor,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(rect.right + 12, rect.center.dy - tpZ.width / 2);
      canvas.rotate(1.5708);
      tpZ.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PrintBedOverlayPainter oldDelegate) =>
      oldDelegate.viewMode != viewMode ||
      oldDelegate.showMeasure != showMeasure ||
      oldDelegate.dimX != dimX ||
      oldDelegate.dimZ != dimZ ||
      oldDelegate.boxColor != boxColor;
}
