import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:lokara/app.dart';
import 'package:lokara/core/device/device_info.dart';
import 'package:lokara/core/engine/engine_client.dart';
import 'package:lokara/core/engine/engine_providers.dart';
import 'package:lokara/core/film/film_client.dart';
import 'package:lokara/core/film/film_providers.dart';

const readyStatus = EngineStatus(
  phase: EnginePhase.ready,
  graphics: 'OpenGL ES',
  scene: 'Clearing',
  triangles: 600000,
  objects: 90,
  visible: true,
  frames: 120,
  speed: EngineSpeed(averageFps: 58.4, medianMs: 16.6, p95Ms: 18, worstMs: 31),
);

class FakeEngine implements EngineClient {
  final calls = <String>[];
  final changes = StreamController<EngineStatus>.broadcast();
  Object? openFails;
  Object? pictureFails;
  Completer<void>? holdOpen;

  @override
  EngineStatus status = readyStatus;

  @override
  String get version => '0.1.0';

  @override
  Stream<EngineStatus> get statusChanges async* {
    yield status;
    yield* changes.stream;
  }

  void report(EngineStatus s) => changes.add(status = s);

  @override
  Future<void> open(EngineQuality quality) async {
    calls.add('open ${quality.name}');
    await holdOpen?.future;
    if (openFails case final e?) throw e;
  }

  @override
  void setQuality(EngineQuality quality) =>
      calls.add('quality ${quality.name}');

  @override
  void turn(Offset by) => calls.add('turn');

  @override
  void slide(Offset by) => calls.add('slide');

  @override
  void zoom(double factor) => calls.add(factor > 1 ? 'closer' : 'further');

  @override
  Future<FinishedPicture> makePicture({
    required int width,
    required int height,
    required int samples,
  }) async {
    calls.add('picture ${width}x$height $samples');
    if (pictureFails case final e?) throw e;
    return FinishedPicture(
      width: 2,
      height: 2,
      pixels: Uint8List(16),
      seconds: 3.25,
    );
  }
}

class FakeScreen implements EngineScreen {
  final calls = <String>[];

  @override
  Future<int> open(int width, int height) async {
    calls.add('open ${width}x$height');
    return 7;
  }

  @override
  Future<void> resize(int width, int height) async =>
      calls.add('resize ${width}x$height');

  @override
  Future<void> close() async => calls.add('close');
}

FilmProgress filmAt(
  FilmStep step, {
  int ready = 0,
  int drawn = 0,
  int reused = 0,
}) => FilmProgress(
  step: step,
  problem: step == FilmStep.failed ? 'The storage is full.' : null,
  frames: 240,
  framesReady: ready,
  framesDrawn: drawn,
  pieces: 5,
  piecesReused: reused,
  drawingSeconds: drawn * 0.5,
  secondsLeft: step == FilmStep.drawing ? 200 : null,
  file: step == FilmStep.done ? '/films/a.mp4' : null,
);

class FakeFilm implements FilmClient {
  final calls = <String>[];
  Object? startFails;
  Object? saveFails;

  @override
  FilmProgress? progress;

  @override
  Future<void> start({
    required int width,
    required int height,
    required int samples,
    required double seconds,
  }) async {
    calls.add('start ${width}x$height $samples $seconds');
    if (startFails case final e?) throw e;
    progress = filmAt(FilmStep.checking);
  }

  @override
  void stop() => calls.add('stop');

  @override
  Future<FilmFacts> look(String file) async {
    calls.add('look $file');
    return FilmFacts(
      frames: 240,
      seconds: 10,
      width: 1280,
      height: 720,
      bytes: 5 * 1024 * 1024,
      poster: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
      ),
    );
  }

  @override
  Future<String> saveToGallery(String file) async {
    calls.add('save');
    if (saveFails case final e?) throw e;
    return 'content://film/1';
  }

  @override
  Future<void> play(String address) async => calls.add('play $address');

  @override
  Future<void> keepAwake({required bool on}) async => calls.add('awake $on');
}

class FakeDevice implements DeviceReader {
  @override
  Future<DeviceInfo> read() async => const DeviceInfo(
    model: 'Test Phone 1',
    android: '15 (API 35)',
    memoryMb: 7680,
    processorCores: 8,
    processor: 'Test Chip',
    heat: Heat.light,
  );
}

class TestApp {
  final engine = FakeEngine();
  final screen = FakeScreen();
  final film = FakeFilm();

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineClientProvider.overrideWithValue(engine),
          engineScreenProvider.overrideWithValue(screen),
          deviceReaderProvider.overrideWithValue(FakeDevice()),
          filmClientProvider.overrideWithValue(film),
        ],
        child: const LokaraApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String entry) async {
    await tester.ensureVisible(find.text(entry));
    await tester.tap(find.text(entry));
    await tester.pumpAndSettle();
  }
}

void useWindow(WidgetTester tester, Size size, {double text = 1}) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
