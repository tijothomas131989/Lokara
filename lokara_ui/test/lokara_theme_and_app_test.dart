import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lokara_ui/app/lokara_app.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_color_tokens.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_engine.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_family.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_palettes.dart';

void main() {
  test('20-appearance theme matrix has 10 distinct families x 2 modes', () {
    expect(LokaraThemeFamily.values.length, 10);
    expect(LokaraThemeMode.values.length, 2);

    final seenDarkBgs = <int>{};
    final seenLightBgs = <int>{};

    for (final fam in LokaraThemeFamily.values) {
      final light = LokaraThemePalettes.tokensFor(fam, LokaraThemeMode.light);
      final dark = LokaraThemePalettes.tokensFor(fam, LokaraThemeMode.dark);

      // Verify genuine lightness vs non-black family darkness
      expect(light.backgroundMiddle.computeLuminance(), greaterThan(0.55));
      expect(dark.backgroundMiddle.computeLuminance(), lessThan(0.15));
      expect(dark.backgroundStart, isNot(equals(const Color(0xFF000000))));

      // Verify 3-stop gradients are genuinely distinct (not flat)
      expect(light.backgroundStart, isNot(equals(light.backgroundMiddle)));
      expect(light.backgroundMiddle, isNot(equals(light.backgroundEnd)));
      expect(dark.backgroundStart, isNot(equals(dark.backgroundMiddle)));
      expect(dark.backgroundMiddle, isNot(equals(dark.backgroundEnd)));

      expect(seenLightBgs.add(light.backgroundMiddle.toARGB32()), isTrue);
      expect(seenDarkBgs.add(dark.backgroundMiddle.toARGB32()), isTrue);
    }
  });

  testWidgets('LokaraApp renders and switches themes in-place without crash', (
    tester,
  ) async {
    await tester.pumpWidget(const LokaraApp());
    await tester.pumpAndSettle();

    expect(find.text('Projects'), findsWidgets);

    // Toggle Light/Dark mode from TopBar button
    final toggleBtn = find.byTooltip('Switch to Light Mode');
    expect(toggleBtn, findsOneWidget);
    await tester.tap(toggleBtn);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Switch to Dark Mode'), findsOneWidget);

    final ctx = tester.element(find.byType(Scaffold).first);
    expect(LokaraColors.of(ctx), isNotNull);
  });

  test('ThemeData builds cleanly for all 20 appearances', () {
    for (final fam in LokaraThemeFamily.values) {
      for (final mode in LokaraThemeMode.values) {
        final theme = LokaraThemeFactory.buildThemeData(
          family: fam,
          mode: mode,
        );
        expect(theme.extension<LokaraColorTokens>(), isNotNull);
      }
    }
  });
}
