import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Authoritative persistent application settings stored atomically at
/// `<appDataDir>/settings/app_settings.json` (`.tmp` + rename).
@immutable
class LokaraAppSettings {
  const LokaraAppSettings({
    this.wifiOnlyDownloads = true,
    this.defaultQuality = 'Balanced',
    this.thermalProtection = true,
    this.autoBackup = true,
    this.textSize = 'Default',
    this.reduceMotion = false,
    this.privateProjects = true,
    this.appLockEnabled = false,
    this.activeLanguageCode = 'en',
    this.activeFontId = '',
    this.lastBackupUtc,
    this.maxConcurrentDownloads = 1,
  });

  final bool wifiOnlyDownloads;
  final String defaultQuality; // Simplified | Balanced | Advanced
  final bool thermalProtection;
  final bool autoBackup;
  final String textSize; // Small | Default | Large
  final bool reduceMotion;
  final bool privateProjects;
  final bool appLockEnabled;
  final String activeLanguageCode;
  final String activeFontId;
  final String? lastBackupUtc;
  final int maxConcurrentDownloads;

  double get textScaleFactor {
    switch (textSize) {
      case 'Small':
        return 0.88;
      case 'Large':
        return 1.18;
      default:
        return 1.0;
    }
  }

  /// Maps UI quality label to the Rust `QualityProfile` contract name.
  String get rustQualityProfile {
    switch (defaultQuality) {
      case 'Simplified':
        return 'MOBILE_SAFE';
      case 'Advanced':
        return 'CINEMATIC';
      default:
        return 'BALANCED';
    }
  }

  LokaraAppSettings copyWith({
    bool? wifiOnlyDownloads,
    String? defaultQuality,
    bool? thermalProtection,
    bool? autoBackup,
    String? textSize,
    bool? reduceMotion,
    bool? privateProjects,
    bool? appLockEnabled,
    String? activeLanguageCode,
    String? activeFontId,
    String? lastBackupUtc,
    int? maxConcurrentDownloads,
  }) {
    return LokaraAppSettings(
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      thermalProtection: thermalProtection ?? this.thermalProtection,
      autoBackup: autoBackup ?? this.autoBackup,
      textSize: textSize ?? this.textSize,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      privateProjects: privateProjects ?? this.privateProjects,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      activeLanguageCode: activeLanguageCode ?? this.activeLanguageCode,
      activeFontId: activeFontId ?? this.activeFontId,
      lastBackupUtc: lastBackupUtc ?? this.lastBackupUtc,
      maxConcurrentDownloads:
          maxConcurrentDownloads ?? this.maxConcurrentDownloads,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'wifiOnlyDownloads': wifiOnlyDownloads,
    'defaultQuality': defaultQuality,
    'thermalProtection': thermalProtection,
    'autoBackup': autoBackup,
    'textSize': textSize,
    'reduceMotion': reduceMotion,
    'privateProjects': privateProjects,
    'appLockEnabled': appLockEnabled,
    'activeLanguageCode': activeLanguageCode,
    'activeFontId': activeFontId,
    'lastBackupUtc': lastBackupUtc,
    'maxConcurrentDownloads': maxConcurrentDownloads,
  };

  factory LokaraAppSettings.fromJson(Map<String, dynamic> json) {
    final q = (json['defaultQuality'] as String?) ?? 'Balanced';
    final ts = (json['textSize'] as String?) ?? 'Default';
    return LokaraAppSettings(
      wifiOnlyDownloads: (json['wifiOnlyDownloads'] as bool?) ?? true,
      defaultQuality: const {'Simplified', 'Balanced', 'Advanced'}.contains(q)
          ? q
          : 'Balanced',
      thermalProtection: (json['thermalProtection'] as bool?) ?? true,
      autoBackup: (json['autoBackup'] as bool?) ?? true,
      textSize: const {'Small', 'Default', 'Large'}.contains(ts)
          ? ts
          : 'Default',
      reduceMotion: (json['reduceMotion'] as bool?) ?? false,
      privateProjects: (json['privateProjects'] as bool?) ?? true,
      appLockEnabled: (json['appLockEnabled'] as bool?) ?? false,
      activeLanguageCode: (json['activeLanguageCode'] as String?) ?? 'en',
      activeFontId: (json['activeFontId'] as String?) ?? '',
      lastBackupUtc: json['lastBackupUtc'] as String?,
      maxConcurrentDownloads:
          ((json['maxConcurrentDownloads'] as num?)?.toInt() ?? 1).clamp(1, 2),
    );
  }
}

/// Authoritative persistent local user profile stored atomically at
/// `<appDataDir>/settings/user_profile.json` (zero cloud sync).
@immutable
class LokaraUserProfile {
  const LokaraUserProfile({
    this.displayName = 'LOKARA Creator',
    this.creatorRole = 'Storyteller',
    this.bio = '',
    this.avatarPath,
    this.preferredLanguageCode = 'en',
    this.updatedAtUtc = '',
  });

