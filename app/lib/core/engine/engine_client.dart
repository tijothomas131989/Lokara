import 'dart:ui';

import 'generated/api/engine.dart';

export 'generated/api/engine.dart'
    show
        EnginePhase,
        EngineProblem,
        EngineQuality,
        EngineSpeed,
        EngineStatus,
        FinishedPicture;

/// All a page may ask of the 3D engine. Pages know only this, never the
/// generated code behind it, so tests can put a stand-in here.
abstract interface class EngineClient {
  String get version;

  EngineStatus get status;

  /// The status whenever it changes, while anybody listens.
  Stream<EngineStatus> get statusChanges;

  /// Starts the engine with a scene, or finds both already there.
  Future<void> open(EngineQuality quality);

  void setQuality(EngineQuality quality);

  /// Movements are parts of the view's size.
  void turn(Offset by);
  void slide(Offset by);
  void zoom(double factor);

  /// One final frame from the present view, averaged from [samples] passes.
  Future<FinishedPicture> makePicture({
    required int width,
    required int height,
    required int samples,
  });
}

/// The place on the screen the engine draws into.
abstract interface class EngineScreen {
  /// Gives the texture to show. The size is in physical pixels.
  Future<int> open(int width, int height);
  Future<void> resize(int width, int height);
  Future<void> close();
}
