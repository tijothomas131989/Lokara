import 'package:flutter/material.dart';

import '../theme/lokara_color_tokens.dart';
import '../theme/lokara_gradients.dart';
import '../theme/lokara_theme_engine.dart';
import 'lokara_top_bar.dart';
import 'window_size_class.dart';

@immutable
class LokaraNavDestination {
  const LokaraNavDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Adaptive multi-form-factor scaffold:
/// - Compact: Fixed-slot localization-safe Bottom Bar
/// - Medium: Navigation Rail
/// - Expanded / Large / ExtraLarge / TV: Persistent Navigation Drawer + D-pad FocusTraversalGroup
class LokaraAdaptiveScaffold extends StatelessWidget {
  const LokaraAdaptiveScaffold({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectIndex,
    required this.themeController,
    required this.body,
    this.primaryAction,
    this.topBarLeading,
    this.topBarActions = const [],
    this.compactBottomNav,
    this.showCompactAppBar = true,
  });

  final String title;
  final List<LokaraNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;
  final LokaraThemeController themeController;
  final Widget body;
  final Widget? primaryAction;
  final Widget? topBarLeading;
  final List<Widget> topBarActions;
  final Widget? compactBottomNav;
  final bool showCompactAppBar;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);

    final background = DecoratedBox(
      decoration: BoxDecoration(gradient: LokaraGradients.background(c)),
      child: body,
    );

    if (metrics.sizeClass == LokaraWindowSizeClass.compact) {
      return FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Scaffold(
          extendBody: compactBottomNav != null,
          appBar: showCompactAppBar
              ? LokaraTopBar(
                  title: title,
                  themeController: themeController,
                  leading: topBarLeading,
                  extraActions: topBarActions,
                )
              : null,
          body: background,
          floatingActionButton: primaryAction,
          bottomNavigationBar:
              compactBottomNav ??
              _LokaraBottomNav(
                destinations: destinations,
                selectedIndex: selectedIndex,
                onSelectIndex: onSelectIndex,
              ),
        ),
      );
    }

    if (metrics.sizeClass == LokaraWindowSizeClass.medium) {
      return FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Scaffold(
          appBar: LokaraTopBar(
            title: title,
            themeController: themeController,
            leading: topBarLeading,
            extraActions: topBarActions,
          ),
          floatingActionButton: primaryAction,
          body: Row(
            children: [
              _LokaraRail(
                destinations: destinations,
                selectedIndex: selectedIndex,
                onSelectIndex: onSelectIndex,
              ),
              Expanded(child: background),
            ],
          ),
        ),
      );
    }

    // Expanded / Large / Extra-Large / Desktop / Android TV
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Scaffold(
        appBar: LokaraTopBar(
          title: title,
          themeController: themeController,
          leading: topBarLeading,
          extraActions: topBarActions,
        ),
        floatingActionButton: primaryAction,
        body: Row(
          children: [
            _LokaraDrawerPane(
              destinations: destinations,
              selectedIndex: selectedIndex,
              onSelectIndex: onSelectIndex,
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: metrics.isTvOrTenFoot ? 24 : 0,
                  vertical: metrics.isTvOrTenFoot ? 12 : 0,
                ),
                child: background,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fixed-slot Bottom Navigation with graceful icon-only fallback for long strings.
class _LokaraBottomNav extends StatelessWidget {
  const _LokaraBottomNav({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final List<LokaraNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hideLabels = textScale > 1.45;

    return Container(
      decoration: BoxDecoration(
        gradient: LokaraGradients.navigation(c),
        border: Border(top: BorderSide(color: c.navigationBorder, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: List.generate(destinations.length, (i) {
              final d = destinations[i];
              final selected = i == selectedIndex;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: d.label,
                  child: InkWell(
                    onTap: () => onSelectIndex(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? c.navigationSelected
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: selected
                            ? Border.all(color: c.cardSelectedBorder, width: 1)
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            selected ? d.selectedIcon : d.icon,
                            size: 22,
                            color: selected ? c.iconSelected : c.navigationIcon,
                          ),
                          if (!hideLabels) ...[
                            const SizedBox(height: 2),
                            Text(
                              d.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? c.iconSelected
                                        : c.navigationText,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _LokaraRail extends StatelessWidget {
  const _LokaraRail({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final List<LokaraNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      width: 88,
      decoration: BoxDecoration(
        gradient: LokaraGradients.navigation(c),
        border: Border(right: BorderSide(color: c.navigationBorder, width: 1)),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: destinations.length,
        itemBuilder: (context, i) {
          final d = destinations[i];
          final selected = i == selectedIndex;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onSelectIndex(i),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: selected ? c.navigationSelected : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: selected
                      ? Border.all(color: c.cardSelectedBorder, width: 1)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected ? d.selectedIcon : d.icon,
                      color: selected ? c.iconSelected : c.navigationIcon,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      d.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: selected ? c.iconSelected : c.navigationText,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LokaraDrawerPane extends StatelessWidget {
  const _LokaraDrawerPane({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final List<LokaraNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      width: 248,
      decoration: BoxDecoration(
        gradient: LokaraGradients.navigation(c),
        border: Border(right: BorderSide(color: c.navigationBorder, width: 1)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    'assets/icons/lokara_icon.png',
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    semanticLabel: 'LOKARA Studio emblem',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'LOKARA STUDIO',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: c.heading, letterSpacing: 1.2),
                ),
              ],
            ),
          ),
          Divider(color: c.divider),
          const SizedBox(height: 4),
          ...List.generate(destinations.length, (i) {
            final d = destinations[i];
            final selected = i == selectedIndex;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelectIndex(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? c.navigationSelected : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: selected
                        ? Border.all(color: c.cardSelectedBorder, width: 1.2)
                        : null,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected ? d.selectedIcon : d.icon,
                        color: selected ? c.iconSelected : c.navigationIcon,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          d.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: selected
                                    ? c.iconSelected
                                    : c.navigationText,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
