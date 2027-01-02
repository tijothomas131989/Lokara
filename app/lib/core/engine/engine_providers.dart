import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android_engine_screen.dart';
import 'engine_client.dart';
import 'rust_engine_client.dart';

final engineClientProvider = Provider<EngineClient>((ref) {
  final client = RustEngineClient();
  ref.onDispose(client.dispose);
  return client;
});

final engineScreenProvider = Provider<EngineScreen>(
  (_) => AndroidEngineScreen(),
);

/// The quality of the live view. Final pictures do not depend on it.
final qualityProvider = NotifierProvider<QualityNotifier, EngineQuality>(
  QualityNotifier.new,
);

class QualityNotifier extends Notifier<EngineQuality> {
  @override
  EngineQuality build() => EngineQuality.medium;

  void choose(EngineQuality quality) {
    state = quality;
    ref.read(engineClientProvider).setQuality(quality);
  }
}

extension QualityWords on EngineQuality {
  String get label => switch (this) {
    EngineQuality.low => 'Low',
    EngineQuality.medium => 'Medium',
    EngineQuality.high => 'High',
  };
}

/// Ready when the engine runs and its scene is loaded. Pages that need the
/// engine watch this; invalidating it tries again.
final engineReadyProvider = FutureProvider<void>(
  (ref) => ref.read(engineClientProvider).open(ref.read(qualityProvider)),
  retry: (_, _) => null, // the page offers a button instead
);

final engineStatusProvider = StreamProvider.autoDispose<EngineStatus>((ref) {
  final client = ref.watch(engineClientProvider);
  return client.statusChanges;
});
