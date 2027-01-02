import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The main action of a page; one per page.
class GoldButton extends StatelessWidget {
  const GoldButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(panelRadius),
          gradient: LinearGradient(colors: colors.gold),
        ),
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(label, textAlign: TextAlign.center),
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(touchTarget, 52)),
            foregroundColor: WidgetStatePropertyAll(colors.onGold),
            iconColor: WidgetStatePropertyAll(colors.onGold),
            textStyle: WidgetStatePropertyAll(context.texts.labelLarge),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(panelRadius),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class QuietButton extends StatelessWidget {
  const QuietButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, textAlign: TextAlign.center),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(touchTarget, touchTarget),
        foregroundColor: colors.text,
        iconColor: colors.accent,
        backgroundColor: colors.overlay,
        side: BorderSide(color: colors.panelEdge),
        textStyle: context.texts.labelLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(panelRadius),
        ),
      ),
    );
  }
}
