import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';
import 'software_viewport_painter.dart';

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
  bool _wireframe = false;
  double _yawRad = 0.6;
  double _pitchRad = 0.45;
  double _distanceM = 36.0;
  double _scaleStartDistance = 36.0;

  // Phase 6.2 Lighting, Environment, Material & Surface Lifecycle state
  double _sunElevationDeg = 32.0;
  double _sunAzimuthDeg = 42.0;
  bool _pointLightEnabled = true;
  bool _spotLightEnabled = false;
  String _environmentMood = 'golden_hour';
  String _materialPreset = 'terrain_pbr';
  bool _surfacePaused = false;
  int _recreationCount = 0;
  int _lastSurfaceWidth = 0;
  int _lastSurfaceHeight = 0;

  int? _textureId;
  int? _uploadedSeed;
  int _seedOffset = 0;
  LokaraPreviewMesh? _previewMesh;
  int _meshVertices = 0;
  int _meshTriangles = 0;
  double _nativeFps = 0.0;
  double _nativeFrameMs = 0.0;
  final ValueNotifier<double> _swFrameMs = ValueNotifier<double>(0.0);
  String _gpuBadge = '';
  Timer? _telemetryTimer;

  int get _effectiveSeed => widget.controller.activeProject.seed + _seedOffset;

  @override
  void initState() {
    super.initState();
    // Seed immediately so frame 1 paints a real 3D mesh on phones, laptops & web.
    final initialSeed = _effectiveSeed;
    _previewMesh = LokaraPreviewMesh.generateFallbackValley(initialSeed);
    _meshVertices = _previewMesh!.vertexCount;
    _meshTriangles = _previewMesh!.triangleCount;
    _gpuBadge =
        '3D Preview Rasterizer • $_meshVertices verts / $_meshTriangles tris';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _attachAndSyncWorld();
    });
  }

  @override
  void didUpdateWidget(covariant WorldEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_uploadedSeed != _effectiveSeed) {
      _syncMeshForSeed(_effectiveSeed);
    }
  }

  @override
  void dispose() {
    _telemetryTimer?.cancel();
    _swFrameMs.dispose();
    if (_textureId != null) {
      LokaraPlatformChannels.disposeFilamentSurface();
    }
    super.dispose();
  }

  Future<void> _attachAndSyncWorld() async {
    if (!mounted) return;
    final seed = _effectiveSeed;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final texId = await LokaraPlatformChannels.attachFilamentSurface(
        width: _lastSurfaceWidth > 0 ? _lastSurfaceWidth : 1280,
        height: _lastSurfaceHeight > 0 ? _lastSurfaceHeight : 720,
      );
      if (!mounted) return;
      if (texId != null) {
        setState(() {
          _textureId = texId;
          _surfacePaused = false;
        });
        await _syncMeshForSeed(seed, forceUpload: true);
        _startNativeTelemetryPolling();
        return;
      }
    }

    _syncMeshForSeed(seed);
  }

  void _startNativeTelemetryPolling() {
    _telemetryTimer?.cancel();
    _telemetryTimer = Timer.periodic(const Duration(milliseconds: 500), (
      _,
    ) async {
      if (!mounted || _textureId == null || _surfacePaused) return;
      final gpu = await LokaraPlatformChannels.getGpuProbeInfo();
      if (!mounted || gpu == null) return;
      setState(() {
        _nativeFps = gpu.fps;
        _nativeFrameMs = gpu.frameTimeMs;
        final fpsStr = _nativeFps > 0
            ? ' • ${_nativeFps.toStringAsFixed(0)} fps (${_nativeFrameMs.toStringAsFixed(1)} ms)'
            : '';
        _gpuBadge =
            '${gpu.renderer}$fpsStr • $_meshVertices verts / $_meshTriangles tris';
      });
    });
  }

  Future<void> _syncMeshForSeed(int seed, {bool forceUpload = false}) async {
    // Dirty-version guard: avoid redundant CPU-to-GPU buffer copies when seed is unchanged
    if (!forceUpload && _uploadedSeed == seed && _previewMesh != null) {
      return;
    }
    final probe = widget.controller.fetchProbeMesh(seed);
    final mesh = probe != null
        ? LokaraPreviewMesh(
            positions: probe.positions,
            colors: probe.colors,
            indices: probe.indices,
          )
        : LokaraPreviewMesh.generateFallbackValley(seed);

    _uploadedSeed = seed;
    _previewMesh = mesh;
    _meshVertices = mesh.vertexCount;
    _meshTriangles = mesh.triangleCount;

    if (_textureId != null) {
      await LokaraPlatformChannels.uploadSceneMesh(
        positions: mesh.positions,
        colors: mesh.colors,
        indices: mesh.indices,
      );
      await _pushCameraAndStateToNative();
    }

    if (mounted) {
      setState(() {
        _gpuBadge = _textureId != null
            ? 'GLES3 SurfaceTexture • $_meshVertices verts / $_meshTriangles tris'
            : '3D Preview Rasterizer • $_meshVertices verts / $_meshTriangles tris';
      });
    }
  }

  Future<void> _pushCameraAndStateToNative() async {
    if (_textureId == null) return;
    await LokaraPlatformChannels.updateOrbit(
      yawRad: _yawRad,
      pitchRad: _pitchRad,
      distanceMeters: _distanceM,
    );
    await LokaraPlatformChannels.setShowGrid(_showGrid);
    await LokaraPlatformChannels.setWireframe(_wireframe);
    await LokaraPlatformChannels.setSceneLighting(
      sunElevationDeg: _sunElevationDeg,
      sunAzimuthDeg: _sunAzimuthDeg,
      pointLightEnabled: _pointLightEnabled,
      spotLightEnabled: _spotLightEnabled,
      environmentMood: _environmentMood,
      materialPreset: _materialPreset,
    );
  }

  void _pushLightingToNative() {
    if (_textureId == null) return;
    LokaraPlatformChannels.setSceneLighting(
      sunElevationDeg: _sunElevationDeg,
      sunAzimuthDeg: _sunAzimuthDeg,
      pointLightEnabled: _pointLightEnabled,
      spotLightEnabled: _spotLightEnabled,
      environmentMood: _environmentMood,
      materialPreset: _materialPreset,
    );
  }

  void _updateCamera({double? yaw, double? pitch, double? distance}) {
    setState(() {
      if (yaw != null) _yawRad = yaw;
      if (pitch != null) _pitchRad = pitch.clamp(0.08, 1.42);
      if (distance != null) _distanceM = distance.clamp(10.0, 90.0);
    });
    if (_textureId != null) {
      LokaraPlatformChannels.updateOrbit(
        yawRad: _yawRad,
        pitchRad: _pitchRad,
        distanceMeters: _distanceM,
      );
    }
  }

  Future<void> _togglePauseSurface() async {
    final nextPaused = !_surfacePaused;
    setState(() => _surfacePaused = nextPaused);
    if (_textureId != null) {
      if (nextPaused) {
        await LokaraPlatformChannels.pauseFilamentSurface();
      } else {
        await LokaraPlatformChannels.resumeFilamentSurface();
      }
    }
  }

  Future<void> _recreateSurface() async {
    setState(() {
      _recreationCount += 1;
      _surfacePaused = false;
    });
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final newTexId = await LokaraPlatformChannels.recreateFilamentSurface(
        width: _lastSurfaceWidth > 0 ? _lastSurfaceWidth : 1280,
        height: _lastSurfaceHeight > 0 ? _lastSurfaceHeight : 720,
      );
      if (mounted && newTexId != null) {
        setState(() => _textureId = newTexId);
        await _pushCameraAndStateToNative();
      }
    }
  }

  void _openRendererComparisonSheet(BuildContext context) {
    final report = widget.controller.rendererSelectionReport;
    final integ = widget.controller.rendererIntegrationSpec;
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceStart,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.80,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (sheetCtx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Phase 6.1 — Renderer Selection Prototype',
              textAlign: TextAlign.center,
              style: Theme.of(sheetCtx).textTheme.titleLarge
                  ?.copyWith(color: c.heading),
            ),
            const SizedBox(height: 6),
            Text(
              'Selected: ${report.selectedPrimaryBackend} • Mobile: ${report.activeMobilePrototype}',
              textAlign: TextAlign.center,
              style: Theme.of(sheetCtx).textTheme.bodySmall
                  ?.copyWith(color: c.success, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            LokaraCard(
              child: Text(
                report.decisionRationale,
                style: Theme.of(sheetCtx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            LokaraCard(
              type: LokaraCardType.blueprint,
              child: Text(
                'Phase 6.2 Integration Contract (v${integ.specVersion}):\n'
                'Lights: ${integ.lightTypes.join(" • ")}\n'
                'Moods: ${integ.environmentMoods.join(", ")}\n'
                'Materials: ${integ.materialPresets.join(", ")}\n'
                'Lifecycle: ${integ.lifecycleEvents.join(", ")}\n\n'
                '${integ.cpuCopyPolicy}',
                style: Theme.of(sheetCtx).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary, height: 1.4),
              ),
            ),
            for (final cand in report.candidates) ...[
              const SizedBox(height: 10),
              LokaraCard(
                type: cand.backendId == report.selectedPrimaryBackend
                    ? LokaraCardType.highlight
                    : LokaraCardType.standard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${cand.displayName} (${cand.licenceSpdx})',
                      style: Theme.of(sheetCtx).textTheme.titleSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Status: ${cand.prototypeStatus}\n'
                      'GPU Support: ${cand.androidGpuSupport}\n'
                      'Memory / Frame Time: ${cand.memoryAndFrameTime}\n'
                      'Flutter Surface: ${cand.flutterSurfaceIntegration}\n'
                      'Materials & Lighting: ${cand.materialAndLighting}\n'
                      'Licence Compatible: ${cand.licenceCompatible ? "Yes" : "No"}',
                      style: Theme.of(sheetCtx).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final project = widget.controller.activeProject;
    final activeMesh = _previewMesh;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    if (_uploadedSeed != null && _uploadedSeed != _effectiveSeed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncMeshForSeed(_effectiveSeed);
      });
    }

    final viewportPane = LokaraCard(
      type: LokaraCardType.highlight,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: metrics.isMultiPane ? 500 : 370,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final pxW = (constraints.maxWidth * dpr).round().clamp(64, 4096);
            final pxH = (constraints.maxHeight * dpr).round().clamp(64, 4096);
            if (_textureId != null &&
                (pxW != _lastSurfaceWidth || pxH != _lastSurfaceHeight)) {
              _lastSurfaceWidth = pxW;
              _lastSurfaceHeight = pxH;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _textureId != null) {
                  LokaraPlatformChannels.resizeFilamentSurface(
                    width: pxW,
                    height: pxH,
                  );
                }
              });
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _textureId != null
                        ? Texture(textureId: _textureId!)
                        : (activeMesh != null
                              ? RepaintBoundary(
                                  child: CustomPaint(
                                    painter: LokaraSoftware3dPainter(
                                      mesh: activeMesh,
                                      yawRad: _yawRad,
                                      pitchRad: _pitchRad,
                                      distanceM: _distanceM,
                                      showGrid: _showGrid,
                                      wireframe: _wireframe,
                                      tokens: c,
                                      sunElevationDeg: _sunElevationDeg,
                                      sunAzimuthDeg: _sunAzimuthDeg,
                                      pointLightEnabled: _pointLightEnabled,
                                      spotLightEnabled: _spotLightEnabled,
                                      environmentMood: _environmentMood,
                                      materialPreset: _materialPreset,
                                      onFrameStats: (ms) {
                                        if ((ms - _swFrameMs.value).abs() >
                                            0.25) {
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                                if (mounted) {
                                                  _swFrameMs.value = ms;
                                                }
                                              });
                                        }
                                      },
                                    ),
                                  ),
                                )
                              : Center(
                                  child: CircularProgressIndicator(
                                    color: c.accent,
                                  ),
                                )),
                  ),

                  // Unified Drag-Orbit, Pinch-Zoom & Mouse-Wheel Zoom surface
                  Positioned.fill(
                    child: Listener(
                      onPointerSignal: (event) {
                        if (event is PointerScrollEvent) {
                          _updateCamera(
                            distance: _distanceM + event.scrollDelta.dy * 0.04,
                          );
                        }
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onScaleStart: (_) {
                          _scaleStartDistance = _distanceM;
                        },
                        onScaleUpdate: (details) {
                          final nextDist = details.pointerCount >= 2
                              ? _scaleStartDistance /
                                    details.scale.clamp(0.3, 4.0)
                              : _distanceM;
                          _updateCamera(
                            yaw: _yawRad + details.focalPointDelta.dx * 0.012,
                            pitch:
                                _pitchRad + details.focalPointDelta.dy * 0.012,
                            distance: nextDist,
                          );
                        },
                      ),
                    ),
                  ),

                  // Paused overlay badge
                  if (_surfacePaused)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: c.backgroundEnd.withValues(alpha: 0.45),
                          child: Center(
                            child: LokaraCard(
                              type: LokaraCardType.hudGlass,
                              child: Text(
                                'Surface Paused (lifecycle safe)',
                                style: Theme.of(ctx).textTheme.labelLarge
                                    ?.copyWith(color: c.warning),
                              ),
                            ),
                          ),
                        ),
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
                        child: ValueListenableBuilder<double>(
                          valueListenable: _swFrameMs,
                          builder: (badgeCtx, swMs, _) {
                            final timing = _textureId == null && swMs > 0
                                ? ' • ${swMs.toStringAsFixed(1)} ms/frame'
                                : '';
                            return Text(
                              '${project.title} (Seed $_effectiveSeed) • $_gpuBadge$timing',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(badgeCtx).textTheme.labelSmall
                                  ?.copyWith(color: c.textPrimary),
                            );
                          },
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
                        horizontal: 10,
                        vertical: 8,
                      ),
                      borderRadius: 16,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final mode in ['Orbit', 'Focus'])
                            ChoiceChip(
                              label: Text(mode),
                              selected: _cameraMode == mode,
                              selectedColor: c.chipSelected,
                              backgroundColor: c.chipBackground,
                              onSelected: (_) {
                                _cameraMode = mode;
                                if (mode == 'Focus') {
                                  _updateCamera(
                                    yaw: 0.6,
                                    pitch: 0.45,
                                    distance: 26.0,
                                  );
                                } else {
                                  _updateCamera(distance: 36.0);
                                }
                              },
                            ),
                          FilterChip(
                            label: const Text('Grid'),
                            selected: _showGrid,
                            selectedColor: c.chipSelected,
                            onSelected: (v) {
                              setState(() => _showGrid = v);
                              if (_textureId != null) {
                                LokaraPlatformChannels.setShowGrid(v);
                              }
                            },
                          ),
                          FilterChip(
                            label: const Text('Wireframe'),
                            selected: _wireframe,
                            selectedColor: c.chipSelected,
                            onSelected: (v) {
                              setState(() => _wireframe = v);
                              if (_textureId != null) {
                                LokaraPlatformChannels.setWireframe(v);
                              }
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.casino_outlined, size: 16),
                            label: const Text('Reseed'),
                            onPressed: () {
                              setState(() => _seedOffset += 1);
                              _syncMeshForSeed(
                                _effectiveSeed,
                                forceUpload: true,
                              );
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.compare_outlined,
                              size: 16,
                            ),
                            label: const Text('Compare 6.1'),
                            onPressed: () =>
                                _openRendererComparisonSheet(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    final lightingAndLifecyclePane = LokaraCard(
      type: LokaraCardType.blueprint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LokaraSectionHeader(
            title: 'Lights, Environment & Surface Lifecycle (6.2)',
            subtitle: 'Live directional sun, point & spot lights, moods, materials & zero-copy upload guards',
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('golden_hour', 'Golden Hour'),
                ('daylight', 'Daylight'),
                ('dusk', 'Dusk'),
                ('alpine_mist', 'Alpine Mist'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _environmentMood == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _environmentMood = key);
                    _pushLightingToNative();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in [
                ('terrain_pbr', 'Terrain PBR'),
                ('clay_matte', 'Clay Matte'),
                ('metallic', 'Metallic'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _materialPreset == key,
                  selectedColor: c.chipSelected,
                  backgroundColor: c.chipBackground,
                  onSelected: (_) {
                    setState(() => _materialPreset = key);
                    _pushLightingToNative();
                  },
                ),
              FilterChip(
                label: const Text('Point Light'),
                selected: _pointLightEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _pointLightEnabled = v);
                  _pushLightingToNative();
                },
              ),
              FilterChip(
                label: const Text('Spot Light'),
                selected: _spotLightEnabled,
                selectedColor: c.chipSelected,
                onSelected: (v) {
                  setState(() => _spotLightEnabled = v);
                  _pushLightingToNative();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Sun Elevation: ${_sunElevationDeg.round()}° (LIGHT-001 floor 8°) • Azimuth: ${_sunAzimuthDeg.round()}°',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          Slider(
            value: _sunElevationDeg,
            min: 8,
            max: 85,
            divisions: 77,
            onChanged: (v) {
              setState(() => _sunElevationDeg = v);
              _pushLightingToNative();
            },
          ),
          Slider(
            value: _sunAzimuthDeg,
            min: 0,
            max: 360,
            divisions: 72,
            onChanged: (v) {
              setState(() => _sunAzimuthDeg = v);
              _pushLightingToNative();
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _togglePauseSurface,
                icon: Icon(
                  _surfacePaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                label: Text(
                  _surfacePaused ? 'Resume Surface' : 'Pause Surface',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _recreateSurface,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(
                  _recreationCount > 0
                      ? 'Recreate Surface ($_recreationCount)'
                      : 'Recreate Surface',
                ),
              ),
            ],
          ),
        ],
      ),
    );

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
            subtitle: 'Drag to orbit • Pinch or scroll to zoom • Tap Reseed for live regeneration',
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
                  const SizedBox(height: 16),
                  lightingAndLifecyclePane,
                ]
              : [
                  viewportPane,
                  const SizedBox(height: 16),
                  lightingAndLifecyclePane,
                  const SizedBox(height: 16),
                  hierarchyPane,
                ],
        ),
      ),
    );
  }
}
