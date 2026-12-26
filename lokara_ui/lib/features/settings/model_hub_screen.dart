import 'package:flutter/material.dart';

import '../../core/bridge/lokara_model_hub.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 16 (`ModelHub.dc.html`) & Phase 9 — Clean, uncluttered 20-theme Model Hub
/// for the 29-entry, 13-category zero-duplicate catalogue.
///
/// Design & honesty rules:
/// - **One flat model list** (zero nested category cards or duplicate rows).
/// - **Phone-memory storage only**: models live outside app-private storage,
///   re-verify on launch/resume, and load into RAM on demand (`max 1 resident`).
/// - **5 clear honest states**: `In RAM`, `Ready`, `Relink`, `Source Only` /
///   `Laptop Pack`, and `Get` / `Resume`.
class ModelHubScreen extends StatefulWidget {
  const ModelHubScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenStorage,
    this.onOpenRuntime,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenStorage;
  final VoidCallback? onOpenRuntime;

  @override
  State<ModelHubScreen> createState() => _ModelHubScreenState();
}

class _ModelHubScreenState extends State<ModelHubScreen> {
  String _filter = 'All';
  String _query = '';
  bool _showAgentPlan = false;

  LokaraModelManager get _mgr => widget.controller.modelManager;

  static const _filters = [
    'All',
    'Ready',
    'Story',
    'World',
    'Character',
    'Camera',
    'Vision',
    'Depth',
    'Voice',
    'Image',
    'Upscale',
    '3D',
    'Cut-outs',
    'Indian',
    'Studio Packs',
  ];

