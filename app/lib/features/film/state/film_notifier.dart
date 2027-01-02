import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/engine/engine_providers.dart';
import '../../../core/film/film_client.dart';
import '../../../core/film/film_providers.dart';

/// Size and care. Both change every frame, so each has its own pieces.
enum FilmEffort {
  draft(640, 360, 4, 'Draft'),
  balanced(1280, 720, 16, 'Balanced'),
  cinematic(1920, 1080, 32, 'Cinematic');

  const FilmEffort(this.width, this.height, this.samples, this.label);

  final int width;
  final int height;
  final int samples;
  final String label;
}

extension FilmStepWork on FilmStep {
  bool get isWorking => switch (this) {
    FilmStep.checking || FilmStep.drawing || FilmStep.joining => true,
    FilmStep.done || FilmStep.stopped || FilmStep.failed => false,
  };
}

class FilmState {
  const FilmState({
    this.effort = FilmEffort.balanced,
    this.starting = false,
    this.progress,
    this.facts,
    this.saving = false,
    this.gallery,
    this.problem,
  });

  /// Of the film being made or made last; the page's choice before that.
  final FilmEffort effort;
  final bool starting;
  final FilmProgress? progress;
  final FilmFacts? facts;
  final bool saving;

  /// The film's address in the gallery, once it is there.
  final String? gallery;
  final Object? problem;

  bool get isWorking => starting || (progress?.step.isWorking ?? false);

  FilmState having({
    bool? starting,
    FilmProgress? progress,
    FilmFacts? facts,
    bool? saving,
    String? gallery,
    Object? problem,
  }) => FilmState(
    effort: effort,
    starting: starting ?? this.starting,
    progress: progress ?? this.progress,
    facts: facts ?? this.facts,
    saving: saving ?? this.saving,
    gallery: gallery ?? this.gallery,
    problem: problem,
  );
}

/// Lives as long as the app: a film goes on while other pages are open.
final filmProvider = NotifierProvider<FilmNotifier, FilmState>(
  FilmNotifier.new,
);

class FilmNotifier extends Notifier<FilmState> {
  static const seconds = 10.0;
  static const _interval = Duration(milliseconds: 250);

  Timer? _timer;

  FilmClient get _client => ref.read(filmClientProvider);

  @override
  FilmState build() {
    ref.onDispose(() => _timer?.cancel());
    // Android may have restarted the pages while the engine worked on.
    final running = _client.progress;
    if (running == null) return const FilmState();
    _watch();
    return FilmState(progress: running);
  }

  Future<void> make(FilmEffort effort) async {
    if (state.isWorking) return;
    state = FilmState(effort: effort, starting: true);
    try {
      // After a failed start, the engine is asked again.
      if (ref.read(engineReadyProvider).hasError) {
        ref.invalidate(engineReadyProvider);
      }
      await ref.read(engineReadyProvider.future);
      await _client.start(
        width: effort.width,
        height: effort.height,
        samples: effort.samples,
        seconds: seconds,
      );
    } on Object catch (e) {
      if (ref.mounted) state = state.having(starting: false, problem: e);
      return;
    }
    if (!ref.mounted) return;
    state = state.having(starting: false, progress: _client.progress);
    _watch();
  }

  void stop() => _client.stop();

  void _watch() {
    _timer?.cancel();
    unawaited(_awake(on: true));
    _timer = Timer.periodic(_interval, (_) => _look());
  }

  void _look() {
    final now = _client.progress;
    if (now == null) return;
    if (now != state.progress) state = state.having(progress: now);
    if (now.step.isWorking) return;
    _timer?.cancel();
    _timer = null;
    unawaited(_awake(on: false));
    if (now.file case final file?) unawaited(_readBack(file));
  }

  Future<void> _awake({required bool on}) async {
    try {
      await _client.keepAwake(on: on);
    } on Object {
      // Only a comfort: the film is made anyway.
    }
  }

  Future<void> _readBack(String file) => _guard(() async {
    final facts = await _client.look(file);
    if (ref.mounted) state = state.having(facts: facts);
  });

  Future<void> save() async {
    final file = state.progress?.file;
    if (file == null || state.saving || state.gallery != null) return;
    state = state.having(saving: true);
    await _guard(() async {
      final address = await _client.saveToGallery(file);
      if (ref.mounted) state = state.having(gallery: address);
    });
    if (ref.mounted) {
      state = state.having(saving: false, problem: state.problem);
    }
  }

  Future<void> play() async {
    if (state.gallery case final address?) {
      await _guard(() => _client.play(address));
    }
  }

  Future<void> _guard(Future<void> Function() work) async {
    try {
      await work();
    } on Object catch (e) {
      if (ref.mounted) state = state.having(problem: e);
    }
  }
}
