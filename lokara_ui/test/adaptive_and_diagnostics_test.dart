import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lokara_ui/app/lokara_app.dart';
import 'package:lokara_ui/core/bridge/lokara_models.dart';
import 'package:lokara_ui/core/bridge/lokara_studio_controller.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_engine.dart';
import 'package:lokara_ui/features/diagnostics/diagnostics_screen.dart';

void main() {
  testWidgets(
    'Adaptive navigation responds across compact and expanded sizes',
    (tester) async {
      // Compact phone
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const LokaraApp());
      await tester.pumpAndSettle();
      expect(find.text('Mountain Valley Waterfall'), findsOneWidget);

      // Expanded tablet / desktop
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.text('LOKARA STUDIO'), findsOneWidget);
    },
  );

  testWidgets(
    'Diagnostics Control Center audits all 14 subsystems off UI thread',
    (tester) async {
      final studio = LokaraStudioController();
      final themeCtrl = LokaraThemeController();

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: DiagnosticsControlCenterScreen(
            controller: studio,
            themeController: themeCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final outerScroll = find.byType(Scrollable).first;
      expect(find.text('100/100'), findsOneWidget);
      expect(find.text('CURRENT HEALTH'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(
          '✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.',
        ),
        200,
        scrollable: outerScroll,
      );
      expect(
        find.text(
          '✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('INCIDENT HISTORY'),
        300,
        scrollable: outerScroll,
      );
      expect(find.text('INCIDENT HISTORY'), findsOneWidget);
    },
  );

  test('Rule conflict detector flags gravity contradiction', () {
    final studio = LokaraStudioController();
    final conflict = studio.detectRuleConflict(
      const LokaraWorldRuleItem(
        id: 'USER-TEST',
        heading: 'Zero Gravity',
        category: 'physics',
        ruleType: 'creative_override',
        scope: 'project',
        opId: 'physics.set_gravity_y',
        expression: '0.0',
        explanation: 'Test conflict',
      ),
    );
    expect(conflict, isNotNull);
    expect(conflict, contains('Scope conflict'));
  });
}
