import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/engine/engine_client.dart';
import '../../../core/engine/engine_providers.dart';

/// The live 3D picture, with one finger to turn and two to move and zoom.
class EngineView extends ConsumerStatefulWidget {
  const EngineView({required this.onProblem, super.key});

  final ValueChanged<Object> onProblem;

  @override
  ConsumerState<EngineView> createState() => _EngineViewState();
}

class _EngineViewState extends ConsumerState<EngineView> {
  late final EngineScreen _screen = ref.read(engineScreenProvider);
  late final EngineClient _engine = ref.read(engineClientProvider);

  int? _texture;
  (int, int)? _asked;
  double _lastScale = 1;

  /// Calls follow one another, so a late "resize" never meets a closed view.
  Future<void> _calls = Future.value();

  void _call(Future<void> Function() next) {
    _calls = _calls.then((_) => next()).catchError((Object e) {
      if (mounted) widget.onProblem(e);
    });
  }

  void _fit(Size size) {
    final pixels = size * MediaQuery.devicePixelRatioOf(context);
    final wanted = (pixels.width.round(), pixels.height.round());
    if (wanted == _asked || wanted.$1 < 1 || wanted.$2 < 1) return;
    final first = _asked == null;
    _asked = wanted;
    _call(() async {
      if (!first) {
        // Of several sizes during a rotation, only the last one counts.
        if (wanted == _asked) await _screen.resize(wanted.$1, wanted.$2);
        return;
      }
      final texture = await _screen.open(wanted.$1, wanted.$2);
      if (mounted) setState(() => _texture = texture);
    });
  }

  @override
  void dispose() {
    final screen = _screen;
    if (_asked != null) {
      unawaited(_calls.then((_) => screen.close()).catchError((Object _) {}));
    }
    super.dispose();
  }

  void _moved(ScaleUpdateDetails d, Size size) {
    final by = Offset(
      d.focalPointDelta.dx / size.width,
      d.focalPointDelta.dy / size.height,
    );
    if (d.pointerCount < 2) {
      _engine.turn(by);
      return;
    }
    _engine.slide(by);
    if (d.scale > 0) {
      _engine.zoom(d.scale / _lastScale);
      _lastScale = d.scale;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit(size);
      });
      final texture = _texture;
      return Semantics(
        label: '3D view. Drag to turn, use two fingers to move and zoom.',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _lastScale = 1,
          onScaleUpdate: (d) => _moved(d, size),
          child: SizedBox.expand(
            child: texture == null ? null : Texture(textureId: texture),
          ),
        ),
      );
    },
  );
}
