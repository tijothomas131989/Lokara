import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lokara_models.dart';
import 'lokara_platform_channels.dart';

/// Persistent PII-masked crash & runtime incident recorder.
///
/// Captures uncaught Flutter framework errors, Dart zone/platform errors,
/// download interruptions, and native Android `Thread.setDefaultUncaughtExceptionHandler`
/// crashes so Diagnostics -> Incident History & Export Report accurately show
/// what happened instead of always reporting "No historical incidents recorded."
class LokaraIncidentLog {
  LokaraIncidentLog._();

  static const int _maxEntries = 50;
  static String? _dataDir;
  static final List<LokaraIncidentHistoryItem> _cache = [];

  static void configure(String? dataDir) {
    if (dataDir != null && dataDir.isNotEmpty) {
      _dataDir = dataDir;
    }
  }

  static String maskPii(String raw) {
    return raw
        .replaceAll(RegExp(r'/data/user/0/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/data/data/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/storage/emulated/0/\S+'), '<REDACTED_PATH>')
        .replaceAll(RegExp(r'/Users/\S+'), '<REDACTED_PATH>');
  }

  static File? _ledgerFile() {
    final dir = _dataDir;
    if (dir == null || dir.isEmpty) return null;
    return File('$dir/incidents/incidents.json');
  }

  /// Records a crash or runtime incident atomically on disk and forwards to native Android.
  static Future<void> record({
    required String subsystemName,
    required String whatHappened,
    required String whyItHappened,
    String whatWasAffected = 'LOKARA runtime',
    String whatWasDone = 'Captured automatically by incident recorder.',
    String currentStatus = 'RECORDED',
    String howToVerify = 'Open Diagnostics -> Incident History after restart.',
  }) async {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final safeWhat = maskPii(whatHappened);
    final safeWhy = maskPii(whyItHappened);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final idx = _cache.indexWhere((e) {
      if (e.subsystemName != subsystemName ||
          e.rootCause.whatHappened != safeWhat) {
        return false;
      }
      final prevMs = DateTime.tryParse(e.timestampUtc)?.millisecondsSinceEpoch;
      return prevMs != null && (nowMs - prevMs).abs() <= 60000;
    });
    if (idx >= 0) {
      final prev = _cache[idx];
      _cache[idx] = LokaraIncidentHistoryItem(
        incidentId: prev.incidentId,
        subsystemName: prev.subsystemName,
        timestampUtc: nowUtc,
        rootCause: LokaraRootCause(
          whatHappened: safeWhat,
          whyItHappened: safeWhy,
          whatWasAffected: whatWasAffected,
          whatWasDone: whatWasDone,
          currentStatus: currentStatus,
          howToVerify: howToVerify,
        ),
      );
      await _persistCache();
      return;
    }

    final item = LokaraIncidentHistoryItem(
      incidentId: 'INC-$nowMs',
      subsystemName: subsystemName,
      timestampUtc: nowUtc,
      rootCause: LokaraRootCause(
        whatHappened: safeWhat,
        whyItHappened: safeWhy,
        whatWasAffected: whatWasAffected,
        whatWasDone: whatWasDone,
        currentStatus: currentStatus,
        howToVerify: howToVerify,
      ),
    );
    _cache.insert(0, item);
    if (_cache.length > _maxEntries) {
      _cache.removeRange(_maxEntries, _cache.length);
    }

    try {
      await LokaraPlatformChannels.recordIncident(
        incidentId: item.incidentId,
        subsystemName: subsystemName,
        timestampUtc: nowUtc,
        whatHappened: safeWhat,
        whyItHappened: safeWhy,
        whatWasAffected: whatWasAffected,
        whatWasDone: whatWasDone,
        currentStatus: currentStatus,
      );
    } catch (_) {}

    await _persistCache();
  }

