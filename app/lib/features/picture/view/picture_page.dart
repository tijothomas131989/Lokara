import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';
import '../../../core/design_system/widgets/buttons.dart';
import '../../../core/design_system/widgets/lokara_page.dart';
import '../../../core/design_system/widgets/notices.dart';
import '../../../core/design_system/widgets/panel.dart';
import '../../../core/engine/engine_problem_text.dart';
import '../../../core/engine/engine_providers.dart';
import '../state/picture_notifier.dart';

class PicturePage extends ConsumerStatefulWidget {
  const PicturePage({super.key});

  @override
  ConsumerState<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends ConsumerState<PicturePage> {
  PictureEffort _effort = PictureEffort.balanced;

  void _make() {
    // After a failed start, the engine is asked again.
    if (ref.read(engineReadyProvider).hasError) {
      ref.invalidate(engineReadyProvider);
    }
    ref.read(pictureProvider.notifier).make(_effort);
  }

  @override
  Widget build(BuildContext context) {
    final picture = ref.watch(pictureProvider);
    final made = picture.isLoading ? null : picture.value;
    return LokaraPage(
      title: 'Final Picture',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Draws the place as you last saw it in the 3D View, in full HD. '
            'More passes give smoother edges, shadows and blur.',
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium,
          ),
          const SizedBox(height: Gap.medium),
          Panel(
            child: AspectRatio(
              aspectRatio: PictureNotifier.width / PictureNotifier.height,
              child: switch (picture) {
                AsyncLoading() => const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Waiting('Drawing…'),
                ),
                AsyncError(:final error) => Trouble(
                  message: problemText(error),
                  onRetry: _make,
                ),
                _ when made != null => InteractiveViewer(
                  maxScale: 8,
                  child: RawImage(
                    image: made.image,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                _ => Center(
                  child: Text('No picture yet', style: context.texts.bodySmall),
                ),
              },
            ),
          ),
          if (made != null) ...[
            const SizedBox(height: Gap.small),
            Text(
              '${made.effort.label}: ${made.effort.samples} passes in '
              '${made.seconds.toStringAsFixed(1)} seconds',
              textAlign: TextAlign.center,
              style: context.texts.titleMedium,
            ),
            Text(
              'A test place. The sky is plain and nothing moves in the wind yet.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ],
          const SizedBox(height: Gap.large),
          Center(
            child: SegmentedButton<PictureEffort>(
              showSelectedIcon: false,
              segments: [
                for (final e in PictureEffort.values)
                  ButtonSegment(value: e, label: Text(e.label)),
              ],
              selected: {_effort},
              onSelectionChanged: (s) => setState(() => _effort = s.single),
            ),
          ),
          const SizedBox(height: Gap.medium),
          GoldButton(
            label: 'Draw the picture',
            icon: Icons.photo_camera_outlined,
            onPressed: picture.isLoading ? null : _make,
          ),
        ],
      ),
    );
  }
}
