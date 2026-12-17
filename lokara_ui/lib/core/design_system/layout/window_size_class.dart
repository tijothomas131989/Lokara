import 'dart:ui';

import 'package:flutter/material.dart';

/// Material 3 WindowSizeClass breakpoints for LOKARA's single responsive UI.
enum LokaraWindowSizeClass {
  compact, // < 600 dp (Phones portrait)
  medium, // 600 - 839 dp (Small tablets, foldables half, phone landscape)
  expanded, // 840 - 1199 dp (Tablets landscape, unfolded foldables)
  large, // 1200 - 1599 dp (Desktop windows, large tablets)
  extraLarge, // >= 1600 dp (Ultrawide desktop, TV 10-foot UI)
}

@immutable
class LokaraAdaptiveMetrics {
  const LokaraAdaptiveMetrics({
    required this.sizeClass,
    required this.hasHinge,
    required this.hingeRect,
    required this.isTvOrTenFoot,
    required this.horizontalPadding,
    required this.maxContentWidth,
    required this.gridColumns,
  });

  final LokaraWindowSizeClass sizeClass;
  final bool hasHinge;
  final Rect? hingeRect;
  final bool isTvOrTenFoot;
  final double horizontalPadding;
  final double maxContentWidth;
  final int gridColumns;

  bool get isMultiPane =>
      sizeClass == LokaraWindowSizeClass.expanded ||
      sizeClass == LokaraWindowSizeClass.large ||
      sizeClass == LokaraWindowSizeClass.extraLarge;

  static LokaraAdaptiveMetrics fromContext(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final features = media.displayFeatures;

    Rect? hinge;
    for (final f in features) {
      if (f.type == DisplayFeatureType.hinge ||
          f.type == DisplayFeatureType.fold) {
        hinge = f.bounds;
        break;
      }
    }

    final sizeClass = switch (width) {
      < 600 => LokaraWindowSizeClass.compact,
      < 840 => LokaraWindowSizeClass.medium,
      < 1200 => LokaraWindowSizeClass.expanded,
      < 1600 => LokaraWindowSizeClass.large,
      _ => LokaraWindowSizeClass.extraLarge,
    };

    // Detect TV / 10-foot navigation mode (no touch / large landscape TV)
    final isTv = media.navigationMode == NavigationMode.directional;

    return switch (sizeClass) {
      LokaraWindowSizeClass.compact => LokaraAdaptiveMetrics(
        sizeClass: sizeClass,
        hasHinge: hinge != null,
        hingeRect: hinge,
        isTvOrTenFoot: isTv,
        horizontalPadding: 16,
        maxContentWidth: 560,
        gridColumns: 1,
      ),
      LokaraWindowSizeClass.medium => LokaraAdaptiveMetrics(
        sizeClass: sizeClass,
        hasHinge: hinge != null,
        hingeRect: hinge,
        isTvOrTenFoot: isTv,
        horizontalPadding: 24,
        maxContentWidth: 760,
        gridColumns: 2,
      ),
      LokaraWindowSizeClass.expanded => LokaraAdaptiveMetrics(
        sizeClass: sizeClass,
        hasHinge: hinge != null,
        hingeRect: hinge,
        isTvOrTenFoot: isTv,
        horizontalPadding: 28,
        maxContentWidth: 1080,
        gridColumns: 3,
      ),
      LokaraWindowSizeClass.large => LokaraAdaptiveMetrics(
        sizeClass: sizeClass,
        hasHinge: hinge != null,
        hingeRect: hinge,
        isTvOrTenFoot: isTv,
        horizontalPadding: 32,
        maxContentWidth: 1320,
        gridColumns: 3,
      ),
      LokaraWindowSizeClass.extraLarge => LokaraAdaptiveMetrics(
        sizeClass: sizeClass,
        hasHinge: hinge != null,
        hingeRect: hinge,
        isTvOrTenFoot: isTv,
        horizontalPadding: 40,
        maxContentWidth: 1520,
        gridColumns: 4,
      ),
    };
  }
}
