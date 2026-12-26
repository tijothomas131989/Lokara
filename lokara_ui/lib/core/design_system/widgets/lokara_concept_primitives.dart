import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/lokara_color_tokens.dart';
import '../theme/lokara_gradients.dart';

/// Shared theme-aware gold/accent metallic helpers derived purely from
/// [LokaraColorTokens] so every concept page adapts across all 20 themes
/// (10 families × Light/Dark) with zero hardcoded colors.
abstract final class LokaraConceptPalette {
  static Color goldHighlight(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark
        ? Color.lerp(c.heading, c.warning, 0.35)!
        : Color.lerp(c.warning, c.textPrimary, 0.15)!;
  }

  static Color goldMid(BuildContext context) =>
      LokaraColors.of(context).warning;

  static Color goldDeep(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Color.lerp(c.warning, isDark ? c.backgroundStart : c.heading, 0.42)!;
  }

  static Color goldBorder(BuildContext context, {double alpha = 0.58}) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return c.warning.withValues(alpha: isDark ? alpha : alpha * 0.82);
  }

  static LinearGradient wordmarkGradient(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.48, 1.0],
        colors: [
          Color.lerp(c.heading, c.warning, 0.25)!,
          c.warning,
          Color.lerp(c.warning, c.backgroundStart, 0.42)!,
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.55, 1.0],
      colors: [c.warning, Color.lerp(c.warning, c.heading, 0.42)!, c.heading],
    );
  }

  static LinearGradient orbRingGradient(BuildContext context) {
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0.0, 0.5, 1.0],
      colors: [goldHighlight(context), goldMid(context), goldDeep(context)],
    );
  }

  static LinearGradient progressGradient(BuildContext context) {
    final c = LokaraColors.of(context);
    return LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      stops: const [0.0, 0.55, 1.0],
      colors: [c.info, c.success, c.warning],
    );
  }

  static Color lipShadow(LokaraColorTokens c) =>
      Color.lerp(c.backgroundStart, c.cardShadow, 0.55)!;
}

/// Full-canvas 3-stop diagonal background with the two subtle ambient radial
/// glow orbs used across the LOKARA concept artboards.
class LokaraAmbientGlowBackdrop extends StatelessWidget {
  const LokaraAmbientGlowBackdrop({
    super.key,
    required this.child,
    this.showOrbs = true,
  });

  final Widget child;
  final bool showOrbs;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LokaraGradients.background(c)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showOrbs) ...[
            Positioned(
              left: -120,
              top: 560,
              child: IgnorePointer(
                child: Container(
                  width: 330,
                  height: 330,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        c.accent.withValues(alpha: isDark ? 0.34 : 0.14),
                        c.accent.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -130,
              top: 980,
              child: IgnorePointer(
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        c.warning.withValues(alpha: isDark ? 0.18 : 0.10),
                        c.warning.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          child,
        ],
      ),
    );
  }
}

/// Signature bevelled gradient card matching `Main.dc.html`:
/// 3-stop diagonal gradient, crisp outer border, gold-accent highlight option,
/// subtle top inner sheen, and grounded 3D bottom lip shadow.
class LokaraBevelCard extends StatefulWidget {
  const LokaraBevelCard({
    super.key,
    required this.child,
    this.highlight = false,
    this.goldTrim = false,
    this.customBorderColor,
    this.borderRadius = 18,
    this.borderWidth,
    this.padding = const EdgeInsets.all(10),
    this.onTap,
    this.semanticLabel,
    this.lipHeight = 4,
  });

  final Widget child;
  final bool highlight;
  final bool goldTrim;
  final Color? customBorderColor;
  final double borderRadius;
  final double? borderWidth;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final double lipHeight;

  @override
  State<LokaraBevelCard> createState() => _LokaraBevelCardState();
}

