import 'package:flutter/material.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

/// Combines AI Director Plan Review, Interactive Timeline, Export Studio
/// (Video MediaCodec, Still Image, 3D Print STL/3MF), and Specialist Model Hub.
class StudioProductionScreen extends StatefulWidget {
  const StudioProductionScreen({
    super.key,
    required this.controller,
    required this.onOpenDiagnostics,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenDiagnostics;

  @override
  State<StudioProductionScreen> createState() => _StudioProductionScreenState();
}

class _StudioProductionScreenState extends State<StudioProductionScreen> {
  double _playheadSec = 2.0;
  bool _planApproved = false;
  String _exportStatus = 'Ready for Video, Still, glTF 2.0, or STL/3MF export';
  String _selectedPurpose = 'Story Planning';

  static const _shots = [
    ('shot_establishing', '1. Establishing Orbit', 0.0, 4.0),
    ('shot_tracking', '2. Traveller Tracking', 4.0, 9.0),
    ('shot_reveal', '3. Waterfall & Deer Reveal', 9.0, 13.5),
  ];

  static const _modelsByPurpose = <String, List<(String, String, String)>>{
    'Story Planning': [
      ('lokara-story-1.5b-q4', 'GGUF Q4_K_M • Apache-2.0', '1.4 GB peak RAM'),
      ('lokara-story-3b-q4', 'GGUF Q4_K_M • Apache-2.0', '2.6 GB peak RAM'),
    ],
    'World Planning': [
      ('lokara-world-2b-q4', 'GGUF Q4_K_M • MIT', '1.8 GB peak RAM'),
    ],
    'Camera Direction': [
      ('lokara-cam-1b-q4', 'GGUF Q4_0 • Apache-2.0', '1.1 GB peak RAM'),
    ],
  };

  String get _activeShotLabel {
    for (final (_, label, start, end) in _shots) {
      if (_playheadSec >= start && _playheadSec <= end) return label;
    }
    return _shots.first.$2;
  }

  Future<void> _triggerVideoExport() async {
    setState(() => _exportStatus = 'Preparing Android MediaCodec H.264/MP4...');
    final project = widget.controller.activeProject;
    final out = await LokaraPlatformChannels.startVideoExport(
      outputPath: 'Documents/LOKARA/Export/${project.projectId}.mp4',
      width: 1280,
      height: 720,
      fps: 30,
      durationSeconds: 13.5,
    );
    if (!mounted) return;
    setState(() {
      _exportStatus = out == null
          ? 'MediaCodec hardware pipeline staged (attach Android runtime to encode .mp4)'
          : 'Exported hardware MP4 to $out';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final project = widget.controller.activeProject;
    final models =
        _modelsByPurpose[_selectedPurpose] ??
        const <(String, String, String)>[];

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
            // 1. AI Director Plan Review
            LokaraCard(
              type: _planApproved
                  ? LokaraCardType.highlight
                  : LokaraCardType.blueprint,
              child: Column(
                children: [
                  LokaraSectionHeader(
                    title: 'AI Director Plan Review',
                    subtitle:
                        '${project.title} • Semantic anchors resolved deterministically by Rust',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        label: const Text('forest_path_start'),
                        backgroundColor: c.chipBackground,
                      ),
                      Chip(
                        label: const Text('waterfall_viewpoint'),
                        backgroundColor: c.chipBackground,
                      ),
                      Chip(
                        label: const Text('traveller_01 (Walk)'),
                        backgroundColor: c.chipSelected,
                      ),
                      Chip(
                        label: const Text('deer_01 (HeadLook)'),
                        backgroundColor: c.chipSelected,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LokaraPrimaryButton(
                    label: _planApproved
                        ? 'Plan Approved & Built'
                        : 'Approve & Build Plan',
                    icon: _planApproved
                        ? Icons.verified_rounded
                        : Icons.fact_check_rounded,
                    onPressed: () => setState(() => _planApproved = true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Interactive Camera & Animation Timeline
            LokaraCard(
              child: Column(
                children: [
                  LokaraSectionHeader(
                    title: 'Camera & Animation Timeline',
                    subtitle:
                        'Playhead: ${_playheadSec.toStringAsFixed(1)}s / 13.5s • $_activeShotLabel',
                  ),
                  Slider(
                    value: _playheadSec,
                    min: 0.0,
                    max: 13.5,
                    divisions: 27,
                    activeColor: c.sliderActive,
                    inactiveColor: c.sliderTrack,
                    onChanged: (v) => setState(() => _playheadSec = v),
                  ),
                  // Documented center-alignment exception: Timeline track lanes align along time axis
                  ..._shots.map((s) {
                    final active = _playheadSec >= s.$3 && _playheadSec <= s.$4;
                    return Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: active ? c.navigationSelected : c.surfaceMiddle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: active ? c.cardSelectedBorder : c.cardBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.videocam_rounded,
                            size: 18,
                            color: active ? c.iconSelected : c.iconSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.$2,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: c.textPrimary),
                            ),
                          ),
                          Text(
                            '${s.$3.toStringAsFixed(1)}s – ${s.$4.toStringAsFixed(1)}s',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Export Studio + Model Hub
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: metrics.isMultiPane ? 2 : 1,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent: 280,
              ),
              children: [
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
                        _exportStatus,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      LokaraPrimaryButton(
                        label: 'Export 720p MP4',
                        icon: Icons.movie_creation_rounded,
                        onPressed: _triggerVideoExport,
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
                        'Specialist Model Hub (SHA-256)',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        children: _modelsByPurpose.keys.map((p) {
                          final sel = p == _selectedPurpose;
                          return ChoiceChip(
                            label: Text(p),
                            selected: sel,
                            selectedColor: c.chipSelected,
                            onSelected: (_) =>
                                setState(() => _selectedPurpose = p),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      ...models.map(
                        (m) => Text(
                          '${m.$1} • ${m.$2} (${m.$3})',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textSecondary),
                        ),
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
                    onPressed: widget.onOpenDiagnostics,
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
