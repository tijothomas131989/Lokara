import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A raised card. With [onTap] it is one large button.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.onTap, super.key});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(panelRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: colors.panelEdge),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors.panel,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.ink,
            offset: const Offset(0, 5),
            blurRadius: 12,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(Gap.medium),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A centred heading above a group.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Gap.large, bottom: Gap.small),
    child: Semantics(
      header: true,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: context.texts.titleMedium,
      ),
    ),
  );
}

/// One line of a table: what it is, and its value.
class Reading extends StatelessWidget {
  const Reading(this.name, this.value, {this.color, super.key});

  final String name;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      // Large text moves the value to its own line.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: Gap.medium,
        children: [
          Text(name, style: context.texts.bodySmall),
          Text(value, style: context.texts.bodyMedium?.copyWith(color: color)),
        ],
      ),
    ),
  );
}
