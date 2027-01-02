import 'package:flutter/services.dart';

import '../engine/engine_client.dart';
import '../engine/generated/api/film.dart' as rust;
import '../engine/generated/frb_generated.dart';
import 'film_client.dart';

/// Rust makes the film; `FilmChannel.kt` looks after the finished file.
class DeviceFilmClient implements FilmClient {
  static const _channel = MethodChannel('app.lokara.studio/film');

  @override
  Future<void> start({
    required int width,
    required int height,
    required int samples,
    required double seconds,
  }) async => rust.startFilm(
    order: rust.FilmOrder(
      folder: await _ask('folder'),
      width: width,
      height: height,
      samples: samples,
      seconds: seconds,
    ),
  );

  bool get _ready => LokaraBridge.instance.initialized;

  @override
  FilmProgress? get progress => _ready ? rust.filmProgress() : null;

  @override
  void stop() {
    if (_ready) rust.stopFilm();
  }

  @override
  Future<FilmFacts> look(String file) async {
    final map = (await _ask<Map<Object?, Object?>>('look', file));
    return FilmFacts(
      frames: map['frames']! as int,
      seconds: map['seconds']! as double,
      width: map['width']! as int,
      height: map['height']! as int,
      bytes: map['bytes']! as int,
      poster: map['poster']! as Uint8List,
    );
  }

  @override
  Future<String> saveToGallery(String file) => _ask('save', file);

  @override
  Future<void> play(String address) => _tell('play', address);

  @override
  Future<void> keepAwake({required bool on}) => _tell('awake', on);

  Future<T> _ask<T extends Object>(String method, [Object? argument]) =>
      _guard(() async => (await _channel.invokeMethod<T>(method, argument))!);

  Future<void> _tell(String method, Object argument) =>
      _guard(() => _channel.invokeMethod<void>(method, argument));

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw EngineProblem(message: e.message ?? 'The film did not open.');
    } on MissingPluginException {
      throw const EngineProblem(message: 'Films can be made on Android only.');
    }
  }
}
