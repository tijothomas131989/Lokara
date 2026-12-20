import 'dart:io';

import 'lokara_platform_channels.dart';

/// Writes sanitized Diagnostics report to a **user-visible** location:
/// - On Android: `MediaStore.Downloads` (`Download/LOKARA/Reports/<fileName>`,
///   works on Android 10–15+ Scoped Storage with zero storage permission!).
/// - On Desktop/Tests: `./Documents/LOKARA/Export/` or system temp fallback.
Future<String> exportSanitizedDiagnosticsFile({
  required String fileName,
  required String content,
}) async {
  if (Platform.isAndroid) {
    final savedPath = await LokaraPlatformChannels.exportTextReport(
      fileName: fileName,
      content: content,
    );
    if (savedPath != null && savedPath.isNotEmpty) {
      return savedPath;
    }
    throw const FileSystemException(
      'Android MediaStore Downloads export returned empty path.',
    );
  }

  final candidates = <Directory>[
    Directory('${Directory.current.path}/Documents/LOKARA/Export'),
  ];

  for (final dir in candidates) {
    try {
      await dir.create(recursive: true);
      final target = File('${dir.path}/$fileName');
      await target.writeAsString(content, flush: true);
      return target.path;
    } catch (_) {
      // Try next host path
    }
  }

  final tempDir = Directory('${Directory.systemTemp.path}/LOKARA/Export');
  await tempDir.create(recursive: true);
  final fallback = File('${tempDir.path}/$fileName');
  await fallback.writeAsString(content, flush: true);
  return fallback.path;
}
