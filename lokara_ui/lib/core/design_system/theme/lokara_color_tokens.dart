import 'package:flutter/material.dart';

/// Centralized immutable semantic color tokens for LOKARA's 20-appearance
/// (10 Families × 2 Modes) Global Theme Engine.
///
/// Accessed exclusively via `LokaraColors.of(context)`.
@immutable
class LokaraColorTokens extends ThemeExtension<LokaraColorTokens> {
  const LokaraColorTokens({
    // Background (3-stop)
    required this.backgroundStart,
    required this.backgroundMiddle,
    required this.backgroundEnd,
    // Surface (3-stop)
    required this.surfaceStart,
    required this.surfaceMiddle,
    required this.surfaceEnd,
    // Elevated Surface (3-stop)
    required this.elevatedSurfaceStart,
    required this.elevatedSurfaceMiddle,
    required this.elevatedSurfaceEnd,
    // Card
    required this.cardStart,
    required this.cardMiddle,
    required this.cardEnd,
    required this.cardBorder,
    required this.cardSelectedBorder,
    required this.cardShadow,
    required this.cardGlow,
    // Typography
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textOnAccent,
    required this.heading,
    required this.sectionHeading,
    required this.caption,
    // Accents
    required this.accent,
    required this.accentLight,
    required this.accentDark,
    required this.accentContainer,
    required this.accentOnContainer,
    // Icons
    required this.iconPrimary,
    required this.iconSecondary,
    required this.iconMuted,
    required this.iconSelected,
    // Navigation
    required this.navigationStart,
    required this.navigationMiddle,
    required this.navigationEnd,
    required this.navigationBorder,
    required this.navigationSelected,
    required this.navigationIcon,
    required this.navigationText,
    // Primary Action / FAB
    required this.primaryActionStart,
    required this.primaryActionMiddle,
    required this.primaryActionEnd,
    required this.primaryActionIcon,
    required this.primaryActionBorder,
    required this.primaryActionGlow,
    // Controls
    required this.switchTrack,
    required this.switchThumb,
    required this.sliderTrack,
    required this.sliderActive,
    required this.chipBackground,
    required this.chipSelected,
    required this.chipBorder,
    required this.inputBackground,
    required this.inputBorder,
    required this.inputFocusedBorder,
    // Dividers & Decorative
    required this.divider,
    required this.decorativeLine,
    required this.decorativeAccent,
    // Semantic Status
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    // Special Materials (Theme-Adapted)
    required this.hudGlassSurface,
    required this.hudGlassBorder,
    required this.hudGlassHighlight,
    required this.hudGlassText,
    required this.blueprintBase,
    required this.blueprintGridTint,
    required this.blueprintRuleLine,
    required this.folioBase,
    required this.folioHighlight,
    required this.folioShadow,
    required this.folioBorder,
    required this.folioAccent,
  });

  final Color backgroundStart;
  final Color backgroundMiddle;
  final Color backgroundEnd;

  final Color surfaceStart;
  final Color surfaceMiddle;
  final Color surfaceEnd;

  final Color elevatedSurfaceStart;
  final Color elevatedSurfaceMiddle;
  final Color elevatedSurfaceEnd;

  final Color cardStart;
  final Color cardMiddle;
  final Color cardEnd;
  final Color cardBorder;
  final Color cardSelectedBorder;
  final Color cardShadow;
  final Color cardGlow;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textOnAccent;
  final Color heading;
  final Color sectionHeading;
  final Color caption;

  final Color accent;
  final Color accentLight;
  final Color accentDark;
  final Color accentContainer;
  final Color accentOnContainer;

  final Color iconPrimary;
  final Color iconSecondary;
  final Color iconMuted;
  final Color iconSelected;

  final Color navigationStart;
  final Color navigationMiddle;
  final Color navigationEnd;
  final Color navigationBorder;
  final Color navigationSelected;
  final Color navigationIcon;
  final Color navigationText;

  final Color primaryActionStart;
  final Color primaryActionMiddle;
  final Color primaryActionEnd;
  final Color primaryActionIcon;
  final Color primaryActionBorder;
  final Color primaryActionGlow;

  final Color switchTrack;
  final Color switchThumb;
  final Color sliderTrack;
  final Color sliderActive;
  final Color chipBackground;
  final Color chipSelected;
  final Color chipBorder;
  final Color inputBackground;
  final Color inputBorder;
  final Color inputFocusedBorder;

