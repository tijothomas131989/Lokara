import 'package:flutter/material.dart';

import 'lokara_color_tokens.dart';
import 'lokara_theme_family.dart';
import 'lokara_theme_palettes.dart';

/// Restrained motion durations respecting [MediaQuery.disableAnimationsOf].
abstract final class LokaraMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration themeSwitch = Duration(milliseconds: 260);
  static const Curve curve = Curves.easeOutCubic;

  static Duration effectiveDuration(BuildContext context, Duration desired) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : desired;
  }
}

/// Centralized theme-aware typography & ThemeData factory.
abstract final class LokaraThemeFactory {
  static ThemeData buildThemeData({
    required LokaraThemeFamily family,
    required LokaraThemeMode mode,
  }) {
    final tokens = LokaraThemePalettes.tokensFor(family, mode);
    final brightness = mode == LokaraThemeMode.light
        ? Brightness.light
        : Brightness.dark;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.accent,
      onPrimary: tokens.textOnAccent,
      secondary: tokens.accentLight,
      onSecondary: tokens.textOnAccent,
      error: tokens.error,
      onError: tokens.textOnAccent,
      surface: tokens.surfaceMiddle,
      onSurface: tokens.textPrimary,
      outline: tokens.cardBorder,
    );

    final textTheme = TextTheme(
      headlineMedium: TextStyle(
        color: tokens.heading,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleLarge: TextStyle(color: tokens.heading, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(
        color: tokens.sectionHeading,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(color: tokens.textPrimary, height: 1.4),
      bodyMedium: TextStyle(color: tokens.textSecondary, height: 1.35),
      bodySmall: TextStyle(color: tokens.caption, height: 1.3),
      labelLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.backgroundMiddle,
      textTheme: textTheme,
      dividerColor: tokens.divider,
      iconTheme: IconThemeData(color: tokens.iconPrimary),
      extensions: [tokens],
    );
  }
}

/// Presentation-only theme state controller.
/// Switching family or toggling Light/Dark updates in place with zero restart.
class LokaraThemeController extends ChangeNotifier {
  LokaraThemeFamily _family = LokaraThemeFamily.royalSapphire;
  LokaraThemeMode _mode = LokaraThemeMode.dark;

  LokaraThemeFamily get family => _family;
  LokaraThemeMode get mode => _mode;

  void setFamily(LokaraThemeFamily family) {
    if (_family == family) return;
    _family = family;
    notifyListeners();
  }

  void setMode(LokaraThemeMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
  }

  void toggleMode() {
    _mode = _mode.toggled;
    notifyListeners();
  }
}
