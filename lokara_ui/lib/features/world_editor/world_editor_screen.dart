import 'package:flutter/foundation.dart';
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
  double _distanceM = 36.0;

  int? _textureId;
  int? _uploadedSeed;
  int _meshVertices = 0;
  int _meshTriangles = 0;
  String _gpuBadge = 'Attaching 3D surface...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _attachAndSyncWorld();
    });
  }

  @override
  void didUpdateWidget(covariant WorldEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final seed = widget.controller.activeProject.seed;
    if (_uploadedSeed != seed) {
      _syncRustMeshToGpu(seed);
    }
  }

  @override
  void dispose() {
    if (_textureId != null) {
      LokaraPlatformChannels.disposeFilamentSurface();
    }
    super.dispose();
  }

  Future<void> _attachAndSyncWorld() async {
    if (!mounted) return;
    final seed = widget.controller.activeProject.seed;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final texId = await LokaraPlatformChannels.attachFilamentSurface(
        width: 1280,
        height: 720,
      );
      if (!mounted) return;
      if (texId != null) {
        setState(() {
          _textureId = texId;
        });
        await _syncRustMeshToGpu(seed);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        final gpu = await LokaraPlatformChannels.getGpuProbeInfo();
        if (!mounted) return;
        setState(() {
          if (gpu != null) {
            _gpuBadge =
                '${gpu.renderer} • $_meshVertices verts / $_meshTriangles tris';
          }
        });
        return;
      }
    }

    // Fallback when running without Android SurfaceTexture (Web / Linux widget tests)
    final probe = widget.controller.fetchProbeMesh(seed);
    if (!mounted) return;
    setState(() {
      _uploadedSeed = seed;
      _meshVertices = probe?.vertexCount ?? 0;
      _meshTriangles = probe?.triangleCount ?? 0;
      _gpuBadge = widget.controller.nativeConnected
          ? 'Rust mesh ready ($_meshVertices verts / $_meshTriangles tris)'
          : 'UI Preview Mode (install Android APK for live GLES3/Filament SurfaceTexture)';
    });
  }

  Future<void> _syncRustMeshToGpu(int seed) async {
    final probe = widget.controller.fetchProbeMesh(seed);
    if (probe == null) return;
    _uploadedSeed = seed;
    _meshVertices = probe.vertexCount;
    _meshTriangles = probe.triangleCount;
    await LokaraPlatformChannels.uploadSceneMesh(
      positions: probe.positions,
      colors: probe.colors,
      indices: probe.indices,
    );
    await LokaraPlatformChannels.updateOrbit(
      yawRad: _yawRad,
      pitchRad: _pitchRad,
      distanceMeters: _distanceM,
    );
    await LokaraPlatformChannels.setShowGrid(_showGrid);
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final project = widget.controller.activeProject;

    if (_uploadedSeed != null && _uploadedSeed != project.seed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncRustMeshToGpu(project.seed);
      });
    }

    final viewportPane = LokaraCard(
      type: LokaraCardType.highlight,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: metrics.isMultiPane ? 480 : 340,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              // Native Zero-Copy GPU Texture when running on Android, otherwise honest host fallback
              Positioned.fill(
                child: _textureId != null
                    ? Texture(textureId: _textureId!)
                    : Center(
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
                                'Native 3D Viewport Surface',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(color: c.heading),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${project.title} • Seed ${project.seed}\n$_gpuBadge',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),

              // Transparent Orbit/Zoom Gesture Surface forwarding to Android GL/Filament camera
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanUpdate: (details) {
                    setState(() {
                      _yawRad += details.delta.dx * 0.012;
                      _pitchRad = (_pitchRad + details.delta.dy * 0.012).clamp(
                        0.08,
                        1.42,
                      );
                    });
                    LokaraPlatformChannels.updateOrbit(
                      yawRad: _yawRad,
                      pitchRad: _pitchRad,
                      distanceMeters: _distanceM,
                    );
                  },
                ),
              ),

              // Top Status Pill
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Center(
                  child: LokaraCard(
                    type: LokaraCardType.hudGlass,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    borderRadius: 14,
                    child: Text(
                      '${project.title} (Seed ${project.seed}) • $_gpuBadge',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: c.textPrimary),
                    ),
                  ),
                ),
              ),

              // Type C HUD Glass Overlay Control Bar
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
                          onSelected: (_) {
                            setState(() {
                              _cameraMode = mode;
                              if (mode == 'Focus') {
                                _yawRad = 0.6;
                                _pitchRad = 0.45;
                                _distanceM = 28.0;
                              } else if (mode == 'Orbit') {
                                _distanceM = 36.0;
                              }
                            });
                            LokaraPlatformChannels.updateOrbit(
                              yawRad: _yawRad,
                              pitchRad: _pitchRad,
                              distanceMeters: _distanceM,
                            );
                          },
                        ),
                      FilterChip(
                        label: const Text('Grid'),
                        selected: _showGrid,
                        selectedColor: c.chipSelected,
                        onSelected: (v) {
                          setState(() => _showGrid = v);
                          LokaraPlatformChannels.setShowGrid(v);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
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
