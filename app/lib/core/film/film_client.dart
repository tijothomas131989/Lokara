import 'dart:typed_data';

import '../engine/generated/api/film.dart';

export '../engine/generated/api/film.dart' show FilmProgress, FilmStep;

/// What a player finds in the finished file. Read back from the file itself,
/// not taken from what the engine believes it wrote.
class FilmFacts {
  const FilmFacts({
    required this.frames,
    required this.seconds,
    required this.width,
    required this.height,
    required this.bytes,
    required this.poster,
  });

  final int frames;
  final double seconds;
  final int width;
  final int height;
  final int bytes;

  /// A frame from the middle, as PNG.
  final Uint8List poster;
}

/// Makes films and hands them to the phone. Problems arrive as EngineProblem.
abstract interface class FilmClient {
  /// The engine must be running. Returns when the work has begun.
  Future<void> start({
    required int width,
    required int height,
    required int samples,
    required double seconds,
  });

  /// The film being made or the last one; nothing before the first.
  FilmProgress? get progress;

  void stop();

  Future<FilmFacts> look(String file);

  /// Copies the film to the phone's gallery and gives its address there.
  Future<String> saveToGallery(String file);

  /// Opens a saved film in the phone's video player.
  Future<void> play(String address);

  /// Keeps the screen on, because Android slows down apps in the dark.
  Future<void> keepAwake({required bool on});
}
