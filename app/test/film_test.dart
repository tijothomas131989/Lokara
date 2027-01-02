import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:lokara/core/engine/engine_client.dart';
import 'package:lokara/core/film/film_client.dart';
import 'package:lokara/features/film/view/film_page.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  /// Lets the page notice what the engine reports.
  Future<void> notice(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await notice(tester);
  }

  Future<TestApp> opened(WidgetTester tester) async {
    final app = TestApp();
    await app.start(tester);
    await app.open(tester, 'Film');
    return app;
  }

  testWidgets('a film is made, read back, saved and played', (tester) async {
    final app = await opened(tester);
    expect(find.text('No film yet'), findsOneWidget);
    await tap(tester, 'Make the film');
    expect(app.engine.calls.first, 'open medium', reason: 'the engine first');
    expect(app.film.calls, ['start 1280x720 16 10.0', 'awake true']);
    expect(find.text('Make the film'), findsNothing);

    app.film.progress = filmAt(FilmStep.drawing, ready: 96, drawn: 48);
    await notice(tester);
    expect(find.text('Frame 96 of 240'), findsOneWidget);
    expect(find.textContaining('3 min 20 s left'), findsOneWidget);

    app.film.progress = filmAt(
      FilmStep.done,
      ready: 240,
      drawn: 192,
      reused: 1,
    );
    await notice(tester);
    await tester.pumpAndSettle();
    expect(app.film.calls, containsAllInOrder(['awake false']));
    expect(app.film.calls, contains('look /films/a.mp4'));
    expect(find.text('192 frames drawn in 1 min 36 s'), findsOneWidget);
    expect(find.textContaining('1 of 5 pieces used again'), findsOneWidget);

    await tap(tester, 'Save to the gallery');
    await tap(tester, 'Play');
    expect(app.film.calls.last, 'play content://film/1');
  });

  testWidgets('stopping offers to continue', (tester) async {
    final app = await opened(tester);
    await tap(tester, 'Make the film');
    await tap(tester, 'Stop');
    expect(app.film.calls.last, 'stop');
    app.film.progress = filmAt(FilmStep.stopped, ready: 60, drawn: 60);
    await notice(tester);
    expect(find.text('Stopped. What is finished is kept.'), findsOneWidget);
    await tap(tester, 'Continue the film');
    expect(app.film.calls.where((c) => c.startsWith('start')), hasLength(2));
    app.film.progress = filmAt(FilmStep.stopped);
    await notice(tester);
  });

  testWidgets('a film goes on while other pages are open', (tester) async {
    final app = await opened(tester);
    await tap(tester, 'Make the film');
    await tester.tap(find.byTooltip('Back'));
    await notice(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('3D View'));
    await tester.tap(find.text('3D View'));
    await notice(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Standing still while the film is made'), findsOneWidget);
    app.film.progress = filmAt(FilmStep.done, ready: 240, drawn: 240);
    await notice(tester);
    expect(find.text('58 pictures per second'), findsOneWidget);
  });

  testWidgets('a restarted page finds the film that is being made', (
    tester,
  ) async {
    final app = TestApp()..film.progress = filmAt(FilmStep.drawing, ready: 48);
    await app.start(tester);
    await tester.ensureVisible(find.text('Film'));
    await tester.tap(find.text('Film'));
    await notice(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Frame 48 of 240'), findsOneWidget);
    app.film.progress = filmAt(FilmStep.failed, ready: 48);
    await notice(tester);
    expect(find.text('The storage is full.'), findsOneWidget);
    expect(find.text('Make the film'), findsOneWidget);
  });

  testWidgets('problems are told and can be tried again', (tester) async {
    final app = await opened(tester);
    app.film.startFails = const EngineProblem(message: 'No free encoder.');
    await tap(tester, 'Make the film');
    expect(find.text('No free encoder.'), findsOneWidget);
    app.film.startFails = null;
    await tap(tester, 'Make the film');
    expect(find.text('No free encoder.'), findsNothing);
    app.film
      ..progress = filmAt(FilmStep.done, ready: 240, drawn: 240)
      ..saveFails = const EngineProblem(message: 'No room in the gallery.');
    await notice(tester);
    await tap(tester, 'Save to the gallery');
    expect(find.text('No room in the gallery.'), findsOneWidget);
    expect(find.text('Save to the gallery'), findsOneWidget);
  });

  testWidgets('working and finished pages fit large text', (tester) async {
    useWindow(tester, const Size(360, 780), text: 2);
    final app = await opened(tester);
    await tap(tester, 'Make the film');
    app.film.progress = filmAt(FilmStep.drawing, ready: 96, drawn: 48);
    await notice(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    app.film.progress = filmAt(FilmStep.done, ready: 240, drawn: 240);
    await notice(tester);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  test('times read well', () {
    expect([0.4, 45.0, 200.0, 3900.0].map(timeInWords), [
      '1 second',
      '45 seconds',
      '3 min 20 s',
      '1 h 5 min',
    ]);
  });
}
