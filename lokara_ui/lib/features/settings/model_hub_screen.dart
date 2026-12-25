import 'package:flutter/material.dart';

import '../../core/bridge/lokara_model_hub.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 16 (`ModelHub.dc.html`) & Phase 9 (`9.1–9.4`) — Complete 20-theme
/// Model Hub with **13 categories & 29 unique entries** (26 phone files +
/// 3 laptop Studio Packs, zero duplicates), phone-memory zero-copy storage,
/// RAM-tier automatic agent-to-model setup, search + task/licence filtering,
/// manifest URL + SHA-256 pin attachment, and resumable HTTPS downloads.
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
  String _taskFilter = 'All';
  String _licenceFilter = 'All';
  String _query = '';
  bool _showAgentPlan = false;

  LokaraModelManager get _mgr => widget.controller.modelManager;

  @override
  void initState() {
    super.initState();
    _mgr.attachBackgroundEvents();
    _mgr.syncModelLocationsFromAndroid();
    _mgr.syncActiveBackgroundJobs();
  }

  static const _filters = [
    'All',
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

  static const _groupMeta = <String, (String, String, IconData)>{
    'Story': (
      'Story and Narrative',
      'Plots, scenes and dialogue outlines',
      Icons.menu_book_rounded,
    ),
    'World': (
      'World and Environment',
      'Biomes, layouts and world rules',
      Icons.public_rounded,
    ),
    'Character': (
      'Character and Animation',
      'Roles, moods, actions and poses',
      Icons.accessibility_new_rounded,
    ),
    'Camera': (
      'Camera and Cinematic',
      'Shot lists, lenses and camera moves',
      Icons.videocam_outlined,
    ),
    'Vision': (
      'Image Understanding',
      'Read reference images and sketches',
      Icons.image_search_rounded,
    ),
    'Depth': (
      'Depth Estimation',
      'Turn a photo into scene depth',
      Icons.layers_outlined,
    ),
    'Voice': (
      'Voice, Dialogue and Sound',
      'Narration, listening and sound effects',
      Icons.graphic_eq_rounded,
    ),
    'Image': (
      'Picture Generation',
      'Photorealistic SD 1.5 & fast stills on phone',
      Icons.photo_camera_back_outlined,
    ),
    'Upscale': (
      'Upscale and Finish',
      '4× enhancement from 512 px up to 2048 px',
      Icons.hd_outlined,
    ),
    '3D': (
      '3D Objects and Humans',
      'Image-to-3D meshes, human bodies & 2.5D depth',
      Icons.view_in_ar_rounded,
    ),
    'Cut-outs': (
      'Cut-outs and Tracking',
      'Video tracking, masks and background removal',
      Icons.content_cut_rounded,
    ),
    'Indian': (
      'Indian Languages (Malayalam first)',
      'Translation, voice and Malayalam listening',
      Icons.translate_rounded,
    ),
    'Studio Packs': (
      'Studio Packs (Laptop-Made)',
      'High-end stills, 3D PBR assets & 480p video packs',
      Icons.laptop_mac_rounded,
    ),
  };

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
      onWifi: true,
    );
    if (!mounted) return;
    if (err == 'manifest_pin_required') {
      _openModelDetailSheet(model, promptForPin: true);
    } else if (err != null) {
      _showMsg(err);
    } else {
      _showMsg('Downloading ${model.displayName} with SHA-256 verification.');
    }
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
    );
    if (!mounted) return;
    _showMsg(
      'Auto-setup: ${summary.alreadyInstalled} installed, ${summary.queued} downloading, ${summary.awaitingPin} awaiting signed manifest pin.',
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
                        'Why recommended: ${model.recommendationReason}',
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Format: ${model.fileFormat.toUpperCase()} (${model.quantization}) · Runtime: ${model.runtimeId} · Context: ${model.contextCapacity}',
                        style: Theme.of(ctx).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'RAM note: ${model.compatibilityUncertainty}',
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
                if (_mgr.locationFor(model.modelId) case final loc?) ...[
                  const SizedBox(height: 10),
                  LokaraBevelCard(
                    borderRadius: 14,
                    lipHeight: 2,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Phone Memory (${loc.storageKind == 'saf_uri' ? 'Linked, Zero Copy' : 'Shared Storage'})',
                          style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                            color: c.info,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          loc.displayPath.isNotEmpty
                              ? loc.displayPath
                              : loc.fileName,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: c.textSecondary,
                            fontSize: 10.6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final res = await _mgr
                                      .verifyModelReadyOnPhoneMemory(
                                        model.modelId,
                                      );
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
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  await _mgr.forgetModelLocation(model.modelId);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  if (!mounted) return;
                                  _showMsg(
                                    'Forgot saved location for ${model.displayName}. File on phone memory was kept.',
                                  );
                                },
                                icon: Icon(
                                  Icons.link_off_rounded,
                                  size: 14,
                                  color: c.error,
                                ),
                                label: const Text(
                                  'Forget',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                LokaraBevelCard(
                  borderRadius: 14,
                  lipHeight: 2,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        model.hasVerifiedPin
                            ? Icons.verified_rounded
                            : model.isLaptopPack
                            ? Icons.laptop_mac_rounded
                            : Icons.lock_outline_rounded,
                        size: 20,
                        color: model.hasVerifiedPin ? c.success : gold,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        model.hasVerifiedPin
                            ? 'Ready for direct Hugging Face download to phone memory (SHA-256 verified)'
                            : model.isLaptopPack
                            ? 'Laptop-made Studio Pack — generate on your laptop or attach a custom HTTPS mirror below'
                            : 'Gated or licence-check item — attach an authorized HTTPS mirror below',
                        textAlign: TextAlign.center,
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: model.hasVerifiedPin ? c.success : c.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  initiallyExpanded: promptForPin && !model.hasVerifiedPin,
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Advanced: Custom Mirror & SHA-256',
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
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LokaraBevelButton(
                        label: model.hasVerifiedPin
                            ? 'Download Now'
                            : 'Save Pin & Get',
                        minHeight: 42,
                        borderRadius: 12,
                        onPressed: () async {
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
        final usedGb = _mgr.installedDiskGb;
        const quotaGb = 24.0;
        final q = _query.trim().toLowerCase();

        final filtered = _mgr.catalog.where((m) {
          if (_taskFilter != 'All' && !m.servesCategory(_taskFilter)) {
            return false;
          }
          if (_licenceFilter != 'All' &&
              !m.licenseLabel.toLowerCase().contains(
                _licenceFilter.toLowerCase(),
              )) {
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

        final visibleKeys = _groupMeta.keys
            .where(
              (k) =>
                  (_taskFilter == 'All' || _taskFilter == k) &&
                  filtered.any((m) => m.servesCategory(k)),
            )
            .toList();

        final installedModels = _mgr.catalog
            .where((m) => _mgr.isInstalled(m.modelId))
            .toList();

        return LokaraAmbientGlowBackdrop(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
                children: [
                  LokaraConceptSubpageHeader(
                    title: 'Model Hub',
                    subtitle: 'AI models for every creative task',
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
                        // DEVICE FIT + AUTO-DOWNLOAD AGENT PIPELINE
                        const LokaraSectionTitleBar(title: 'Device Fit'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          highlight: true,
                          goldTrim: true,
                          borderRadius: 22,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  LokaraThemeIconBadge(
                                    icon: Icons.phone_android_rounded,
                                    tint: c.success,
                                    size: 38,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Every pick fits an 8 GB phone',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        Text(
                                          'Peak RAM stays under 3.7 GB · one model at a time',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                                fontSize: 11,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'RAM is an estimate with a 4K context. LOKARA measures real use on your phone after install.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: c.textMuted,
                                      fontSize: 10.6,
                                    ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 40),
                                        foregroundColor: c.heading,
                                        side: BorderSide(
                                          color: c.cardBorder.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      onPressed: () => setState(
                                        () => _showAgentPlan = !_showAgentPlan,
                                      ),
                                      icon: Icon(
                                        _showAgentPlan
                                            ? Icons.expand_less_rounded
                                            : Icons.auto_awesome_mosaic_rounded,
                                        size: 16,
                                        color: gold,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Agent Plan (${autoPlan.tier})',
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LokaraBevelButton(
                                      label: 'Auto-Setup Agents',
                                      icon: Icons.download_for_offline_rounded,
                                      minHeight: 40,
                                      borderRadius: 12,
                                      onPressed: _handleAutoSetup,
                                    ),
                                  ),
                                ],
                              ),
                              if (_showAgentPlan) ...[
                                const SizedBox(height: 10),
                                for (final a in autoPlan.assignments)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _mgr.isInstalled(a.modelId)
                                              ? Icons.check_circle_rounded
                                              : Icons.schedule_rounded,
                                          size: 14,
                                          color: _mgr.isInstalled(a.modelId)
                                              ? c.success
                                              : gold,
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
                                      ?.copyWith(color: gold, fontSize: 10.6),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // RECOMMENDED PICK
                        const LokaraSectionTitleBar(title: 'Recommended'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          onTap: () {
                            final m = _mgr.findById('ministral_3_3b');
                            if (m != null) _openModelDetailSheet(m);
                          },
                          child: Row(
                            children: [
                              LokaraThemeIconBadge(
                                icon: Icons.star_rounded,
                                tint: gold,
                                size: 42,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Recommended for your device',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: gold,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10.5,
                                          ),
                                    ),
                                    Text(
                                      'Ministral 3 3B',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    Text(
                                      'Character and Animation · 2.1 GB · ~3.0 GB RAM',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: c.textSecondary,
                                            fontSize: 10.8,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 102,
                                child: LokaraBevelButton(
                                  label: _mgr.isInstalled('ministral_3_3b')
                                      ? 'Installed'
                                      : 'Download',
                                  minHeight: 36,
                                  borderRadius: 12,
                                  onPressed: () {
                                    final m = _mgr.findById('ministral_3_3b');
                                    if (m != null) _handleGetModel(m);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // PHONE MEMORY STORAGE (Zero-Copy External Location)
                        const LokaraSectionTitleBar(
                          title: 'Phone Memory Storage',
                        ),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  LokaraThemeIconBadge(
                                    icon: Icons.sd_storage_outlined,
                                    tint: c.info,
                                    size: 38,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _mgr.modelsFolderLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: c.heading,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        Text(
                                          'Stored on phone memory, not inside the app. Loaded into RAM on demand.',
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
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                        foregroundColor: c.heading,
                                        side: BorderSide(
                                          color: c.cardBorder.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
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
                                              : 'Folder selection is only available on Android (cancelled).',
                                        );
                                      },
                                      icon: Icon(
                                        Icons.folder_open_rounded,
                                        size: 16,
                                        color: gold,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Choose Folder',
                                          style: TextStyle(fontSize: 11.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: LokaraBevelButton(
                                      label: 'Import (No Copy)',
                                      icon: Icons.link_rounded,
                                      minHeight: 38,
                                      borderRadius: 12,
                                      onPressed: () async {
                                        final cat = _taskFilter == 'All'
                                            ? 'Story'
                                            : _taskFilter;
                                        final res = await _mgr
                                            .importModelForCategory(cat);
                                        if (!mounted) return;
                                        _showMsg(res.message);
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // STARTER PACK (6.4 GB shared core)
                        const LokaraSectionTitleBar(
                          title: 'Starter Pack (6.4 GB)',
                        ),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Qwen3.5 2B + Gemma 4 E2B + Granite 4.1 3B cover categories 1 to 5 and listening in 7 with zero duplicate files.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: c.textSecondary,
                                      fontSize: 10.6,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final sid
                                      in LokaraModelManager.starterPackIds)
                                    Builder(
                                      builder: (_) {
                                        final sm = _mgr.findById(sid);
                                        if (sm == null) {
                                          return const SizedBox.shrink();
                                        }
                                        final ok = _mgr.isInstalled(sid);
                                        return ActionChip(
                                          avatar: Icon(
                                            ok
                                                ? Icons.check_circle_rounded
                                                : Icons.download_rounded,
                                            size: 14,
                                            color: ok ? c.success : gold,
                                          ),
                                          label: Text(
                                            '${sm.displayName} (${sm.downloadSizeLabel})',
                                            style: const TextStyle(
                                              fontSize: 10.8,
                                            ),
                                          ),
                                          onPressed: () => ok
                                              ? _openModelDetailSheet(sm)
                                              : _handleGetModel(sm),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // SEARCH + MODELS BY TASK (13 categories, 29 unique models)
                        const LokaraSectionTitleBar(title: 'Models by Task'),
                        const SizedBox(height: 8),
                        TextField(
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            hintText: 'Search 29 models (13 categories)...',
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
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final key in _filters)
                              ChoiceChip(
                                label: Text(key),
                                selected: _taskFilter == key,
                                selectedColor: c.chipSelected,
                                backgroundColor: c.chipBackground,
                                onSelected: (_) =>
                                    setState(() => _taskFilter = key),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final lic in const [
                              'All',
                              'Apache 2.0',
                              'MIT',
                            ])
                              FilterChip(
                                label: Text(
                                  lic == 'All' ? 'All Licences' : lic,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _licenceFilter == lic,
                                selectedColor: c.chipSelected,
                                backgroundColor: c.chipBackground,
                                onSelected: (_) =>
                                    setState(() => _licenceFilter = lic),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final key in visibleKeys) ...[
                          Builder(
                            builder: (_) {
                              final meta = _groupMeta[key]!;
                              final rows = filtered
                                  .where((m) => m.servesCategory(key))
                                  .toList();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: LokaraBevelCard(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          LokaraThemeIconBadge(
                                            icon: meta.$3,
                                            tint: c.info,
                                            size: 34,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  meta.$1,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelLarge
                                                      ?.copyWith(
                                                        color: c.heading,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                                Text(
                                                  meta.$2,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: c.textMuted,
                                                        fontSize: 10.6,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            key == 'Voice'
                                                ? 'Optional'
                                                : '${rows.length} models',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: c.textSecondary,
                                                  fontSize: 10,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(0, 32),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                foregroundColor: c.heading,
                                                side: BorderSide(
                                                  color: c.cardBorder
                                                      .withValues(alpha: 0.50),
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                              onPressed: () async {
                                                final messenger =
                                                    ScaffoldMessenger.maybeOf(
                                                      context,
                                                    );
                                                final res = await _mgr
                                                    .importModelForCategory(
                                                      key,
                                                    );
                                                messenger?.showSnackBar(
                                                  SnackBar(
                                                    content: Text(res.message),
                                                  ),
                                                );
                                              },
                                              icon: Icon(
                                                Icons.file_upload_outlined,
                                                size: 14,
                                                color: c.info,
                                              ),
                                              label: const FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  'Import',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(0, 32),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                foregroundColor: c.heading,
                                                side: BorderSide(
                                                  color: c.cardBorder
                                                      .withValues(alpha: 0.50),
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                              onPressed: () async {
                                                final messenger =
                                                    ScaffoldMessenger.maybeOf(
                                                      context,
                                                    );
                                                final res = await _mgr
                                                    .exportCategoryToPhoneMemory(
                                                      key,
                                                    );
                                                messenger?.showSnackBar(
                                                  SnackBar(
                                                    content: Text(res.message),
                                                  ),
                                                );
                                              },
                                              icon: Icon(
                                                Icons.save_alt_rounded,
                                                size: 14,
                                                color: c.success,
                                              ),
                                              label: const FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  'Export',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      for (final m in rows) ...[
                                        Divider(
                                          height: 1,
                                          color: c.divider.withValues(
                                            alpha: 0.25,
                                          ),
                                        ),
                                        _buildModelRow(
                                          m,
                                          c,
                                          gold,
                                          activeCategory: key,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],

                        const SizedBox(height: 6),

                        // INSTALLED MODELS & STORAGE
                        const LokaraSectionTitleBar(title: 'Installed Models'),
                        const SizedBox(height: 8),
                        LokaraBevelCard(
                          borderRadius: 20,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (installedModels.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'No models installed yet. Download a model above or tap Import (No Copy) to link one from phone memory.',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: c.textSecondary,
                                          fontSize: 11,
                                        ),
                                  ),
                                ),
                              for (final m in installedModels) ...[
                                Row(
                                  children: [
                                    LokaraThemeIconBadge(
                                      icon: _mgr.isLoaded(m.modelId)
                                          ? Icons.bolt_rounded
                                          : Icons.check_circle_outline_rounded,
                                      tint: _mgr.isLoaded(m.modelId)
                                          ? c.success
                                          : c.info,
                                      size: 32,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.displayName,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            '${m.allCategories.join(', ')} · ${m.downloadSizeLabel} · ${_mgr.isLoaded(m.modelId) ? "Loaded in RAM" : "On disk (idle)"}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.textSecondary,
                                                  fontSize: 10.5,
                                                ),
                                          ),
                                          if (_mgr.locationFor(m.modelId)
                                              case final loc?)
                                            Text(
                                              'Phone Memory: ${loc.displayPath.isNotEmpty ? loc.displayPath : loc.fileName}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: c.info,
                                                    fontSize: 9.8,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: _mgr.isLoaded(m.modelId)
                                          ? 'Unload'
                                          : 'Load',
                                      icon: Icon(
                                        _mgr.isLoaded(m.modelId)
                                            ? Icons.eject_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 18,
                                        color: gold,
                                      ),
                                      onPressed: () {
                                        if (_mgr.isLoaded(m.modelId)) {
                                          _mgr.unloadModel(m.modelId);
                                        } else {
                                          _mgr.loadModel(m.modelId);
                                        }
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'Delete model',
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: c.error,
                                      ),
                                      onPressed: () {
                                        final err = _mgr.deleteInstalledModel(
                                          m.modelId,
                                          inUse: _mgr.isLoaded(m.modelId),
                                        );
                                        _showMsg(
                                          err ?? 'Deleted ${m.displayName}.',
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Model storage',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: c.textSecondary),
                                  ),
                                  Text(
                                    '${usedGb.toStringAsFixed(1)} GB of ${quotaGb.toInt()} GB',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: c.heading,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              LokaraProgressBar(
                                fraction: (usedGb / quotaGb).clamp(0.02, 1.0),
                                height: 7,
                              ),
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
                                  minimumSize: const Size(0, 46),
                                  foregroundColor: c.heading,
                                  side: BorderSide(
                                    color: c.cardBorder.withValues(alpha: 0.55),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                ),
                                onPressed: () {
                                  _mgr.syncFromRustBridge();
                                  _showMsg(
                                    'Catalog verified: ${_mgr.catalog.length} models synchronized.',
                                  );
                                },
                                icon: Icon(
                                  Icons.sync_rounded,
                                  size: 16,
                                  color: c.info,
                                ),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Check Updates'),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LokaraBevelButton(
                                label: 'Manage Storage',
                                icon: Icons.storage_rounded,
                                minHeight: 46,
                                borderRadius: 15,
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

  Widget _buildModelRow(
    LokaraModelMetadata m,
    LokaraColorTokens c,
    Color gold, {
    String activeCategory = 'All',
  }) {
    final installed = _mgr.isInstalled(m.modelId);
    final task = _mgr.taskFor(m.modelId);
    final loc = _mgr.locationFor(m.modelId);
    final reused = m.isReusedIn(activeCategory);
    final activeDl =
        task != null &&
        (task.state == LokaraDownloadState.downloading ||
            task.state == LokaraDownloadState.verifying);

    Widget chip(String label, Color tint) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: tint.withValues(alpha: 0.16),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: tint, fontSize: 9.2, fontWeight: FontWeight.w700),
      ),
    );

    return InkWell(
      onTap: () => _openModelDetailSheet(m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 5,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            m.displayName,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.6,
                                ),
                          ),
                          chip(m.badge, gold),
                          if (reused) chip('Reused · shared core', c.info),
                          if (m.isLaptopPack) chip('Laptop Pack', c.warning),
                          if (m.licenceFlag != null)
                            chip('Licence Check', c.warning),
                          if (loc != null) chip('Phone Memory', c.success),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${m.downloadSizeLabel} · ${m.estimatedRamLabel} · ${m.licenseLabel}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary, fontSize: 10.6),
                      ),
                      if (loc != null && loc.displayPath.isNotEmpty)
                        Text(
                          loc.displayPath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.info, fontSize: 9.6),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (installed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      color: c.success.withValues(alpha: 0.2),
                      border: Border.all(
                        color: c.success.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      'Installed',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: c.success,
                        fontWeight: FontWeight.w700,
                        fontSize: 10.5,
                      ),
                    ),
                  )
                else if (activeDl)
                  IconButton(
                    tooltip: 'Pause',
                    icon: Icon(Icons.pause_rounded, size: 18, color: gold),
                    onPressed: () => _mgr.pauseDownload(m.modelId),
                  )
                else
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(56, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      foregroundColor: c.heading,
                      side: BorderSide(color: gold.withValues(alpha: 0.65)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: () => _handleGetModel(m),
                    child: Text(
                      task?.state == LokaraDownloadState.paused ||
                              task?.state == LokaraDownloadState.interrupted
                          ? 'Resume'
                          : 'Get',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            if (task != null && !installed) ...[
              const SizedBox(height: 5),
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
}
