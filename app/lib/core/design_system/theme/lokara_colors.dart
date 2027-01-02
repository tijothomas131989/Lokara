import 'package:flutter/widgets.dart';

/// Every colour of one look. Widgets read these from the theme; a colour
/// written anywhere outside this folder fails the build (scripts/check_layers.sh).
@immutable
class LokaraColors {
  const LokaraColors({
    required this.background,
    required this.panel,
    required this.panelEdge,
    required this.inset,
    required this.gold,
    required this.accent,
    required this.onGold,
    required this.text,
    required this.quietText,
    required this.good,
    required this.warning,
    required this.problem,
    required this.ink,
    required this.overlay,
  });

  /// Top left to bottom right.
  final List<Color> background;
  final List<Color> panel;
  final Color panelEdge;

  /// Sunken areas inside a panel.
  final Color inset;
  final List<Color> gold;
  final Color accent;
  final Color onGold;
  final Color text;
  final Color quietText;
  final Color good;
  final Color warning;
  final Color problem;

  /// The darkest tone, for shadows and behind pictures.
  final Color ink;

  /// Behind words that lie on a picture.
  final Color overlay;
}

/// From the owner's concept pages.
const royalSapphireDarkColors = LokaraColors(
  background: [Color(0xFF040A2C), Color(0xFF0A1F72), Color(0xFF1442B0)],
  panel: [Color(0xFF244BB8), Color(0xFF163590), Color(0xFF0A1E68)],
  panelEdge: Color(0x66BED7FF),
  inset: Color(0xFF0A1440),
  gold: [Color(0xFFFFE9A8), Color(0xFFFFB63A)],
  accent: Color(0xFFFFD76A),
  onGold: Color(0xFF3A2204),
  text: Color(0xFFEAF2FF),
  quietText: Color(0xFFB5C8F5),
  good: Color(0xFF4ADE9B),
  warning: Color(0xFFFFC24D),
  problem: Color(0xFFFFB4AB),
  ink: Color(0xFF061246),
  overlay: Color(0xCC040A2C),
);
