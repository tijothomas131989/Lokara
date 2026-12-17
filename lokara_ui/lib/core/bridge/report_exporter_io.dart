import 'dart:io';

/// Writes a sanitized human-readable diagnostics report to `Documents/LOKARA/Export/`
/// (or platform fallback directory when external shared storage is unavailable).
Future<String> exportSanitizedDiagnosticsFile({
  required String fileName,
  required String content,
}) async {
  final candidates = <Directory>[
    if (Platform.isAndroid)
      Directory('/storage/emulated/0/Documents/LOKARA/Export'),
    Directory('${Directory.current.path}/Documents/LOKARA/Export'),
  ];

  for (final dir in candidates) {
    try {
      await dir.create(recursive: true);
      final target = File('${dir.path}/$fileName');
      await target.writeAsString(content, flush: true);
      return target.path;
    } catch (_) {
      // Try next scoped path
    }
  }

  final tempDir = Directory('${Directory.systemTemp.path}/LOKARA/Export');
  await tempDir.create(recursive: true);
  final fallback = File('${tempDir.path}/$fileName');
  await fallback.writeAsString(content, flush: true);
  return fallback.path;
}