  final Color divider;
  final Color decorativeLine;
  final Color decorativeAccent;

  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  final Color hudGlassSurface;
  final Color hudGlassBorder;
  final Color hudGlassHighlight;
  final Color hudGlassText;

  final Color blueprintBase;
  final Color blueprintGridTint;
  final Color blueprintRuleLine;

  final Color folioBase;
  final Color folioHighlight;
  final Color folioShadow;
  final Color folioBorder;
  final Color folioAccent;

  @override
  LokaraColorTokens copyWith({
    Color? backgroundStart,
    Color? backgroundMiddle,
    Color? backgroundEnd,
    Color? accent,
  }) {
    return LokaraColorTokens(
      backgroundStart: backgroundStart ?? this.backgroundStart,
      backgroundMiddle: backgroundMiddle ?? this.backgroundMiddle,
      backgroundEnd: backgroundEnd ?? this.backgroundEnd,
      surfaceStart: surfaceStart,
      surfaceMiddle: surfaceMiddle,
      surfaceEnd: surfaceEnd,
      elevatedSurfaceStart: elevatedSurfaceStart,
      elevatedSurfaceMiddle: elevatedSurfaceMiddle,
      elevatedSurfaceEnd: elevatedSurfaceEnd,
      cardStart: cardStart,
      cardMiddle: cardMiddle,
      cardEnd: cardEnd,
      cardBorder: cardBorder,
      cardSelectedBorder: cardSelectedBorder,
      cardShadow: cardShadow,
      cardGlow: cardGlow,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      textOnAccent: textOnAccent,
      heading: heading,
      sectionHeading: sectionHeading,
      caption: caption,
      accent: accent ?? this.accent,
      accentLight: accentLight,
      accentDark: accentDark,
      accentContainer: accentContainer,
      accentOnContainer: accentOnContainer,
      iconPrimary: iconPrimary,
      iconSecondary: iconSecondary,
      iconMuted: iconMuted,
      iconSelected: iconSelected,
      navigationStart: navigationStart,
      navigationMiddle: navigationMiddle,
      navigationEnd: navigationEnd,
      navigationBorder: navigationBorder,
      navigationSelected: navigationSelected,
      navigationIcon: navigationIcon,
      navigationText: navigationText,
      primaryActionStart: primaryActionStart,
      primaryActionMiddle: primaryActionMiddle,
      primaryActionEnd: primaryActionEnd,
      primaryActionIcon: primaryActionIcon,
      primaryActionBorder: primaryActionBorder,
      primaryActionGlow: primaryActionGlow,
      switchTrack: switchTrack,
      switchThumb: switchThumb,
      sliderTrack: sliderTrack,
      sliderActive: sliderActive,
      chipBackground: chipBackground,
      chipSelected: chipSelected,
      chipBorder: chipBorder,
      inputBackground: inputBackground,
      inputBorder: inputBorder,
      inputFocusedBorder: inputFocusedBorder,
      divider: divider,
      decorativeLine: decorativeLine,
      decorativeAccent: decorativeAccent,
      success: success,
      warning: warning,
      error: error,
      info: info,
      hudGlassSurface: hudGlassSurface,
      hudGlassBorder: hudGlassBorder,
      hudGlassHighlight: hudGlassHighlight,
      hudGlassText: hudGlassText,
      blueprintBase: blueprintBase,
      blueprintGridTint: blueprintGridTint,
      blueprintRuleLine: blueprintRuleLine,
      folioBase: folioBase,
      folioHighlight: folioHighlight,
      folioShadow: folioShadow,
      folioBorder: folioBorder,
      folioAccent: folioAccent,
    );
  }

