import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/theme/lokara_theme_family.dart';
import '../../core/design_system/theme/lokara_theme_palettes.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.studioController,
    required this.onOpenDiagnostics,
  });

  final LokaraThemeController themeController;
  final LokaraStudioController studioController;
  final VoidCallback onOpenDiagnostics;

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
    final spec = studioController.productSpec;
    final bench = studioController.ffiBenchmark;
    final gpu = studioController.gpuProbe;
    final codec = studioController.codecProbe;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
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
                        backgroundColor: studioController.nativeConnected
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
                        label: Text('API ${spec.minSdk}–${spec.targetSdk}'),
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
                              ? 'Mem: LOW (${studioController.memoryPressureLevel})'
                              : 'Lifecycle: ${studioController.lastLifecycleEvent}',
                        ),
                        backgroundColor: studioController.lowMemoryWarningActive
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
            const SizedBox(height: 20),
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
                        onPressed: () => _openTechInvestigationSheet(context),
                        icon: const Icon(Icons.inventory_2_rounded),
                        label: const Text('Inspect Phase 0.2 Report'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Phase 0.3 — Architecture Contracts & Registry',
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
                          studioController.archSpec.agentProtocolVersion,
                        ),
                        backgroundColor: c.chipBackground,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LokaraPrimaryButton(
                    label: 'Inspect Phase 0.3 Contracts',
                    icon: Icons.architecture_rounded,
                    onPressed: () => _openArchitectureSpecSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Phase 4.1 — Units & Spatial Coordinate System',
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
                    label: const Text('Inspect Spatial & Units Spec (4.1)'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
                    label: const Text('Inspect Mesh Representation (5.1)'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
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
            const SizedBox(height: 20),
            LokaraCard(
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Global 20-Appearance Theme Engine',
                    subtitle: '10 unmistakable theme families × Light / Dark mode toggle (zero Deep Black / AMOLED duplicates)',
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<LokaraThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: LokaraThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded),
                        label: Text('Light Mode'),
                      ),
                      ButtonSegment(
                        value: LokaraThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded),
                        label: Text('Dark Mode'),
                      ),
                    ],
                    selected: {themeController.mode},
                    onSelectionChanged: (set) {
                      themeController.setMode(set.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'en',
                        icon: Icon(Icons.translate_rounded),
                        label: Text('English'),
                      ),
                      ButtonSegment(
                        value: 'es',
                        icon: Icon(Icons.translate_rounded),
                        label: Text('Español'),
                      ),
                    ],
                    selected: {studioController.locale.languageCode},
                    onSelectionChanged: (set) {
                      studioController.setLocale(Locale(set.first));
                    },
                  ),
                  const SizedBox(height: 16),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: LokaraThemeFamily.values.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          metrics.sizeClass == LokaraWindowSizeClass.compact
                          ? 2
                          : metrics.gridColumns,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 126,
                    ),
                    itemBuilder: (context, idx) {
                      final fam = LokaraThemeFamily.values[idx];
                      final selected = fam == themeController.family;
                      final preview = LokaraThemePalettes.tokensFor(
                        fam,
                        themeController.mode,
                      );
                      return LokaraCard(
                        selected: selected,
                        padding: const EdgeInsets.all(10),
                        onTap: () => themeController.setFamily(fam),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              height: 28,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: preview.cardBorder),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    preview.backgroundStart,
                                    preview.backgroundMiddle,
                                    preview.accent,
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              fam.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: c.heading),
                            ),
                            Text(
                              fam.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
