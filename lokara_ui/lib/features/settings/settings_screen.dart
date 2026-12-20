import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/theme/lokara_theme_family.dart';
import '../../core/design_system/theme/lokara_theme_palettes.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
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
  });

  final LokaraThemeController themeController;
  final LokaraStudioController studioController;
  final VoidCallback onOpenDiagnostics;
  final VoidCallback? onBack;
  final VoidCallback? onOpenModelHub;
  final VoidCallback? onOpenAiRuntime;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenStorage;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _wifiOnlyDownloads = true;
  bool _thermalProtection = true;
  bool _autoBackup = true;
  bool _reduceMotion = false;
  bool _privateProjects = true;
  bool _appLock = false;
  String _defaultQuality = 'Balanced';
  String _textSize = 'Default';

  LokaraThemeController get themeController => widget.themeController;
  LokaraStudioController get studioController => widget.studioController;
  VoidCallback get onOpenDiagnostics => widget.onOpenDiagnostics;

  void _openProductSpecSheet(BuildContext context) {
    final spec = studioController.productSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Phase 0.1 — Product & Scope (v${spec.specVersion})',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(color: c.heading),
                ),
                const SizedBox(height: 6),
                Text(
                  spec.loadedFromRustFfi
                      ? 'Loaded directly from Rust domain via lokara_get_product_spec FFI'
                      : 'Loaded from synchronized UI baseline (Rust FFI not attached on this host)',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: spec.loadedFromRustFfi ? c.success : c.warning,
                  ),
                ),
                const SizedBox(height: 16),
                _SpecSectionCard(
                  title: '0.1.1 Frozen Product Statement',
                  body:
                      '${spec.productStatement}\n\nRule: ${spec.engineeringRule}',
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title:
                      '0.1.2 First Target Workflow (${spec.workflowSteps.length} Steps)',
                  body: spec.workflowSteps
                      .map((s) => '${s.step}. ${s.title} — ${s.summary}')
                      .join('\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.1.3 First-Release Non-Goals',
                  body: spec.nonGoals.map((g) => '• $g').join('\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.1.4 – 0.1.6 Android API & RAM Classes',
                  body:
                      'Android API: minSdk ${spec.minSdk} • targetSdk ${spec.targetSdk} • Offline Core: ${spec.offlineCoreGuaranteed ? "100% Guaranteed (0 models needed)" : "No"}\nMax concurrent LLMs: ${spec.maxConcurrentResidentLlms}\n\n'
                      '${spec.ramTiers.map((r) => '• ${r.label} -> ${r.recommendedQuality}: ${r.aiGuidance}').join('\n')}',
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.1.7 Initial Export Formats & Limits',
                  body: spec.exportLimits
                      .map(
                        (e) =>
                            '• ${e.extension.toUpperCase()} (${e.maxResolution}${e.maxDurationSeconds != null ? ", max ${e.maxDurationSeconds}s" : ""}): ${e.hardGateRule}',
                      )
                      .join('\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.1.9 Honest Feature Priority Register',
                  body: spec.featureRegister
                      .map(
                        (f) =>
                            '• [${f.priority} | Phase ${f.phase}] ${f.title} — ${f.status}',
                      )
                      .join('\n'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openTechInvestigationSheet(BuildContext context) {
    final tech = studioController.techSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Phase 0.2 — Technical Investigations (v${tech.specVersion})',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(color: c.heading),
                ),
                const SizedBox(height: 6),
                Text(
                  tech.loadedFromRustFfi
                      ? 'Loaded from Rust domain via lokara_get_tech_investigations FFI'
                      : 'Loaded from synchronized UI baseline (Rust FFI not attached on this host)',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: tech.loadedFromRustFfi ? c.success : c.warning,
                  ),
                ),
                const SizedBox(height: 16),
                _SpecSectionCard(
                  title: '0.2.1–0.2.11 Evaluated Stack Decisions',
                  body: tech.comparisons
                      .map(
                        (e) =>
                            '• ${e.area}: ${e.selectedOption} (vs ${e.alternativeEvaluated})\n  ${e.decisionRationale}',
                      )
                      .join('\n\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.2.5 & 0.2.6 Android GPU & MediaCodec Targets',
                  body:
                      'GPUs: ${tech.gpuVendorsTargeted.join(" • ")}\nVideo Codec: ${tech.hardwareVideoCodec}',
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.2.8 GGUF Quantisation & RAM Profiles',
                  body: tech.llmQuantProfiles
                      .map(
                        (q) =>
                            '• ${q.quantId} (${q.bitsPerWeight}, >= ${q.ramFloorMb} MB RAM) — ${q.targetRamTier}\n  ${q.tradeOff}',
                      )
                      .join('\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.2.12 Permissive Dependency Licence Inventory',
                  body: tech.dependencyLicences
                      .map(
                        (d) =>
                            '• ${d.name} (${d.version}) — ${d.spdxLicence} [${d.layer}]',
                      )
                      .join('\n'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openSpatialSpecSheet(BuildContext context) {
    final sp = studioController.spatialCoordinateSpec;
    final p = sp.precisionPolicy;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceStart,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Phase 4.1 — Units & Coordinate System',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge
                  ?.copyWith(color: c.heading),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Distance: ${sp.distanceUnit}\n'
                'Time: ${sp.timeUnit}\n'
                'Angles: ${sp.angleUnit} (internal)\n'
                'Handedness: ${sp.handedness} (basis verified: ${sp.basisVerifiedRightHanded})\n'
                'Up: ${sp.upAxis}  |  Forward: ${sp.forwardAxis}  |  Right: ${sp.rightAxis}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textPrimary, fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Spaces:\n${sp.spaces.map((s) => '• $s').join('\n')}\n\n'
                'Conversions:\n${sp.conversions.map((s) => '• $s').join('\n')}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Precision Policy:\n'
                'Runtime: ${p.runtimePrecision}  |  Accumulation: ${p.accumulationPrecision}\n'
                'eps(pos)=${p.positionEpsilonM} m  |  eps(angle)=${p.angleEpsilonRad} rad  |  eps(time)=${p.timeEpsilonS} s\n'
                'Floating-origin threshold: ${p.floatingOriginShiftThresholdM} m  |  Max safe coord: ${p.maxSafeWorldCoordM} m\n\n'
                '${p.summary}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final mp = studioController.mathPrimitivesSpec;
                return LokaraCard(
                  child: Text(
                    'Phase 4.2 Math Primitives:\n'
                    'Rotation: ${mp.rotationModel}\n'
                    'Euler Policy: ${mp.eulerBoundaryPolicy}\n'
                    'Splines: ${mp.splineTypes.join(" • ")}\n'
                    'Easing Curves (${mp.easingCurves.length}): ${mp.easingCurves.join(", ")}\n\n'
                    '${mp.safeZeroHandling}',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final sq = studioController.spatialQueriesSpec;
                return LokaraCard(
                  child: Text(
                    'Phase 4.3 Spatial Queries:\n'
                    'Volumes: ${sq.boundingVolumes.join(" • ")}\n'
                    'Tests: ${sq.intersectionTests.join(", ")}\n'
                    'Frustum: ${sq.frustumModel}\n'
                    'Index: ${sq.spatialIndex}\n\n'
                    '${sq.determinismGuarantee}',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            _SpatialSelfTestCard(studioController: studioController),
          ],
        ),
      ),
    );
  }

  void _openMeshRepSpecSheet(BuildContext context) {
    final spec = studioController.meshRepresentationSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceStart,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Phase 5.1 — Mesh Representation Contract',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge
                  ?.copyWith(color: c.heading),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Vertex Stride: ${spec.vertexStrideBytes} bytes\n'
                'Index Formats: ${spec.indexFormats.join(" • ")}\n'
                'Topologies: ${spec.supportedTopologies.join(" • ")}\n\n'
                'Vertex Attributes:\n${spec.vertexAttributes.map((a) => '• $a').join('\n')}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textPrimary, fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Tangents:\n${spec.tangentPolicy}\n\n'
                'UV Policy:\n${spec.uvPolicy}\n\n'
                'Material Slots:\n${spec.materialSlotModel}\n\n'
                'Local Transform Space:\n${spec.transformSpace}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              child: Text(
                'Bounding Volumes:\n${spec.boundingVolumes.map((b) => '• $b').join('\n')}\n\n'
                'Metadata Fields:\n${spec.metadataFields.join(", ")}',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final ops = studioController.meshOperationsSpec;
                return LokaraCard(
                  child: Text(
                    'Phase 5.2 Mesh Operations:\n'
                    'Primitives (${ops.primitives.length}): ${ops.primitives.join(", ")}\n'
                    'Operations (${ops.operations.length}): ${ops.operations.join(", ")}\n\n'
                    'Subdivision: ${ops.subdivisionMethod}\n'
                    'Simplification: ${ops.simplificationMethod}\n'
                    'Splits: ${ops.splitModes.join(" • ")}\n'
                    'Checks: ${ops.validationChecks.join(", ")}',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final gf = studioController.generatorFrameworkSpec;
                return LokaraCard(
                  child: Text(
                    'Phase 5.3 Generator Framework:\n'
                    'Built-ins (${gf.builtinGenerators.length}):\n${gf.builtinGenerators.map((g) => '• $g').join('\n')}\n\n'
                    'Seed: ${gf.seedPolicy}\n'
                    'Cancel: ${gf.cancellationModel}\n'
                    'Budget: ${gf.memoryBudgetPolicy}\n'
                    'Cache: ${gf.cachePolicy}',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            _GeometryPerfCard(studioController: studioController),
          ],
        ),
      ),
    );
  }

  void _openArchitectureSpecSheet(BuildContext context) {
    final arch = studioController.archSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Phase 0.3 — Architecture Contracts (v${arch.specVersion})',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(color: c.heading),
                ),
                const SizedBox(height: 6),
                Text(
                  arch.loadedFromRustFfi
                      ? 'Loaded directly from Rust domain via lokara_get_architecture_decisions FFI'
                      : 'Loaded from synchronized UI baseline (Rust FFI not attached on this host)',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: arch.loadedFromRustFfi ? c.success : c.warning,
                  ),
                ),
                const SizedBox(height: 16),
                _SpecSectionCard(
                  title: '0.3.1–0.3.4 Frozen Coordinate & Unit Conventions',
                  body:
                      'Unit: ${arch.distanceUnit} • Handedness: ${arch.handedness}\nAxes: Up ${arch.upAxis}, Forward ${arch.forwardAxis} (+X Right)',
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title: '0.3.5–0.3.9 Schemas, Protocol & Deterministic Seed Policy',
                  body:
                      'Manifest Schema: v${arch.projectSchemaVersion} • Logic Schema: v${arch.logicSchemaVersion}\nAgent Protocol: ${arch.agentProtocolVersion}\nSeed Policy: ${arch.seedPolicy}',
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title:
                      '0.3.8 Registered Generator Registry (${arch.generators.length})',
                  body: arch.generators
                      .map(
                        (g) =>
                            '• ${g.generatorId} (${g.category}) — ${g.description}',
                      )
                      .join('\n'),
                ),
                const SizedBox(height: 12),
                _SpecSectionCard(
                  title:
                      '0.3.10–0.3.11 Resource Budgets & Diagnostics Contract',
                  body: arch.resourceBudgets
                      .map(
                        (b) =>
                            '• ${b.tier}: max ${b.maxCachedChunks} chunks, ${b.maxSceneTriangles} tris, ${b.maxLlmMemoryMb} MB LLM, ${b.maxVideoHeightPx}p video',
                      )
                      .join('\n'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final spec = studioController.productSpec;
    final bench = studioController.ffiBenchmark;
    final gpu = studioController.gpuProbe;
    final codec = studioController.codecProbe;
    final gold = LokaraConceptPalette.goldMid(context);
    final healthScore = studioController.diagnosticsReport?.healthScore ?? 98;
    final projectCount = studioController.visibleProjects.length;
    final worldCount = projectCount > 0 ? projectCount : 1;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 118 : 28),
            children: [
              _SettingsHeroHeader(
                notificationCount:
                    studioController.issueProjects.length +
                    (studioController.lowMemoryWarningActive ? 1 : 0) +
                    2,
                onBack: widget.onBack,
                onTapNotifications:
                    widget.onOpenNotifications ?? onOpenDiagnostics,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // USER PROFILE (Settings.dc.html)
                    const LokaraSectionTitleBar(title: 'User Profile'),
                    const SizedBox(height: 8),
                    LokaraBevelCard(
                      highlight: true,
                      borderRadius: 22,
                      lipHeight: 5,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 82,
                                height: 82,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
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
                                      child: Container(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient:
                                              LokaraGradients.primaryAction(c),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          'LK',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(
                                                color: c.primaryActionIcon,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: -2,
                                      bottom: -2,
                                      child: Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient:
                                              LokaraConceptPalette.orbRingGradient(
                                                context,
                                              ),
                                          border: Border.all(
                                            color: c.backgroundStart,
                                            width: 2,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.edit_rounded,
                                          size: 13,
                                          color: c.backgroundStart,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      'LOKARA Creator',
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
                                      studioController.lowMemoryWarningActive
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
                                                : c.textSecondary,
                                            fontSize: 11.2,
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
                                        borderRadius: BorderRadius.circular(12),
                                        color: c.backgroundStart.withValues(
                                          alpha: 0.65,
                                        ),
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
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color:
                                                        LokaraConceptPalette.goldHighlight(
                                                          context,
                                                        ),
                                                    fontSize: 10.2,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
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
                                      borderRadius: BorderRadius.circular(14),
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
                                                  fontWeight: FontWeight.w800,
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
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: LokaraBevelButton(
                                  label: 'Edit Profile',
                                  icon: Icons.edit_rounded,
                                  minHeight: 44,
                                  onPressed: () {
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Local offline profile ready',
                                            ),
                                          ),
                                        );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    foregroundColor: c.heading,
                                    side: BorderSide(color: gold),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                  ),
                                  onPressed: onOpenDiagnostics,
                                  icon: Icon(
                                    Icons.cloud_done_outlined,
                                    size: 16,
                                    color: gold,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Account and Sync'),
                                  ),
                                ),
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
                            subtitle: 'Installed models and versions',
                            trailing: '3 installed',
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
                            value: _wifiOnlyDownloads,
                            onChanged: (v) =>
                                setState(() => _wifiOnlyDownloads = v),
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
                                  subtitle: 'Advanced needs a capable device',
                                ),
                                const SizedBox(height: 8),
                                _ConceptSegmentedPill<String>(
                                  values: const [
                                    ('Simplified', 'Simplified', null),
                                    ('Balanced', 'Balanced', null),
                                    ('Advanced', 'Advanced', null),
                                  ],
                                  selected: _defaultQuality,
                                  onSelected: (v) =>
                                      setState(() => _defaultQuality = v),
                                ),
                              ],
                            ),
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.thermostat_rounded,
                            tint: c.error,
                            title: 'Thermal and Battery Protection',
                            subtitle: 'Lowers quality when the device runs hot',
                            value: _thermalProtection,
                            onChanged: (v) =>
                                setState(() => _thermalProtection = v),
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
                            subtitle: 'Recovery snapshots every session',
                            value: _autoBackup,
                            onChanged: (v) => setState(() => _autoBackup = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // GENERAL (includes live English / Español switcher!)
                    const LokaraSectionTitleBar(title: 'General'),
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
                                  icon: Icons.translate_rounded,
                                  tint: c.info,
                                  title: 'Language',
                                  subtitle: 'Applies immediately across LOKARA',
                                ),
                                const SizedBox(height: 8),
                                SegmentedButton<String>(
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(
                                      value: 'en',
                                      icon: Icon(Icons.translate_rounded),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('English'),
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: 'es',
                                      icon: Icon(Icons.translate_rounded),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('Español'),
                                      ),
                                    ),
                                  ],
                                  selected: {
                                    studioController.locale.languageCode,
                                  },
                                  onSelectionChanged: (set) {
                                    studioController.setLocale(
                                      Locale(set.first),
                                    );
                                  },
                                ),
                              ],
                            ),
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
                                  selected: _textSize,
                                  onSelected: (v) =>
                                      setState(() => _textSize = v),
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
                            trailing: '3 new',
                            onTap:
                                widget.onOpenNotifications ?? onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.motion_photos_off_rounded,
                            tint: c.accentLight,
                            title: 'Reduce Motion',
                            subtitle: 'Calmer animations',
                            value: _reduceMotion,
                            onChanged: (v) => setState(() => _reduceMotion = v),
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
                            subtitle: 'Stored on this device by default',
                            value: _privateProjects,
                            onChanged: (v) =>
                                setState(() => _privateProjects = v),
                          ),
                          _rowDivider(c),
                          _SettingsSwitchRow(
                            icon: Icons.lock_outline_rounded,
                            tint: c.info,
                            title: 'App Lock',
                            subtitle: 'Fingerprint or face unlock',
                            value: _appLock,
                            onChanged: (v) => setState(() => _appLock = v),
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.verified_user_outlined,
                            tint: c.accent,
                            title: 'Permissions',
                            subtitle: 'Files, camera and microphone',
                            onTap: onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.download_rounded,
                            tint: c.error,
                            title: 'Export or Delete My Data',
                            subtitle: 'Local data sovereignty',
                            onTap: onOpenDiagnostics,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // SUPPORT AND ABOUT
                    const LokaraSectionTitleBar(title: 'Support and About'),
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
                            trailing: '$healthScore · Healthy',
                            onTap: onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.bar_chart_rounded,
                            tint: c.info,
                            title: 'Performance Monitor',
                            subtitle: 'RAM, CPU, GPU and thermal',
                            onTap: onOpenDiagnostics,
                          ),
                          _rowDivider(c),
                          _SettingsNavRow(
                            icon: Icons.info_outline_rounded,
                            tint: c.accentLight,
                            title: 'About LOKARA',
                            subtitle: 'Version, licences and credits',
                            trailing:
                                'v${studioController.buildInfo.appVersion}',
                            onTap: () => _openProductSpecSheet(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // PRESERVED PHASE 0.1–5.4 ENGINEERING SPECS & LIVE TELEMETRY
                    const LokaraSectionTitleBar(title: 'Engine Specs & Probes'),
                    const SizedBox(height: 8),
                    LokaraCard(
                      type: LokaraCardType.blueprint,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title: 'Phase 0.1 — Product Scope & Native Bridge',
                            subtitle: 'Verifies live Rust FFI startup initialization, Android RAM/storage bounds, and frozen v1 limits',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  studioController.nativeConnected
                                      ? 'Rust FFI: LIVE'
                                      : 'Rust FFI: HOST STUB',
                                ),
                                backgroundColor:
                                    studioController.nativeConnected
                                    ? c.chipSelected
                                    : c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  'RAM: ${studioController.deviceAvailRamMb}/${studioController.deviceTotalRamMb} MB',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  'API ${spec.minSdk}–${spec.targetSdk}',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  'v${studioController.buildInfo.appVersion}+${studioController.buildInfo.androidVersionCode} • ${studioController.buildInfo.licenceSpdx}',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  'Logs: ${studioController.loggingPolicy?.minLevel ?? "INFO_SANITIZED"}',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  studioController.lowMemoryWarningActive
                                      ? 'Pressure: LOW (${studioController.memoryPressureLevel})'
                                      : 'State: ${studioController.lastLifecycleEvent}',
                                ),
                                backgroundColor:
                                    studioController.lowMemoryWarningActive
                                    ? c.warning.withValues(alpha: 0.22)
                                    : c.chipBackground,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            studioController.nativePingBanner,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          LokaraPrimaryButton(
                            label: 'Inspect Phase 0.1 Spec',
                            icon: Icons.fact_check_rounded,
                            onPressed: () => _openProductSpecSheet(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LokaraCard(
                      type: LokaraCardType.blueprint,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title: 'Phase 0.2 — Technical Probes & Licences',
                            subtitle: 'Runs live Rust FFI compute benchmark, Android GPU driver scan, and MediaCodec H.264 encode verification',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  bench != null
                                      ? 'FFI 200x: ${(bench.elapsedUs / 1000.0).toStringAsFixed(2)} ms'
                                      : 'FFI Benchmark: Ready',
                                ),
                                backgroundColor: bench != null
                                    ? c.chipSelected
                                    : c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  gpu != null
                                      ? 'GPU: ${gpu.renderer}'
                                      : 'GPU Probe: Ready',
                                ),
                                backgroundColor: gpu != null
                                    ? c.chipSelected
                                    : c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  codec != null
                                      ? 'H.264 HW: ${codec.hardwareAvcAvailable ? "YES" : "SW"}'
                                      : 'MediaCodec: Ready',
                                ),
                                backgroundColor: codec != null
                                    ? c.chipSelected
                                    : c.chipBackground,
                              ),
                            ],
                          ),
                          if (studioController.probeEncodeSummary != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              studioController.probeEncodeSummary!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textSecondary),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              LokaraPrimaryButton(
                                label: studioController.phase02ProbesRunning
                                    ? 'Probing Hardware...'
                                    : 'Run 0.2 Live Probes',
                                icon: Icons.speed_rounded,
                                onPressed: studioController.phase02ProbesRunning
                                    ? () {}
                                    : () => studioController.runPhase02Probes(),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _openTechInvestigationSheet(context),
                                icon: const Icon(Icons.inventory_2_rounded),
                                label: const Text('Inspect Phase 0.2 Report'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LokaraCard(
                      type: LokaraCardType.blueprint,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title:
                                'Phase 0.3 — Architecture Contracts & Registry',
                            subtitle: 'Frozen coordinate system, schemas, AI agent protocol, generator registry, and RAM budgets',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  '${studioController.archSpec.handedness} • ${studioController.archSpec.upAxis} Up',
                                ),
                                backgroundColor: c.chipSelected,
                              ),
                              Chip(
                                label: Text(
                                  '${studioController.archSpec.generators.length} Generators',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                              Chip(
                                label: Text(
                                  studioController
                                      .archSpec
                                      .agentProtocolVersion,
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LokaraPrimaryButton(
                            label: 'Inspect Phase 0.3 Contracts',
                            icon: Icons.architecture_rounded,
                            onPressed: () =>
                                _openArchitectureSpecSheet(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LokaraCard(
                      type: LokaraCardType.blueprint,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title:
                                'Phase 4.1 — Units & Spatial Coordinate System',
                            subtitle: 'Canonical metres, seconds, radians, right-handed Y-up/-Z-forward basis & f32/f64 precision policy',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  '${studioController.spatialCoordinateSpec.distanceUnit} • ${studioController.spatialCoordinateSpec.timeUnit} • ${studioController.spatialCoordinateSpec.angleUnit}',
                                ),
                                backgroundColor: c.chipSelected,
                              ),
                              Chip(
                                label: Text(
                                  'Origin rebase @ ${(studioController.spatialCoordinateSpec.precisionPolicy.floatingOriginShiftThresholdM / 1000).round()} km',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _openSpatialSpecSheet(context),
                            icon: const Icon(Icons.explore_outlined),
                            label: const Text(
                              'Inspect Spatial & Units Spec (4.1)',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LokaraCard(
                      type: LokaraCardType.blueprint,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title: 'Phase 5.1 — Procedural Mesh Representation',
                            subtitle: 'Canonical vertex stride, u16/u32 index buffers, CCW triangle topology, tangents, material slots & bounds',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                label: Text(
                                  '${studioController.meshRepresentationSpec.vertexStrideBytes}B Vertex Stride',
                                ),
                                backgroundColor: c.chipSelected,
                              ),
                              Chip(
                                label: Text(
                                  '${studioController.meshRepresentationSpec.supportedTopologies.length} Topologies',
                                ),
                                backgroundColor: c.chipBackground,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _openMeshRepSpecSheet(context),
                            icon: const Icon(Icons.view_in_ar_outlined),
                            label: const Text(
                              'Inspect Mesh Representation (5.1)',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LokaraCard(
                      type: LokaraCardType.highlight,
                      child: Column(
                        children: [
                          const LokaraSectionHeader(
                            title: 'Diagnostics & Health Control Center',
                            subtitle: 'Live 14-subsystem runtime audit, incident ledger, and sanitized report export',
                          ),
                          const SizedBox(height: 10),
                          LokaraPrimaryButton(
                            label: 'Open Diagnostics Center',
                            icon: Icons.monitor_heart_rounded,
                            onPressed: onOpenDiagnostics,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // SIGN OUT / FOOTER (Settings.dc.html)
                    Semantics(
                      button: true,
                      label: 'Sign Out',
                      child: GestureDetector(
                        onTap: () {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Local offline studio session stays active.',
                              ),
                            ),
                          );
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 50),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(26),
                            color: c.error.withValues(alpha: 0.16),
                            border: Border.all(
                              color: c.error.withValues(alpha: 0.78),
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.logout_rounded,
                                size: 18,
                                color: c.error,
                              ),
                              const SizedBox(width: 9),
                              Text(
                                'Sign Out',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: c.error,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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

class _GeometryPerfCard extends StatefulWidget {
  const _GeometryPerfCard({required this.studioController});

  final LokaraStudioController studioController;

  @override
  State<_GeometryPerfCard> createState() => _GeometryPerfCardState();
}

class _GeometryPerfCardState extends State<_GeometryPerfCard> {
  LokaraGeometryPerfReport? _report;

  void _run() {
    setState(() {
      _report = widget.studioController.runGeometryPerfBenchmark();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final report = _report;
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Phase 5.4 — Geometry Performance & Seed Check',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Runs static batching, GPU instancing memory comparison, 3-level LOD generation, cache budget check, and deterministic seed reproduction.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _run,
            icon: const Icon(Icons.speed_outlined),
            label: const Text('Run Phase 5.4 Geometry Benchmark'),
          ),
          if (report != null) ...[
            const SizedBox(height: 10),
            Text(
              report.summary,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: report.reproducibleFromSeed ? c.success : c.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Cache tier: ${report.cacheTierLabel} (${report.cacheMaxEntries} entries / ${report.cacheMaxBytes ~/ (1024 * 1024)} MiB) • LOD tris: ${report.lodTriangleCounts.join(" → ")}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _SpatialSelfTestCard extends StatefulWidget {
  const _SpatialSelfTestCard({required this.studioController});

  final LokaraStudioController studioController;

  @override
  State<_SpatialSelfTestCard> createState() => _SpatialSelfTestCardState();
}

class _SpatialSelfTestCardState extends State<_SpatialSelfTestCard> {
  LokaraSpatialValidationReport? _report;

  void _runSuite() {
    setState(() {
      _report = widget.studioController.runSpatialValidationSuite();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final report = _report;
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Phase 4.4 — Spatial Validation Self-Test',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Runs vector/matrix ops, coordinate conversions, quaternion edge cases, large/small world scales, NaN/Inf guards, and deterministic spatial query checks.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _runSuite,
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Run Phase 4.4 Spatial Self-Test'),
          ),
          if (report != null) ...[
            const SizedBox(height: 10),
            Text(
              report.summary,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: report.allPassed ? c.success : c.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final check in report.checks)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      check.passed
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      size: 16,
                      color: check.passed ? c.success : c.error,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${check.checkId}: ${check.detail}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SpecSectionCard extends StatelessWidget {
  const _SpecSectionCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.start,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary, height: 1.45),
          ),
        ],
      ),
    );
  }
}
