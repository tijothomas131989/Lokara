/// Web / non-IO fallback for diagnostic export (clipboard copy remains active).
Future<String> exportSanitizedDiagnosticsFile({
  required String fileName,
  required String content,
}) async {
  return 'web-memory://$fileName (${content.length} chars ready via clipboard)';
}