  @override
  LokaraColorTokens lerp(ThemeExtension<LokaraColorTokens>? other, double t) {
    if (other is! LokaraColorTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return LokaraColorTokens(
      backgroundStart: l(backgroundStart, other.backgroundStart),
      backgroundMiddle: l(backgroundMiddle, other.backgroundMiddle),
      backgroundEnd: l(backgroundEnd, other.backgroundEnd),
      surfaceStart: l(surfaceStart, other.surfaceStart),
      surfaceMiddle: l(surfaceMiddle, other.surfaceMiddle),
      surfaceEnd: l(surfaceEnd, other.surfaceEnd),
      elevatedSurfaceStart: l(elevatedSurfaceStart, other.elevatedSurfaceStart),
      elevatedSurfaceMiddle: l(
        elevatedSurfaceMiddle,
        other.elevatedSurfaceMiddle,
      ),
      elevatedSurfaceEnd: l(elevatedSurfaceEnd, other.elevatedSurfaceEnd),
      cardStart: l(cardStart, other.cardStart),
      cardMiddle: l(cardMiddle, other.cardMiddle),
      cardEnd: l(cardEnd, other.cardEnd),
      cardBorder: l(cardBorder, other.cardBorder),
      cardSelectedBorder: l(cardSelectedBorder, other.cardSelectedBorder),
      cardShadow: l(cardShadow, other.cardShadow),
      cardGlow: l(cardGlow, other.cardGlow),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      textOnAccent: l(textOnAccent, other.textOnAccent),
      heading: l(heading, other.heading),
      sectionHeading: l(sectionHeading, other.sectionHeading),
      caption: l(caption, other.caption),
      accent: l(accent, other.accent),
      accentLight: l(accentLight, other.accentLight),
      accentDark: l(accentDark, other.accentDark),
      accentContainer: l(accentContainer, other.accentContainer),
      accentOnContainer: l(accentOnContainer, other.accentOnContainer),
      iconPrimary: l(iconPrimary, other.iconPrimary),
      iconSecondary: l(iconSecondary, other.iconSecondary),
      iconMuted: l(iconMuted, other.iconMuted),
      iconSelected: l(iconSelected, other.iconSelected),
      navigationStart: l(navigationStart, other.navigationStart),
      navigationMiddle: l(navigationMiddle, other.navigationMiddle),
      navigationEnd: l(navigationEnd, other.navigationEnd),
      navigationBorder: l(navigationBorder, other.navigationBorder),
      navigationSelected: l(navigationSelected, other.navigationSelected),
      navigationIcon: l(navigationIcon, other.navigationIcon),
      navigationText: l(navigationText, other.navigationText),
      primaryActionStart: l(primaryActionStart, other.primaryActionStart),
      primaryActionMiddle: l(primaryActionMiddle, other.primaryActionMiddle),
      primaryActionEnd: l(primaryActionEnd, other.primaryActionEnd),
      primaryActionIcon: l(primaryActionIcon, other.primaryActionIcon),
      primaryActionBorder: l(primaryActionBorder, other.primaryActionBorder),
      primaryActionGlow: l(primaryActionGlow, other.primaryActionGlow),
      switchTrack: l(switchTrack, other.switchTrack),
      switchThumb: l(switchThumb, other.switchThumb),
      sliderTrack: l(sliderTrack, other.sliderTrack),
      sliderActive: l(sliderActive, other.sliderActive),
      chipBackground: l(chipBackground, other.chipBackground),
      chipSelected: l(chipSelected, other.chipSelected),
      chipBorder: l(chipBorder, other.chipBorder),
      inputBackground: l(inputBackground, other.inputBackground),
      inputBorder: l(inputBorder, other.inputBorder),
      inputFocusedBorder: l(inputFocusedBorder, other.inputFocusedBorder),
      divider: l(divider, other.divider),
      decorativeLine: l(decorativeLine, other.decorativeLine),
      decorativeAccent: l(decorativeAccent, other.decorativeAccent),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      error: l(error, other.error),
      info: l(info, other.info),
      hudGlassSurface: l(hudGlassSurface, other.hudGlassSurface),
      hudGlassBorder: l(hudGlassBorder, other.hudGlassBorder),
      hudGlassHighlight: l(hudGlassHighlight, other.hudGlassHighlight),
      hudGlassText: l(hudGlassText, other.hudGlassText),
      blueprintBase: l(blueprintBase, other.blueprintBase),
      blueprintGridTint: l(blueprintGridTint, other.blueprintGridTint),
      blueprintRuleLine: l(blueprintRuleLine, other.blueprintRuleLine),
      folioBase: l(folioBase, other.folioBase),
      folioHighlight: l(folioHighlight, other.folioHighlight),
      folioShadow: l(folioShadow, other.folioShadow),
      folioBorder: l(folioBorder, other.folioBorder),
      folioAccent: l(folioAccent, other.folioAccent),
    );
  }
}

/// Primary semantic accessor for LOKARA UI components.
abstract final class LokaraColors {
  static LokaraColorTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<LokaraColorTokens>();
    assert(ext != null, 'LokaraColorTokens missing from ThemeData.extensions');
    return ext!;
  }
}
