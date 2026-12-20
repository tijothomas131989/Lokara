import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Page 21 (`DiagnosticsPage.dc.html`) — Dedicated full-screen Diagnostics &
/// Health Control Center (`settings/diagnostics`).
///
/// Preserves the live 14-subsystem audit, `CURRENT HEALTH` list, root-cause
/// inspection sheet, copy/export/refresh actions, and `INCIDENT HISTORY` ledger
/// while matching the 20-theme LOKARA concept design language with zero
/// hardcoded colors.
class DiagnosticsControlCenterScreen extends StatefulWidget {
  const DiagnosticsControlCenterScreen({
    super.key,
    required this.controller,
    required this.themeController,
  });

  final LokaraStudioController controller;
  final LokaraThemeController themeController;

  @override
  State<DiagnosticsControlCenterScreen> createState() =>
      _DiagnosticsControlCenterScreenState();
}

class _DiagnosticsControlCenterScreenState
    extends State<DiagnosticsControlCenterScreen> {
  bool _showHistory = false;
  Timer? _telemetryTimer;
  final List<double> _fpsSamples = <double>[];
  final List<double> _frameMsSamples = <double>[];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
    // Run asynchronously after first frame — never block UI startup.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.refreshDeviceTelemetry();
      if (widget.controller.diagnosticsReport == null) {
        widget.controller.runFullDiagnostics();
      }
      _telemetryTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (!mounted) return;
        widget.controller.refreshDeviceTelemetry();
      });
    });
  }

  @override
  void dispose() {
    _telemetryTimer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || timings.isEmpty) return;
    var changed = false;
    for (final t in timings) {
      final totalMs = t.totalSpan.inMicroseconds / 1000.0;
      if (totalMs <= 0.1 || totalMs > 500.0) continue;
      final fps = (1000.0 / totalMs).clamp(1.0, 120.0);
      _frameMsSamples.add(totalMs);
      _fpsSamples.add(fps);
      if (_frameMsSamples.length > 30) _frameMsSamples.removeAt(0);
      if (_fpsSamples.length > 30) _fpsSamples.removeAt(0);
      changed = true;
    }
    if (changed) {
      setState(() {});
    }
  }

  void _showRootCause(LokaraSubsystemHealth sub) {
    final c = LokaraColors.of(context);
    final rc =
        sub.rootCause ??
        LokaraRootCause(
          whatHappened: '${sub.name}: ${sub.status.label}',
          whyItHappened: sub.summary,
          whatWasAffected: sub.name,
          whatWasDone:
              'Live non-blocking probe executed (${sub.latencyMs} ms).',
          currentStatus: sub.status.label,
          howToVerify: 'Tap Run Diagnostics to re-verify live state.',
        );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.elevatedSurfaceMiddle,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sub.name,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge
                    ?.copyWith(color: c.heading),
              ),
              const SizedBox(height: 14),
              _RootCauseField('WHAT HAPPENED', rc.whatHappened),
              _RootCauseField('WHY IT HAPPENED', rc.whyItHappened),
              _RootCauseField('WHAT WAS AFFECTED', rc.whatWasAffected),
              _RootCauseField('WHAT WAS DONE', rc.whatWasDone),
              _RootCauseField('CURRENT STATUS', rc.currentStatus),
              _RootCauseField('HOW TO VERIFY', rc.howToVerify),
              const SizedBox(height: 12),
              LokaraPrimaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final gold = LokaraConceptPalette.goldMid(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final report = ctrl.diagnosticsReport;
        final tel = ctrl.deviceTelemetry;
        final score = report?.healthScore ?? 0;
        final totalRamMb = (tel?.totalRamMb ?? 0) > 0
            ? tel!.totalRamMb
            : ctrl.deviceTotalRamMb;
        final availRamMb = (tel?.availRamMb ?? 0) > 0
            ? tel!.availRamMb
            : ctrl.deviceAvailRamMb;
        final totalRamGb = totalRamMb > 0 ? totalRamMb / 1024.0 : 0.0;
        final usedRamGb = totalRamMb > 0
            ? ((totalRamMb - availRamMb).clamp(0, totalRamMb)) / 1024.0
            : 0.0;
        final ramFraction = totalRamGb > 0
            ? (usedRamGb / totalRamGb).clamp(0.0, 1.0)
            : 0.0;
        final ramFootprintNote = (tel?.appPssMb ?? 0) > 0
            ? 'of ${totalRamGb.toStringAsFixed(1)} GB · app ${tel!.appPssMb} MB'
            : (totalRamGb > 0
                  ? 'of ${totalRamGb.toStringAsFixed(1)} GB'
                  : 'Host stub');

        final cpuPct = tel?.cpuUsagePct;
        final cpuCores = tel?.cpuCores ?? 0;
        final cpuValue = cpuPct != null
            ? '${cpuPct.round()}%'
            : (cpuCores > 0 ? 'Active' : 'N/A');
        final cpuFootnote = cpuCores > 0
            ? (cpuPct != null
                  ? '$cpuCores cores (live)'
                  : '$cpuCores cores · OS restricts /proc')
            : 'Desktop/Web host';
        final cpuProgress = cpuPct != null
            ? (cpuPct / 100.0).clamp(0.0, 1.0)
            : 0.0;

        final gpuProbe = ctrl.gpuProbe;
        final gpuValue = gpuProbe != null && gpuProbe.fps > 0
            ? '${gpuProbe.fps.round()} fps'
            : (gpuProbe != null ? 'Ready' : 'N/A');
        final gpuFootnote = gpuProbe != null
            ? gpuProbe.renderer
            : 'Run probe / open viewport';
        final gpuProgress = gpuProbe != null && gpuProbe.fps > 0
            ? (gpuProbe.fps / 60.0).clamp(0.0, 1.0)
            : 0.0;

        final tempC = tel?.batteryTempC;
        final thermalLabel = tel?.thermalStatus ?? 'Unknown';
        final tempValue = tempC != null
            ? '${tempC.toStringAsFixed(1)}°C'
            : thermalLabel;
        final tempProgress = tempC != null
            ? ((tempC - 20.0) / 40.0).clamp(0.0, 1.0)
            : 0.0;

        final installedModels = ctrl.modelManager.installedIds.length;
        final aiStatusText = ctrl.lowMemoryWarningActive
            ? 'Low RAM'
            : (installedModels > 0
                  ? 'Ready ($installedModels)'
                  : 'Idle · 0 loaded');
        final aiStatusColor = ctrl.lowMemoryWarningActive
            ? c.warning
            : c.success;

        final hasFrames = _fpsSamples.isNotEmpty;
        final avgFpsText = hasFrames
            ? (_fpsSamples.reduce((a, b) => a + b) / _fpsSamples.length)
                  .round()
                  .toString()
            : '--';
        final minFpsText = hasFrames
            ? _fpsSamples.reduce(math.min).round().toString()
            : '--';
        final avgMsText = _frameMsSamples.isNotEmpty
            ? '${(_frameMsSamples.reduce((a, b) => a + b) / _frameMsSamples.length).toStringAsFixed(1)} ms'
            : '--';

        final deviceLabel = tel != null && tel.deviceModel.isNotEmpty
            ? tel.deviceModel
            : 'Non-Android / Host';
        final osLabel = tel != null && tel.sdkInt > 0
            ? 'Android ${tel.androidRelease} (API ${tel.sdkInt})'
            : 'API target ${ctrl.productSpec.targetSdk}';
        final abiLabel = tel != null ? tel.primaryAbi : 'host';
        final gpuApiLabel = gpuProbe != null
            ? '${gpuProbe.version} (${gpuProbe.renderer})'
            : 'GLES 3.0 (not probed yet)';

        final healthLabel = report == null
            ? 'Checking'
            : (score >= 80
                  ? 'Healthy'
                  : score >= 60
                  ? 'Attention'
                  : 'Check');

        return Scaffold(
          backgroundColor: c.backgroundStart,
          body: LokaraAmbientGlowBackdrop(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 36 : 28),
                  children: [
                    LokaraConceptSubpageHeader(
                      title: 'Diagnostics',
                      subtitle: 'Health, speed and device status',
                      icon: Icons.monitor_heart_rounded,
                      onBack: () => Navigator.of(context).pop(),
                      onRightAction: ctrl.exportDiagnosticsToDocuments,
                      rightActionIcon: Icons.ios_share_rounded,
                      rightActionTooltip: 'Export Report',
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // SYSTEM HEALTH (DiagnosticsPage.dc.html)
                          const LokaraSectionTitleBar(title: 'System Health'),
                          const SizedBox(height: 8),
                          LokaraBevelCard(
                            highlight: true,
                            goldTrim: true,
                            borderRadius: 22,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Column(
                                      children: [
                                        LokaraRingGauge(
                                          value: score / 100.0,
                                          centerLabel: report == null
                                              ? '--'
                                              : '$score',
                                          size: 92,
                                          strokeWidth: 9,
                                          warm: score < 70,
                                          fontSize: 22,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          healthLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: score >= 70
                                                    ? c.success
                                                    : c.warning,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 10.8,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        children: [
                                          _HealthDotRow(
                                            label: 'App',
                                            status: 'OK',
                                            color: c.success,
                                          ),
                                          const SizedBox(height: 10),
                                          _HealthDotRow(
                                            label: 'Rust Core',
                                            status: ctrl.nativeConnected
                                                ? 'OK'
                                                : 'Stub',
                                            color: ctrl.nativeConnected
                                                ? c.success
                                                : c.info,
                                          ),
                                          const SizedBox(height: 10),
                                          _HealthDotRow(
                                            label: 'GPU & Renderer',
                                            status: gpuProbe != null
                                                ? 'GLES 3 OK'
                                                : 'Unprobed',
                                            color: gpuProbe != null
                                                ? c.success
                                                : c.info,
                                          ),
                                          const SizedBox(height: 10),
                                          _HealthDotRow(
                                            label: 'AI Runtime',
                                            status: aiStatusText,
                                            color: aiStatusColor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  report == null
                                      ? 'Running live audit...'
                                      : 'Last Full Audit: ${report.auditedAtUtc} · ${report.checksPassed} passed · ${report.warningsCount} warnings',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.textSecondary,
                                        fontSize: 10.8,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // PERFORMANCE MONITOR (2x2 grid)
                          const LokaraSectionTitleBar(
                            title: 'Performance Monitor',
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _PerfMetricTile(
                                  label: 'RAM',
                                  value: totalRamGb > 0
                                      ? '${usedRamGb.toStringAsFixed(1)} GB'
                                      : 'N/A',
                                  progress: ramFraction,
                                  footnote: ramFootprintNote,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: _PerfMetricTile(
                                  label: 'CPU',
                                  value: cpuValue,
                                  progress: cpuProgress,
                                  footnote: cpuFootnote,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              Expanded(
                                child: _PerfMetricTile(
                                  label: 'GPU',
                                  value: gpuValue,
                                  progress: gpuProgress,
                                  footnote: gpuFootnote,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: _PerfMetricTile(
                                  label: 'Temperature',
                                  value: tempValue,
                                  progress: tempProgress,
                                  footnote: thermalLabel,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // FRAME RATE CHART
                          const LokaraSectionTitleBar(title: 'Frame Rate'),
                          const SizedBox(height: 8),
                          LokaraBevelCard(
                            borderRadius: 22,
                            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 98,
                                  width: double.infinity,
                                  child: _fpsSamples.length < 2
                                      ? Center(
                                          child: Text(
                                            'Measuring live frame rate...',
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(color: c.textMuted),
                                          ),
                                        )
                                      : CustomPaint(
                                          painter: _FpsChartPainter(
                                            samples: _fpsSamples,
                                            lineColor: gold,
                                            gridColor: c.cardBorder.withValues(
                                              alpha: 0.25,
                                            ),
                                            labelColor: c.textMuted,
                                          ),
                                        ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    for (final (idx, val, lbl) in [
                                      (0, avgFpsText, 'Avg fps'),
                                      (1, minFpsText, 'Lowest'),
                                      (2, avgMsText, 'Frame time'),
                                    ]) ...[
                                      if (idx > 0) const SizedBox(width: 7),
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
                                              Text(
                                                val,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      color: c.heading,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                lbl,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: c.textSecondary,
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
                          ),
                          const SizedBox(height: 14),

                          // DEVICE AND BUILD
                          const LokaraSectionTitleBar(
                            title: 'Device and Build',
                          ),
                          const SizedBox(height: 8),
                          LokaraBevelCard(
                            borderRadius: 22,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: Column(
                              children: [
                                for (final (idx, k, v) in [
                                  (0, 'Device', deviceLabel),
                                  (1, 'OS', osLabel),
                                  (2, 'ABI', abiLabel),
                                  (3, 'GPU API', gpuApiLabel),
                                  (
                                    4,
                                    'Rust core',
                                    ctrl.nativeConnected
                                        ? 'Connected'
                                        : 'Host stub',
                                  ),
                                  (5, 'LOKARA', ctrl.buildInfo.appVersion),
                                ]) ...[
                                  if (idx > 0)
                                    Divider(
                                      height: 1,
                                      color: c.divider.withValues(alpha: 0.30),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          k,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                        ),
                                        Flexible(
                                          child: Text(
                                            v,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: c.heading,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // PRIMARY ACTION BAR
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                    foregroundColor: c.heading,
                                    side: BorderSide(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  onPressed: ctrl.exportDiagnosticsToDocuments,
                                  icon: Icon(
                                    Icons.download_rounded,
                                    size: 16,
                                    color: c.info,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('Export Report'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Share Report',
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    padding: EdgeInsets.zero,
                                    foregroundColor: c.heading,
                                    side: BorderSide(
                                      color: c.cardBorder.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  onPressed: ctrl.shareDiagnosticsReport,
                                  child: Icon(
                                    Icons.share_rounded,
                                    size: 18,
                                    color: gold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: LokaraBevelButton(
                                  label: ctrl.diagnosticsRunning
                                      ? 'Auditing...'
                                      : 'Run Diagnostics',
                                  icon: Icons.monitor_heart_rounded,
                                  minHeight: 48,
                                  borderRadius: 15,
                                  onPressed: ctrl.diagnosticsRunning
                                      ? () {}
                                      : () {
                                          ctrl.refreshDeviceTelemetry();
                                          ctrl.runFullDiagnostics();
                                        },
                                ),
                              ),
                            ],
                          ),
                          if (ctrl.lastExportMessage != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              ctrl.lastExportMessage!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.success),
                            ),
                          ],
                          const SizedBox(height: 18),

                          // PRESERVED LIVE 14-SUBSYSTEM AUDIT
                          const LokaraSectionHeader(
                            title: 'CURRENT HEALTH',
                            subtitle: 'Live measurable checks across all 14 LOKARA subsystems',
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: ctrl.copyDiagnosticsToClipboard,
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('COPY DIAGNOSTIC REPORT'),
                              ),
                              OutlinedButton.icon(
                                onPressed: ctrl.runFullDiagnostics,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                ),
                                label: const Text('REFRESH'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (report != null &&
                              report.activeIssuesCount == 0 &&
                              report.warningsCount == 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: LokaraCard(
                                child: Text(
                                  '✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(color: c.success),
                                ),
                              ),
                            ),
                          if (report != null)
                            ...report.subsystems.map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(bottom: 9),
                                child: LokaraBevelCard(
                                  borderRadius: 16,
                                  lipHeight: 3,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                  onTap: () => _showRootCause(s),
                                  child: Row(
                                    children: [
                                      LokaraThemeIconBadge(
                                        icon:
                                            s.status ==
                                                LokaraSubsystemStatus.healthy
                                            ? Icons.verified_rounded
                                            : Icons.info_outline_rounded,
                                        tint:
                                            s.status ==
                                                LokaraSubsystemStatus.healthy
                                            ? c.success
                                            : c.warning,
                                        size: 32,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    color: c.heading,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              s.summary,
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
                                      const SizedBox(width: 6),
                                      Chip(
                                        label: Text(
                                          s.status.label,
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                        backgroundColor: c.chipBackground,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),

                          // PRESERVED INCIDENT HISTORY LEDGER
                          LokaraBevelCard(
                            borderRadius: 18,
                            lipHeight: 3,
                            onTap: () =>
                                setState(() => _showHistory = !_showHistory),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'INCIDENT HISTORY',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(color: c.sectionHeading),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      _showHistory
                                          ? Icons.expand_less_rounded
                                          : Icons.expand_more_rounded,
                                      color: c.iconPrimary,
                                    ),
                                  ],
                                ),
                                if (_showHistory) ...[
                                  const SizedBox(height: 10),
                                  if (report == null ||
                                      report.incidentHistory.isEmpty)
                                    Text(
                                      'No resolved historical incidents recorded.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(color: c.textSecondary),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HealthDotRow extends StatelessWidget {
  const _HealthDotRow({
    required this.label,
    required this.status,
    required this.color,
  });

  final String label;
  final String status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [BoxShadow(color: color, blurRadius: 8)],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: c.heading,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
        Text(
          status,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _PerfMetricTile extends StatelessWidget {
  const _PerfMetricTile({
    required this.label,
    required this.value,
    required this.progress,
    required this.footnote,
  });

  final String label;
  final String value;
  final double progress;
  final String footnote;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 3,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 11.2,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: c.heading, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          LokaraProgressBar(fraction: progress, height: 7),
          const SizedBox(height: 5),
          Text(
            footnote,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textMuted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _FpsChartPainter extends CustomPainter {
  const _FpsChartPainter({
    required this.samples,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
  });

  final List<double> samples;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const leftPad = 20.0;
    const rightPad = 4.0;
    const topPad = 10.0;
    const bottomPad = 10.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    for (final (tick, frac) in const [('60', 0.0), ('48', 0.5), ('36', 1.0)]) {
      final y = topPad + plotH * frac;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: tick,
          style: TextStyle(color: labelColor, fontSize: 9),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    if (samples.length < 2) return;
    final linePath = Path();
    final fillPath = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = leftPad + plotW * (i / (samples.length - 1));
      final norm = ((samples[i] - 36.0) / 24.0).clamp(0.0, 1.0);
      final y = topPad + plotH * (1.0 - norm);
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, topPad + plotH);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(leftPad + plotW, topPad + plotH);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.45),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, plotW, plotH)),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _FpsChartPainter oldDelegate) => true;
}

class _RootCauseField extends StatelessWidget {
  const _RootCauseField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: c.sectionHeading,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }
}
