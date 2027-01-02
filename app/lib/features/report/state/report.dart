import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/device_info.dart';
import '../../../core/engine/engine_client.dart';
import '../../../core/engine/engine_providers.dart';
import '../../film/state/film_notifier.dart';
import '../../picture/state/picture_notifier.dart';

/// What was measured so far. Nothing here is estimated: what has not been
/// measured says so. Holds no personal data.
class Report {
  const Report({
    required this.engineVersion,
    required this.status,
    required this.quality,
    this.device,
    this.picture,
    this.film,
  });

  static const notMeasured = 'Not measured yet';

  final DeviceInfo? device;
  final String engineVersion;
  final EngineStatus status;
  final EngineQuality quality;
  final MadePicture? picture;
  final FilmState? film;

  Map<String, Map<String, String>> get sections {
    final d = device;
    final s = status.speed;
    final p = picture;
    String ms(double v) => '${v.toStringAsFixed(1)} ms';
    return {
      'Device': {
        'Model': d?.model ?? 'Unknown',
        'Android': d?.android ?? 'Unknown',
        'Processor': d == null
            ? 'Unknown'
            : '${d.processor}, ${d.processorCores} cores',
        'Memory': d == null
            ? 'Unknown'
            : '${(d.memoryMb / 1024).toStringAsFixed(1)} GB',
        'Heat now': d?.heat.words ?? 'Unknown',
      },
      '3D Engine': {
        'Version': engineVersion,
        'Graphics': status.graphics ?? 'Not started',
        'Scene': status.scene ?? 'None',
        'Triangles': '${status.triangles}',
        if (status.problem != null) 'Problem': status.problem!,
      },
      'Live View': {
        'Quality': quality.label,
        'Speed': s == null
            ? notMeasured
            : '${s.averageFps.toStringAsFixed(1)} per second',
        if (s != null) ...{
          'Usual frame': ms(s.medianMs),
          'Slow frames (1 in 20)': ms(s.p95Ms),
          'Slowest frame': ms(s.worstMs),
        },
      },
      'Final Picture': {
        'Full HD frame': p == null
            ? notMeasured
            : '${p.seconds.toStringAsFixed(1)} s for ${p.effort.samples} passes',
      },
      'Film': _filmLines(),
    };
  }

  Map<String, String> _filmLines() {
    final f = film?.progress;
    if (f == null) return {'10 seconds': notMeasured};
    final facts = film!.facts;
    return {
      'Setting': film!.effort.label,
      'State': f.problem ?? f.step.name,
      'Frames drawn now': '${f.framesDrawn} of ${f.frames}',
      'Each frame': f.framesDrawn == 0
          ? notMeasured
          : '${(f.drawingSeconds / f.framesDrawn).toStringAsFixed(2)} s',
      'Pieces used again': '${f.piecesReused} of ${f.pieces}',
      if (facts != null)
        'File':
            '${facts.frames} frames, ${facts.seconds.toStringAsFixed(2)} s, '
            '${facts.width} × ${facts.height}, '
            '${(facts.bytes / (1024 * 1024)).toStringAsFixed(1)} MB',
    };
  }

  String get asText {
    final out = StringBuffer('LOKARA Stage 0 report\n');
    sections.forEach((title, lines) {
      out.write('\n$title\n');
      lines.forEach((name, value) => out.write('  $name: $value\n'));
    });
    return out.toString();
  }
}

final reportProvider = Provider.autoDispose<Report>((ref) {
  final client = ref.watch(engineClientProvider);
  return Report(
    device: ref.watch(deviceInfoProvider).value,
    engineVersion: client.version,
    status: ref.watch(engineStatusProvider).value ?? client.status,
    quality: ref.watch(qualityProvider),
    picture: ref.watch(pictureProvider).value,
    film: ref.watch(filmProvider),
  );
});
