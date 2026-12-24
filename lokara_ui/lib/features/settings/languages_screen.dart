import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/bridge/lokara_language_catalog.dart';
import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// World Languages Hub — 115 living world languages with 5 verified distinct
/// Google Fonts (OFL) per script, 31 verified Piper Neural TTS voices, and
/// honest Android System TextToSpeech fallback for every remaining language.
///
/// Built strictly from [LokaraColorTokens] (zero hardcoded colors across all 20 themes).
class LanguagesScreen extends StatefulWidget {
  const LanguagesScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenSettings,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;

  @override
  State<LanguagesScreen> createState() => _LanguagesScreenState();
}

class _LanguagesScreenState extends State<LanguagesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _regionFilter = 'All';
  String? _expandedCode;

  static const List<String> _regions = [
    'All',
    'Installed',
    'European',
    'Indic',
    'Asian',
    'Middle East',
    'African',
    'Americas & Pacific',
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    unawaited(LokaraPlatformChannels.stopTts());
    super.dispose();
  }

  LokaraLanguageManager get _mgr => widget.controller.languageManager;

  void _msg(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  String _fmtBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes > 0) {
      return '${(bytes / 1024).round()} KB';
    }
    return '0 KB';
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, _mgr]),
      builder: (context, _) {
        final activeCode = widget.controller.appSettings.activeLanguageCode;
        final activeSpec = LokaraLanguageCatalog.findByCode(activeCode);
        final query = _searchCtrl.text.trim().toLowerCase();

        final filtered = LokaraLanguageCatalog.allLanguages.where((lang) {
          if (_regionFilter == 'Installed') {
            if (lang.code != activeSpec.code &&
                !_mgr.isAnyComponentInstalled(lang.code)) {
              return false;
            }
          } else if (_regionFilter != 'All' && lang.region != _regionFilter) {
            return false;
          }
          if (query.isEmpty) return true;
          return lang.englishName.toLowerCase().contains(query) ||
              lang.nativeName.toLowerCase().contains(query) ||
              lang.code.toLowerCase().contains(query) ||
              lang.script.toLowerCase().contains(query) ||
              lang.region.toLowerCase().contains(query);
        }).toList();

        return LokaraAmbientGlowBackdrop(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
                children: [
                  LokaraConceptSubpageHeader(
                    title: 'World Languages',
                    subtitle:
                        '115 languages · 5 distinct fonts · offline voice',
                    icon: Icons.translate_rounded,
                    onBack: widget.onBack,
                    onRightAction: widget.onOpenSettings,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ACTIVE LANGUAGE HERO CARD
                        const LokaraSectionTitleBar(title: 'Active Language'),
                        const SizedBox(height: 8),
                        _ActiveLanguageHeroCard(
                          spec: activeSpec,
                          controller: widget.controller,
                          manager: _mgr,
                          gold: gold,
                          onMsg: _msg,
                        ),
                        const SizedBox(height: 14),

                        // SEARCH BAR
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Search 115+ world languages...',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: c.textSecondary,
                            ),
                            suffixIcon: _searchCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  ),
                            filled: true,
                            fillColor: c.cardStart,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: c.cardBorder),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // REGION FILTER CHIPS
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final r in _regions) ...[
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(r),
                                    selected: _regionFilter == r,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _regionFilter = r),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        LokaraSectionTitleBar(
                          title: 'Catalog (${filtered.length})',
                        ),
                        const SizedBox(height: 8),

                        if (filtered.isEmpty)
                          LokaraBevelCard(
                            borderRadius: 18,
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              'No languages match your search.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: c.textSecondary),
                            ),
                          )
                        else
                          for (final lang in filtered) ...[
                            _LanguageCard(
                              spec: lang,
                              isActive: lang.code == activeSpec.code,
                              expanded: _expandedCode == lang.code,
                              controller: widget.controller,
                              manager: _mgr,
                              gold: gold,
                              fmtBytes: _fmtBytes,
                              onMsg: _msg,
                              onToggleExpand: () {
                                setState(() {
                                  _expandedCode = _expandedCode == lang.code
                                      ? null
                                      : lang.code;
                                });
                              },
                            ),
                            const SizedBox(height: 8),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActiveLanguageHeroCard extends StatelessWidget {
  const _ActiveLanguageHeroCard({
    required this.spec,
    required this.controller,
    required this.manager,
    required this.gold,
    required this.onMsg,
  });

  final LokaraLanguageSpec spec;
  final LokaraStudioController controller;
  final LokaraLanguageManager manager;
  final Color gold;
  final ValueChanged<String> onMsg;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final fontsInstalled = manager.installedFontsCount(spec.code);
    final hasVoice = manager.isVoiceInstalled(spec.code);
    final activeFontId = controller.appSettings.activeFontId;

    return LokaraBevelCard(
      highlight: true,
      goldTrim: true,
      borderRadius: 22,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LokaraThemeIconBadge(
                icon: Icons.translate_rounded,
                tint: gold,
                size: 40,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${spec.englishName} · ${spec.nativeName}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${spec.script} · ${spec.rtl ? 'RTL' : 'LTR'} · '
                      '$fontsInstalled/${spec.fonts.length} fonts · '
                      '${hasVoice ? 'Neural voice ready' : 'System TTS fallback'}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, fontSize: 11.2),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Preview voice',
                icon: Icon(Icons.volume_up_rounded, color: gold),
                onPressed: () async {
                  final ok = await LokaraPlatformChannels.speakTtsPreview(
                    languageCode: spec.code,
                    text: spec.sampleText,
                  );
                  if (!ok) {
                    onMsg('Voice preview requires Android TextToSpeech.');
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Directionality(
            textDirection: spec.rtl ? TextDirection.rtl : TextDirection.ltr,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: c.backgroundStart.withValues(alpha: 0.48),
                border: Border.all(
                  color: LokaraConceptPalette.goldBorder(context),
                ),
              ),
              child: Text(
                spec.sampleText,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: c.heading,
                  fontFamily: controller.activeFontFamily,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '5 Verified Font Styles (UI · 3D World Text · Video Subtitles)',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: c.textMuted, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in spec.fonts)
                Builder(
                  builder: (_) {
                    final installed = manager.isFontInstalled(
                      spec.code,
                      f.fontId,
                    );
                    final selected = activeFontId == f.fontId;
                    return ActionChip(
                      avatar: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : (installed
                                  ? Icons.font_download_rounded
                                  : Icons.download_rounded),
                        size: 16,
                        color: selected ? c.primaryActionIcon : gold,
                      ),
                      label: Text('${f.styleLabel}: ${f.familyName}'),
                      backgroundColor: selected ? gold : c.chipBackground,
                      labelStyle: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(
                            color: selected ? c.backgroundStart : c.heading,
                            fontWeight: FontWeight.w600,
                          ),
                      onPressed: () async {
                        if (installed) {
                          final path = manager.fontLocalPath(
                            spec.code,
                            f.fontId,
                          );
                          await controller.setActiveWorldLanguage(
                            spec.code,
                            fontId: f.fontId,
                            fontFamily: f.familyName,
                            fontFilePath: path,
                            rtl: spec.rtl,
                          );
                          onMsg('Applied ${f.familyName} across LOKARA.');
                        } else {
                          final err = await manager.downloadFont(
                            spec.code,
                            f,
                            wifiOnly: controller.appSettings.wifiOnlyDownloads,
                          );
                          onMsg(
                            err ?? 'Queued ${f.familyName} (${f.sizeLabel}).',
                          );
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard({
    required this.spec,
    required this.isActive,
    required this.expanded,
    required this.controller,
    required this.manager,
    required this.gold,
    required this.fmtBytes,
    required this.onMsg,
    required this.onToggleExpand,
  });

  final LokaraLanguageSpec spec;
  final bool isActive;
  final bool expanded;
  final LokaraStudioController controller;
  final LokaraLanguageManager manager;
  final Color gold;
  final String Function(int) fmtBytes;
  final ValueChanged<String> onMsg;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final fontsCount = manager.installedFontsCount(spec.code);
    final voice = spec.neuralVoice;
    final voiceReady = manager.isVoiceInstalled(spec.code);
    final installedBytes = manager.installedBytesFor(spec.code);

    return LokaraBevelCard(
      highlight: isActive,
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleExpand,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${spec.englishName} (${spec.nativeName})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          if (spec.rtl) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                color: c.warning.withValues(alpha: 0.2),
                              ),
                              child: Text(
                                'RTL',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: c.warning,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                          ],
                          if (isActive) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.check_circle_rounded,
                              size: 15,
                              color: c.success,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${spec.region} · ${spec.script} · '
                        '$fontsCount/5 fonts · '
                        '${voice != null ? (voiceReady ? 'Piper voice installed' : 'Piper ${voice.sizeLabel}') : 'System TTS'}'
                        '${installedBytes > 0 ? ' · ${fmtBytes(installedBytes)}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textMuted, fontSize: 10.6),
                      ),
                    ],
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: c.textSecondary,
                ),
              ],
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: c.divider.withValues(alpha: 0.35)),
            const SizedBox(height: 10),
            Directionality(
              textDirection: spec.rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Text(
                spec.sampleText,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: isActive
                      ? null
                      : () async {
                          await manager.installLanguageMetadataPack(spec);
                          await controller.setActiveWorldLanguage(
                            spec.code,
                            rtl: spec.rtl,
                          );
                          onMsg('Active language set to ${spec.englishName}.');
                        },
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: Text(isActive ? 'Active' : 'Set Active'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await manager.downloadAllFontsForLanguage(
                      spec,
                      wifiOnly: controller.appSettings.wifiOnlyDownloads,
                    );
                    onMsg(
                      'Queued ${spec.englishName} pack & 5 verified OFL fonts.',
                    );
                  },
                  icon: const Icon(Icons.font_download_rounded, size: 16),
                  label: Text(
                    fontsCount == spec.fonts.length
                        ? '5 Fonts Ready'
                        : 'Get 5 Fonts',
                  ),
                ),
                if (voice != null && !voiceReady)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final err = await manager.downloadNeuralVoice(
                        spec,
                        wifiOnly: controller.appSettings.wifiOnlyDownloads,
                      );
                      onMsg(
                        err ??
                            'Queued ${spec.englishName} Piper voice (${voice.sizeLabel}).',
                      );
                    },
                    icon: const Icon(Icons.record_voice_over_rounded, size: 16),
                    label: Text('Voice (${voice.sizeLabel})'),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await LokaraPlatformChannels.speakTtsPreview(
                      languageCode: spec.code,
                      text: spec.sampleText,
                    );
                    if (!ok) {
                      onMsg('Voice preview runs on Android devices.');
                    }
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Speak'),
                ),
                if (installedBytes > 0)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await manager.deleteLanguagePack(spec.code);
                      onMsg('Deleted downloaded ${spec.englishName} pack.');
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: c.error,
                    ),
                    label: Text('Delete', style: TextStyle(color: c.error)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Per-font download progress list
            for (final font in spec.fonts) ...[
              Builder(
                builder: (_) {
                  final jobId = 'font_${spec.code}_${font.fontId}';
                  final st = manager.statusFor(jobId);
                  final inst = manager.isFontInstalled(spec.code, font.fontId);
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          inst
                              ? Icons.check_circle_outline_rounded
                              : Icons.text_fields_rounded,
                          size: 14,
                          color: inst ? c.success : c.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${font.styleLabel} · ${font.familyName} (${font.sizeLabel})',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: 11,
                                ),
                          ),
                        ),
                        if (st == LokaraAssetStatus.downloading ||
                            st == LokaraAssetStatus.verifying ||
                            st == LokaraAssetStatus.queued)
                          SizedBox(
                            width: 68,
                            child: LinearProgressIndicator(
                              value: st == LokaraAssetStatus.verifying
                                  ? null
                                  : manager.progressFor(jobId),
                            ),
                          )
                        else if (!inst)
                          TextButton(
                            onPressed: () async {
                              final err = await manager.downloadFont(
                                spec.code,
                                font,
                                wifiOnly:
                                    controller.appSettings.wifiOnlyDownloads,
                              );
                              onMsg(
                                err ??
                                    'Queued ${font.familyName} (${font.sizeLabel}).',
                              );
                            },
                            child: const Text('Get'),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ],
      ),
    );
  }
}