class _LokaraBevelCardState extends State<LokaraBevelCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderColor =
        widget.customBorderColor ??
        (widget.goldTrim || widget.highlight
            ? LokaraConceptPalette.goldBorder(
                context,
                alpha: widget.highlight ? 0.62 : 0.48,
              )
            : c.cardBorder.withValues(alpha: isDark ? 0.56 : 0.72));
    final effectiveBorderWidth =
        widget.borderWidth ?? (widget.highlight ? 1.5 : 1.0);
    final gradient = widget.highlight
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.48, 1.0],
            colors: [
              Color.lerp(c.cardEnd, c.accentLight, isDark ? 0.24 : 0.10)!,
              c.cardMiddle,
              c.cardStart,
            ],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.5, 1.0],
            colors: [c.cardEnd, c.cardMiddle, c.cardStart],
          );

    final innerContent = Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(
          color: effectiveBorderColor,
          width: effectiveBorderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: LokaraConceptPalette.lipShadow(c)
                .withValues(alpha: isDark ? 0.85 : 0.22),
            offset: Offset(0, widget.lipHeight),
            blurRadius: 0,
          ),
          BoxShadow(
            color: c.cardShadow.withValues(alpha: isDark ? 0.55 : 0.16),
            offset: const Offset(0, 10),
            blurRadius: 18,
          ),
          if (widget.highlight)
            BoxShadow(
              color: c.cardGlow.withValues(alpha: isDark ? 0.32 : 0.18),
              blurRadius: 22,
              spreadRadius: 0,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          math.max(0, widget.borderRadius - effectiveBorderWidth),
        ),
        child: Stack(
          children: [
            // Subtle top glass sheen mirroring CSS `inset 0 1px 0 rgba(...,0.28)`.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1.4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.hudGlassHighlight.withValues(
                    alpha: isDark ? 0.38 : 0.65,
                  ),
                ),
              ),
            ),
            Padding(padding: widget.padding, child: widget.child),
          ],
        ),
      ),
    );

    if (widget.onTap == null) return innerContent;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap?.call();
        },
        child: AnimatedScale(
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          scale: _pressed ? 0.97 : 1.0,
          child: innerContent,
        ),
      ),
    );
  }
}

