import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_language_catalog.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/theme/lokara_theme_family.dart';
import '../../core/design_system/theme/lokara_theme_palettes.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.studioController,
    required this.onOpenDiagnostics,
    this.onBack,
    this.onOpenModelHub,
    this.onOpenAiRuntime,
    this.onOpenNotifications,
    this.onOpenStorage,
    this.onOpenAbout,
    this.onOpenLanguages,
  });

  final LokaraThemeController themeController;
  final LokaraStudioController studioController;
  final VoidCallback onOpenDiagnostics;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenAiRuntime;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenStorage;
  final VoidCallback? onOpenAbout;
  final VoidCallback? onOpenLanguages;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  LokaraThemeController get themeController => widget.themeController;
  LokaraStudioController get studioController => widget.studioController;
  VoidCallback get onOpenDiagnostics => widget.onOpenDiagnostics;

  void _msg(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openEditProfileSheet() async {
    final profile = studioController.userProfile;
    final nameCtrl = TextEditingController(text: profile.displayName);
    final roleCtrl = TextEditingController(text: profile.creatorRole);
    final bioCtrl = TextEditingController(text: profile.bio);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final c = LokaraColors.of(sheetCtx);
        final gold = LokaraConceptPalette.goldMid(sheetCtx);
        return ListenableBuilder(
          listenable: studioController,
          builder: (ctx, _) {
            final cur = studioController.userProfile;
            final hasAvatar = cur.hasExistingAvatar;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.cardStart,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: LokaraConceptPalette.goldBorder(ctx),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Edit Profile',
                      textAlign: TextAlign.center,
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LokaraConceptPalette.orbRingGradient(ctx),
                          ),
                          child: ClipOval(
                            child: hasAvatar
                                ? Image.file(
                                    File(cur.avatarPath!),
                                    fit: BoxFit.cover,
                                    errorBuilder: (errCtx, errObj, stack) =>
                                        _buildInitialsCircle(
                                          ctx,
                                          c,
                                          cur.initials,
                                        ),
                                  )
                                : _buildInitialsCircle(ctx, c, cur.initials),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    final saved = await studioController
                                        .pickAndSaveProfileAvatar();
                                    if (saved != null) {
                                      _msg('Profile photo updated.');
                                    }
                                  } catch (_) {
                                    _msg(
                                      studioController.lastBridgeError ?? 'Could not read that photo. Please try a local JPG or PNG image.',
                                    );
                                  }
                                },
                                icon: Icon(
                                  Icons.photo_library_outlined,
                                  size: 16,
                                  color: gold,
                                ),
                                label: const Text('Choose photo'),
                              ),
                              if (hasAvatar)
                                TextButton.icon(
                                  onPressed: () async {
                                    await studioController
                                        .removeProfileAvatar();
                                    _msg('Profile photo removed.');
                                  },
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                    color: c.error,
                                  ),
                                  label: Text(
                                    'Remove',
                                    style: TextStyle(color: c.error),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Display Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: roleCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Creator Role',
                        hintText: 'Storyteller, Director, 3D Artist...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bioCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Short Bio (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () async {
                              await studioController.updateUserProfile(
                                displayName: nameCtrl.text,
                                creatorRole: roleCtrl.text,
                                bio: bioCtrl.text,
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              _msg('Profile saved locally.');
                            },
                            child: const Text('Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    nameCtrl.dispose();
    roleCtrl.dispose();
    bioCtrl.dispose();
  }

  Widget _buildInitialsCircle(
    BuildContext context,
    LokaraColorTokens c,
    String initials,
  ) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LokaraGradients.primaryAction(c),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(color: c.primaryActionIcon, fontWeight: FontWeight.w800),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);
    final healthScore = studioController.diagnosticsReport?.healthScore ?? 98;
    final projectCount = studioController.visibleProjects.length;
    final worldCount = projectCount > 0 ? projectCount : 1;
    final profile = studioController.userProfile;
    final settings = studioController.appSettings;
    final unreadCount = studioController.unreadNotificationCount;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _SettingsHeroHeader(
                notificationCount: unreadCount,
                onBack: widget.onBack,
                onTapNotifications:
                    widget.onOpenNotifications ?? onOpenDiagnostics,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // USER PROFILE (bare top-right edit icon — zero padding/circle/border!)
                    const LokaraSectionTitleBar(title: 'User Profile'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.all(12),
                      child: Stack(
                        children: [
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Semantics(
                              button: true,
                              label: 'Edit profile',
                              child: Tooltip(
                                message: 'Edit profile',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _openEditProfileSheet,
                                  child: Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                    color: gold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Column(
                            children: [
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: _openEditProfileSheet,
                                    child: Container(
                                      width: 82,
                                      height: 82,
                                      padding: const EdgeInsets.all(3.5),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient:
                                            LokaraConceptPalette.orbRingGradient(
                                              context,
                                            ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: gold.withValues(alpha: 0.45),
                                            blurRadius: 18,
                                          ),
                                        ],
                                      ),
                                      child: ClipOval(
                                        child: profile.hasExistingAvatar
                                            ? Image.file(
                                                File(profile.avatarPath!),
                                                fit: BoxFit.cover,
                                                errorBuilder:
                                                    (errCtx, errObj, stack) =>
                                                        _buildInitialsCircle(
                                                          context,
                                                          c,
                                                          profile.initials,
                                                        ),
                                              )
                                            : _buildInitialsCircle(
                                                context,
                                                c,
                                                profile.initials,
                                              ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 22),
                                      child: Column(
                                        children: [
                                          Text(
                                            profile.displayName,
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            profile.bio.isNotEmpty
                                                ? profile.bio
                                                : profile.creatorRole,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.textSecondary,
                                                  fontSize: 11.2,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            studioController
                                                    .lowMemoryWarningActive
                                                ? 'Mem: LOW (${studioController.memoryPressureLevel})'
                                                : 'Lifecycle: ${studioController.lastLifecycleEvent}',
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      studioController
                                                          .lowMemoryWarningActive
                                                      ? c.warning
                                                      : c.textMuted,
                                                  fontSize: 10.2,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: c.backgroundStart
                                                  .withValues(alpha: 0.65),
                                              border: Border.all(
                                                color:
                                                    LokaraConceptPalette.goldBorder(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.shield_outlined,
                                                  size: 12,
                                                  color: gold,
                                                ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Text(
                                                    'Local profile · Offline ready',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color:
                                                              LokaraConceptPalette.goldHighlight(
                                                                context,
                                                              ),
                                                          fontSize: 10.2,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  for (final (idx, val, lbl) in [
                                    (0, '$projectCount', 'Projects'),
                                    (1, '$worldCount', 'Worlds'),
                                    (
                                      2,
                                      'v${studioController.buildInfo.appVersion}',
                                      'Build',
                                    ),
                                  ]) ...[
                                    if (idx > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          color: c.backgroundStart.withValues(
                                            alpha: 0.45,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                val,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      color: c.heading,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                              ),
                                            ),
                                            Text(
                                              lbl,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: c.textMuted,
                                                    fontSize: 10.5,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // APP THEME (5x2 concept swatch grid — ALL 20 themes!)
                    const LokaraSectionTitleBar(title: 'App Theme'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          _ConceptSegmentedPill<LokaraThemeMode>(
                            values: const [
                              (
                                LokaraThemeMode.light,
                                'Light',
                                Icons.light_mode_rounded,
                              ),
                              (
                                LokaraThemeMode.dark,
                                'Dark',
                                Icons.dark_mode_rounded,
                              ),
                            ],
                            selected: themeController.mode,
                            onSelected: themeController.setMode,
                          ),
                          const SizedBox(height: 12),
                          for (var row = 0; row < 2; row++) ...[
                            if (row > 0) const SizedBox(height: 8),
                            Row(
                              children: [
                                for (var col = 0; col < 5; col++) ...[
                                  if (col > 0) const SizedBox(width: 4),
                                  Expanded(
                                    child: _ThemeSwatchTile(
                                      family: LokaraThemeFamily
                                          .values[row * 5 + col],
                                      mode: themeController.mode,
                                      selected:
                                          LokaraThemeFamily.values[row * 5 +
                                              col] ==
                                          themeController.family,
                                      onTap: () => themeController.setFamily(
                                        LokaraThemeFamily.values[row * 5 + col],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                          const SizedBox(height: 10),
                          Divider(
                            height: 1,
                            color: c.divider.withValues(alpha: 0.45),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${themeController.family.displayName} · ${themeController.mode.label}',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '10 families × 2 modes. Changes apply instantly.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textMuted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // AI AND MODELS
                    const LokaraSectionTitleBar(title: 'AI and Models'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsNavRow(
                            icon: Icons.view_in_ar_rounded,
                            tint: c.accentLight,
                            title: 'Model Manager',
                            subtitle:
                                '13 categories · 29 models (zero duplicates)',
                            trailing:
                                '${studioController.modelManager.installedIds.length} installed',
                            onTap: widget.onOpenModelHub ?? onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.memory_rounded,
                            tint: c.info,
                            title: 'AI Runtime',
                            subtitle: 'Loading and memory management',
                            trailing: 'Auto',
                            onTap: widget.onOpenAiRuntime ?? onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.wifi_rounded,
                            tint: c.accent,
                            title: 'Download on Wi-Fi only',
                            subtitle: 'Large model downloads',
                            value:
                                studioController.appSettings.wifiOnlyDownloads,
                            onChanged: (v) async {
                              await studioController.setWifiOnlyDownloads(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // QUALITY AND PERFORMANCE
                    const LokaraSectionTitleBar(
                      title: 'Quality and Performance',
                    ),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            child: Column(
                              children: [
                                _SettingsHeaderInline(
                                  icon: Icons.speed_rounded,
                                  tint: c.warning,
                                  title: 'Default Quality',
                                  subtitle:
                                      studioController.thermalThrottleActive
                                      ? 'Protected: running ${studioController.effectiveQualityLabel}'
                                      : 'Advanced needs a capable device',
                                ),
                                const SizedBox(height: 8),
                                _ConceptSegmentedPill<String>(
                                  values: const [
                                    ('Simplified', 'Simplified', null),
                                    ('Balanced', 'Balanced', null),
                                    ('Advanced', 'Advanced', null),
                                  ],
                                  selected: settings.defaultQuality,
                                  onSelected: (v) async {
                                    await studioController.setDefaultQuality(v);
                                  },
                                ),
                              ],
                            ),
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.thermostat_rounded,
                            tint: c.error,
                            title: 'Thermal and Battery Protection',
                            subtitle: studioController.thermalThrottleActive
                                ? (studioController.thermalThrottleReason ??
                                      'Protection active')
                                : 'Lowers quality when the device runs hot',
                            value: settings.thermalProtection,
                            onChanged: (v) async {
                              await studioController.setThermalProtection(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // STORAGE AND BACKUP
                    const LokaraSectionTitleBar(title: 'Storage and Backup'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsNavRow(
                            icon: Icons.storage_rounded,
                            tint: c.info,
                            title: 'Storage Manager',
                            subtitle: 'Projects, cache, models, assets',
                            trailing:
                                '${studioController.deviceAvailStorageMb} MB free',
                            onTap: widget.onOpenStorage ?? onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.backup_rounded,
                            tint: c.success,
                            title: 'Auto Backup',
                            subtitle: settings.lastBackupUtc == null
                                ? 'Recovery snapshots every session'
                                : 'Last backup saved locally',
                            value: settings.autoBackup,
                            onChanged: (v) async {
                              await studioController.setAutoBackup(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // GENERAL (World Languages hub + Text Size + real Notifications + Reduce Motion)
                    const LokaraSectionTitleBar(title: 'General'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          Builder(
                            builder: (_) {
                              final activeLang =
                                  LokaraLanguageCatalog.findByCode(
                                    settings.activeLanguageCode,
                                  );
                              final fontsReady = studioController
                                  .languageManager
                                  .installedFontsCount(activeLang.code);
                              return _SettingsNavRow(
                                icon: Icons.translate_rounded,
                                tint: c.info,
                                title: 'Language',
                                subtitle:
                                    '${activeLang.englishName} · $fontsReady/5 fonts · 115 world languages',
                                trailing: activeLang.nativeName,
                                onTap:
                                    widget.onOpenLanguages ?? onOpenDiagnostics,
                              );
                            },
                          ),
                          _rowDivider(c),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            child: Column(
                              children: [
                                _SettingsHeaderInline(
                                  icon: Icons.text_fields_rounded,
                                  tint: c.warning,
                                  title: 'Text Size',
                                  subtitle: 'Clamped accessibility scaling',
                                ),
                                const SizedBox(height: 8),
                                _ConceptSegmentedPill<String>(
                                  values: const [
                                    ('Small', 'Small', null),
                                    ('Default', 'Default', null),
                                    ('Large', 'Large', null),
                                  ],
                                  selected: settings.textSize,
                                  onSelected: (v) async {
                                    await studioController.setTextSize(v);
                                  },
                                ),
                              ],
                            ),
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.notifications_none_rounded,
                            tint: c.error,
                            title: 'Notification Center',
                            subtitle: 'Render, download and system alerts',
                            trailing: unreadCount == 0
                                ? 'All read'
                                : '$unreadCount new',
                            onTap:
                                widget.onOpenNotifications ?? onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.motion_photos_off_rounded,
                            tint: c.accentLight,
                            title: 'Reduce Motion',
                            subtitle: 'Calmer animations',
                            value: settings.reduceMotion,
                            onChanged: (v) async {
                              await studioController.setReduceMotion(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // PRIVACY AND SECURITY
                    const LokaraSectionTitleBar(title: 'Privacy and Security'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsSwitchRow(
                            icon: Icons.shield_outlined,
                            tint: c.success,
                            title: 'Keep Projects Private',
                            subtitle: 'Masks titles & omits export metadata',
                            value: settings.privateProjects,
                            onChanged: (v) async {
                              await studioController.setPrivateProjects(v);
                            },
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.lock_outline_rounded,
                            tint: c.info,
                            title: 'App Lock',
                            subtitle: 'Fingerprint, face, or device PIN',
                            value: settings.appLockEnabled,
                            onChanged: (v) async {
                              final res = await studioController
                                  .setAppLockEnabled(v);
                              if (mounted && (!res.ok || v)) {
                                _msg(res.message);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // SYSTEM AND HEALTH (cleaned: removed About LOKARA & redundant links)
                    const LokaraSectionTitleBar(title: 'System and Health'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      borderRadius: 22,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsNavRow(
                            icon: Icons.monitor_heart_rounded,
                            tint: c.success,
                            title: 'Diagnostics',
                            subtitle: 'Rust, GPU, AI and render health',
                            trailing: studioController.diagnosticsReport == null
                                ? 'Run audit'
                                : '$healthScore · ${healthScore >= 80 ? 'Healthy' : 'Check'}',
                            onTap: onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.info_outline_rounded,
                            tint: c.info,
                            title: 'About LOKARA',
                            subtitle: 'Version, privacy, licences & feedback',
                            trailing:
                                'v${studioController.buildInfo.appVersion}',
                            onTap: widget.onOpenAbout ?? onOpenDiagnostics,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    const SizedBox(height: 10),
                    Text(
                      'LOKARA v${studioController.buildInfo.appVersion} · Offline-first AI 3D studio',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rowDivider(LokaraColorTokens c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Divider(height: 1, color: c.divider.withValues(alpha: 0.35)),
  );
}

class _SettingsHeroHeader extends StatelessWidget {
  const _SettingsHeroHeader({
    required this.notificationCount,
    required this.onTapNotifications,
    this.onBack,
  });

  final int notificationCount;
  final VoidCallback onTapNotifications;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final gold = LokaraConceptPalette.goldMid(context);

    return SizedBox(
      height: 158 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.62, 1.0],
              colors: [
                c.backgroundStart,
                c.backgroundStart,
                c.backgroundStart.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
            child: Image.asset(
              'assets/concept/home/hero_bg.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(1.0, 0.24),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.45, 0.78],
                colors: [
                  c.backgroundStart.withValues(alpha: isDark ? 0.88 : 0.92),
                  c.backgroundStart.withValues(alpha: isDark ? 0.50 : 0.58),
                  c.backgroundStart.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          if (onBack != null)
            Positioned(
              left: 12,
              top: topInset + 10,
              child: Tooltip(
                message: 'Back',
                child: GestureDetector(
                  onTap: onBack,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.hudGlassSurface.withValues(
                        alpha: isDark ? 0.72 : 0.90,
                      ),
                      border: Border.all(
                        color: c.hudGlassBorder.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 26,
                      color: c.hudGlassText,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: onBack != null ? 64 : 10,
            top: topInset + 2,
            child: const LokaraAppEmblem(size: 74),
          ),
          Positioned(
            right: 12,
            top: topInset + 10,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: 'Notifications',
                  child: GestureDetector(
                    onTap: onTapNotifications,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.hudGlassSurface.withValues(
                                alpha: isDark ? 0.72 : 0.90,
                              ),
                              border: Border.all(
                                color: c.hudGlassBorder.withValues(alpha: 0.65),
                              ),
                            ),
                            child: Icon(
                              Icons.notifications_none_rounded,
                              size: 21,
                              color: c.hudGlassText,
                            ),
                          ),
                          if (notificationCount > 0)
                            Positioned(
                              top: -2,
                              right: -2,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 18,
                                  minHeight: 18,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: c.error,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '$notificationCount',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: c.textOnAccent,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        height: 1.0,
                                      ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            top: topInset + 90,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.settings_rounded,
                  size: 31,
                  color: gold,
                  shadows: [
                    Shadow(color: gold.withValues(alpha: 0.55), blurRadius: 10),
                  ],
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) =>
                          LokaraConceptPalette.wordmarkGradient(context)
                              .createShader(rect),
                      child: Text(
                        'Settings',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontSize: 29,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: c.heading,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 15,
            right: 14,
            top: topInset + 128,
            child: Text(
              'Profile, theme and app preferences',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.textPrimary.withValues(alpha: 0.90),
                fontWeight: FontWeight.w500,
                fontSize: 12.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConceptSegmentedPill<T> extends StatelessWidget {
  const _ConceptSegmentedPill({
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String, IconData?)> values;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: isDark
            ? c.backgroundStart.withValues(alpha: 0.65)
            : c.divider.withValues(alpha: 0.35),
        border: Border.all(color: c.cardBorder.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          for (final item in values)
            Expanded(
              child: GestureDetector(
                onTap: () => onSelected(item.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: item.$1 == selected
                        ? LokaraConceptPalette.orbRingGradient(context)
                        : null,
                    boxShadow: item.$1 == selected
                        ? [
                            BoxShadow(
                              color: c.warning.withValues(alpha: 0.38),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (item.$3 != null) ...[
                        Icon(
                          item.$3,
                          size: 16,
                          color: item.$1 == selected
                              ? c.backgroundStart
                              : c.textSecondary,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            item.$2,
                            maxLines: 1,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: item.$1 == selected
                                      ? c.backgroundStart
                                      : c.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeSwatchTile extends StatelessWidget {
  const _ThemeSwatchTile({
    required this.family,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final LokaraThemeFamily family;
  final LokaraThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final preview = LokaraThemePalettes.tokensFor(family, mode);
    final gold = LokaraConceptPalette.goldMid(context);
    final shortName = family.displayName.split(' ').last;

    return Semantics(
      button: true,
      selected: selected,
      label: '${family.displayName} theme',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? gold
                            : c.cardBorder.withValues(alpha: 0.50),
                        width: selected ? 2.5 : 1.0,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          preview.backgroundStart,
                          preview.backgroundMiddle,
                          preview.accent,
                        ],
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: gold.withValues(alpha: 0.60),
                                blurRadius: 12,
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: c.cardShadow.withValues(alpha: 0.42),
                                offset: const Offset(0, 3),
                                blurRadius: 6,
                              ),
                            ],
                    ),
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: preview.accentLight,
                            boxShadow: [
                              BoxShadow(
                                color: preview.accentLight,
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      right: -2,
                      top: -4,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LokaraConceptPalette.orbRingGradient(
                            context,
                          ),
                          border: Border.all(
                            color: c.backgroundStart,
                            width: 1.4,
                          ),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 11,
                          color: c.backgroundStart,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                shortName,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? c.heading : c.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 10.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            _GlossIconSquare(icon: icon, tint: tint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    trailing!,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(Icons.chevron_right_rounded, color: c.accentLight, size: 20),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          _GlossIconSquare(icon: icon, tint: tint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: c.heading,
            activeTrackColor: c.warning,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SettingsHeaderInline extends StatelessWidget {
  const _SettingsHeaderInline({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        _GlossIconSquare(icon: icon, tint: tint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GlossIconSquare extends StatelessWidget {
  const _GlossIconSquare({required this.icon, required this.tint});

  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(tint, c.heading, 0.25)!,
            Color.lerp(tint, c.backgroundStart, 0.22)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: c.cardShadow.withValues(alpha: 0.42),
            offset: const Offset(0, 3),
            blurRadius: 6,
          ),
        ],
      ),
      child: Icon(icon, size: 18, color: c.textOnAccent),
    );
  }
}
