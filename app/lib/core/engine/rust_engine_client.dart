import 'dart:async';

import 'package:flutter/services.dart';

import 'engine_client.dart';
import 'generated/api/engine.dart' as rust;
import 'generated/frb_generated.dart';

/// The real engine.
class RustEngineClient implements EngineClient {
  static const _interval = Duration(milliseconds: 250);

  Future<void>? _library;
  Future<void>? _opening;
  late final StreamController<EngineStatus> _changes =
      StreamController.broadcast(onListen: _watch, onCancel: _rest);
  Timer? _timer;
  EngineStatus? _last;

  Future<void> _load() async {
    try {
      await LokaraBridge.init();
    } on Object {
      _library = null;
      throw const EngineProblem(
        message:
            'The 3D engine does not run on this device. '
            'It needs a 64-bit phone with Android 10 or newer.',
      );
    }
  }

  @override
  String get version => _ready ? rust.engineVersion() : '-';

  bool get _ready => LokaraBridge.instance.initialized;

  @override
  EngineStatus get status => _ready
      ? rust.engineStatus()
      : const EngineStatus(
          phase: EnginePhase.stopped,
          triangles: 0,
          objects: 0,
          visible: false,
          frames: 0,
        );

  @override
  Stream<EngineStatus> get statusChanges => _changes.stream;

  void _watch() {
    _last = null;
    _look();
    _timer = Timer.periodic(_interval, (_) => _look());
  }

  void _rest() {
    _timer?.cancel();
    _timer = null;
  }

  void _look() {
    final now = status;
    if (now != _last) {
      _last = now;
      _changes.add(now);
    }
  }

  /// Two pages asking at once share one start.
  @override
  Future<void> open(EngineQuality quality) =>
      _opening ??= _open(quality).whenComplete(() => _opening = null);

  Future<void> _open(EngineQuality quality) async {
    await (_library ??= _load());
    await rust.startEngine(
      graphics: rust.EngineGraphics.automatic,
      quality: quality,
    );
    if (status.scene != null) return;
    final (meadow, stone, bark, twig, grass, fern, fernShapes) = await (
      _scan('meadow'),
      _scan('stone'),
      _scan('bark'),
      _scan('twig'),
      _scan('grass'),
      _scan('fern'),
      _worldFile('fern.shapes'),
    ).wait;
    await rust.loadClearing(
      files: rust.ClearingFiles(
        meadow: meadow,
        stone: stone,
        bark: bark,
        twig: twig,
        grass: grass,
        fern: fern,
        fernShapes: fernShapes,
      ),
    );
  }

  /// Made by scripts/make_materials.py.
  Future<Uint8List> _worldFile(String name) async {
    return Uint8List.sublistView(await rootBundle.load('assets/world/$name'));
  }

  Future<rust.SurfaceScan> _scan(String name) async {
    return rust.SurfaceScan(
      color: await _worldFile('${name}_color.ktx2'),
      normal: await _worldFile('${name}_normal.ktx2'),
      occlusionRoughnessMetal: await _worldFile('${name}_orm.ktx2'),
    );
  }

  @override
  void setQuality(EngineQuality quality) =>
      rust.setEngineQuality(quality: quality);

  @override
  void turn(Offset by) => rust.turnView(dx: by.dx, dy: by.dy);

  @override
  void slide(Offset by) => rust.slideView(dx: by.dx, dy: by.dy);

  @override
  void zoom(double factor) => rust.zoomView(factor: factor);

  @override
  Future<FinishedPicture> makePicture({
    required int width,
    required int height,
    required int samples,
  }) => rust.makePicture(width: width, height: height, samples: samples);

  void dispose() {
    _rest();
    unawaited(_changes.close());
  }
}
