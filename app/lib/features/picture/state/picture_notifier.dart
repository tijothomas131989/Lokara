import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/engine/engine_providers.dart';

/// How many passes are averaged into one final frame.
enum PictureEffort {
  draft(4, 'Draft'),
  balanced(16, 'Balanced'),
  cinematic(64, 'Cinematic');

  const PictureEffort(this.samples, this.label);

  final int samples;
  final String label;
}

class MadePicture {
  const MadePicture({
    required this.image,
    required this.effort,
    required this.seconds,
  });

  final ui.Image image;
  final PictureEffort effort;
  final double seconds;
}

final pictureProvider = AsyncNotifierProvider<PictureNotifier, MadePicture?>(
  PictureNotifier.new,
  retry: (_, _) => null,
);

class PictureNotifier extends AsyncNotifier<MadePicture?> {
  static const width = 1920;
  static const height = 1080;

  /// Pictures live outside Dart's memory and must be given back by hand.
  ui.Image? _held;

  void _letGo() {
    _held?.dispose();
    _held = null;
  }

  @override
  Future<MadePicture?> build() async {
    ref.onDispose(_letGo);
    return null;
  }

  Future<void> make(PictureEffort effort) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    _letGo();
    state = await AsyncValue.guard(() async {
      await ref.read(engineReadyProvider.future);
      final made = await ref
          .read(engineClientProvider)
          .makePicture(width: width, height: height, samples: effort.samples);
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        made.pixels,
        made.width,
        made.height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      return MadePicture(
        image: _held = await done.future,
        effort: effort,
        seconds: made.seconds,
      );
    });
  }
}
