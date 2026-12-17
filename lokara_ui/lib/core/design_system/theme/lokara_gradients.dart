import 'package:flutter/material.dart';

import 'lokara_color_tokens.dart';

/// Mandatory Top-Left -> Bottom-Right 3-stop gradient builders.
abstract final class LokaraGradients {
  static LinearGradient background(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.backgroundStart, c.backgroundMiddle, c.backgroundEnd],
  );

  static LinearGradient surface(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.surfaceStart, c.surfaceMiddle, c.surfaceEnd],
  );

  static LinearGradient elevatedSurface(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [
      c.elevatedSurfaceStart,
      c.elevatedSurfaceMiddle,
      c.elevatedSurfaceEnd,
    ],
  );

  static LinearGradient card(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.cardStart, c.cardMiddle, c.cardEnd],
  );

  static LinearGradient highlightCard(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.cardMiddle, c.cardEnd, c.accentContainer],
  );

  static LinearGradient navigation(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.navigationStart, c.navigationMiddle, c.navigationEnd],
  );

  static LinearGradient primaryAction(LokaraColorTokens c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: const [0.0, 0.5, 1.0],
    colors: [c.primaryActionStart, c.primaryActionMiddle, c.primaryActionEnd],
  );
}
