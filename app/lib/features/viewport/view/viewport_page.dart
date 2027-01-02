import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';
import '../../../core/design_system/widgets/lokara_page.dart';
import '../../../core/design_system/widgets/notices.dart';
import '../../../core/engine/engine_client.dart';
import '../../../core/engine/engine_problem_text.dart';
import '../../../core/engine/engine_providers.dart';
import '../../film/state/film_notifier.dart';
import 'engine_view.dart';

class ViewportPage extends ConsumerStatefulWidget {
  const ViewportPage({super.key});

  @override
  ConsumerState<ViewportPage> createState() => _ViewportPageState();
}

class _ViewportPageState extends ConsumerState<ViewportPage> {
  Object? _viewProblem;

  void _retry() {
    setState(() => _viewProblem = null);
    ref.invalidate(engineReadyProvider);
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(engineReadyProvider);
    // The engine can also fail later, while the view is open.
    final failed = ref.watch(
      engineStatusProvider.select(
        (s) => s.value?.phase == EnginePhase.failed ? s.value?.problem : null,
      ),
    );
    final problem =
        _viewProblem ??
        ready.error ??
        (failed == null ? null : EngineProblem(message: failed));
    return LokaraPage.filled(
      title: '3D View',
      child: ready.isLoading
          ? const Waiting('Building the place…')
          : problem != null
          ? Trouble(message: problemText(problem), onRetry: _retry)
          : Stack(
              children: [
                Positioned.fill(
                  child: EngineView(
                    onProblem: (e) => setState(() => _viewProblem = e),
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _Controls(),
                ),
              ],
            ),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(engineStatusProvider.select((s) => s.value?.speed));
    final filming = ref.watch(filmProvider.select((f) => f.isWorking));
    return ColoredBox(
      color: context.colors.overlay,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(Gap.medium),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                filming
                    ? 'Standing still while the film is made'
                    : speed == null
                    ? 'Measuring speed…'
                    : '${speed.averageFps.toStringAsFixed(0)} pictures per second',
                textAlign: TextAlign.center,
                style: context.texts.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'A test place. The sky is plain and nothing moves in the wind yet.',
                textAlign: TextAlign.center,
                style: context.texts.bodySmall,
              ),
              const SizedBox(height: Gap.small),
              SegmentedButton<EngineQuality>(
                showSelectedIcon: false,
                segments: [
                  for (final q in EngineQuality.values)
                    ButtonSegment(value: q, label: Text(q.label)),
                ],
                selected: {ref.watch(qualityProvider)},
                onSelectionChanged: (s) =>
                    ref.read(qualityProvider.notifier).choose(s.single),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
