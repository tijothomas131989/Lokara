import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

/// Combines Timeline, Export Studio (Video/Still/3D-Print), and Model Hub
/// cleanly inside the Studio Production workspace.
class StudioProductionScreen extends StatelessWidget {
  const StudioProductionScreen({
    super.key,
    required this.controller,
    required this.onOpenDiagnostics,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenDiagnostics;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
            const LokaraSectionHeader(
              title: 'Timeline, Export Studio & Model Hub',
              subtitle: 'Shot sequencing, hardware MediaCodec export, watertight STL/3MF validation, and optional specialist models',
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: metrics.gridColumns,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: metrics.isMultiPane ? 1.25 : 1.35,
              children: [
                LokaraCard(
                  type: LokaraCardType.highlight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.movie_creation_rounded,
                        size: 32,
                        color: c.accentLight,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '3-Shot Timeline Ready',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Establishing (4s) -> Tracking (5s) -> Waterfall Reveal (4.5s)',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                LokaraCard(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.video_file_rounded, size: 32, color: c.accent),
                      const SizedBox(height: 8),
                      Text(
                        'Export Studio',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Video (MediaCodec), Still PNG, and Watertight STL/3MF Print Gate',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                LokaraCard(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.memory_rounded, size: 32, color: c.accent),
                      const SizedBox(height: 8),
                      Text(
                        'Specialist Model Hub',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sequential load/unload with SHA-256 checksum verification (0 LLMs required)',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LokaraCard(
              child: Column(
                children: [
                  Text(
                    'System Health & AI Ground-Truth Bridge',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: c.heading),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Inspect all 14 live LOKARA subsystems or export a privacy-sanitized diagnostic report.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  LokaraPrimaryButton(
                    label: 'Open Diagnostics Center',
                    icon: Icons.health_and_safety_rounded,
                    onPressed: onOpenDiagnostics,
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