/// Exact concept 3-column section header:
/// left gradient hairline fading into gold, centered bold title, right link.
class LokaraSectionTitleBar extends StatelessWidget {
  const LokaraSectionTitleBar({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [gold.withValues(alpha: 0.0), gold],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 6,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: c.heading,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: actionLabel != null && onAction != null
                ? InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onAction,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          actionLabel!,
                          maxLines: 1,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: c.accentLight,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

/// Tactile bevelled primary CTA button (`Continue`, `Create`, etc.).
class LokaraBevelButton extends StatelessWidget {
  const LokaraBevelButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.minHeight = 38,
    this.borderRadius = 13,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double minHeight;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: onPressed,
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              gradient: LokaraGradients.primaryAction(c),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: c.primaryActionBorder.withValues(
                  alpha: isDark ? 0.72 : 0.90,
                ),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: LokaraConceptPalette.lipShadow(c)
                      .withValues(alpha: isDark ? 0.85 : 0.25),
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
                BoxShadow(
                  color: c.primaryActionGlow.withValues(alpha: 0.45),
                  offset: const Offset(0, 6),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: c.primaryActionIcon),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.primaryActionIcon,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Recessed capsule progress bar with smooth theme-matched gradient fill.
class LokaraProgressBar extends StatelessWidget {
  const LokaraProgressBar({
    super.key,
    required this.fraction,
    this.height = 7,
    this.showGlow = true,
  });

  final double fraction;
  final double height;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clamped = fraction.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: isDark
            ? c.backgroundStart.withValues(alpha: 0.72)
            : c.divider.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: clamped <= 0.001
          ? const SizedBox.shrink()
          : LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: math.max(height, constraints.maxWidth * clamped),
                  height: height,
                  decoration: BoxDecoration(
                    gradient: LokaraConceptPalette.progressGradient(context),
                    borderRadius: BorderRadius.circular(height / 2),
                    boxShadow: showGlow
                        ? [
                            BoxShadow(
                              color: c.info.withValues(
                                alpha: isDark ? 0.55 : 0.25,
                              ),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
    );
  }
}

/// Circular gradient progress ring gauge matching `LOKARA Health`,
/// `Storage Usage`, and `Device Performance` cards.
class LokaraRingGauge extends StatelessWidget {
  const LokaraRingGauge({
    super.key,
    required this.value,
    required this.centerLabel,
    this.size = 62,
    this.strokeWidth = 7.5,
    this.warm = false,
    this.fontSize = 15,
  });

  final double value;
  final String centerLabel;
  final double size;
  final double strokeWidth;
  final bool warm;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark
        ? c.backgroundStart.withValues(alpha: 0.62)
        : c.divider.withValues(alpha: 0.45);
    final colors = warm
        ? [
            LokaraConceptPalette.goldHighlight(context),
            c.warning,
            LokaraConceptPalette.goldDeep(context),
          ]
        : [c.info, c.accentLight, c.success];

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingGaugePainter(
          fraction: value.clamp(0.0, 1.0),
          strokeWidth: strokeWidth,
          trackColor: trackColor,
          gradientColors: colors,
        ),
        child: Center(
          child: Text(
            centerLabel,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: c.heading,
              fontWeight: FontWeight.w800,
              fontSize: fontSize,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  const _RingGaugePainter({
    required this.fraction,
    required this.strokeWidth,
    required this.trackColor,
    required this.gradientColors,
  });

  final double fraction;
  final double strokeWidth;
  final Color trackColor;
  final List<Color> gradientColors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    if (fraction <= 0.001) return;
    final sweep = math.pi * 2 * fraction;
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [...gradientColors, gradientColors.first],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Top-right circular Notifications bell (with live badge) and gold-ringed
/// Profile & Settings avatar with gear badge. Reused on Home and future hero headers.
class LokaraConceptHeroTopButtons extends StatelessWidget {
  const LokaraConceptHeroTopButtons({
    super.key,
    required this.notificationCount,
    required this.onTapNotifications,
    required this.onTapProfileSettings,
  });

  final int notificationCount;
  final VoidCallback onTapNotifications;
  final VoidCallback onTapProfileSettings;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Notifications, $notificationCount new',
          child: Tooltip(
            message: 'Notifications',
            child: GestureDetector(
              onTap: onTapNotifications,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.hudGlassSurface.withValues(
                          alpha: isDark ? 0.72 : 0.90,
                        ),
                        border: Border.all(
                          color: c.hudGlassBorder.withValues(alpha: 0.65),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: c.cardShadow.withValues(alpha: 0.45),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.notifications_none_rounded,
                        color: c.hudGlassText,
                        size: 23,
                      ),
                    ),
                    if (notificationCount > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 19,
                            minHeight: 19,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: c.error,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: c.backgroundStart,
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: c.cardShadow.withValues(alpha: 0.45),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$notificationCount',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: c.textOnAccent,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10.5,
                                  height: 1.0,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        LokaraProfileSettingsOrb(onTap: onTapProfileSettings),
      ],
    );
  }
}

/// Global live notifier synced by `LokaraStudioController` so every main page's
/// top-right [LokaraProfileSettingsOrb] updates immediately when the user edits
/// their name or profile photo.
class LokaraProfileAvatarNotifier {
  LokaraProfileAvatarNotifier._();

  static final ValueNotifier<({String? avatarPath, String initials})> current =
      ValueNotifier<({String? avatarPath, String initials})>((
        avatarPath: null,
        initials: 'LK',
      ));

  static void update({String? avatarPath, required String initials}) {
    current.value = (avatarPath: avatarPath, initials: initials);
  }
}

/// Reusable circular Profile/Settings orb matching the concept design across
/// ALL main pages: displays the user's saved avatar photo (or initials/icon
/// fallback) with the small bottom-right settings gear badge.
class LokaraProfileSettingsOrb extends StatelessWidget {
  const LokaraProfileSettingsOrb({
    super.key,
    required this.onTap,
    this.size = 48,
    this.tooltip = 'Profile and settings',
  });

  final VoidCallback onTap;
  final double size;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final goldRing = LokaraConceptPalette.orbRingGradient(context);
    final badgeSize = (size * 0.44).clamp(18.0, 22.0);

    return ValueListenableBuilder<({String? avatarPath, String initials})>(
      valueListenable: LokaraProfileAvatarNotifier.current,
      builder: (context, profile, _) {
        final path = profile.avatarPath;
        final hasFile =
            path != null && path.isNotEmpty && File(path).existsSync();

        return Semantics(
          button: true,
          label: tooltip,
          child: Tooltip(
            message: tooltip,
            child: GestureDetector(
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: size,
                      height: size,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: goldRing,
                        boxShadow: [
                          BoxShadow(
                            color: c.warning.withValues(alpha: 0.42),
                            blurRadius: 14,
                          ),
                          BoxShadow(
                            color: c.cardShadow.withValues(alpha: 0.45),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: hasFile
                            ? Image.file(
                                File(path),
                                fit: BoxFit.cover,
                                errorBuilder: (errCtx, errObj, stackTrace) =>
                                    _fallbackCircle(
                                      context,
                                      c,
                                      profile.initials,
                                      size,
                                    ),
                              )
                            : _fallbackCircle(
                                context,
                                c,
                                profile.initials,
                                size,
                              ),
                      ),
                    ),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        width: badgeSize,
                        height: badgeSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: goldRing,
                          border: Border.all(
                            color: c.backgroundStart,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: c.cardShadow.withValues(alpha: 0.45),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.settings_rounded,
                          size: badgeSize * 0.56,
                          color: c.backgroundStart,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _fallbackCircle(
    BuildContext context,
    LokaraColorTokens c,
    String initials,
    double size,
  ) {
    final hasCustomInitials = initials.isNotEmpty && initials != 'LK';
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LokaraGradients.primaryAction(c),
      ),
      alignment: Alignment.center,
      child: hasCustomInitials
          ? Text(
              initials,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: c.primaryActionIcon,
                fontWeight: FontWeight.w800,
                fontSize: (size * 0.31).clamp(11.0, 16.0),
              ),
            )
          : Icon(
              Icons.person_outline_rounded,
              color: c.primaryActionIcon,
              size: (size * 0.48).clamp(18.0, 24.0),
            ),
    );
  }
}

/// Floating 3D pill bottom navigation bar matching `Main.dc.html` exactly:
/// 5 slots with an elevated gold-ringed `+ Create` orb in the center and a
/// glowing underline beneath the active destination.
class LokaraFloatingPillNav extends StatelessWidget {
  const LokaraFloatingPillNav({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    required this.labels,
  });

  /// Active visual slot: `0=Home`, `1=Projects`, `2=Create`, `3=Studio`, `4=Library`.
  /// Pass `-1` when viewing secondary screens (World Editor, Settings, etc.).
  final int activeTab;
  final ValueChanged<int> onSelectTab;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = LokaraConceptPalette.goldMid(context);
    final goldLight = LokaraConceptPalette.goldHighlight(context);
    final goldRing = LokaraConceptPalette.orbRingGradient(context);
    final inactiveColor = isDark ? c.navigationIcon : c.textSecondary;

    const icons = [
      (Icons.home_outlined, Icons.home_rounded),
      (Icons.folder_outlined, Icons.folder_rounded),
      (Icons.add_rounded, Icons.add_rounded),
      (Icons.view_in_ar_outlined, Icons.view_in_ar_rounded),
      (Icons.grid_view_outlined, Icons.grid_view_rounded),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 22, 12, 10),
        child: SizedBox(
          height: 76,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Floating pill body
              Container(
                height: 74,
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                decoration: BoxDecoration(
                  gradient: LokaraGradients.navigation(c),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: c.navigationBorder.withValues(
                      alpha: isDark ? 0.62 : 0.85,
                    ),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: LokaraConceptPalette.lipShadow(c)
                          .withValues(alpha: isDark ? 0.88 : 0.22),
                      offset: const Offset(0, 5),
                      blurRadius: 0,
                    ),
                    BoxShadow(
                      color: c.cardShadow.withValues(
                        alpha: isDark ? 0.62 : 0.20,
                      ),
                      offset: const Offset(0, 14),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(5, (i) {
                    if (i == 2) {
                      // Center Create label beneath the protruding orb.
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelectTab(2),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: isDark ? goldLight : c.heading,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                            ),
                          ),
                        ),
                      );
                    }

                    final selected = i == activeTab;
                    final fg = selected ? c.heading : inactiveColor;
                    final iconColor = selected ? gold : inactiveColor;
                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: selected,
                        label: labels[i],
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => onSelectTab(i),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 2),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  selected ? icons[i].$2 : icons[i].$1,
                                  size: 24,
                                  color: iconColor,
                                  shadows: selected
                                      ? [
                                          Shadow(
                                            color: gold.withValues(alpha: 0.78),
                                            blurRadius: 10,
                                          ),
                                        ]
                                      : null,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  labels[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: fg,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        fontSize: 11.5,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: selected ? 32 : 0,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(2),
                                    gradient: LinearGradient(
                                      colors: [
                                        gold.withValues(alpha: 0.0),
                                        gold,
                                        gold.withValues(alpha: 0.0),
                                      ],
                                    ),
                                    boxShadow: selected
                                        ? [
                                            BoxShadow(
                                              color: gold.withValues(
                                                alpha: 0.85,
                                              ),
                                              blurRadius: 8,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              // Protruding elevated gold-ringed `+ Create` orb
              Positioned(
                top: -22,
                child: Semantics(
                  button: true,
                  selected: activeTab == 2,
                  label: labels[2],
                  child: GestureDetector(
                    onTap: () => onSelectTab(2),
                    child: Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: goldRing,
                        boxShadow: [
                          BoxShadow(
                            color: gold.withValues(alpha: isDark ? 0.58 : 0.36),
                            blurRadius: 22,
                          ),
                          BoxShadow(
                            color: c.cardShadow.withValues(alpha: 0.55),
                            offset: const Offset(0, 8),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LokaraGradients.primaryAction(c),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 31,
                          color: c.primaryActionIcon,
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
    );
  }
}

/// Theme-adaptive, seamlessly blended LOKARA crest emblem.
///
/// Replaces harsh rounded-square `ClipRRect` icon stickers by zooming past the
/// dark outer corners and applying a smooth radial alpha feather mask + soft
/// ambient theme glow so the floating-island crest melts realistically into
/// every light or dark hero background across all 20 themes.
class LokaraAppEmblem extends StatelessWidget {
  const LokaraAppEmblem({
    super.key,
    required this.size,
    this.semanticLabel = 'LOKARA logo',
    this.showSubtleRim = false,
  });

  final double size;
  final String semanticLabel;
  final bool showSubtleRim;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft ambient halo matching theme accent & gold warmth.
          IgnorePointer(
            child: Container(
              width: size * 0.96,
              height: size * 0.96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    gold.withValues(alpha: isDark ? 0.34 : 0.24),
                    c.accentLight.withValues(alpha: isDark ? 0.16 : 0.12),
                    c.backgroundStart.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.52, 1.0],
                ),
              ),
            ),
          ),
          // Feathered circular emblem with zoomed crop to remove dark corners.
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => RadialGradient(
              radius: 0.5,
              stops: const [0.0, 0.54, 0.74, 0.90, 1.0],
              colors: [
                c.heading,
                c.heading,
                c.heading.withValues(alpha: 0.78),
                c.heading.withValues(alpha: 0.22),
                c.heading.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: ClipOval(
              child: Transform.scale(
                scale: 1.04,
                child: Image.asset(
                  'assets/icons/lokara_icon.png',
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  semanticLabel: semanticLabel,
                ),
              ),
            ),
          ),
          if (showSubtleRim)
            IgnorePointer(
              child: Container(
                width: size * 0.90,
                height: size * 0.90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: gold.withValues(alpha: isDark ? 0.42 : 0.34),
                    width: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Transparent, 20-theme-adaptive vector icon medallion.
///
/// Replaces opaque dark-bubble copied PNG icons (`quick_*.png`, `action_*.png`,
/// `tool_*.png`, `status_ai_brain.png`, `import_project.png`) so icons render
/// razor-sharp on any Light or Dark theme with zero sticker background boxes.
class LokaraThemeIconBadge extends StatelessWidget {
  const LokaraThemeIconBadge({
    super.key,
    required this.icon,
    required this.tint,
    this.size = 44,
    this.badgeIcon,
    this.circular = false,
  });

  final IconData icon;
  final Color tint;
  final double size;
  final IconData? badgeIcon;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = circular ? size : size * 0.32;
    final topColor = Color.lerp(tint, c.heading, isDark ? 0.22 : 0.10)!;
    final bottomColor = Color.lerp(tint, c.accent, isDark ? 0.32 : 0.18)!;

    return SizedBox(
      width: size + 6,
      height: size + 4,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Translucent radial glow — blends softly into frosted glass cards.
          IgnorePointer(
            child: Container(
              width: size * 1.12,
              height: size * 1.12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    tint.withValues(alpha: isDark ? 0.32 : 0.18),
                    tint.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          // 3D translucent jewel squircle / circle with specular rim.
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: circular ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circular ? null : BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  topColor.withValues(alpha: isDark ? 0.92 : 0.88),
                  bottomColor.withValues(alpha: isDark ? 0.90 : 0.84),
                ],
              ),
              border: Border.all(
                color: c.primaryActionIcon.withValues(
                  alpha: isDark ? 0.34 : 0.58,
                ),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: tint.withValues(alpha: isDark ? 0.42 : 0.26),
                  offset: const Offset(0, 4),
                  blurRadius: 10,
                ),
                BoxShadow(
                  color: c.cardShadow.withValues(alpha: isDark ? 0.45 : 0.18),
                  offset: const Offset(0, 2),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Subtle upper-left glass reflection sheen.
                Positioned(
                  left: 3,
                  right: 3,
                  top: 2,
                  height: size * 0.42,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(radius),
                        bottom: Radius.circular(size * 0.5),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          c.primaryActionIcon.withValues(alpha: 0.28),
                          c.primaryActionIcon.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Icon(icon, size: size * 0.54, color: c.primaryActionIcon),
              ],
            ),
          ),
          if (badgeIcon != null)
            Positioned(
              right: 0,
              bottom: -1,
              child: Container(
                width: (size * 0.38).clamp(14.0, 20.0),
                height: (size * 0.38).clamp(14.0, 20.0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LokaraConceptPalette.orbRingGradient(context),
                  border: Border.all(
                    color: c.elevatedSurfaceMiddle,
                    width: 1.4,
                  ),
                ),
                child: Icon(
                  badgeIcon,
                  size: (size * 0.24).clamp(9.0, 13.0),
                  color: c.backgroundStart,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared 20-theme hero header for concept subpages (Pages 16–22).
///
/// Uses masked `hero_bg.jpg`, circular glass Back/action buttons, feathered
/// [LokaraAppEmblem], gold icon + metallic gradient wordmark, and subtitle.
class LokaraConceptSubpageHeader extends StatelessWidget {
  const LokaraConceptSubpageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onBack,
    this.onRightAction,
    this.rightActionIcon = Icons.tune_rounded,
    this.rightActionTooltip = 'Settings',
    this.bgAlignment = const Alignment(0.92, 0.0),
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onBack;
  final VoidCallback? onRightAction;
  final IconData rightActionIcon;
  final String rightActionTooltip;
  final Alignment bgAlignment;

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
              alignment: bgAlignment,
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
          if (onRightAction != null)
            Positioned(
              right: 12,
              top: topInset + 10,
              child: rightActionTooltip == 'Settings'
                  ? LokaraProfileSettingsOrb(
                      onTap: onRightAction!,
                      size: 46,
                      tooltip: rightActionTooltip,
                    )
                  : Tooltip(
                      message: rightActionTooltip,
                      child: GestureDetector(
                        onTap: onRightAction,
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
                            rightActionIcon,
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
                  icon,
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
                        title,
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
              subtitle,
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

/// Real project viewport snapshot viewer (`cache/thumbnail.png`).
/// Falls back cleanly to a 20-theme procedural landscape placeholder when no
/// snapshot has been captured yet — never substitutes unrelated fantasy art.
class LokaraProjectSnapshot extends StatelessWidget {
  const LokaraProjectSnapshot({
    super.key,
    required this.snapshotPath,
    required this.title,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
    this.snapshotVersion = 0,
    this.showCenterIcon = false,
  });

  final String? snapshotPath;
  final String title;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final int snapshotVersion;
  final bool showCenterIcon;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    File? file;
    if (snapshotPath != null && snapshotPath!.isNotEmpty) {
      final candidate = File(snapshotPath!);
      if (candidate.existsSync()) {
        file = candidate;
      }
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: file != null
            ? Image.file(
                file,
                key: ValueKey('${file.path}_$snapshotVersion'),
                fit: BoxFit.cover,
                width: width,
                height: height,
                errorBuilder: (ctx, err, stack) => _fallback(ctx, c),
              )
            : _fallback(context, c),
      ),
    );
  }

  Widget _fallback(BuildContext context, LokaraColorTokens c) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(c.cardStart, c.info, 0.25)!,
            Color.lerp(c.backgroundStart, c.accent, 0.35)!,
          ],
        ),
      ),
      child: CustomPaint(
        painter: _MiniMountainSilhouettePainter(
          ridgeColor: c.heading.withValues(alpha: 0.22),
          peakColor: c.accentLight.withValues(alpha: 0.32),
        ),
        child: Center(
          child: showCenterIcon
              ? Icon(
                  Icons.landscape_rounded,
                  size: 30,
                  color: c.heading.withValues(alpha: 0.85),
                )
              : Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.landscape_rounded,
                        size: 24,
                        color: c.heading.withValues(alpha: 0.82),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No snapshot',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: c.textSecondary,
                          fontSize: 9.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _MiniMountainSilhouettePainter extends CustomPainter {
  const _MiniMountainSilhouettePainter({
    required this.ridgeColor,
    required this.peakColor,
  });

  final Color ridgeColor;
  final Color peakColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final far = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.68)
      ..lineTo(w * 0.28, h * 0.42)
      ..lineTo(w * 0.56, h * 0.60)
      ..lineTo(w * 0.82, h * 0.36)
      ..lineTo(w, h * 0.58)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(far, Paint()..color = ridgeColor);

    final near = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.82)
      ..lineTo(w * 0.34, h * 0.56)
      ..lineTo(w * 0.64, h * 0.78)
      ..lineTo(w * 0.90, h * 0.58)
      ..lineTo(w, h * 0.76)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(near, Paint()..color = peakColor);
  }

  @override
  bool shouldRepaint(covariant _MiniMountainSilhouettePainter old) =>
      old.ridgeColor != ridgeColor || old.peakColor != peakColor;
}
