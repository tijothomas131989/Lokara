import 'package:flutter/material.dart';

import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 8 (`WorldEditor.dc.html`) modular concept widgets.
///
/// Built strictly from `LokaraColors.of(context)`, `LokaraConceptPalette`,
/// `LokaraAppEmblem`, and `LokaraThemeIconBadge` with zero hardcoded colors so
/// every element adapts cleanly across all 20 app themes (`10 families × Light/Dark`).

class WorldEditorHeroHeader extends StatelessWidget {
  const WorldEditorHeroHeader({super.key, this.onBack, this.onOpenSettings});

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
              alignment: const Alignment(0.95, 0.18),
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
              child: _HeaderGlassButton(
                tooltip: 'Back',
                icon: Icons.chevron_left_rounded,
                iconSize: 26,
                onTap: onBack!,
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
              child: _HeaderGlassButton(
                tooltip: 'Settings',
                icon: Icons.tune_rounded,
                onTap: onOpenSettings!,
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
                  Icons.terrain_rounded,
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
                        'World Editor',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 28,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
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
              'Sculpt, place and shape your world',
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

class _HeaderGlassButton extends StatelessWidget {
  const _HeaderGlassButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconSize = 21,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.hudGlassSurface.withValues(alpha: isDark ? 0.72 : 0.90),
            border: Border.all(color: c.hudGlassBorder.withValues(alpha: 0.65)),
          ),
          child: Icon(icon, size: iconSize, color: c.hudGlassText),
        ),
      ),
    );
  }
}

class WorldEditorTransformBar extends StatelessWidget {
  const WorldEditorTransformBar({
    super.key,
    required this.selectedName,
    required this.gizmoMode,
    required this.onSelectGizmo,
    this.fpsLabel = '60 fps',
  });

