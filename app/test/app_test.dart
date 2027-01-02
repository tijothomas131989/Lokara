import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:go_router/go_router.dart';
import 'package:lokara/core/engine/engine_client.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  const entries = ['3D View', 'Final Picture', 'Film', 'Report'];

  testWidgets('the start opens without touching the engine', (tester) async {
    final app = TestApp();
    await app.start(tester);
    expect(find.text('LOKARA'), findsOneWidget);
    expect(app.engine.calls, isEmpty);
  });

  testWidgets('every entry leads to its page and back', (tester) async {
    final app = TestApp();
    await app.start(tester);
    for (final entry in entries) {
      await app.open(tester, entry);
      expect(find.text(entry), findsOneWidget, reason: 'one title only');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('LOKARA'), findsOneWidget);
    }
  });

  testWidgets('the licences open and close', (tester) async {
    final app = TestApp();
    await app.start(tester);
    await app.open(tester, 'Licences');
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.tap(find.byType(BackButton).first);
    await tester.pumpAndSettle();
    expect(find.text('Final Picture'), findsOneWidget);
  });

  testWidgets('an unknown address explains itself and leads home', (
    tester,
  ) async {
    final app = TestApp();
    await app.start(tester);
    GoRouter.of(tester.element(find.text('LOKARA'))).go('/nowhere');
    await tester.pumpAndSettle();
    expect(find.text('Page Not Found'), findsOneWidget);
    await tester.tap(find.text('Go to the start'));
    await tester.pumpAndSettle();
    expect(find.text('LOKARA'), findsOneWidget);
  });

  // Overflowing text or boxes make a widget test fail by themselves.
  for (final (name, size, text) in const [
    ('small phone', Size(320, 568), 1.0),
    ('phone, double text', Size(360, 780), 2.0),
    ('phone on its side', Size(780, 360), 1.0),
    ('tablet', Size(1280, 800), 1.3),
  ]) {
    testWidgets('pages fit: $name', (tester) async {
      useWindow(tester, size, text: text);
      final app = TestApp();
      await app.start(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      for (final entry in entries) {
        await app.open(tester, entry);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
    });
  }

  group('3D view', () {
    testWidgets('opens at the real pixel size and closes again', (
      tester,
    ) async {
      useWindow(tester, const Size(400, 800));
      final app = TestApp();
      await app.start(tester);
      await app.open(tester, '3D View');
      expect(app.engine.calls.first, 'open medium');
      expect(app.screen.calls.single, startsWith('open 400x'));
      expect(tester.widget<Texture>(find.byType(Texture)).textureId, 7);
      expect(find.text('58 pictures per second'), findsOneWidget);

      tester.view.physicalSize = const Size(800, 400);
      await tester.pumpAndSettle();
      expect(app.screen.calls.last, startsWith('resize 800x'));

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(app.screen.calls.last, 'close');
    });

    testWidgets('fingers and buttons reach the engine', (tester) async {
      final app = TestApp();
      await app.start(tester);
      await app.open(tester, '3D View');
      await tester.timedDragFrom(
        const Offset(300, 200),
        const Offset(120, 0),
        const Duration(milliseconds: 200),
      );
      expect(app.engine.calls, contains('turn'));
      expect(app.engine.calls, isNot(contains('slide')));

      final one = await tester.startGesture(const Offset(300, 200));
      final two = await tester.startGesture(const Offset(400, 200));
      for (var i = 0; i < 6; i++) {
        await two.moveBy(const Offset(20, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      expect(app.engine.calls, containsAll(['slide', 'closer']));

      await tester.tap(find.text('High'));
      await tester.pumpAndSettle();
      expect(app.engine.calls.last, 'quality high');
    });

    testWidgets('a failed start can be tried again', (tester) async {
      final app = TestApp()
        ..engine.openFails = const EngineProblem(message: 'No graphics here.');
      await app.start(tester);
      await app.open(tester, '3D View');
      expect(find.text('No graphics here.'), findsOneWidget);
      expect(app.screen.calls, isEmpty);
      app.engine.openFails = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(Texture), findsOneWidget);
    });

    testWidgets('a failure while open closes the view', (tester) async {
      final app = TestApp();
      await app.start(tester);
      await app.open(tester, '3D View');
      app.engine.report(
        const EngineStatus(
          phase: EnginePhase.failed,
          problem: 'The 3D engine stopped unexpectedly.',
          triangles: 0,
          objects: 0,
          visible: false,
          frames: 0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The 3D engine stopped unexpectedly.'), findsOneWidget);
      expect(app.screen.calls.last, 'close');
    });
  });

  testWidgets('a final picture shows its time, a failure its reason', (
    tester,
  ) async {
    final app = TestApp();
    await app.start(tester);
    await app.open(tester, 'Final Picture');
    Future<void> draw() async {
      await tester.ensureVisible(find.text('Draw the picture'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Draw the picture'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    await draw();
    expect(app.engine.calls.last, 'picture 1920x1080 16');
    expect(find.text('Balanced: 16 passes in 3.3 seconds'), findsOneWidget);
    app.engine.pictureFails = const EngineProblem(message: 'Out of memory.');
    await draw();
    expect(find.text('Out of memory.'), findsOneWidget);
  });

  testWidgets('the report copies measured values and admits gaps', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final app = TestApp();
    await app.start(tester);
    await app.open(tester, 'Report');
    await tester.ensureVisible(find.text('Copy the report'));
    await tester.tap(find.text('Copy the report'));
    await tester.pumpAndSettle();
    expect(copied, contains('Model: Test Phone 1'));
    expect(copied, contains('Memory: 7.5 GB'));
    expect(copied, contains('Speed: 58.4 per second'));
    expect(copied, contains('Full HD frame: Not measured yet'));
  });
}