  @override
  void initState() {
    super.initState();
    _mgr.attachBackgroundEvents();
    _mgr.syncModelLocationsFromAndroid();
    _mgr.syncActiveBackgroundJobs();
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleGetModel(LokaraModelMetadata model) async {
    final err = await _mgr.startDownload(
      modelId: model.modelId,
      availableStorageMb: widget.controller.deviceAvailStorageMb > 0
          ? widget.controller.deviceAvailStorageMb
          : 24 * 1024,
      onWifi: widget.controller.appSettings.wifiOnlyDownloads,
    );
    if (!mounted) return;
    if (err == 'manifest_pin_required') {
      _openModelDetailSheet(model, promptForPin: true);
    } else if (err != null) {
      _showMsg(err);
    } else {
      _showMsg('Downloading ${model.displayName} to phone memory.');
    }
  }

  Future<void> _handleLinkModel(LokaraModelMetadata? model) async {
    final cat =
        model?.taskCategory ??
        (_filter == 'All' || _filter == 'Ready' ? 'Story' : _filter);
    final res = await _mgr.importModelForCategory(
      cat,
      modelId: model?.modelId ?? '',
    );
    if (!mounted) return;
    _showMsg(res.message);
  }

  Future<void> _handleAutoSetup() async {
    final totalRam = widget.controller.deviceTotalRamMb > 0
        ? widget.controller.deviceTotalRamMb
        : 8192;
    final availRam = widget.controller.deviceAvailRamMb > 0
        ? widget.controller.deviceAvailRamMb
        : 5200;
    final availStorage = widget.controller.deviceAvailStorageMb > 0
        ? widget.controller.deviceAvailStorageMb
        : 24 * 1024;
    final summary = await _mgr.autoSetupAgents(
      totalRamMb: totalRam,
      availRamMb: availRam,
      availableStorageMb: availStorage,
      onWifi: widget.controller.appSettings.wifiOnlyDownloads,
    );
    if (!mounted) return;
    _showMsg(
      'Auto-setup: ${summary.alreadyInstalled} ready, ${summary.queued} downloading, ${summary.awaitingPin} awaiting pin.',
    );
  }

  void _openModelDetailSheet(
    LokaraModelMetadata model, {
    bool promptForPin = false,
  }) {
    final urlCtrl = TextEditingController(text: model.downloadUrl ?? '');
    final shaCtrl = TextEditingController(text: model.expectedSha256 ?? '');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LokaraColors.of(context).elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final c = LokaraColors.of(ctx);
        final gold = LokaraConceptPalette.goldMid(ctx);
        final loc = _mgr.locationFor(model.modelId);
        final ready = _mgr.isInstalled(model.modelId);
        final inRam = _mgr.isLoaded(model.modelId);
        final needsRelink = loc != null && loc.needsRelink;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            18 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  model.displayName,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${model.allCategories.join(' · ')} · ${model.publisher} · v${model.version} · ${model.licenseLabel}',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 12),
                LokaraBevelCard(
                  borderRadius: 16,
                  lipHeight: 2,
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.recommendationReason,
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${model.downloadSizeLabel} · ${model.estimatedRamLabel} · ${model.fileFormat.toUpperCase()} (${model.quantization}) · ${model.runtimeId}',
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        model.compatibilityUncertainty,
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: c.warning),
                      ),
                      if (model.licenceFlag != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Licence check: ${model.licenceFlag}',
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: c.warning,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (model.upstreamUrl != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Upstream repo: ${model.upstreamUrl}',
                          style: Theme.of(ctx).textTheme.bodySmall
                              ?.copyWith(color: c.info),
                        ),
                      ],
                      for (final lim in model.limitations) ...[
                        const SizedBox(height: 3),
                        Text(
                          '• $lim',
                          style: Theme.of(ctx).textTheme.bodySmall
                              ?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                if (loc != null) ...[
                  const SizedBox(height: 10),
                  LokaraBevelCard(
                    borderRadius: 14,
                    lipHeight: 2,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ready
                              ? 'Ready on Phone Memory'
                              : switch (loc.status) {
                                  LokaraModelLocationStatus.permissionLost =>
                                    'Access Revoked — Relink Required',
                                  LokaraModelLocationStatus.wrongFormat =>
                                    'Wrong File Format — Replace Required',
                                  LokaraModelLocationStatus
                                      .incompatibleBundle =>
                                    'Incompatible MNN Bundle Layout',
                                  _ =>
                                    'File Moved or Missing — Relink Required',
                                },
                          style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                            color: ready
                                ? c.success
                                : (loc.isInvalidFormat ? c.error : c.warning),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (loc.formatSummary.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Detected: ${loc.formatSummary}',
                            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              color: c.info,
                              fontSize: 10.4,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 3),
                        Text(
                          loc.statusReason.isNotEmpty && !ready
                              ? loc.statusReason
                              : (loc.displayPath.isNotEmpty
                                    ? loc.displayPath
                                    : loc.fileName),
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: loc.isInvalidFormat
                                ? c.error
                                : c.textSecondary,
                            fontSize: 10.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (ready)
                              OutlinedButton.icon(
                                onPressed: () {
                                  if (inRam) {
                                    _mgr.unloadModel(model.modelId);
                                  } else {
                                    _mgr.loadModel(model.modelId);
                                  }
                                  Navigator.of(ctx).pop();
                                },
                                icon: Icon(
                                  inRam
                                      ? Icons.eject_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 14,
                                  color: gold,
                                ),
                                label: Text(
                                  inRam ? 'Unload RAM' : 'Load into RAM',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final res = await _mgr
                                    .verifyModelReadyOnPhoneMemory(
                                      model.modelId,
                                    );
                                await _mgr.syncModelLocationsFromAndroid();
                                if (!mounted) return;
                                _showMsg(res.message);
                              },
                              icon: Icon(
                                Icons.verified_outlined,
                                size: 14,
                                color: c.info,
                              ),
                              label: const Text(
                                'Verify',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                            if (needsRelink && model.hasVerifiedPin)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await _mgr.forgetModelLocation(model.modelId);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  await _handleGetModel(model);
                                },
                                icon: Icon(
                                  Icons.download_rounded,
                                  size: 14,
                                  color: c.success,
                                ),
                                label: Text(
                                  model.isMultiFileBundle
                                      ? 'Download Non-ZIP (${model.bundleFiles.length} files)'
                                      : 'Download Fresh Copy',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: c.success,
                                  ),
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                Navigator.of(ctx).pop();
                                await _handleLinkModel(model);
                              },
                              icon: Icon(
                                Icons.link_rounded,
                                size: 14,
                                color: gold,
                              ),
                              label: Text(
                                needsRelink ? 'Relink File' : 'Replace Link',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                await _mgr.forgetModelLocation(model.modelId);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                if (!mounted) return;
                                _showMsg(
                                  'Forgot saved link for ${model.displayName}. File on phone memory was kept.',
                                );
                              },
                              icon: Icon(
                                Icons.link_off_rounded,
                                size: 14,
                                color: c.error,
                              ),
                              label: Text(
                                'Forget',
                                style: TextStyle(color: c.error, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (model.isSourceOnly)
                  LokaraBevelCard(
                    borderRadius: 14,
                    lipHeight: 2,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Icon(Icons.code_rounded, size: 20, color: c.info),
                        const SizedBox(height: 4),
                        Text(
                          'PyTorch source package (no direct phone runtime yet). Use our built-in procedural rig today or link a converted local pack below.',
                          textAlign: TextAlign.center,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: c.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (model.isLaptopPack)
                  LokaraBevelCard(
                    borderRadius: 14,
                    lipHeight: 2,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Icon(Icons.laptop_mac_rounded, size: 20, color: gold),
                        const SizedBox(height: 4),
                        Text(
                          'Laptop-made Studio Pack — generate on your laptop and import the pack from phone memory.',
                          textAlign: TextAlign.center,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: c.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ExpansionTile(
                    initiallyExpanded: promptForPin && !model.hasVerifiedPin,
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      model.hasVerifiedPin
                          ? 'Advanced: Custom Mirror & SHA-256'
                          : 'Attach Authorized HTTPS Mirror & SHA-256',
                      style: Theme.of(ctx).textTheme.labelMedium
                          ?.copyWith(color: gold, fontWeight: FontWeight.w700),
                    ),
                    children: [
                      TextField(
                        controller: urlCtrl,
                        decoration: const InputDecoration(
                          labelText: 'HTTPS model URL',
                          hintText: 'https://.../model.gguf',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: shaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Expected SHA-256 (64 hex)',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await _handleLinkModel(model);
                        },
                        icon: Icon(Icons.link_rounded, size: 16, color: c.info),
                        label: const Text('Link File'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (model.isSourceOnly || model.isLaptopPack)
                      Expanded(
                        child: LokaraBevelButton(
                          label: 'Close',
                          minHeight: 42,
                          borderRadius: 12,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      )
                    else
                      Expanded(
                        child: LokaraBevelButton(
                          label: ready
                              ? 'Ready'
                              : model.hasVerifiedPin
                              ? 'Download'
                              : 'Save Pin & Get',
                          minHeight: 42,
                          borderRadius: 12,
                          onPressed: () async {
                            if (ready) {
                              Navigator.of(ctx).pop();
                              return;
                            }
                            if (!model.hasVerifiedPin ||
                                urlCtrl.text.trim() !=
                                    (model.downloadUrl ?? '').trim() ||
                                shaCtrl.text.trim() !=
                                    (model.expectedSha256 ?? '').trim()) {
                              final err = _mgr.pinDownloadSource(
                                modelId: model.modelId,
                                httpsUrl: urlCtrl.text,
                                expectedSha256: shaCtrl.text,
                              );
                              if (err != null) {
                                _showMsg(err);
                                return;
                              }
                            }
                            Navigator.of(ctx).pop();
                            await _handleGetModel(model);
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      urlCtrl.dispose();
      shaCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    return ListenableBuilder(
      listenable: _mgr,
      builder: (context, _) {
        final totalRam = widget.controller.deviceTotalRamMb > 0
            ? widget.controller.deviceTotalRamMb
            : 8192;
        final availRam = widget.controller.deviceAvailRamMb > 0
            ? widget.controller.deviceAvailRamMb
            : 5200;
        final autoPlan = _mgr.resolveAutoPlan(
          totalRamMb: totalRam,
          availRamMb: availRam,
        );
        final readyCount = _mgr.installedIds.length;
        final q = _query.trim().toLowerCase();

        final visibleModels = _mgr.catalog.where((m) {
          if (_filter == 'Ready' && !_mgr.isInstalled(m.modelId)) {
            return false;
          } else if (_filter != 'All' &&
              _filter != 'Ready' &&
              !m.servesCategory(_filter)) {
            return false;
          }
          if (q.isNotEmpty) {
            final hay =
                '${m.displayName} ${m.allCategories.join(' ')} ${m.badge} ${m.publisher} ${m.licenseLabel}'
                    .toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        }).toList();

        return LokaraAmbientGlowBackdrop(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 136 : 28),
                children: [
                  LokaraConceptSubpageHeader(
                    title: 'Model Hub',
                    subtitle: 'Phone-memory AI models · load on demand',
                    icon: Icons.hub_rounded,
                    onBack: widget.onBack,
                    onRightAction: widget.onOpenRuntime,
                    rightActionIcon: Icons.memory_rounded,
                    rightActionTooltip: 'AI Runtime',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ONE COMPACT STORAGE & QUICK ACTIONS CARD
                        LokaraBevelCard(
                          highlight: true,
                          goldTrim: true,
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  LokaraThemeIconBadge(
                                    icon: Icons.sd_storage_outlined,
                                    tint: readyCount > 0 ? c.success : c.info,
                                    size: 36,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _mgr.modelsFolderLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        Text(
                                          '$readyCount ready · peak RAM under 3.7 GB · 1 model in RAM',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                                fontSize: 10.6,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => _showAgentPlan = !_showAgentPlan,
                                    ),
                                    child: Text(
                                      _showAgentPlan ? 'Hide' : 'Plan',
                                      style: TextStyle(
                                        color: gold,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        foregroundColor: c.heading,
                                        side: BorderSide(
                                          color: c.cardBorder.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                      ),
                                      onPressed: () async {
                                        final picked = await _mgr
                                            .chooseModelsFolder();
                                        if (!mounted) return;
                                        _showMsg(
                                          picked != null
                                              ? 'Folder saved: ${picked.label}'
                                              : 'Folder picker is only available on Android (cancelled).',
                                        );
                                      },
                                      icon: Icon(
                                        Icons.folder_open_rounded,
                                        size: 14,
                                        color: gold,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Folder',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        foregroundColor: c.heading,
                                        side: BorderSide(
                                          color: c.cardBorder.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                      ),
                                      onPressed: () => _handleLinkModel(null),
                                      icon: Icon(
                                        Icons.link_rounded,
                                        size: 14,
                                        color: c.info,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Link File',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: LokaraBevelButton(
                                      label: 'Auto-Setup',
                                      minHeight: 36,
                                      borderRadius: 11,
                                      onPressed: _handleAutoSetup,
                                    ),
                                  ),
                                ],
                              ),
                              if (_showAgentPlan) ...[
                                const SizedBox(height: 10),
                                Divider(
                                  height: 1,
                                  color: c.divider.withValues(alpha: 0.3),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Recommended Plan · ${autoPlan.tier}',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: gold,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                for (final a in autoPlan.assignments)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _mgr.isInstalled(a.modelId)
                                              ? Icons.check_circle_rounded
                                              : Icons.radio_button_unchecked,
                                          size: 13,
                                          color: _mgr.isInstalled(a.modelId)
                                              ? c.success
                                              : c.textMuted,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '${a.agentLabel} → ${a.displayName}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontSize: 11,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          a.downloadSizeLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: c.textMuted,
                                                fontSize: 10,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                              if (_mgr.statusMessage != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _mgr.statusMessage!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: gold, fontSize: 10.4),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // SEARCH + SINGLE HORIZONTAL FILTER STRIP
                        TextField(
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            hintText: 'Search 29 models...',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: c.backgroundStart.withValues(alpha: 0.5),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: c.cardBorder.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final key in _filters)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(
                                      key == 'Ready'
                                          ? 'Ready ($readyCount)'
                                          : key,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    selected: _filter == key,
                                    selectedColor: c.chipSelected,
                                    backgroundColor: c.chipBackground,
                                    onSelected: (_) =>
                                        setState(() => _filter = key),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

                        // ONE FLAT, CLEAN MODEL LIST (ZERO NESTED CATEGORY CARDS!)
                        LokaraSectionTitleBar(
                          title: _filter == 'All'
                              ? 'All Models (${visibleModels.length})'
                              : '$_filter (${visibleModels.length})',
                        ),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Column(
                            children: [
                              if (visibleModels.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 18,
                                  ),
                                  child: Text(
                                    _filter == 'Ready'
                                        ? 'No models are ready on phone memory yet. Download one or tap Link File.'
                                        : 'No matching models found.',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: c.textSecondary),
                                  ),
                                ),
                              for (
                                var i = 0;
                                i < visibleModels.length;
                                i++
                              ) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    color: c.divider.withValues(alpha: 0.25),
                                  ),
                                _buildFlatModelRow(visibleModels[i], c, gold),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // FOOTER ACTIONS
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  foregroundColor: c.heading,
                                  side: BorderSide(
                                    color: c.cardBorder.withValues(alpha: 0.55),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () async {
                                  _mgr.syncFromRustBridge();
                                  await _mgr.syncModelLocationsFromAndroid();
                                  if (!mounted) return;
                                  _showMsg(
                                    'Verified: ${_mgr.installedIds.length} ready out of ${_mgr.catalog.length} models.',
                                  );
                                },
                                icon: Icon(
                                  Icons.sync_rounded,
                                  size: 16,
                                  color: c.info,
                                ),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Refresh Ready'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LokaraBevelButton(
                                label: 'Manage Storage',
                                icon: Icons.storage_rounded,
                                minHeight: 44,
                                borderRadius: 14,
                                onPressed: widget.onOpenStorage,
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildFlatModelRow(
    LokaraModelMetadata m,
    LokaraColorTokens c,
    Color gold,
  ) {
    final ready = _mgr.isInstalled(m.modelId);
    final inRam = _mgr.isLoaded(m.modelId);
    final loc = _mgr.locationFor(m.modelId);
    final needsRelink = loc != null && loc.needsRelink;
    final task = _mgr.taskFor(m.modelId);
    final activeDl =
        !ready &&
        task != null &&
        (task.state == LokaraDownloadState.downloading ||
            task.state == LokaraDownloadState.verifying ||
            task.state == LokaraDownloadState.queued);
    final reused = m.isReusedIn(_filter);

    return InkWell(
      onTap: () => _openModelDetailSheet(m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            m.displayName,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                          ),
                          if (reused)
                            Text(
                              'Shared',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: c.info,
                                    fontSize: 9.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          if (m.licenceFlag != null && !ready)
                            Text(
                              'Licence Check',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: c.warning,
                                    fontSize: 9.6,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${m.allCategories.join(', ')} · ${m.downloadSizeLabel} · ${m.estimatedRamLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary, fontSize: 10.6),
                      ),
                      if (loc != null && loc.displayPath.isNotEmpty)
                        Text(
                          needsRelink
                              ? switch (loc.status) {
                                  LokaraModelLocationStatus.permissionLost =>
                                    'Permission revoked: ${loc.displayPath}',
                                  LokaraModelLocationStatus.wrongFormat =>
                                    'Wrong format: ${loc.displayPath}',
                                  LokaraModelLocationStatus
                                      .incompatibleBundle =>
                                    'Incompatible bundle: ${loc.displayPath}',
                                  _ => 'Missing: ${loc.displayPath}',
                                }
                              : loc.displayPath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: needsRelink
                                    ? (loc.isInvalidFormat
                                          ? c.error
                                          : c.warning)
                                    : c.success,
                                fontSize: 9.6,
                              ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildActionPill(
                  m: m,
                  c: c,
                  gold: gold,
                  ready: ready,
                  inRam: inRam,
                  needsRelink: needsRelink,
                  activeDl: activeDl,
                  task: task,
                ),
              ],
            ),
            if (!ready &&
                !needsRelink &&
                task != null &&
                task.state != LokaraDownloadState.installed) ...[
              const SizedBox(height: 6),
              LokaraProgressBar(fraction: task.progress, height: 5),
              if (task.message != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    task.message!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textMuted, fontSize: 9.8),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionPill({
    required LokaraModelMetadata m,
    required LokaraColorTokens c,
    required Color gold,
    required bool ready,
    required bool inRam,
    required bool needsRelink,
    required bool activeDl,
    required LokaraModelDownloadTask? task,
  }) {
    Widget pill(String text, Color fg, {VoidCallback? onTap}) => InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          color: fg.withValues(alpha: 0.16),
          border: Border.all(color: fg.withValues(alpha: 0.55)),
        ),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
            fontSize: 10.6,
          ),
        ),
      ),
    );

    if (inRam) {
      return pill('In RAM', gold, onTap: () => _openModelDetailSheet(m));
    }
    if (ready) {
      return pill('Ready', c.success, onTap: () => _openModelDetailSheet(m));
    }
    if (needsRelink) {
      return pill('Relink', c.warning, onTap: () => _handleLinkModel(m));
    }
    if (activeDl) {
      return IconButton(
        tooltip: 'Pause',
        icon: Icon(Icons.pause_rounded, size: 19, color: gold),
        onPressed: () => _mgr.pauseDownload(m.modelId),
      );
    }
    if (m.isSourceOnly) {
      return pill('Source Only', c.info, onTap: () => _openModelDetailSheet(m));
    }
    if (m.isLaptopPack) {
      return pill(
        'Laptop Pack',
        c.warning,
        onTap: () => _openModelDetailSheet(m),
      );
    }
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(58, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        foregroundColor: c.heading,
        side: BorderSide(color: gold.withValues(alpha: 0.65)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      onPressed: () => _handleGetModel(m),
      child: Text(
        task?.state == LokaraDownloadState.paused ||
                task?.state == LokaraDownloadState.interrupted
            ? 'Resume'
            : 'Get',
        style: const TextStyle(fontSize: 11),
      ),
    );
  }
}