  /// Auto-resolves prior INTERRUPTED incidents for a subsystem prefix (e.g.,
  /// `Model Downloader (<id>)`) once download verification succeeds.
  static Future<void> resolveBySubsystemPrefix(String prefix) async {
    if (prefix.isEmpty) return;
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    var changed = false;
    for (var i = 0; i < _cache.length; i++) {
      final e = _cache[i];
      if (e.subsystemName.startsWith(prefix) &&
          e.status != 'RESOLVED' &&
          e.status != 'NATIVE_CRASH') {
        _cache[i] = LokaraIncidentHistoryItem(
          incidentId: e.incidentId,
          subsystemName: e.subsystemName,
          timestampUtc: e.timestampUtc,
          rootCause: LokaraRootCause(
            whatHappened: e.rootCause.whatHappened,
            whyItHappened: e.rootCause.whyItHappened,
            whatWasAffected: e.rootCause.whatWasAffected,
            whatWasDone: 'Recovered cleanly and verified offline ($nowUtc).',
            currentStatus: 'RESOLVED',
            howToVerify: e.rootCause.howToVerify,
          ),
        );
        changed = true;
      }
    }
    if (changed) {
      await _persistCache();
    }
    try {
      await LokaraPlatformChannels.resolveIncidentsByPrefix(prefix);
    } catch (_) {}
  }

  static Future<void> _persistCache() async {
    final f = _ledgerFile();
    if (f == null) return;
    try {
      await f.parent.create(recursive: true);
      final list = _cache.map(_toJson).toList();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(list), flush: true);
      if (f.existsSync()) await f.delete();
      await tmp.rename(f.path);
    } catch (_) {}
  }

  /// Loads merged incident records from native Android crash ledger & local file.
  static Future<List<LokaraIncidentHistoryItem>> loadAll() async {
    final merged = <String, LokaraIncidentHistoryItem>{};
    for (final item in _cache) {
      merged[item.incidentId] = item;
    }
    try {
      final nativeItems = await LokaraPlatformChannels.listIncidents();
      for (final map in nativeItems) {
        final item = _fromJson(map);
        if (item != null) merged[item.incidentId] = item;
      }
    } catch (_) {}
    final f = _ledgerFile();
    if (f != null && f.existsSync()) {
      try {
        final decoded = jsonDecode(await f.readAsString());
        if (decoded is List) {
          for (final entry in decoded) {
            if (entry is Map<String, dynamic>) {
              final item = _fromJson(entry);
              if (item != null) merged[item.incidentId] = item;
            }
          }
        }
      } catch (_) {}
    }
    final sorted = merged.values.toList()
      ..sort((a, b) => b.timestampUtc.compareTo(a.timestampUtc));
    if (sorted.length > _maxEntries) {
      return sorted.sublist(0, _maxEntries);
    }
    return sorted;
  }

  static List<LokaraIncidentHistoryItem> snapshotSync() =>
      List<LokaraIncidentHistoryItem>.unmodifiable(_cache);

  static Map<String, dynamic> _toJson(LokaraIncidentHistoryItem item) => {
    'incidentId': item.incidentId,
    'subsystemName': item.subsystemName,
    'timestampUtc': item.timestampUtc,
    'whatHappened': item.rootCause.whatHappened,
    'whyItHappened': item.rootCause.whyItHappened,
    'whatWasAffected': item.rootCause.whatWasAffected,
    'whatWasDone': item.rootCause.whatWasDone,
    'currentStatus': item.rootCause.currentStatus,
    'howToVerify': item.rootCause.howToVerify,
  };

  static LokaraIncidentHistoryItem? _fromJson(Map<String, dynamic> m) {
    final id = (m['incidentId'] as String?) ?? '';
    final sub = (m['subsystemName'] as String?) ?? 'Runtime';
    final ts = (m['timestampUtc'] as String?) ?? '';
    if (id.isEmpty) return null;
    return LokaraIncidentHistoryItem(
      incidentId: id,
      subsystemName: sub,
      timestampUtc: ts,
      rootCause: LokaraRootCause(
        whatHappened: (m['whatHappened'] as String?) ?? 'Unexpected error',
        whyItHappened: (m['whyItHappened'] as String?) ?? 'Unknown cause',
        whatWasAffected: (m['whatWasAffected'] as String?) ?? 'LOKARA runtime',
        whatWasDone: (m['whatWasDone'] as String?) ?? 'Logged automatically.',
        currentStatus: (m['currentStatus'] as String?) ?? 'RECORDED',
        howToVerify:
            (m['howToVerify'] as String?) ?? 'Re-run diagnostics after fix.',
      ),
    );
  }
}
