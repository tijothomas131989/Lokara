import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:integration_test/integration_test.dart';
import 'package:lokara/app.dart';
import 'package:lokara/core/engine/engine_client.dart';
import 'package:lokara/core/engine/engine_providers.dart';
import 'package:lokara/core/film/film_client.dart';
import 'package:lokara/core/film/film_providers.dart';
import 'package:lokara/features/film/state/film_notifier.dart';
import 'package:material_ui/material_ui.dart';

/// The whole chain on real Android: Flutter, Kotlin, Rust and Filament.
/// An emulator proves that it works, not how fast it is on a phone.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> until(
    WidgetTester tester,
    String what,
    bool Function() done, {
    int seconds = 120,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('Waited too long for: $what');
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the 3D view draws, turns, closes and comes back', (
    tester,
  ) async {
    final all = ProviderContainer();
    addTearDown(all.dispose);
    final engine = all.read(engineClientProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: all, child: const LokaraApp()),
    );
    await tester.pumpAndSettle();
    final clock = Stopwatch()..start();
    void step(String what) => debugPrint(
      '${clock.elapsed.inSeconds}s: $what, ${engine.status.frames} frames',
    );

    for (var visit = 1; visit <= 3; visit++) {
      final before = engine.status.frames;
      await tester.ensureVisible(find.text('3D View'));
      await tester.tap(find.text('3D View'));
      await until(tester, 'the view, visit $visit', () {
        final s = engine.status;
        if (s.phase == EnginePhase.failed) fail('Engine: ${s.problem}');
        return find.byType(Texture).evaluate().isNotEmpty &&
            s.frames > before + 5;
      });
      step('visit $visit draws with ${engine.status.graphics}');
      await tester.drag(find.byType(Texture), const Offset(120, 0));
      await until(tester, 'more frames', () {
        return engine.status.frames > before + 10;
      });
      await tester.tap(find.byTooltip('Back'));
      await until(tester, 'the view to close', () => !engine.status.visible);
      await tester.pumpAndSettle();
    }

    // Small, because here the processor draws it.
    final made = await engine.makePicture(width: 320, height: 180, samples: 4);
    debugPrint('Final picture: ${made.seconds.toStringAsFixed(1)} s');
    final bytes = made.pixels;
    expect(bytes.length, 320 * 180 * 4);
    final colours = <int>{
      for (var i = 0; i < bytes.length; i += 4)
        bytes[i] >> 4 << 8 | bytes[i + 1] >> 4 << 4 | bytes[i + 2] >> 4,
    };
    expect(colours.length, greaterThan(20), reason: 'an empty picture');

    // A real film of two pieces, then again from what was kept.
    final film = all.read(filmClientProvider);
    Future<FilmProgress> make() async {
      await film.start(width: 160, height: 90, samples: 1, seconds: 2.5);
      await until(
        tester,
        'the film',
        () => !film.progress!.step.isWorking,
        seconds: 180,
      );
      final p = film.progress!;
      step('film ${p.step.name}, ${p.framesDrawn} drawn, ${p.problem}');
      expect(p.step, FilmStep.done, reason: p.problem);
      return p;
    }

    final first = await make();
    expect((first.framesDrawn, first.pieces), (60, 2));
    final facts = await film.look(first.file!);
    debugPrint(
      'The film holds ${facts.frames} frames, ${facts.seconds} s, '
      '${facts.width}x${facts.height}, ${facts.bytes} bytes',
    );
    expect((facts.frames, facts.width, facts.height), (60, 160, 90));
    expect(facts.seconds, closeTo(2.5, 0.05));
    expect(facts.poster.length, greaterThan(2000), reason: 'an empty frame');
    final again = await make();
    expect((again.framesDrawn, again.piecesReused), (0, 2));
    expect(await film.saveToGallery(again.file!), startsWith('content://'));

    const channel = MethodChannel('app.lokara.studio/device');
    expect(await channel.invokeMapMethod<String, Object?>('read'), isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 8)));
}
