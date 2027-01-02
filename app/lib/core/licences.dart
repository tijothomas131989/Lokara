import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds what Flutter cannot know by itself to the licence page: the fonts and
/// everything inside the engine library. Read only when the page is opened.
void registerLicences() => LicenseRegistry.addLicense(() async* {
  for (final font in ['Inter', 'Sora']) {
    yield LicenseEntryWithLineBreaks([
      font,
    ], await rootBundle.loadString('assets/licences/$font-OFL.txt'));
  }
  yield* Stream.fromIterable(
    engineLicences(await rootBundle.loadString('assets/licences/engine.txt')),
  );
});

/// The format is written by scripts/collect_licences.py.
@visibleForTesting
Iterable<LicenseEntry> engineLicences(String file) sync* {
  for (final block in file.split('\n=== PART ===\n').skip(1)) {
    final gap = block.indexOf('\n\n');
    yield LicenseEntryWithLineBreaks(
      block.substring(0, gap).split('\n'),
      block.substring(gap + 2),
    );
  }
}
