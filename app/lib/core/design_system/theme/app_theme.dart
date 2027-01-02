import 'package:material_ui/material_ui.dart';

import 'lokara_colors.dart';

class LokaraTheme extends ThemeExtension<LokaraTheme> {
  const LokaraTheme(this.colors);

  final LokaraColors colors;

  @override
  LokaraTheme copyWith({LokaraColors? colors}) =>
      LokaraTheme(colors ?? this.colors);

  /// Looks are switched at once; blending two of them gives muddy tones.
  @override
  LokaraTheme lerp(LokaraTheme? other, double t) =>
      t < 0.5 ? this : other ?? this;
}

extension LokaraThemeOf on BuildContext {
  LokaraColors get colors => Theme.of(this).extension<LokaraTheme>()!.colors;
  TextTheme get texts => Theme.of(this).textTheme;
}

/// Distances between and inside things.
abstract final class Gap {
  static const double small = 8;
  static const double medium = 14;
  static const double large = 24;
}

const double panelRadius = 20;

/// Smallest thing a finger must be able to hit.
const double touchTarget = 48;

final ThemeData royalSapphireDark = _build(royalSapphireDarkColors);

ThemeData _build(LokaraColors c) {
  TextStyle heading(double size, FontWeight weight) => TextStyle(
    fontFamily: 'Sora',
    fontSize: size,
    height: 1.2,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: c.text,
  );
  TextStyle body(double size, FontWeight weight, Color color) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    height: 1.35,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
  );
  final scheme = ColorScheme.fromSeed(
    seedColor: c.panel.first,
    brightness: Brightness.dark,
    primary: c.accent,
    onPrimary: c.onGold,
    surface: c.background.first,
    onSurface: c.text,
    error: c.problem,
  );
  return ThemeData(
    colorScheme: scheme,
    // LokaraPage paints the background; nothing may cover it.
    scaffoldBackgroundColor: Colors.transparent,
    extensions: [LokaraTheme(c)],
    splashFactory: InkSparkle.splashFactory,
    textTheme: TextTheme(
      headlineSmall: heading(22, FontWeight.w800),
      titleMedium: heading(15, FontWeight.w700),
      titleLarge: heading(20, FontWeight.w800),
      bodyLarge: body(16, FontWeight.w500, c.text),
      bodyMedium: body(14, FontWeight.w400, c.text),
      bodySmall: body(13, FontWeight.w400, c.quietText),
      labelLarge: heading(14, FontWeight.w700),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(64, touchTarget)),
        side: WidgetStatePropertyAll(BorderSide(color: c.panelEdge)),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.onGold : c.text,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.overlay,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: body(14, FontWeight.w500, c.text),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