  final String selectedName;
  final String gizmoMode;
  final ValueChanged<String> onSelectGizmo;
  final String fpsLabel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 3,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: c.backgroundStart.withValues(alpha: 0.55),
                  border: Border.all(
                    color: c.cardBorder.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.videocam_outlined, size: 12, color: c.info),
                    const SizedBox(width: 4),
                    Text(
                      'Perspective',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w600,
                        fontSize: 10.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: c.success.withValues(alpha: 0.18),
                  border: Border.all(color: c.success.withValues(alpha: 0.55)),
                ),
                child: Text(
                  fpsLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.success,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Selected · $selectedName',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.textSecondary,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (idx, id, label, icon) in [
                (0, 'move', 'Move', Icons.open_with_rounded),
                (1, 'rotate', 'Rotate', Icons.rotate_right_rounded),
                (2, 'scale', 'Scale', Icons.open_in_full_rounded),
              ]) ...[
                if (idx > 0) const SizedBox(width: 7),
                Expanded(
                  child: GestureDetector(
                    onTap: () => onSelectGizmo(id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: gizmoMode == id
                            ? LokaraConceptPalette.orbRingGradient(context)
                            : null,
                        color: gizmoMode == id
                            ? null
                            : c.backgroundStart.withValues(alpha: 0.45),
                        border: Border.all(
                          color: gizmoMode == id
                              ? gold
                              : c.cardBorder.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            icon,
                            size: 15,
                            color: gizmoMode == id
                                ? c.backgroundStart
                                : c.heading,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: gizmoMode == id
                                          ? c.backgroundStart
                                          : c.heading,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.8,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class WorldEditorToolsGrid extends StatelessWidget {
  const WorldEditorToolsGrid({
    super.key,
    required this.activeTool,
    required this.onSelectTool,
  });

  final String activeTool;
  final ValueChanged<String> onSelectTool;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    final tools = [
      ('Select', Icons.near_me_rounded, c.info),
      ('Terrain', Icons.terrain_rounded, c.warning),
      ('Paint', Icons.brush_rounded, c.accentLight),
      ('Objects', Icons.view_in_ar_rounded, c.accent),
      ('Water', Icons.water_rounded, c.info),
      ('Foliage', Icons.park_rounded, c.success),
      ('Paths', Icons.route_rounded, c.warning),
      ('Anchors', Icons.push_pin_outlined, c.error),
    ];

    return Column(
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var col = 0; col < 4; col++) ...[
                if (col > 0) const SizedBox(width: 7),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final item = tools[row * 4 + col];
                      final selected = item.$1 == activeTool;
                      return LokaraBevelCard(
                        borderRadius: 16,
                        lipHeight: 3,
                        goldTrim: selected,
                        customBorderColor: selected ? gold : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 6,
                        ),
                        onTap: () => onSelectTool(item.$1),
                        semanticLabel: item.$1,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            LokaraThemeIconBadge(
                              icon: item.$2,
                              tint: item.$3,
                              size: 34,
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.$1,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: selected
                                          ? c.heading
                                          : c.textPrimary,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      fontSize: 10.2,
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
      ],
    );
  }
}

class WorldEditorBrushCard extends StatelessWidget {
  const WorldEditorBrushCard({
    super.key,
    required this.brushMode,
    required this.brushSizeM,
    required this.strengthPct,
    required this.onBrushModeChanged,
    required this.onBrushSizeChanged,
    required this.onStrengthChanged,
  });

  final String brushMode;
  final double brushSizeM;
  final double strengthPct;
  final ValueChanged<String> onBrushModeChanged;
  final ValueChanged<double> onBrushSizeChanged;
  final ValueChanged<double> onStrengthChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        children: [
          Row(
            children: [
              for (final (idx, mode) in [
                (0, 'Raise'),
                (1, 'Lower'),
                (2, 'Smooth'),
                (3, 'Flatten'),
              ]) ...[
                if (idx > 0) const SizedBox(width: 6),
                Expanded(
                  child: GestureDetector(
                    onTap: () => onBrushModeChanged(mode),
                    child: Container(
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        gradient: mode == brushMode
                            ? LokaraConceptPalette.orbRingGradient(context)
                            : null,
                        color: mode == brushMode
                            ? null
                            : c.backgroundStart.withValues(alpha: 0.45),
                        border: Border.all(
                          color: mode == brushMode
                              ? gold
                              : c.cardBorder.withValues(alpha: 0.35),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          mode,
                          maxLines: 1,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: mode == brushMode
                                    ? c.backgroundStart
                                    : c.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _SliderRow(
            label: 'Brush Size',
            valueLabel: '${brushSizeM.round()} m',
            value: brushSizeM,
            min: 5,
            max: 120,
            onChanged: onBrushSizeChanged,
          ),
          _SliderRow(
            label: 'Strength',
            valueLabel: '${strengthPct.round()} %',
            value: strengthPct,
            min: 5,
            max: 100,
            onChanged: onStrengthChanged,
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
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

class WorldEditorLayersCard extends StatelessWidget {
  const WorldEditorLayersCard({
    super.key,
    required this.visibility,
    required this.onToggle,
  });

  final Map<String, bool> visibility;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final rows = [
      ('Terrain', '1 mesh', Icons.terrain_rounded, c.warning),
      ('Water', '3 bodies', Icons.water_rounded, c.info),
      ('Vegetation', '148 items', Icons.park_rounded, c.success),
      ('Props', '38 items', Icons.inventory_2_outlined, c.accent),
      ('Characters', '6 placed', Icons.person_outline_rounded, c.error),
      ('Lights', '4 lamps', Icons.light_mode_outlined, c.accentLight),
    ];

    return LokaraBevelCard(
      borderRadius: 20,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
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
                final (name, count, icon, tint) = rows[i];
                final visible = visibility[name] ?? true;
                return InkWell(
                  onTap: () => onToggle(name),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        LokaraThemeIconBadge(icon: icon, tint: tint, size: 30),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: visible ? c.heading : c.textMuted,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                              ),
                              Text(
                                visible ? count : 'hidden',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: c.textMuted,
                                      fontSize: 10.8,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          visible
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_outlined,
                          size: 19,
                          color: visible ? c.accentLight : c.textMuted,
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
    );
  }
}

class WorldEditorSelectedObjectCard extends StatelessWidget {
  const WorldEditorSelectedObjectCard({
    super.key,
    required this.name,
    required this.typeLabel,
    required this.x,
    required this.y,
    required this.z,
    required this.onDuplicate,
    required this.onSnap,
    required this.onDelete,
  });

  final String name;
  final String typeLabel;
  final double x;
  final double y;
  final double z;
  final VoidCallback onDuplicate;
  final VoidCallback onSnap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      highlight: true,
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LokaraThemeIconBadge(
                icon: Icons.water_rounded,
                tint: c.info,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      typeLabel,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _TransformVecRow(
            label: 'Position',
            vals: [
              ('X', x.toStringAsFixed(1)),
              ('Y', y.toStringAsFixed(1)),
              ('Z', z.toStringAsFixed(1)),
            ],
          ),
          const SizedBox(height: 6),
          const _TransformVecRow(
            label: 'Rotation',
            vals: [('X', '0°'), ('Y', '18°'), ('Z', '0°')],
          ),
          const SizedBox(height: 6),
          const _TransformVecRow(
            label: 'Scale',
            vals: [('X', '1.0'), ('Y', '1.4'), ('Z', '1.0')],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    foregroundColor: c.heading,
                    side: BorderSide(
                      color: c.cardBorder.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: onDuplicate,
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Duplicate'),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    foregroundColor: c.heading,
                    side: BorderSide(color: gold.withValues(alpha: 0.65)),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: onSnap,
                  icon: Icon(
                    Icons.center_focus_strong_rounded,
                    size: 14,
                    color: gold,
                  ),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Snap'),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    foregroundColor: c.error,
                    side: BorderSide(color: c.error.withValues(alpha: 0.72)),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 14),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Delete'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransformVecRow extends StatelessWidget {
  const _TransformVecRow({required this.label, required this.vals});

  final String label;
  final List<(String, String)> vals;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: c.textMuted,
              fontSize: 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (var i = 0; i < vals.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                color: c.backgroundStart.withValues(alpha: 0.45),
                border: Border.all(color: c.cardBorder.withValues(alpha: 0.30)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${vals[i].$1} ${vals[i].$2}',
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.6,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class WorldEditorAnchorsCard extends StatelessWidget {
  const WorldEditorAnchorsCard({
    super.key,
    required this.anchors,
    required this.onAddAnchor,
    required this.onSelectAnchor,
  });

  final List<String> anchors;
  final VoidCallback onAddAnchor;
  final ValueChanged<String> onSelectAnchor;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);
    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (final a in anchors)
            ActionChip(
              avatar: Icon(Icons.push_pin_rounded, size: 13, color: c.warning),
              backgroundColor: c.backgroundStart.withValues(alpha: 0.48),
              side: BorderSide(color: c.cardBorder.withValues(alpha: 0.42)),
              label: Text(
                a,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w600),
              ),
              onPressed: () => onSelectAnchor(a),
            ),
          ActionChip(
            avatar: Icon(Icons.add_rounded, size: 15, color: gold),
            backgroundColor: c.backgroundStart.withValues(alpha: 0.30),
            side: BorderSide(color: gold.withValues(alpha: 0.65)),
            label: Text(
              'Add anchor',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: LokaraConceptPalette.goldHighlight(context),
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: onAddAnchor,
          ),
        ],
      ),
    );
  }
}

class WorldEditorSceneBudgetCard extends StatelessWidget {
  const WorldEditorSceneBudgetCard({
    super.key,
    required this.triangleCount,
    required this.maxTriangles,
    required this.usedRamMb,
    required this.totalRamMb,
    required this.objectCount,
    required this.qualityLabel,
  });

  final int triangleCount;
  final int maxTriangles;
  final int usedRamMb;
  final int totalRamMb;
  final int objectCount;
  final String qualityLabel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final triFrac = (triangleCount / (maxTriangles <= 0 ? 1 : maxTriangles))
        .clamp(0.06, 1.0);
    final ramFrac = (usedRamMb / (totalRamMb <= 0 ? 1 : totalRamMb)).clamp(
      0.08,
      1.0,
    );
    final objFrac = (objectCount / 400.0).clamp(0.08, 1.0);

    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _BudgetBarRow(
            label: 'Triangles',
            valueText:
                '${triangleCount >= 1000 ? "${(triangleCount / 1000).toStringAsFixed(1)}K" : "$triangleCount"} / ${(maxTriangles / 1000).round()}K',
            fraction: triFrac,
          ),
          const SizedBox(height: 8),
          _BudgetBarRow(
            label: 'Memory',
            valueText:
                '${(usedRamMb / 1024).toStringAsFixed(1)} / ${(totalRamMb / 1024).toStringAsFixed(1)} GB',
            fraction: ramFrac,
          ),
          const SizedBox(height: 8),
          _BudgetBarRow(
            label: 'Objects',
            valueText: '$objectCount / 400',
            fraction: objFrac,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 14,
                color: c.success,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Within the $qualityLabel quality budget',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetBarRow extends StatelessWidget {
  const _BudgetBarRow({
    required this.label,
    required this.valueText,
    required this.fraction,
  });

  final String label;
  final String valueText;
  final double fraction;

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
              valueText,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LokaraProgressBar(fraction: fraction, height: 6),
      ],
    );
  }
}

/// Compact horizontal icon-only camera & viewport toolbar placed OUTSIDE/BELOW
/// the 3D viewport so terrain and models remain completely unobstructed.
class WorldEditorViewportIconBar extends StatelessWidget {
  const WorldEditorViewportIconBar({
    super.key,
    required this.cameraMode,
    required this.isFullscreen,
    required this.onSelectCameraMode,
    required this.onFocus,
    required this.onReset,
    required this.onReseed,
    required this.onCompare,
    required this.onToggleFullscreen,
  });

  final String cameraMode;
  final bool isFullscreen;
  final ValueChanged<String> onSelectCameraMode;
  final VoidCallback onFocus;
  final VoidCallback onReset;
  final VoidCallback onReseed;
  final VoidCallback onCompare;
  final VoidCallback onToggleFullscreen;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    Widget iconBtn({
      required String tooltip,
      required IconData icon,
      required VoidCallback onTap,
      bool active = false,
    }) {
      return Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          selected: active,
          label: tooltip,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 38,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: active
                    ? LokaraConceptPalette.orbRingGradient(context)
                    : null,
                color: active
                    ? null
                    : c.backgroundStart.withValues(alpha: 0.42),
                border: Border.all(
                  color: active ? gold : c.cardBorder.withValues(alpha: 0.36),
                ),
              ),
              child: Icon(
                icon,
                size: 18,
                color: active ? c.backgroundStart : c.heading,
              ),
            ),
          ),
        ),
      );
    }

    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 3,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconBtn(
              tooltip: 'Orbit',
              icon: Icons.threesixty_rounded,
              active: cameraMode == 'Orbit',
              onTap: () => onSelectCameraMode('Orbit'),
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: 'Pan',
              icon: Icons.pan_tool_alt_rounded,
              active: cameraMode == 'Pan',
              onTap: () => onSelectCameraMode('Pan'),
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: 'Free-Fly',
              icon: Icons.flight_rounded,
              active: cameraMode == 'Free-Fly',
              onTap: () => onSelectCameraMode('Free-Fly'),
            ),
            const SizedBox(width: 6),
            Container(
              width: 1,
              height: 22,
              color: c.divider.withValues(alpha: 0.45),
            ),
            const SizedBox(width: 6),
            iconBtn(
              tooltip: 'Focus',
              icon: Icons.center_focus_strong_rounded,
              onTap: onFocus,
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: 'Reset',
              icon: Icons.restart_alt_rounded,
              onTap: onReset,
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: 'Reseed',
              icon: Icons.casino_rounded,
              onTap: onReseed,
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: 'Compare 6.1',
              icon: Icons.compare_rounded,
              onTap: onCompare,
            ),
            const SizedBox(width: 5),
            iconBtn(
              tooltip: isFullscreen ? 'Exit Fullscreen' : 'Fullscreen',
              icon: isFullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              active: isFullscreen,
              onTap: onToggleFullscreen,
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated concept card for the **Paths** tool inside World Editor.
class WorldEditorPathsCard extends StatelessWidget {
  const WorldEditorPathsCard({
    super.key,
    required this.waypoints,
    required this.onAddWaypoint,
    required this.onRemoveWaypoint,
    required this.onFocusWaypoint,
    required this.onRebuildPath,
  });

  final List<String> waypoints;
  final VoidCallback onAddWaypoint;
  final ValueChanged<int> onRemoveWaypoint;
  final ValueChanged<String> onFocusWaypoint;
  final VoidCallback onRebuildPath;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraBevelCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            'Connected Roads, Bridges & Paths',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Add connected terrain waypoints to link settlements, bridges, and river trails.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (waypoints.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'No path waypoints yet.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted),
              ),
            )
          else
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < waypoints.length; i++)
                  InputChip(
                    avatar: Icon(Icons.route_rounded, size: 15, color: c.info),
                    label: Text(waypoints[i]),
                    backgroundColor: c.chipBackground,
                    onPressed: () => onFocusWaypoint(waypoints[i]),
                    onDeleted: () => onRemoveWaypoint(i),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAddWaypoint,
                  icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Add Waypoint'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LokaraBevelButton(
                  label: 'Rebuild Path',
                  icon: Icons.route_rounded,
                  minHeight: 40,
                  borderRadius: 12,
                  onPressed: onRebuildPath,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
