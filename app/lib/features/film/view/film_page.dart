import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';
import '../../../core/design_system/widgets/buttons.dart';
import '../../../core/design_system/widgets/lokara_page.dart';
import '../../../core/design_system/widgets/panel.dart';
import '../../../core/engine/engine_problem_text.dart';
import '../../../core/film/film_client.dart';
import '../state/film_notifier.dart';

class FilmPage extends ConsumerStatefulWidget {
  const FilmPage({super.key});

  @override
  ConsumerState<FilmPage> createState() => _FilmPageState();
}

class _FilmPageState extends ConsumerState<FilmPage> {
  late FilmEffort _effort = ref.read(filmProvider).effort;

  @override
  Widget build(BuildContext context) {
    final film = ref.watch(filmProvider);
    final notifier = ref.read(filmProvider.notifier);
    final problem = film.problem == null
        ? film.progress?.problem
        : problemText(film.problem!);
    return LokaraPage(
      title: 'Film',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Makes a 10-second walk through the place. Every 2 seconds are one '
            'piece, saved as soon as it is done. If the work is interrupted, '
            'start it again and it continues with the next piece.',
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium,
          ),
          const SizedBox(height: Gap.medium),
          Panel(
            child: AspectRatio(aspectRatio: 16 / 9, child: _Screen(film)),
          ),
          if (film.facts case final facts?) ...[
            const SizedBox(height: Gap.small),
            _Finished(film.progress!, facts),
          ],
          if (problem != null) ...[
            const SizedBox(height: Gap.medium),
            Semantics(
              liveRegion: true,
              child: Text(
                problem,
                textAlign: TextAlign.center,
                style: context.texts.bodyMedium?.copyWith(
                  color: context.colors.problem,
                ),
              ),
            ),
          ],
          const SizedBox(height: Gap.large),
          if (film.isWorking)
            Center(
              child: QuietButton(
                label: 'Stop',
                icon: Icons.stop_outlined,
                onPressed: film.starting ? null : notifier.stop,
              ),
            )
          else ...[
            if (film.facts != null) ...[
              Center(
                child: film.gallery == null
                    ? QuietButton(
                        label: film.saving ? 'Saving…' : 'Save to the gallery',
                        icon: Icons.save_alt_outlined,
                        onPressed: film.saving ? null : notifier.save,
                      )
                    : QuietButton(
                        label: 'Play',
                        icon: Icons.play_arrow_outlined,
                        onPressed: notifier.play,
                      ),
              ),
              const SizedBox(height: Gap.large),
            ],
            Center(
              child: SegmentedButton<FilmEffort>(
                showSelectedIcon: false,
                segments: [
                  for (final e in FilmEffort.values)
                    ButtonSegment(value: e, label: Text(e.label)),
                ],
                selected: {_effort},
                onSelectionChanged: (s) => setState(() => _effort = s.single),
              ),
            ),
            const SizedBox(height: Gap.small),
            Text(
              '${_effort.width} × ${_effort.height}, '
              '${_effort.samples} passes for every frame',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
            const SizedBox(height: Gap.medium),
            GoldButton(
              label: film.progress?.step == FilmStep.stopped
                  ? 'Continue the film'
                  : 'Make the film',
              icon: Icons.movie_creation_outlined,
              onPressed: () => notifier.make(_effort),
            ),
          ],
        ],
      ),
    );
  }
}

/// The picture area: nothing yet, the work going on, or a frame of the film.
class _Screen extends StatelessWidget {
  const _Screen(this.film);

  final FilmState film;

  @override
  Widget build(BuildContext context) {
    if (film.facts case final facts? when !film.isWorking) {
      return Image.memory(
        facts.poster,
        semanticLabel: 'A frame from the middle of the film',
        gaplessPlayback: true,
      );
    }
    final p = film.progress;
    if (!film.isWorking) {
      final words = switch (p?.step) {
        FilmStep.stopped => 'Stopped. What is finished is kept.',
        FilmStep.done => 'Reading the film…',
        _ => 'No film yet',
      };
      return Center(
        child: Text(
          words,
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(width: 280, child: _Progress(p)),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.progress);

  final FilmProgress? progress;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final words = switch (p?.step) {
      null => 'Building the place…',
      FilmStep.checking => 'Looking for finished pieces…',
      FilmStep.joining => 'Joining the pieces…',
      _ => 'Frame ${p!.framesReady} of ${p.frames}',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          words,
          textAlign: TextAlign.center,
          style: context.texts.titleMedium,
        ),
        const SizedBox(height: Gap.medium),
        LinearProgressIndicator(
          value: p?.step == FilmStep.drawing ? p!.framesReady / p.frames : null,
          semanticsLabel: 'Film progress',
        ),
        const SizedBox(height: Gap.medium),
        Text(
          p?.secondsLeft == null
              ? 'Keep LOKARA open.'
              : '${timeInWords(p!.secondsLeft!)} left. Keep LOKARA open.',
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
      ],
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished(this.progress, this.facts);

  final FilmProgress progress;
  final FilmFacts facts;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Column(
      children: [
        Text(
          p.framesDrawn == 0
              ? 'Nothing had changed, so nothing was drawn again'
              : '${p.framesDrawn} frames drawn in '
                    '${timeInWords(p.drawingSeconds)}',
          textAlign: TextAlign.center,
          style: context.texts.titleMedium,
        ),
        Text(
          '${facts.seconds.toStringAsFixed(1)} seconds of film, '
          '${facts.width} × ${facts.height}. '
          '${p.piecesReused} of ${p.pieces} pieces used again.',
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
        Text(
          'A test place. The sky is plain and nothing moves in the wind yet.',
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
      ],
    );
  }
}

/// "45 seconds", "3 min 20 s", "1 h 5 min".
String timeInWords(double seconds) {
  final s = seconds.ceil();
  if (s == 1) return '1 second';
  if (s < 60) return '$s seconds';
  if (s < 3600) return '${s ~/ 60} min ${s % 60} s';
  return '${s ~/ 3600} h ${s % 3600 ~/ 60} min';
}