  final String displayName;
  final String creatorRole;
  final String bio;
  final String? avatarPath;
  final String preferredLanguageCode;
  final String updatedAtUtc;

  String get initials {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'LK';
    if (parts.length == 1) {
      final word = parts.first;
      return word.length >= 2
          ? word.substring(0, 2).toUpperCase()
          : word.toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  bool get hasExistingAvatar {
    final p = avatarPath;
    if (p == null || p.isEmpty) return false;
    try {
      return File(p).existsSync();
    } catch (_) {
      return false;
    }
  }

  LokaraUserProfile copyWith({
    String? displayName,
    String? creatorRole,
    String? bio,
    String? avatarPath,
    bool clearAvatar = false,
    String? preferredLanguageCode,
    String? updatedAtUtc,
  }) {
    return LokaraUserProfile(
      displayName: displayName ?? this.displayName,
      creatorRole: creatorRole ?? this.creatorRole,
      bio: bio ?? this.bio,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      preferredLanguageCode:
          preferredLanguageCode ?? this.preferredLanguageCode,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'displayName': displayName,
    'creatorRole': creatorRole,
    'bio': bio,
    'avatarPath': avatarPath,
    'preferredLanguageCode': preferredLanguageCode,
    'updatedAtUtc': updatedAtUtc,
  };

  factory LokaraUserProfile.fromJson(Map<String, dynamic> json) {
    final rawName = (json['displayName'] as String?)?.trim() ?? '';
    return LokaraUserProfile(
      displayName: rawName.isEmpty ? 'LOKARA Creator' : rawName,
      creatorRole: (json['creatorRole'] as String?)?.trim() ?? 'Storyteller',
      bio: (json['bio'] as String?)?.trim() ?? '',
      avatarPath: json['avatarPath'] as String?,
      preferredLanguageCode: (json['preferredLanguageCode'] as String?) ?? 'en',
      updatedAtUtc: (json['updatedAtUtc'] as String?) ?? '',
    );
  }
}

/// Real in-app notification item for Notification Center (replaces hardcoded
/// counts like `'3 new'` / `+ 2`).
@immutable
class LokaraNotificationEntry {
  const LokaraNotificationEntry({
    required this.id,
    required this.category,
    required this.title,
    required this.detail,
    required this.timestampUtc,
    this.actionLabel,
    this.read = false,
  });

  final String id;
  final String category; // Generation | Rendering | Downloads | System
  final String title;
  final String detail;
  final String timestampUtc;
  final String? actionLabel;
  final bool read;

  LokaraNotificationEntry copyWith({bool? read}) => LokaraNotificationEntry(
    id: id,
    category: category,
    title: title,
    detail: detail,
    timestampUtc: timestampUtc,
    actionLabel: actionLabel,
    read: read ?? this.read,
  );
}

/// Atomic `.tmp` + rename JSON repository for Settings & User Profile.
class LokaraSettingsStore {
  LokaraSettingsStore._();

  static File _settingsFile(String dataDir) =>
      File('$dataDir/settings/app_settings.json');

  static File _profileFile(String dataDir) =>
      File('$dataDir/settings/user_profile.json');

  static Future<LokaraAppSettings> loadSettings(String? dataDir) async {
    if (dataDir == null || dataDir.isEmpty) return const LokaraAppSettings();
    final f = _settingsFile(dataDir);
    if (!f.existsSync()) return const LokaraAppSettings();
    try {
      final raw = await f.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return LokaraAppSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const LokaraAppSettings();
  }

  static Future<void> saveSettings(
    String? dataDir,
    LokaraAppSettings settings,
  ) async {
    if (dataDir == null || dataDir.isEmpty) return;
    await _writeAtomic(_settingsFile(dataDir), settings.toJson());
  }

  static Future<LokaraUserProfile> loadProfile(String? dataDir) async {
    if (dataDir == null || dataDir.isEmpty) return const LokaraUserProfile();
    final f = _profileFile(dataDir);
    if (!f.existsSync()) return const LokaraUserProfile();
    try {
      final raw = await f.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return LokaraUserProfile.fromJson(decoded);
      }
    } catch (_) {}
    return const LokaraUserProfile();
  }

  static Future<void> saveProfile(
    String? dataDir,
    LokaraUserProfile profile,
  ) async {
    if (dataDir == null || dataDir.isEmpty) return;
    await _writeAtomic(_profileFile(dataDir), profile.toJson());
  }

  static Future<void> _writeAtomic(
    File target,
    Map<String, dynamic> payload,
  ) async {
    try {
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsString(jsonEncode(payload), flush: true);
      if (target.existsSync()) await target.delete();
      await tmp.rename(target.path);
    } catch (_) {}
  }
}
