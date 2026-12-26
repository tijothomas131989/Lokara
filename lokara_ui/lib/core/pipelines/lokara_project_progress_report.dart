import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/lokara_platform_channels.dart';
import '../bridge/lokara_studio_controller.dart';
import 'lokara_world_bundle_store.dart';
import 'lokara_world_gen_models.dart';

/// Generates a rich, human-readable investigation report covering project workflows,
/// active/pending background sessions, every saved Generate World build step
/// (exact model ID, status, elapsed ms, tokens/s, peak RSS, skipped/failed reasons,
/// `.glb` size/existence), device RAM headroom, and GPU/Filament status.
///
/// Honors `Keep Projects Private` by masking project titles/paths when enabled.
class LokaraProjectProgressReport {
  LokaraProjectProgressReport._();

  static Future<String> build({
    required LokaraStudioController controller,
    String? projectId,
    LokaraWorldGenPlan? activePlan,
    String? activeStageLabel,
    String? activePhaseText,
    int? activeElapsedMs,
    double? activeTokPerSec,
    int? activeRssMb,
    int? activeFreeRamMb,
    String? activeGlbPath,
    String? activeError,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final privateMode = controller.appSettings.privateProjects;
    String maskTitle(String title) => title;
    String maskPath(String path) =>
        privateMode ? '<appData>/${path.split('/').last}' : path;

    final buf = StringBuffer()
      ..writeln('============================================================')
      ..writeln('LOKARA PROJECT & PIPELINE PROGRESS REPORT')
      ..writeln('============================================================')
      ..writeln('Generated At (UTC): $now')
      ..writeln('Scope: ${projectId ?? "ALL PROJECTS"}')
      ..writeln(
        'Device RAM: ${controller.deviceAvailRamMb} / ${controller.deviceTotalRamMb} MB free',
      )
      ..writeln('Quality Profile: ${controller.appSettings.defaultQuality}');

    try {
      final gpu = await LokaraPlatformChannels.getGpuProbeInfo();
      final fil = await LokaraPlatformChannels.probeFilamentStatus();
      if (gpu != null) {
        buf
          ..writeln('GPU Renderer: ${gpu.renderer}')
          ..writeln(
            'GPU FPS / Frame ms: ${gpu.fps.toStringAsFixed(1)} fps (${gpu.frameTimeMs.toStringAsFixed(2)} ms)',
          );
      }
      if (fil != null) {
        buf
          ..writeln(
            'Active Viewport Backend: ${fil['activeRenderer'] ?? "unknown"}',
          )
          ..writeln(
            'Filament Version: ${fil['filamentVersion']} (init=${fil['filamentInitialized']})',
          )
          ..writeln(
            'Filament Active GLB: ${fil['activeGlbPath']?.toString().isNotEmpty == true ? maskPath(fil['activeGlbPath'].toString()) : 'none'}',
          );
        final skyPath = fil['skyboxPhotoPath']?.toString();
        if (skyPath != null && skyPath.isNotEmpty) {
          buf.writeln('Filament Sky Photo: ${maskPath(skyPath)}');
        }
        final err = fil['initError']?.toString();
        if (err != null && err.isNotEmpty) {
          buf.writeln('Filament Init Error: $err');
        }
      }
    } catch (_) {
      buf.writeln('GPU Probe: unavailable on this host');
    }

    if (activePlan != null) {
      buf
        ..writeln()
        ..writeln('ACTIVE WORLD GENERATION')
        ..writeln(
          '------------------------------------------------------------',
        )
        ..writeln('World Name: ${maskTitle(activePlan.worldName)}')
        ..writeln('World ID: ${activePlan.worldId}')
        ..writeln(
          'Theme / Profile: ${activePlan.theme.title} (${activePlan.theme.renderingProfile}, disallowLowPoly=${activePlan.theme.disallowLowPoly})',
        )
        ..writeln('Story Model: ${activePlan.storyModelId}')
        ..writeln('Legacy/Mis-ordered Plan: ${activePlan.isLegacyOneStepPlan}');
      if (activeStageLabel != null && activeStageLabel.isNotEmpty) {
        buf.writeln('Stage: $activeStageLabel');
      }
      if (activePhaseText != null && activePhaseText.isNotEmpty) {
        buf.writeln('Current Phase: $activePhaseText');
      }
      if (activeElapsedMs != null && activeElapsedMs > 0) {
        buf.writeln(
          'Elapsed: ${LokaraWorldBuildEtaEstimator.formatDuration(activeElapsedMs ~/ 1000)} ($activeElapsedMs ms)',
        );
      }
      if (activeTokPerSec != null && activeTokPerSec > 0) {
        buf.writeln('Live Speed: ${activeTokPerSec.toStringAsFixed(2)} tok/s');
      }
      if (activeRssMb != null && activeRssMb > 0) {
        buf.writeln(
          'Process RSS: $activeRssMb MB${activeFreeRamMb != null && activeFreeRamMb > 0 ? " (Free: $activeFreeRamMb MB)" : ""}',
        );
      }
      if (activeGlbPath != null && activeGlbPath.isNotEmpty) {
        final f = File(activeGlbPath);
        final sizeKb = f.existsSync() ? (f.lengthSync() ~/ 1024) : 0;
        buf.writeln(
          'World GLB: ${maskPath(activeGlbPath)} (${f.existsSync() ? "$sizeKb KB" : "MISSING"})',
        );
      }
      if (activeError != null && activeError.isNotEmpty) {
        buf.writeln('Active Error: $activeError');
      }
      buf.writeln('Steps (${activePlan.executionSteps.length}):');
      for (final s in activePlan.executionSteps) {
        _writeStep(buf, s, maskPath);
      }
    }

    // Active / pending / error background sessions across selected scope
    final sessions = projectId == null
        ? controller.workSessionManager.activeSessions
        : controller.workSessionManager.sessionsForProject(projectId);
    buf
      ..writeln()
      ..writeln('ONGOING & SAVED WORK SESSIONS (${sessions.length})')
      ..writeln('------------------------------------------------------------');
    if (sessions.isEmpty) {
      buf.writeln('- None active.');
    } else {
      for (final s in sessions) {
        buf
          ..writeln(
            '- [${s.status.name.toUpperCase()}] ${maskTitle(s.title)} '
            '(${s.kind.title}, stage=${s.stage}, ${(s.progress * 100).round()}%)',
          )
          ..writeln(
            '  Model: ${s.activeModelId ?? "n/a"} | Tokens: ${s.tokensGenerated} | '
            'Speed: ${s.tokPerSec.toStringAsFixed(1)} tok/s | RSS: ${s.rssMb} MB',
          )
          ..writeln('  Status: ${s.statusMessage}');
        if (s.error != null && s.error!.isNotEmpty) {
          buf.writeln('  Error: ${s.error}');
        }
      }
    }

    // Per-project saved world bundles (all steps, skipped/failed diagnostics, GLB stats)
    final targetProjects = projectId == null
        ? controller.projects
        : controller.projects.where((p) => p.projectId == projectId).toList();
    buf
      ..writeln()
      ..writeln('PROJECTS (${targetProjects.length})')
      ..writeln('------------------------------------------------------------');
    for (final p in targetProjects) {
      buf
        ..writeln(
          '• ${maskTitle(p.title)} (id=${p.projectId}, seed=${p.seed}, rev=v${p.revision}, health=${p.healthStatus.name})',
        )
        ..writeln(
          '  Quality: ${p.qualityTier.label} | Nodes: ${p.nodeCount} | Storage: ${p.formattedStorageSize}',
        );
      if (controller.runtimeDataDir.isNotEmpty) {
        final bundles = await LokaraWorldBundleStore.listBundles(
          controller.runtimeDataDir,
          p.projectId,
        );
        if (bundles.isEmpty) {
          buf.writeln('  Generated Worlds: 0');
        } else {
          buf.writeln('  Generated Worlds (${bundles.length}):');
          for (final b in bundles) {
            if (activePlan != null && b.worldId == activePlan.worldId) {
              buf.writeln(
                '  * ${maskTitle(b.worldName)} (${b.worldId}) — shown in ACTIVE WORLD GENERATION above',
              );
              continue;
            }
            final dir = LokaraWorldBundleStore.bundleDir(
              controller.runtimeDataDir,
              p.projectId,
              b.worldId,
            ).path;
            final glb = File('$dir/scene/world.glb');
            final glbStatus = glb.existsSync()
                ? '${glb.lengthSync() ~/ 1024} KB'
                : 'MISSING';
            buf.writeln(
              '  * ${maskTitle(b.worldName)} (${b.worldId}) | theme=${b.theme.id} | '
              'storyModel=${b.storyModelId} | glb=$glbStatus | legacy=${b.isLegacyOneStepPlan}',
            );
            for (final st in b.executionSteps) {
              _writeStep(buf, st, maskPath, indent: '    ');
            }
          }
        }
      }
    }

    // Recent models ready count
    final readyModels = controller.modelManager.catalog
        .where((m) => controller.modelManager.isInstalled(m.modelId))
        .map((m) => m.modelId)
        .toList();
    buf
      ..writeln()
      ..writeln('READY MODELS ON PHONE (${readyModels.length})')
      ..writeln('------------------------------------------------------------')
      ..writeln(readyModels.isEmpty ? '- None ready.' : readyModels.join(', '));

    return buf.toString();
  }

  static void _writeStep(
    StringBuffer buf,
    LokaraWorldExecutionStep s,
    String Function(String) maskPath, {
    String indent = '  ',
  }) {
    final timing = s.elapsedMs != null ? ' | ${s.elapsedMs}ms' : '';
    final rss = s.peakRssMb != null ? ' | peak=${s.peakRssMb}MB' : '';
    final used = s.usedModelId != null ? ' (used=${s.usedModelId})' : '';
    buf.writeln(
      '$indent${s.stepIndex}. [${s.status.name.toUpperCase()}] ${s.title} '
      '-> ${s.assignedModelId}$used$timing$rss',
    );
    if (s.outputSummary != null && s.outputSummary!.isNotEmpty) {
      buf.writeln('$indent   Note: ${s.outputSummary}');
    }
    if (s.outputPath != null && s.outputPath!.isNotEmpty) {
      buf.writeln('$indent   Output: ${maskPath(s.outputPath!)}');
    }
    if (s.error != null && s.error!.isNotEmpty) {
      buf.writeln('$indent   ERROR: ${s.error}');
    }
  }

  /// Copies the generated detailed report to the system clipboard and shows a snackbar.
  static Future<void> copyToClipboard(
    BuildContext context, {
    required LokaraStudioController controller,
    String? projectId,
    LokaraWorldGenPlan? activePlan,
    String? activeStageLabel,
    String? activePhaseText,
    int? activeElapsedMs,
    double? activeTokPerSec,
    int? activeRssMb,
    int? activeFreeRamMb,
    String? activeGlbPath,
    String? activeError,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final text = await build(
      controller: controller,
      projectId: projectId,
      activePlan: activePlan,
      activeStageLabel: activeStageLabel,
      activePhaseText: activePhaseText,
      activeElapsedMs: activeElapsedMs,
      activeTokPerSec: activeTokPerSec,
      activeRssMb: activeRssMb,
      activeFreeRamMb: activeFreeRamMb,
      activeGlbPath: activeGlbPath,
      activeError: activeError,
    );
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Copied detailed progress report to clipboard — paste it to investigate.',
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }
}
