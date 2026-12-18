import 'package:flutter/material.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

class WorldEditorScreen extends StatefulWidget {
  const WorldEditorScreen({super.key, required this.controller});

  final LokaraStudioController controller;

  @override
  State<WorldEditorScreen> createState() => _WorldEditorScreenState();
}

class _WorldEditorScreenState extends State<WorldEditorScreen> {
  String _cameraMode = 'Orbit';
  String _selectedNodeId = 'waterfall_main';
  bool _showGrid = true;
  double _yawRad = 0.6;
  double _pitchRad = 0.45;
  final double _distanceM = 38.0;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final project = widget.controller.activeProject;

    final viewportPane = LokaraCard(
      type: LokaraCardType.highlight,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: metrics.isMultiPane ? 480 : 320,
        child: Stack(
          children: [
            // Interactive Orbit Gesture Surface forwarding to Google Filament channel
            GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  _yawRad += details.delta.dx * 0.01;
                  _pitchRad = (_pitchRad + details.delta.dy * 0.01).clamp(
                    -1.45,
                    1.45,
                  );
                });
                LokaraPlatformChannels.updateOrbit(
                  yawRad: _yawRad,
                  pitchRad: _pitchRad,
                  distanceMeters: _distanceM,
                );
              },
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.view_in_ar_rounded,
                        size: 54,
                        color: c.accentLight,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Google Filament PBR Surface',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(color: c.heading),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${project.title} • Seed ${project.seed}\nCamera: $_cameraMode (${_yawRad.toStringAsFixed(2)}, ${_pitchRad.toStringAsFixed(2)}) • Grid: ${_showGrid ? "ON" : "OFF"} • Selected: $_selectedNodeId',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Type C HUD Glass Overlay Bar
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: LokaraCard(
                type: LokaraCardType.hudGlass,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                borderRadius: 16,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final mode in ['Orbit', 'Free-Fly', 'Focus'])
                      ChoiceChip(
                        label: Text(mode),
                        selected: _cameraMode == mode,
                        selectedColor: c.chipSelected,
                        backgroundColor: c.chipBackground,
                        onSelected: (_) => setState(() => _cameraMode = mode),
                      ),
                    FilterChip(
                      label: const Text('Grid'),
                      selected: _showGrid,
                      selectedColor: c.chipSelected,
                      onSelected: (v) => setState(() => _showGrid = v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // Documented center-alignment exception: Scene hierarchy tree aligns along tree axis
    final hierarchyNodes = [
      ('terrain_main', 'Mountain Valley Terrain', Icons.terrain_rounded),
      ('waterfall_main', 'Valley Waterfall & River', Icons.water_rounded),
      (
        'traveller_01',
        'Traveller (Rigged Placeholder)',
        Icons.directions_walk_rounded,
      ),
      ('tree_cluster', 'Pine Forest (Instanced LOD)', Icons.park_rounded),
      ('camera_shot_1', 'Shot 1: Establishing Orbit', Icons.videocam_rounded),
    ];

    final hierarchyPane = LokaraCard(
      child: Column(
        children: [
          const LokaraSectionHeader(
            title: 'Scene Hierarchy & Inspector',
            subtitle:
                'Stable object identities preserve edits on local regeneration',
          ),
          const SizedBox(height: 8),
          ...hierarchyNodes.map((entry) {
            final (id, label, icon) = entry;
            final selected = _selectedNodeId == id;
            return ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: selected,
              selectedTileColor: c.navigationSelected,
              leading: Icon(
                icon,
                color: selected ? c.iconSelected : c.iconPrimary,
              ),
              title: Text(
                label,
                textAlign: TextAlign.start,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: c.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              onTap: () => setState(() => _selectedNodeId = id),
            );
          }),
        ],
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: metrics.isMultiPane
              ? [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: viewportPane),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: hierarchyPane),
                    ],
                  ),
                ]
              : [viewportPane, const SizedBox(height: 16), hierarchyPane],
        ),
      ),
    );
  }
}
