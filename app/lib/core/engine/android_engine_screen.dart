import 'package:flutter/services.dart';

import 'engine_client.dart';

/// Talks to `EngineView.kt`. Only sizes travel here; the picture itself goes
/// from the engine to the screen without passing through Dart.
class AndroidEngineScreen implements EngineScreen {
  static const _channel = MethodChannel('app.lokara.studio/engine_view');

  @override
  Future<int> open(int width, int height) => _guard(() async {
    final id = await _channel.invokeMethod<int>('open', [width, height]);
    return id!;
  });

  @override
  Future<void> resize(int width, int height) =>
      _guard(() => _channel.invokeMethod<void>('resize', [width, height]));

  @override
  Future<void> close() => _guard(() => _channel.invokeMethod<void>('close'));

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw EngineProblem(message: e.message ?? 'The 3D view did not open.');
    } on MissingPluginException {
      throw const EngineProblem(
        message: 'The 3D view is available on Android only.',
      );
    }
  }
}
