import 'package:flutter/material.dart';

import '../theme/lokara_color_tokens.dart';
import '../theme/lokara_gradients.dart';
import '../theme/lokara_theme_engine.dart';

enum LokaraCardType {
  /// Type A: Standard 3-stop theme gradient card
  standard,

  /// Type B: Stronger 3-stop gradient + glow + selected border
  highlight,

  /// Type C1: Optical HUD Glass for 3D Viewport toolbars
  hudGlass,

  /// Type C2: Theme-tinted Blueprint / Parchment for Story & World Logic
  blueprint,

  /// Type C3: Studio Folio surface for Project & Export headers
  folio,
}

/// Centralized Three-Class Card Component with restrained [LokaraMotion].
class LokaraCard extends StatefulWidget {
  const LokaraCard({
    super.key,
    required this.child,
    this.type = LokaraCardType.standard,
    this.selected = false,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
  });

  final Widget child;
  final LokaraCardType type;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  State<LokaraCard> createState() => _LokaraCardState();
}

class _LokaraCardState extends State<LokaraCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final duration = LokaraMotion.effectiveDuration(context, LokaraMotion.fast);

    final decoration = switch (widget.type) {
      LokaraCardType.standard => BoxDecoration(
        gradient: LokaraGradients.card(c),
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(
          color: widget.selected ? c.cardSelectedBorder : c.cardBorder,
          width: widget.selected ? 1.8 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: widget.selected ? c.cardGlow : c.cardShadow,
            blurRadius: widget.selected ? 16 : 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      LokaraCardType.highlight => BoxDecoration(
        gradient: LokaraGradients.highlightCard(c),
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: c.cardSelectedBorder, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: c.cardGlow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      LokaraCardType.hudGlass => BoxDecoration(
        color: c.hudGlassSurface,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: c.hudGlassBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: c.hudGlassHighlight,
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      LokaraCardType.blueprint => BoxDecoration(
        color: c.blueprintBase,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: c.blueprintRuleLine, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: c.blueprintGridTint,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      LokaraCardType.folio => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.5, 1.0],
          colors: [c.folioHighlight, c.folioBase, c.folioShadow],
        ),
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: c.folioBorder, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: c.cardShadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
    };

    Widget card = AnimatedContainer(
      duration: duration,
      curve: LokaraMotion.curve,
      decoration: decoration,
      padding: widget.padding,
      child: widget.child,
    );

    if (widget.onTap != null) {
      card = Semantics(
        button: true,
        selected: widget.selected,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) {
            setState(() => _pressed = false);
            widget.onTap?.call();
          },
          child: AnimatedScale(
            duration: duration,
            curve: LokaraMotion.curve,
            scale: _pressed ? 0.98 : 1.0,
            child: card,
          ),
        ),
      );
    }

    return card;
  }
}

/// Primary 3-stop gradient studio action button adhering to 48dp touch targets.
class LokaraPrimaryButton extends StatelessWidget {
  const LokaraPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: Opacity(
        opacity: onPressed == null ? 0.55 : 1.0,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 120),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                gradient: LokaraGradients.primaryAction(c),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.primaryActionBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: c.primaryActionGlow,
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: c.primaryActionIcon, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: c.primaryActionIcon,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
